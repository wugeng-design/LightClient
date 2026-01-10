/// Roster 管理器
///
/// 职责：
/// - XMPP Roster 同步（XEP-0144）
/// - 联系人本地存储
/// - Roster Push 处理
/// - 订阅关系管理
///
/// 架构位置：
/// ```
/// SyncRepositoryImpl.syncRoster()
///          ↓ 直接调用
/// RosterManager.syncRoster()
///          ↓
/// SendCoordinator + RosterDao + EventBus
/// ```
///
/// 设计决策：
/// - 抽象接口支持 mock 测试
/// - 直接被 Repository 调用，不再绕道 DataSyncCoordinator
/// - 内部维护已处理 JID 去重
library;

import 'dart:async';

import 'package:arise_edx/features/im_v2/core/async/cancellation_token.dart';
import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/data/module/send_coordinator.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/roster_dao.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import 'package:whixp/whixp.dart' as whixp show RosterManager;

// ============================================================================
// 抽象接口
// ============================================================================

/// Roster 管理器接口
///
/// 定义 Roster（联系人列表）同步的契约
abstract class RosterManager {
  /// 同步 Roster
  ///
  /// 请求服务器返回完整联系人列表，保存到本地数据库
  ///
  /// [token] 取消令牌，支持中断
  /// 返回同步结果
  Future<RosterSyncResult> syncRoster(CancellationToken token);

  /// 获取本地缓存的联系人列表
  Future<List<RosterEntry>> getCachedRoster();

  /// 获取联系人数量
  Future<int> getContactCount();

  /// 添加联系人（发送订阅请求）
  ///
  /// [bareJid] 对方 JID
  /// [name] 显示名称（可选）
  /// [group] 分组名称（可选）
  Future<void> addContact(String bareJid, {String? name, String? group});

  /// 移除联系人
  Future<void> removeContact(String bareJid);

  /// 接受订阅请求
  Future<void> acceptSubscription(String bareJid);

  /// 拒绝订阅请求
  Future<void> rejectSubscription(String bareJid);

  /// 重置同步状态（用于下次完整同步）
  void resetSyncState();

  /// 释放资源
  void dispose();
}

// ============================================================================
// 数据类
// ============================================================================

/// Roster 同步结果
class RosterSyncResult {
  /// 是否成功
  final bool success;

  /// 同步的联系人总数
  final int totalCount;

  /// 新发现的联系人 JID 集合
  final Set<String> newJids;

  /// 耗时
  final Duration duration;

  /// 错误信息（失败时）
  final String? error;

  const RosterSyncResult._({
    required this.success,
    required this.totalCount,
    required this.newJids,
    required this.duration,
    this.error,
  });

  factory RosterSyncResult.success({
    required int totalCount,
    required Set<String> newJids,
    required Duration duration,
  }) {
    return RosterSyncResult._(
      success: true,
      totalCount: totalCount,
      newJids: newJids,
      duration: duration,
    );
  }

  factory RosterSyncResult.failure({
    required String error,
    required Duration duration,
  }) {
    return RosterSyncResult._(
      success: false,
      totalCount: 0,
      newJids: const {},
      duration: duration,
      error: error,
    );
  }

  /// 新发现的联系人数量
  int get newCount => newJids.length;

  @override
  String toString() =>
      'RosterSyncResult(success: $success, total: $totalCount, new: $newCount)';
}

/// Roster 条目
class RosterEntry {
  /// 联系人 JID
  final String bareJid;

  /// 显示名称
  final String? name;

  /// 订阅关系
  /// - 'none': 无订阅
  /// - 'to': 已订阅对方
  /// - 'from': 对方已订阅我
  /// - 'both': 双向订阅
  final String subscription;

  /// 分组列表
  final List<String> groups;

  const RosterEntry({
    required this.bareJid,
    this.name,
    required this.subscription,
    this.groups = const [],
  });

  /// 是否双向好友
  bool get isMutualFriend => subscription == 'both';

  /// 是否已订阅对方
  bool get hasSubscribedTo => subscription == 'to' || subscription == 'both';

  /// 是否被对方订阅
  bool get isSubscribedFrom => subscription == 'from' || subscription == 'both';
}

// ============================================================================
// 实现类
// ============================================================================

/// Roster 管理器实现
class RosterManagerImpl implements RosterManager {
  final SendCoordinator _sendCoordinator;
  final EventBus _eventBus;
  final RosterDao _rosterDao;

  /// 数据库刷新回调
  final Future<void> Function()? _flushCallback;

  /// 已处理的 JID（用于去重，识别新联系人）
  final Set<String> _processedJids = {};

  /// 同步超时时间
  static const _syncTimeout = Duration(seconds: 10);

  /// 日志标签
  static const String _tag = 'RosterManager';

