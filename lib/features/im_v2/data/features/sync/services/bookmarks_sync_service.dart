/// Bookmarks 同步服务
///
/// 职责：
/// - 获取 XMPP Bookmarks
/// - 保存到 Groups 和 Conversations 表
/// - 发送 BookmarksSyncCompleted 事件
///
/// 不直接负责：
/// - 班级发现（由 DataSyncCoordinator 调用）
/// - 加入群聊（由 MucJoinService 处理）
///
/// 从 DataSyncCoordinator._syncBookmarksQuick()/_saveBookmarksToDatabase() 提取
library;

import 'dart:async';

import 'package:arise_edx/features/im_v2/core/async/cancellation_token.dart';
import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/app_database.dart'
    show GroupsCompanion;
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/conversations_dao.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/groups_dao.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import 'package:drift/drift.dart' show Value;
import 'package:whixp/whixp.dart' show ConferenceBookmark;
import '../../../module/send_coordinator.dart';
import 'sync_service.dart';

/// Bookmarks 同步服务
class BookmarksSyncService implements SyncService {
  final SendCoordinator _sendCoordinator;
  final EventBus _eventBus;
  final GroupsDao _groupsDao;
  final ConversationsDao _conversationsDao;

  /// 已处理的群组 JID（用于去重）
  final Set<String> _processedJids = {};

  BookmarksSyncService({
    required SendCoordinator sendCoordinator,
    required EventBus eventBus,
    required GroupsDao groupsDao,
    required ConversationsDao conversationsDao,
  })  : _sendCoordinator = sendCoordinator,
        _eventBus = eventBus,
        _groupsDao = groupsDao,
        _conversationsDao = conversationsDao;

  @override
  String get name => 'BookmarksSync';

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
    final result = await syncBookmarks(token);
    return result.success;
  }

  /// 同步 Bookmarks
  ///
  /// 返回获取到的 bookmarks 列表
  Future<SyncResult<List<ConferenceBookmark>>> syncBookmarks(
      CancellationToken token) async {
    final stopwatch = Stopwatch()..start();
    imLog('📥 请求 Bookmarks...', tag: 'BookmarksSync');

    try {
      token.throwIfCancelled();

      // 获取书签数据
      final bookmarks = await _sendCoordinator.getBookmarks();
      imLog('📥 获取到 ${bookmarks.length} 个 Bookmarks', tag: 'BookmarksSync');

      token.throwIfCancelled();

      // 保存到数据库
      await _saveToDatabase(bookmarks);

      // 发送同步完成事件
      _eventBus.emit(BookmarksSyncCompleted(bookmarks.length));

      stopwatch.stop();
      imLogSuccess('Bookmarks 完成: ${bookmarks.length} 个群组',
          tag: 'BookmarksSync');

      return SyncResult.success(bookmarks, stopwatch.elapsed);
    } on CancelledException {
      stopwatch.stop();
      return SyncResult.failure('Cancelled', stopwatch.elapsed);
    } catch (e) {
      stopwatch.stop();
      imLogWarn('Bookmarks 同步失败: $e', tag: 'BookmarksSync');
      return SyncResult.failure(e.toString(), stopwatch.elapsed);
    }
  }

  /// 获取新发现的群组 JID（与已处理列表去重）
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

  /// 保存 Bookmarks 到数据库
  Future<void> _saveToDatabase(List<ConferenceBookmark> bookmarks) async {
    if (bookmarks.isEmpty) {
      imLog('📥 无 Bookmarks 需要保存', tag: 'BookmarksSync');
      return;
    }

    imLog('📥 保存 ${bookmarks.length} 个 Bookmarks 到数据库...',
        tag: 'BookmarksSync');

    // 批量构建数据
    final groupCompanions = <GroupsCompanion>[];
    final conversationJids = <String>[];

    for (final bookmark in bookmarks) {
      final roomBareJid = JidHelper.normalizeBareJid(bookmark.jid);

      // xmppName 是 NOT NULL 字段
      final xmppName =
          (bookmark.name != null && bookmark.name!.isNotEmpty)
              ? bookmark.name!
              : '';

      groupCompanions.add(GroupsCompanion(
        roomBareJid: Value(roomBareJid),
        xmppName: Value(xmppName),
        syncedAt: Value(DateTime.now()),
      ));

      conversationJids.add(roomBareJid);
    }

    // 批量创建会话（只触发一次 Stream 更新）
    await _conversationsDao.ensureExistsBatch(conversationJids);

    // 批量保存群组
    await _groupsDao.insertGroups(groupCompanions);

    imLogSuccess('📥 已保存 ${bookmarks.length} 个 Bookmarks 到数据库',
        tag: 'BookmarksSync');
  }

  @override
  void dispose() {
    _processedJids.clear();
  }
}
