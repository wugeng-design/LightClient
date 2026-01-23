/// MUC (Multi-User Chat) 管理器
///
/// 职责：
/// - Bookmarks 同步：获取 XMPP 书签列表
/// - 群组数据库管理：保存群组到 Groups/Conversations 表
/// - MUC 房间加入：发送 presence 加入群聊
/// - 自我存在确认：等待服务器 self-presence 响应
/// - 并发控制：批量加入时控制并发数
///
/// 架构位置：
/// ```
/// DataSyncOrchestrator / GroupRepository
///          ↓
/// MucManager.syncBookmarks() / joinGroups()
///          ↓
/// SendCoordinator + GroupsDao + ConversationsDao + EventBus
/// ```
///
/// 与其他 Manager 的关系：
/// - MucManager: 负责 Bookmarks 和 MUC 加入
/// - MamManager: 负责 MAM 历史消息拉取
/// - ClassSyncManager: 负责班级发现和成员同步
///
/// 设计决策：
/// - 抽象接口支持 mock 测试
/// - 事件驱动等待 self-presence 确认
/// - 支持增量同步（通过已处理 JID 去重）
library;

import 'dart:async';

import 'package:arise_edx/features/im_v2/core/async/cancellation_token.dart';
import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import 'package:arise_edx/features/im_v2/data/module/send_coordinator.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/app_database.dart'
    show Group, GroupsCompanion;
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/conversations_dao.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/groups_dao.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import 'package:drift/drift.dart' show Value;
import 'package:whixp/whixp.dart' show ConferenceBookmark;

import '../../models/sync_types.dart';
import 'room_join_state_tracker.dart';

// ============================================================================
// 抽象接口
// ============================================================================

/// MUC 管理器接口
///
/// 定义 Bookmarks 同步和 MUC 房间操作的契约
abstract class MucManager {
  /// 同步 Bookmarks
  ///
  /// 从服务器获取书签列表，保存到本地数据库
  ///
  /// [token] 取消令牌
  /// 返回同步结果
  Future<BookmarksSyncResult> syncBookmarks(CancellationToken token);

  /// 加入多个群聊
  ///
  /// [groups] 要加入的群组列表
  /// [nickname] 加入时使用的昵称
  /// [token] 取消令牌
  /// [concurrent] 并发数（默认 5）
  /// 返回加入结果
  Future<MucJoinResult> joinGroups(
    List<Group> groups,
    String nickname,
    CancellationToken token, {
    int concurrent = 5,
  });

  /// 加入单个群聊房间
  ///
  /// [roomBareJid] 群 JID
  /// [name] 群名称（用于日志）
  /// [nickname] 加入时使用的昵称
  /// [token] 取消令牌
  /// 返回是否成功
  Future<bool> joinSingleRoom(
    String roomBareJid,
    String name,
    String nickname,
    CancellationToken token,
  );

  /// 离开群聊房间
  ///
  /// [roomBareJid] 群 JID
  Future<void> leaveRoom(String roomBareJid);

  /// 获取所有本地群组
  Future<List<Group>> getAllGroups();

  /// 获取新发现的群组 JID
  ///
  /// 与已处理列表对比，返回新发现的 JID
  Future<Set<String>> getNewGroupJids();

  /// 标记 JID 已处理
  void markProcessed(String jid);

  /// 批量标记 JID 已处理
  void markProcessedAll(Iterable<String> jids);

  /// 重置同步状态（清除已处理列表）
  void resetSyncState();

  /// 释放资源
  void dispose();
}

// ============================================================================
// 数据类
// ============================================================================

/// Bookmarks 同步结果
class BookmarksSyncResult {
  /// 是否成功
  final bool success;

  /// 书签总数
  final int totalCount;

  /// 新发现的群组 JID（首次出现在 bookmarks 中）
  final Set<String> newJids;

  /// 耗时
  final Duration duration;

  /// 错误信息（失败时）
  final String? error;

  /// 原始书签列表（成功时）
  final List<ConferenceBookmark> bookmarks;

  const BookmarksSyncResult._({
    required this.success,
    required this.totalCount,
    required this.newJids,
    required this.duration,
    required this.bookmarks,
    this.error,
  });

