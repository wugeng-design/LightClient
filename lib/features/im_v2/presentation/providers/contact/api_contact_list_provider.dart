/// API 联系人列表 Provider
///
/// 提供通讯录列表页面的数据管理：
/// - 默认列表：API 分页加载（不使用本地缓存）
/// - 搜索功能：API 搜索 + 防抖
///
/// 设计原则：
/// - 不使用本地缓存，避免状态不确定性
/// - 默认视图和搜索视图独立状态，互不干扰
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/entities/contact_info.dart';
import '../conversation/conversation_provider.dart' show contactRepositoryProvider;
import '../user/im_permission_provider.dart';

// =============================================================================
// 默认列表 Provider（API 分页）
// =============================================================================

/// API 联系人列表状态
class ApiContactListState {
  const ApiContactListState({
    this.contacts = const [],
    this.isLoading = false,
    this.isLoadingMore = false,
    this.hasMore = true,
    this.cursor,
    this.error,
  });

  /// 联系人列表
  final List<ContactInfo> contacts;

  /// 是否正在加载（首次加载或刷新）
  final bool isLoading;

  /// 是否正在加载更多
  final bool isLoadingMore;

  /// 是否还有更多数据
  final bool hasMore;

  /// 当前分页游标
  final int? cursor;

  /// 错误信息
  final String? error;

  /// 是否为空状态（加载完成且无数据）
  bool get isEmpty => !isLoading && contacts.isEmpty && error == null;

  /// 是否有错误
  bool get hasError => error != null;

