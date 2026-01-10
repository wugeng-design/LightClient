/// Roster 同步服务
///
/// 职责：
/// - 发送 Roster 请求
/// - 等待 RosterSyncCompleted 事件
/// - 返回联系人 JID 列表
///
/// 从 DataSyncCoordinator._syncRosterQuick() 提取
library;

import 'dart:async';

import 'package:arise_edx/features/im_v2/core/async/cancellation_token.dart';
import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/roster_dao.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import '../../../module/send_coordinator.dart';
import 'sync_service.dart';

/// Roster 同步服务
class RosterSyncService implements SyncService {
  final SendCoordinator _sendCoordinator;
  final EventBus _eventBus;
  final RosterDao _rosterDao;
  final Future<void> Function()? _flushCallback;

  /// 已处理的会话 JID（用于去重）
  final Set<String> _processedJids = {};

  /// 同步超时时间
  static const _syncTimeout = Duration(seconds: 10);

  RosterSyncService({
    required SendCoordinator sendCoordinator,
    required EventBus eventBus,
    required RosterDao rosterDao,
    Future<void> Function()? flushCallback,
  })  : _sendCoordinator = sendCoordinator,
        _eventBus = eventBus,
        _rosterDao = rosterDao,
        _flushCallback = flushCallback;

  @override
  String get name => 'RosterSync';

  /// 标记 JID 已处理
  void markProcessed(String jid) {
    _processedJids.add(jid);
  }

  /// 批量标记 JID 已处理
  void markProcessedAll(Iterable<String> jids) {
    _processedJids.addAll(jids);
  }

  /// 清除已处理记录
  void clearProcessed() {
    _processedJids.clear();
  }

  @override
  Future<bool> sync(CancellationToken token) async {
    final result = await syncRoster(token);
    return result.success;
  }

  /// 同步 Roster
  ///
  /// 返回同步结果，包含新发现的联系人 JID 列表
  Future<SyncResult<Set<String>>> syncRoster(CancellationToken token) async {
    final stopwatch = Stopwatch()..start();
    imLog('📥 请求 Roster...', tag: 'RosterSync');

    final completer = Completer<void>();
    StreamSubscription<RosterSyncCompleted>? subscription;

    try {
      token.throwIfCancelled();

      // 先订阅事件，再发送请求，避免竞态
      subscription = _eventBus.on<RosterSyncCompleted>().listen((event) {
        imLog('📥 收到 RosterSyncCompleted (${event.contactCount} 个联系人)',
            tag: 'RosterSync');
        if (!completer.isCompleted) {
          completer.complete();
        }
      });

      // 发送请求
      await _sendCoordinator.requestRoster();

      token.throwIfCancelled();

      // 等待事件（带超时保护）
      await completer.future.timeout(
        _syncTimeout,
        onTimeout: () {
          imLogWarn('Roster 同步超时', tag: 'RosterSync');
        },
      );

      // 等待数据库写入完成
      await _flushCallback?.call();

      token.throwIfCancelled();

      // 获取所有好友关系，与已处理列表去重
      final rosters = await _rosterDao.getAll();
      final newJids = <String>{};

      for (final roster in rosters) {
        if (!_processedJids.contains(roster.bareJid)) {
          newJids.add(roster.bareJid);
        }
      }

      stopwatch.stop();
      imLogSuccess(
          'Roster 完成: ${rosters.length} 个联系人，${newJids.length} 个新',
          tag: 'RosterSync');

      return SyncResult.success(newJids, stopwatch.elapsed);
    } on CancelledException {
      stopwatch.stop();
      return SyncResult.failure('Cancelled', stopwatch.elapsed);
    } catch (e) {
      stopwatch.stop();
      imLogWarn('Roster 同步失败: $e', tag: 'RosterSync');
      return SyncResult.failure(e.toString(), stopwatch.elapsed);
    } finally {
      await subscription?.cancel();
    }
  }

  @override
  void dispose() {
    _processedJids.clear();
  }
}