  factory BookmarksSyncResult.success({
    required int totalCount,
    required Set<String> newJids,
    required Duration duration,
    required List<ConferenceBookmark> bookmarks,
  }) {
    return BookmarksSyncResult._(
      success: true,
      totalCount: totalCount,
      newJids: newJids,
      duration: duration,
      bookmarks: bookmarks,
    );
  }

  factory BookmarksSyncResult.failure({
    required String error,
    required Duration duration,
  }) {
    return BookmarksSyncResult._(
      success: false,
      totalCount: 0,
      newJids: const {},
      duration: duration,
      bookmarks: const [],
      error: error,
    );
  }

  /// 新发现的群组数量
  int get newCount => newJids.length;

  @override
  String toString() =>
      'BookmarksSyncResult(success: $success, total: $totalCount, new: $newCount)';
}

// ============================================================================
// 实现类
// ============================================================================

/// MUC 管理器实现
class MucManagerImpl implements MucManager {
  final SendCoordinator _sendCoordinator;
  final EventBus _eventBus;
  final GroupsDao _groupsDao;
  final ConversationsDao _conversationsDao;

  /// 房间加入状态追踪器
  ///
  /// 🔧 修复：群加入成功后立即标记状态，确保后续 MAM 同步能正确执行
  /// 解决时序问题：joinSingleRoom 返回时，MucRejoinHandler 的 onRoomJoined 可能还未执行
  final RoomJoinStateTracker? _roomStateTracker;

  /// 数据库刷新回调
  final Future<void> Function()? _flushCallback;

  /// 已处理的群组 JID（用于去重，识别新群组）
  final Set<String> _processedJids = {};

  /// 日志标签
  static const String _tag = 'MucManager';

  /// 加入超时时间
  static const Duration _joinTimeout = Duration(seconds: 5);

  /// 批次间延迟
  static const Duration _batchDelay = Duration(milliseconds: 50);

  MucManagerImpl({
    required SendCoordinator sendCoordinator,
    required EventBus eventBus,
    required GroupsDao groupsDao,
    required ConversationsDao conversationsDao,
    RoomJoinStateTracker? roomStateTracker,
    Future<void> Function()? flushCallback,
  })  : _sendCoordinator = sendCoordinator,
        _eventBus = eventBus,
        _groupsDao = groupsDao,
        _conversationsDao = conversationsDao,
        _roomStateTracker = roomStateTracker,
        _flushCallback = flushCallback;

  @override
  Future<BookmarksSyncResult> syncBookmarks(CancellationToken token) async {
    final stopwatch = Stopwatch()..start();
    imLog('📥 开始同步 Bookmarks...', tag: _tag);

    try {
      token.throwIfCancelled();

      // 1. 从服务器获取书签
      final bookmarks = await _sendCoordinator.getBookmarks();
      imLog('📥 获取到 ${bookmarks.length} 个 Bookmarks', tag: _tag);

      token.throwIfCancelled();

      // 2. 保存到数据库
      await _saveBookmarksToDatabase(bookmarks);

      // 3. 等待数据库写入完成
      await _flushCallback?.call();

      // 4. 发送同步完成事件
      _eventBus.emit(BookmarksSyncCompleted(bookmarks.length));

      token.throwIfCancelled();

      // 5. 计算新发现的群组
      final newJids = <String>{};
      for (final bookmark in bookmarks) {
        final normalizedJid = JidHelper.normalizeBareJid(bookmark.jid);
        if (!_processedJids.contains(normalizedJid)) {
          newJids.add(normalizedJid);
          _processedJids.add(normalizedJid);
        }
      }

      stopwatch.stop();

      final result = BookmarksSyncResult.success(
        totalCount: bookmarks.length,
        newJids: newJids,
        duration: stopwatch.elapsed,
        bookmarks: bookmarks,
      );

      imLogSuccess(
        '📥 Bookmarks 同步完成: $result (${stopwatch.elapsedMilliseconds}ms)',
        tag: _tag,
      );

      return result;
    } on CancelledException {
      stopwatch.stop();
      imLog('📥 Bookmarks 同步被取消', tag: _tag);
      return BookmarksSyncResult.failure(
        error: 'Cancelled',
        duration: stopwatch.elapsed,
      );
    } catch (e, stack) {
      stopwatch.stop();
      imLogError('📥 Bookmarks 同步失败', tag: _tag, error: e, stackTrace: stack);
      return BookmarksSyncResult.failure(
        error: e.toString(),
        duration: stopwatch.elapsed,
      );
    }
  }