  RosterManagerImpl({
    required SendCoordinator sendCoordinator,
    required EventBus eventBus,
    required RosterDao rosterDao,
    Future<void> Function()? flushCallback,
  })  : _sendCoordinator = sendCoordinator,
        _eventBus = eventBus,
        _rosterDao = rosterDao,
        _flushCallback = flushCallback;

  @override
  Future<RosterSyncResult> syncRoster(CancellationToken token) async {
    final stopwatch = Stopwatch()..start();
    imLog('📥 开始 Roster 同步...', tag: _tag);

    final completer = Completer<int>();
    StreamSubscription<RosterSyncCompleted>? subscription;

    try {
      token.throwIfCancelled();

      // 1. 先订阅事件，再发送请求，避免竞态
      subscription = _eventBus.on<RosterSyncCompleted>().listen((event) {
        imLog('📥 收到 RosterSyncCompleted (${event.contactCount} 个联系人)',
            tag: _tag);
        if (!completer.isCompleted) {
          completer.complete(event.contactCount);
        }
      });

      // 2. 发送 Roster 请求
      await _sendCoordinator.requestRoster();

      token.throwIfCancelled();

      // 3. 等待事件（带超时保护）
      final contactCount = await completer.future.timeout(
        _syncTimeout,
        onTimeout: () {
          imLogWarn('Roster 同步超时', tag: _tag);
          return 0;
        },
      );

      // 4. 等待数据库写入完成
      await _flushCallback?.call();

      token.throwIfCancelled();

      // 5. 获取所有联系人，与已处理列表对比找出新增
      final rosters = await _rosterDao.getAll();
      final newJids = <String>{};

      for (final roster in rosters) {
        if (!_processedJids.contains(roster.bareJid)) {
          newJids.add(roster.bareJid);
          _processedJids.add(roster.bareJid);
        }
      }

      stopwatch.stop();

      final result = RosterSyncResult.success(
        totalCount: rosters.length,
        newJids: newJids,
        duration: stopwatch.elapsed,
      );

      imLogSuccess(
        '📥 Roster 完成: ${result.totalCount} 个联系人，${result.newCount} 个新增 (${stopwatch.elapsedMilliseconds}ms)',
        tag: _tag,
      );

      return result;
    } on CancelledException {
      stopwatch.stop();
      imLog('📥 Roster 同步被取消', tag: _tag);
      return RosterSyncResult.failure(
        error: 'Cancelled',
        duration: stopwatch.elapsed,
      );
    } catch (e, stack) {
      stopwatch.stop();
      imLogError('📥 Roster 同步失败', tag: _tag, error: e, stackTrace: stack);
      return RosterSyncResult.failure(
        error: e.toString(),
        duration: stopwatch.elapsed,
      );
    } finally {
      await subscription?.cancel();
    }
  }

  @override
  Future<List<RosterEntry>> getCachedRoster() async {
    try {
      final rosters = await _rosterDao.getAll();
      return rosters.map((r) => RosterEntry(
        bareJid: r.bareJid,
        name: r.name,
        subscription: r.subscription ?? 'none',
        groups: [], // 当前 DAO 模型可能不含 groups
      )).toList();
    } catch (e) {
      imLogWarn('获取缓存 Roster 失败: $e', tag: _tag);
      return [];
    }
  }

  @override
  Future<int> getContactCount() async {
    try {
      return await _rosterDao.getCount();
    } catch (e) {
      return 0;
    }
  }

  @override
  Future<void> addContact(String bareJid, {String? name, String? group}) async {
    imLog('添加联系人: $bareJid', tag: _tag);
    // 使用 whixp RosterManager 发送订阅请求
    whixp.RosterManager.subscribe(bareJid);
    // 后续处理由 SubscriptionHandler 完成
  }

  @override
  Future<void> removeContact(String bareJid) async {
    imLog('移除联系人: $bareJid', tag: _tag);
    // 使用 whixp RosterManager 发送取消订阅
    whixp.RosterManager.unsubscribe(bareJid);
    await _rosterDao.deleteByBareJid(bareJid);
    _processedJids.remove(bareJid);
  }

  @override
  Future<void> acceptSubscription(String bareJid) async {
    imLog('接受订阅: $bareJid', tag: _tag);
    // 使用 whixp RosterManager 发送已订阅确认
    whixp.RosterManager.subscribed(bareJid);
    // 同时发送订阅请求，建立双向关系
    whixp.RosterManager.subscribe(bareJid);
  }

  @override
  Future<void> rejectSubscription(String bareJid) async {
    imLog('拒绝订阅: $bareJid', tag: _tag);
    // 使用 whixp RosterManager 发送取消订阅确认
    whixp.RosterManager.unsubscribed(bareJid);
  }

  @override
  void resetSyncState() {
    _processedJids.clear();
    imLog('已重置同步状态', tag: _tag);
  }

  @override
  void dispose() {
    _processedJids.clear();
    imLog('RosterManager disposed', tag: _tag);
  }
}