  ApiContactListState copyWith({
    List<ContactInfo>? contacts,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    int? cursor,
    String? error,
    bool clearError = false,
  }) {
    return ApiContactListState(
      contacts: contacts ?? this.contacts,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasMore: hasMore ?? this.hasMore,
      cursor: cursor ?? this.cursor,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// API 联系人列表 Notifier
///
/// 管理通讯录默认列表的分页加载
class ApiContactListNotifier extends AutoDisposeNotifier<ApiContactListState> {
  static const int _pageSize = 50;

  @override
  ApiContactListState build() {
    // 首次构建时自动加载
    Future.microtask(() => loadInitial());
    return const ApiContactListState(isLoading: true);
  }

  /// 初始加载
  Future<void> loadInitial() async {
    state = const ApiContactListState(isLoading: true);

    try {
      final repository = ref.read(contactRepositoryProvider);
      final result = await repository.getContactsFromApi(limit: _pageSize);

      // 应用权限过滤
      final filteredContacts = _applyPermissionFilter(result.contacts);

      state = ApiContactListState(
        contacts: filteredContacts,
        hasMore: result.hasMore,
        cursor: result.nextCursor,
        isLoading: false,
      );
    } catch (e) {
      state = ApiContactListState(
        isLoading: false,
        error: e.toString(),
      );
    }
  }

  /// 加载更多
  Future<void> loadMore() async {
    // 防止重复加载
    if (state.isLoadingMore || !state.hasMore || state.isLoading) {
      return;
    }

    state = state.copyWith(isLoadingMore: true, clearError: true);

    try {
      final repository = ref.read(contactRepositoryProvider);
      final result = await repository.getContactsFromApi(
        cursor: state.cursor,
        limit: _pageSize,
      );

      // 应用权限过滤
      final filteredContacts = _applyPermissionFilter(result.contacts);

      state = state.copyWith(
        contacts: [...state.contacts, ...filteredContacts],
        hasMore: result.hasMore,
        cursor: result.nextCursor,
        isLoadingMore: false,
      );
    } catch (e) {
      state = state.copyWith(
        isLoadingMore: false,
        error: e.toString(),
      );
    }
  }

  /// 刷新（重新加载）
  Future<void> refresh() async {
    await loadInitial();
  }

  /// 应用权限过滤
  ///
  /// - 教师：只显示管理员
  /// - 其他：显示全部
  List<ContactInfo> _applyPermissionFilter(List<ContactInfo> contacts) {
    final permissions = ref.read(imPermissionsProvider);
    if (permissions.isTeacher) {
      return contacts.where((c) => c.isAdmin).toList();
    }
    return contacts;
  }
}

/// API 联系人列表 Provider
final apiContactListProvider =
    AutoDisposeNotifierProvider<ApiContactListNotifier, ApiContactListState>(
  ApiContactListNotifier.new,
);

// =============================================================================
// 搜索 Provider（独立状态）
// =============================================================================

/// 联系人搜索状态
class ContactSearchState {
  const ContactSearchState({
    this.keyword = '',
    this.results = const [],
    this.isSearching = false,
    this.isLoadingMore = false,
    this.hasMore = false,
    this.cursor,
    this.error,
  });

  /// 搜索关键词
  final String keyword;

  /// 搜索结果
  final List<ContactInfo> results;

  /// 是否正在搜索（首次搜索）
  final bool isSearching;

  /// 是否正在加载更多
  final bool isLoadingMore;

  /// 是否还有更多数据
  final bool hasMore;

  /// 当前分页游标
  final int? cursor;

  /// 错误信息
  final String? error;

  /// 是否为空结果（搜索完成且无结果）
  bool get isEmpty => !isSearching && keyword.isNotEmpty && results.isEmpty && error == null;

  /// 是否有错误
  bool get hasError => error != null;

  ContactSearchState copyWith({
    String? keyword,
    List<ContactInfo>? results,
    bool? isSearching,
    bool? isLoadingMore,
    bool? hasMore,
    int? cursor,
    String? error,
    bool clearError = false,
    bool clearCursor = false,
  }) {
    return ContactSearchState(
      keyword: keyword ?? this.keyword,
      results: results ?? this.results,
      isSearching: isSearching ?? this.isSearching,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasMore: hasMore ?? this.hasMore,
      cursor: clearCursor ? null : (cursor ?? this.cursor),
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// 联系人搜索 Notifier
///
/// 管理通讯录搜索功能，带 300ms 防抖，支持分页加载
class ContactSearchNotifier extends AutoDisposeNotifier<ContactSearchState> {
  Timer? _debounceTimer;
  static const Duration _debounceDuration = Duration(milliseconds: 300);
  static const int _searchLimit = 30;

  @override
  ContactSearchState build() {
    ref.onDispose(() {
      _debounceTimer?.cancel();
    });
    return const ContactSearchState();
  }

  /// 设置搜索关键词（带防抖）
  void setKeyword(String keyword) {
    // 更新关键词（立即响应 UI）
    state = state.copyWith(
      keyword: keyword,
      clearError: true,
      clearCursor: true,
    );

    // 取消之前的定时器
    _debounceTimer?.cancel();

    if (keyword.trim().isEmpty) {
      // 清空时立即清除结果
      state = const ContactSearchState();
      return;
    }

    // 设置新的定时器
    _debounceTimer = Timer(_debounceDuration, () {
      _performSearch(keyword.trim());
    });
  }

  /// 执行搜索（首次加载）
  Future<void> _performSearch(String keyword) async {
    if (keyword.isEmpty) return;

    state = state.copyWith(
      isSearching: true,
      results: [], // 清空旧结果
      clearCursor: true,
    );

    try {
      final repository = ref.read(contactRepositoryProvider);
      final result = await repository.searchContactsFromApiPaginated(
        keyword,
        limit: _searchLimit,
      );

      // 应用权限过滤
      final filteredResults = _applyPermissionFilter(result.contacts);

      state = state.copyWith(
        results: filteredResults,
        isSearching: false,
        hasMore: result.hasMore,
        cursor: result.nextCursor,
      );
    } catch (e) {
      state = state.copyWith(
        isSearching: false,
        error: e.toString(),
      );
    }
  }

  /// 加载更多搜索结果
  Future<void> loadMore() async {
    // 防止重复加载
    if (state.isLoadingMore || !state.hasMore || state.isSearching) {
      return;
    }
    if (state.keyword.trim().isEmpty) {
      return;
    }

    state = state.copyWith(isLoadingMore: true, clearError: true);

    try {
      final repository = ref.read(contactRepositoryProvider);
      final result = await repository.searchContactsFromApiPaginated(
        state.keyword.trim(),
        cursor: state.cursor,
        limit: _searchLimit,
      );

      // 应用权限过滤
      final filteredResults = _applyPermissionFilter(result.contacts);

      state = state.copyWith(
        results: [...state.results, ...filteredResults],
        isLoadingMore: false,
        hasMore: result.hasMore,
        cursor: result.nextCursor,
      );
    } catch (e) {
      state = state.copyWith(
        isLoadingMore: false,
        error: e.toString(),
      );
    }
  }

  /// 清空搜索
  void clear() {
    _debounceTimer?.cancel();
    state = const ContactSearchState();
  }

  /// 重试搜索
  void retry() {
    if (state.keyword.isNotEmpty) {
      _performSearch(state.keyword);
    }
  }

  /// 应用权限过滤
  List<ContactInfo> _applyPermissionFilter(List<ContactInfo> contacts) {
    final permissions = ref.read(imPermissionsProvider);
    if (permissions.isTeacher) {
      return contacts.where((c) => c.isAdmin).toList();
    }
    return contacts;
  }
}

/// 联系人搜索 Provider
final contactSearchProvider =
    AutoDisposeNotifierProvider<ContactSearchNotifier, ContactSearchState>(
  ContactSearchNotifier.new,
);

// =============================================================================
// 辅助 Provider
// =============================================================================

/// 当前是否处于搜索模式
///
/// 根据搜索关键词判断
final isContactSearchModeProvider = Provider.autoDispose<bool>((ref) {
  final searchState = ref.watch(contactSearchProvider);
  return searchState.keyword.isNotEmpty;
});