  @override
  Future<MucJoinResult> joinGroups(
    List<Group> groups,
    String nickname,
    CancellationToken token, {
    int concurrent = 5,
  }) async {
    if (groups.isEmpty) {
      imLog('🚪 没有需要加入的群聊', tag: _tag);
      return const MucJoinResult(successCount: 0, failCount: 0);
    }

    final stopwatch = Stopwatch()..start();
    imLogInfo('🚪 准备加入 ${groups.length} 个群聊, nickname=$nickname', tag: _tag);

    int successCount = 0;
    int failCount = 0;

    // 分批加入，控制并发
    for (var i = 0; i < groups.length; i += concurrent) {
      // 每批次前检查是否已取消
      if (token.isCancelled) {
        imLog('同步已取消，中断加入群聊流程', tag: _tag);
        break;
      }

      final batch = groups.skip(i).take(concurrent).toList();
      final results = await Future.wait(
        batch.map((group) => joinSingleRoom(
              group.roomBareJid,
              group.name,
              nickname,
              token,
            )),
      );

      // 统计结果
      for (final success in results) {
        if (success) {
          successCount++;
        } else {
          failCount++;
        }
      }

      // 批次间短暂延迟，避免服务器限流
      if (i + concurrent < groups.length && !token.isCancelled) {
        await Future.delayed(_batchDelay);
      }
    }

    stopwatch.stop();

    final result = MucJoinResult(
      successCount: successCount,
      failCount: failCount,
      duration: stopwatch.elapsed,
    );

    imLog('🚪 群聊加入完成: $result (${stopwatch.elapsedMilliseconds}ms)',
        tag: _tag);

    return result;
  }

  @override
  Future<bool> joinSingleRoom(
    String roomBareJid,
    String name,
    String nickname,
    CancellationToken token,
  ) async {
    if (token.isCancelled) {
      return false;
    }

    imLog('🚪 正在加入群聊: $name ($roomBareJid) as $nickname', tag: _tag);

    final normalizedRoomJid = JidHelper.normalizeBareJid(roomBareJid);
    final completer = Completer<bool>();
    StreamSubscription<GroupEventReceived>? subscription;

    try {
      // 订阅 GroupEventReceived 事件，等待 self-presence
      subscription = _eventBus.on<GroupEventReceived>().listen((event) {
        if (event.groupEventType == GroupEventType.memberJoined &&
            JidHelper.equalsBareJid(event.roomBareJid, normalizedRoomJid) &&
            event.data['isSelfPresence'] == true) {
          if (!completer.isCompleted) {
            completer.complete(true);
          }
        }
      });

      // 发送加入请求
      await _sendCoordinator.joinRoom(
        roomBareJid,
        nickname,
        maxHistoryStanzas: 0, // 不请求历史，MAM 同步会单独处理
      );

      // 等待确认或超时
      final success = await completer.future.timeout(
        _joinTimeout,
        onTimeout: () {
          imLogWarn('⏱️ 加入群聊超时 ($roomBareJid)，继续执行', tag: _tag);
          return false;
        },
      );

      if (success) {
        // 🔧 修复：立即标记房间已加入，确保后续 MAM 同步能正确执行
        // 解决时序问题：此时 MucRejoinHandler 的 onRoomJoined 可能还在事件队列中等待执行
        imLog(
          '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n'
          '✅ joinSingleRoom 成功\n'
          '   roomBareJid: $normalizedRoomJid\n'
          '   name: $name\n'
          '   → 调用 markRoomJoined...\n'
          '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━',
          tag: _tag,
        );
        _roomStateTracker?.markRoomJoined(normalizedRoomJid);

        // 🔧 方案2：自动添加 Bookmark 到服务器
        // 场景：确保下次登录时 Bookmarks 同步能返回此群组
        // 注意：异步执行，不阻塞加入流程
        _autoAddBookmark(normalizedRoomJid, name, nickname);

        imLogSuccess('✅ 已确认加入群聊: $name ($roomBareJid)', tag: _tag);
      } else {
        imLogWarn('⚠️ joinSingleRoom 超时或失败: $normalizedRoomJid', tag: _tag);
      }
      return success;
    } catch (e) {
      imLogWarn('❌ 加入群聊失败 ($roomBareJid): $e', tag: _tag);
      if (!completer.isCompleted) {
        completer.complete(false);
      }
      return false;
    } finally {
      await subscription?.cancel();
    }
  }

