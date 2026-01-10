/// Bookmark Provider - 群聊功能增强 Phase 1
///
/// 管理群聊收藏（保存到通讯录）功能
/// 使用 XMPP Bookmark (XEP-0048) 协议
///
/// 功能:
/// - 获取已收藏的群列表
/// - 判断群是否已收藏
/// - 添加/移除收藏
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:whixp/whixp.dart';

import '../../../core/utils/jid_helper.dart';

/// Bookmark 操作结果
class BookmarkOperationResult {
  const BookmarkOperationResult._({
    required this.success,
    this.error,
  });

  factory BookmarkOperationResult.ok() =>
      const BookmarkOperationResult._(success: true);

  factory BookmarkOperationResult.fail(String error) =>
      BookmarkOperationResult._(success: false, error: error);

  final bool success;
  final String? error;
}

/// 已收藏群组 JID 集合 Provider
///
/// 响应式监听所有已收藏的群组
/// 返回标准化后的 bareJid 集合（小写）
final bookmarkedGroupsProvider =
    StateNotifierProvider<BookmarkedGroupsNotifier, AsyncValue<Set<String>>>(
  (ref) => BookmarkedGroupsNotifier(),
);

/// 已收藏群组状态管理器
class BookmarkedGroupsNotifier extends StateNotifier<AsyncValue<Set<String>>> {
  BookmarkedGroupsNotifier() : super(const AsyncValue.loading()) {
    _loadBookmarks();
  }

  /// 从服务器加载收藏列表
  Future<void> _loadBookmarks() async {
    if (!mounted) return;
    state = const AsyncValue.loading();

    final result = await BookmarksManager.getBookmarksSafe();

    if (!mounted) return;
    if (result.success && result.data != null) {
      final jids = result.data!
          .map((b) => JidHelper.normalizeBareJid(b.jid))
          .toSet();
      state = AsyncValue.data(jids);
    } else {
      state = AsyncValue.error(
        result.error ?? 'Failed to load bookmarks',
        StackTrace.current,
      );
    }
  }

  /// 刷新收藏列表
  Future<void> refresh() async {
    await _loadBookmarks();
  }

  /// 添加收藏
  Future<BookmarkOperationResult> addBookmark({
    required String groupBareJid,
    String? groupName,
    String? nickname,
    bool autojoin = false,
  }) async {
    final normalizedBareJid = JidHelper.normalizeBareJid(groupBareJid);

    final bookmark = BookmarksManager.conferenceBookmark(
      jid: normalizedBareJid,
      name: groupName,
      nick: nickname,
      autojoin: autojoin,
    );

    final result = await BookmarksManager.addBookmarkSafe(bookmark);

    if (result.success) {
      // 乐观更新本地状态
      state.whenData((jids) {
        state = AsyncValue.data({...jids, normalizedBareJid});
      });
      return BookmarkOperationResult.ok();
    } else {
      return BookmarkOperationResult.fail(result.error ?? 'Add bookmark failed');
    }
  }

  /// 移除收藏
  Future<BookmarkOperationResult> removeBookmark(String groupBareJid) async {
    final normalizedBareJid = JidHelper.normalizeBareJid(groupBareJid);

    final result = await BookmarksManager.removeBookmarkSafe(normalizedBareJid);

    if (result.success) {
      // 乐观更新本地状态
      state.whenData((jids) {
        final newJids = Set<String>.from(jids)..remove(normalizedBareJid);
        state = AsyncValue.data(newJids);
      });
      return BookmarkOperationResult.ok();
    } else {
      return BookmarkOperationResult.fail(
        result.error ?? 'Remove bookmark failed',
      );
    }
  }

  /// 切换收藏状态
  Future<BookmarkOperationResult> toggleBookmark({
    required String groupBareJid,
    String? groupName,
    String? nickname,
  }) async {
    final normalizedBareJid = JidHelper.normalizeBareJid(groupBareJid);

    final isBookmarked = state.valueOrNull?.contains(normalizedBareJid) ?? false;

    if (isBookmarked) {
      return await removeBookmark(normalizedBareJid);
    } else {
      return await addBookmark(
        groupBareJid: normalizedBareJid,
        groupName: groupName,
        nickname: nickname,
      );
    }
  }
}

/// 判断指定群是否已收藏 Provider
///
/// 使用方式:
/// ```dart
/// final isBookmarked = ref.watch(isGroupBookmarkedProvider(groupBareJid));
/// ```
final isGroupBookmarkedProvider = Provider.family<bool, String>((ref, groupBareJid) {
  final bookmarksAsync = ref.watch(bookmarkedGroupsProvider);
  final normalizedBareJid = JidHelper.normalizeBareJid(groupBareJid);

  return bookmarksAsync.maybeWhen(
    data: (jids) => jids.contains(normalizedBareJid),
    orElse: () => false,
  );
});

/// Bookmark 操作 Provider
///
/// 提供添加/移除/切换收藏的操作方法
///
/// 使用方式:
/// ```dart
/// final actions = ref.read(bookmarkActionsProvider);
/// await actions.toggleBookmark(groupBareJid: jid, groupName: name);
/// ```
final bookmarkActionsProvider = Provider<BookmarkActions>((ref) {
  return BookmarkActions(ref);
});

/// Bookmark 操作类
class BookmarkActions {
  final Ref _ref;

  BookmarkActions(this._ref);

  /// 添加收藏
  Future<BookmarkOperationResult> add({
    required String rawGroupBareJid,
    String? groupName,
    String? nickname,
    bool autojoin = false,
  }) async {
    return await _ref.read(bookmarkedGroupsProvider.notifier).addBookmark(
          groupBareJid: rawGroupBareJid,
          groupName: groupName,
          nickname: nickname,
          autojoin: autojoin,
        );
  }

  /// 移除收藏
  Future<BookmarkOperationResult> remove(String rawGroupBareJid) async {
    return await _ref.read(bookmarkedGroupsProvider.notifier).removeBookmark(
          rawGroupBareJid,
        );
  }

  /// 切换收藏状态
  Future<BookmarkOperationResult> toggle({
    required String rawGroupBareJid,
    String? groupName,
    String? nickname,
  }) async {
    return await _ref.read(bookmarkedGroupsProvider.notifier).toggleBookmark(
          groupBareJid: rawGroupBareJid,
          groupName: groupName,
          nickname: nickname,
        );
  }

  /// 刷新收藏列表
  Future<void> refresh() async {
    await _ref.read(bookmarkedGroupsProvider.notifier).refresh();
  }
}
