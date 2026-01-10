/// Bookmarks 发送器
///
/// 职责：处理 Bookmarks（群聊书签）相关操作
/// - 书签查询：getBookmarks, requestBookmarks
/// - 书签管理：addBookmark, removeBookmark
///
/// XEP-0048: Bookmarks
///
/// ## 架构说明
///
/// 本类使用 whixp 的**高层 API**（`BookmarksManager.getBookmarksSafe()`），
/// 该 API 直接返回结果，不会触发 `ReceiveCoordinator` 的 stanza handler。
///
/// 因此需要在方法内**手动发送事件**（如 `BookmarksSyncCompleted`），
/// 以便 `DataSyncCoordinator` 等依赖事件协调的组件能正常工作。
///
/// 对比：`RosterSender` 虽然也用高层 API，但 whixp 内部会将 Roster 响应
/// 同时转发给 stanza handler，所以不需要手动发事件。
///
/// TODO(architecture): 考虑统一事件发送机制
/// - 方案 A: 所有 Sender 手动发事件（当前方案）
/// - 方案 B: 不依赖事件，DataSyncCoordinator 直接 await Sender 返回值
/// - 方案 C: 改进 whixp，让所有高层 API 都转发响应给 stanza handler
library;

import 'package:whixp/whixp.dart' show BookmarksManager, ConferenceBookmark;

import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/monitoring/im_metrics.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';

/// Bookmarks 发送器
///
/// 使用 whixp BookmarksManager 处理 Bookmarks 操作
class BookmarksSender {
  final EventBus _eventBus;
  final ImMetricsCollector? _metrics;

  BookmarksSender({
    required EventBus eventBus,
    ImMetricsCollector? metrics,
  })  : _eventBus = eventBus,
        _metrics = metrics;

  // ===========================================================================
  // Bookmarks 查询
  // ===========================================================================

  /// 请求 Bookmarks（群聊列表）
  ///
  /// XEP-0048: Bookmarks
  /// 使用 whixp BookmarksManager.getBookmarksSafe()，带错误处理
  ///
  /// 注意：此方法会手动发送 [BookmarksSyncCompleted] 事件，
  /// 因为 whixp 高层 API 不会触发 stanza handler。
  /// 见文件顶部的架构说明。
  Future<void> requestBookmarks() async {
    final watch = _metrics?.startOperation('outbound_bookmarks');

    // 使用 whixp BookmarksManager 安全方法
    final result = await BookmarksManager.getBookmarksSafe();

    if (watch != null) {
      _metrics!.endOperation(
        'outbound_bookmarks',
        watch,
        success: result.success,
        errorType: result.success ? null : 'BookmarksError',
      );
    }

    if (!result.success) {
      imLogError('请求失败: ${result.error}', tag: 'Bookmarks');

      _eventBus.emit(SystemError(
        source: 'BookmarksSender.requestBookmarks',
        error: result.error ?? 'Unknown error',
        severity: ErrorSeverity.warning,
        recoverable: true,
      ));

      // 即使失败也发送完成事件，避免等待方超时
      _eventBus.emit(BookmarksSyncCompleted(0));
      throw Exception(result.error);
    }

    final count = result.data?.length ?? 0;
    imLogSuccess('请求成功: $count 个群组', tag: 'Bookmarks');

    // 发送同步完成事件，DataSyncCoordinator 等待此事件
    _eventBus.emit(BookmarksSyncCompleted(count));
  }

  /// 获取所有书签
  ///
  /// XEP-0048: Bookmarks
  Future<List<ConferenceBookmark>> getBookmarks() async {
    final result = await BookmarksManager.getBookmarksSafe();

    if (!result.success) {
      imLogError('获取失败: ${result.error}', tag: 'Bookmarks');
      throw Exception(result.error);
    }

    return result.data ?? [];
  }

  // ===========================================================================
  // Bookmarks 管理
  // ===========================================================================

  /// 添加书签
  ///
  /// [bookmark] 群聊书签
  Future<void> addBookmark(ConferenceBookmark bookmark) async {
    final result = await BookmarksManager.addBookmarkSafe(bookmark);

    if (!result.success) {
      imLogError('添加失败: ${bookmark.jid} - ${result.error}', tag: 'Bookmarks');
      throw Exception(result.error);
    }

    imLog('已添加: ${bookmark.name ?? bookmark.jid}', tag: 'Bookmarks');
  }

  /// 删除书签
  ///
  /// [roomBareJid] 群聊 JID
  Future<void> removeBookmark(String roomBareJid) async {
    final result = await BookmarksManager.removeBookmarkSafe(roomBareJid);

    if (!result.success) {
      imLogError('删除失败: $roomBareJid - ${result.error}', tag: 'Bookmarks');
      throw Exception(result.error);
    }

    imLog('已删除: $roomBareJid', tag: 'Bookmarks');
  }
}