  @override
  Future<void> leaveRoom(String roomBareJid) async {
    try {
      final normalizedJid = JidHelper.normalizeBareJid(roomBareJid);
      imLog('🚪 离开群聊: $normalizedJid', tag: _tag);
      // 获取我在该群的昵称
      final group = await _groupsDao.getGroup(normalizedJid);
      final nickname = group?.myNickname ?? normalizedJid;
      await _sendCoordinator.leaveRoom(normalizedJid, nickname);
    } catch (e, stack) {
      imLogError('离开群聊失败 ($roomBareJid)', tag: _tag, error: e, stackTrace: stack);
    }
  }

  @override
  Future<List<Group>> getAllGroups() async {
    try {
      return await _groupsDao.getAllGroups();
    } catch (e) {
      imLogWarn('获取群组列表失败: $e', tag: _tag);
      return [];
    }
  }

  @override
  Future<Set<String>> getNewGroupJids() async {
    final groups = await _groupsDao.getAllGroups();
    final newJids = <String>{};

    for (final group in groups) {
      if (!_processedJids.contains(group.roomBareJid)) {
        newJids.add(group.roomBareJid);
      }
    }

    return newJids;
  }

  @override
  void markProcessed(String jid) {
    _processedJids.add(jid);
  }

  @override
  void markProcessedAll(Iterable<String> jids) {
    _processedJids.addAll(jids);
  }

  @override
  void resetSyncState() {
    _processedJids.clear();
    imLog('已重置同步状态', tag: _tag);
  }

  // ==========================================================================
  // 私有方法
  // ==========================================================================

  /// 保存 Bookmarks 到数据库
  Future<void> _saveBookmarksToDatabase(List<ConferenceBookmark> bookmarks) async {
    if (bookmarks.isEmpty) {
      imLog('📥 无 Bookmarks 需要保存', tag: _tag);
      return;
    }

    imLog('📥 保存 ${bookmarks.length} 个 Bookmarks 到数据库...', tag: _tag);

    // 批量构建数据
    final groupCompanions = <GroupsCompanion>[];
    final conversationJids = <String>[];

    for (final bookmark in bookmarks) {
      final roomBareJid = JidHelper.normalizeBareJid(bookmark.jid);

      // name 是 NOT NULL 字段
      final name = (bookmark.name != null && bookmark.name!.isNotEmpty)
          ? bookmark.name!
          : '';

      groupCompanions.add(GroupsCompanion(
        roomBareJid: Value(roomBareJid),
        name: Value(name),
        syncedAt: Value(DateTime.now()),
      ));

      conversationJids.add(roomBareJid);
    }

    // 批量创建会话（只触发一次 Stream 更新）
    await _conversationsDao.ensureExistsBatch(conversationJids);

    // 批量保存群组
    await _groupsDao.insertGroups(groupCompanions);

    imLogSuccess('📥 已保存 ${bookmarks.length} 个 Bookmarks 到数据库', tag: _tag);
  }

  @override
  void dispose() {
    _processedJids.clear();
    imLog('MucManager disposed', tag: _tag);
  }

  // ==========================================================================
  // 方案2：自动 Bookmark
  // ==========================================================================

  /// 自动添加 Bookmark 到服务器
  ///
  /// 🔧 方案2：群加入成功后自动添加 Bookmark
  /// 确保下次登录时 Bookmarks 同步能返回此群组
  ///
  /// [roomBareJid] 群 JID（已规范化）
  /// [name] 群名称
  /// [nickname] 用户在群内的昵称
  void _autoAddBookmark(String roomBareJid, String name, String nickname) {
    // 异步执行，不阻塞加入流程
    Future(() async {
      try {
        final bookmark = ConferenceBookmark(
          jid: roomBareJid,
          name: name.isNotEmpty ? name : null,
          nick: nickname,
          autojoin: true, // 下次登录自动加入
        );

        await _sendCoordinator.addBookmark(bookmark);
        imLog('📚 已自动添加 Bookmark: $roomBareJid', tag: _tag);
      } catch (e) {
        // Bookmark 添加失败不影响群聊功能，仅记录警告
        imLogWarn('📚 自动添加 Bookmark 失败 ($roomBareJid): $e', tag: _tag);
      }
    });
  }
}
