/// 联系人列表页 - v2 重构
///
/// 通讯录页面，支持：
/// - 默认视图：API 分页加载全部联系人
/// - 搜索视图：API 搜索（独立状态）
/// - 按首字母分组显示
/// - 右侧字母索引快速跳转
///
/// 设计原则：
/// - 不使用本地缓存，确保数据最新
/// - 默认视图和搜索视图独立，互不干扰
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/i18n/app_localizations.dart';
import '../../../../../shared/widgets/overlay/overlay.dart';
import '../../../domain/entities/contact_info.dart';
import '../../providers/contact/api_contact_list_provider.dart';
import '../../providers/contact/contact_list_provider.dart';
import '../../providers/user/im_permission_provider.dart';
import '../../theme/im_design_tokens.dart';
import '../../widgets/business/alphabet_index.dart';
import '../../widgets/business/contact_tile.dart';
import '../chat/chat_detail_page.dart';

/// 联系人列表页
class ContactListPage extends ConsumerStatefulWidget {
  const ContactListPage({super.key});

  @override
  ConsumerState<ContactListPage> createState() => _ContactListPageState();
}

class _ContactListPageState extends ConsumerState<ContactListPage> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  final Map<String, GlobalKey> _sectionKeys = {};

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    // 检查是否滚动到底部，触发加载更多
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      final isSearchMode = ref.read(isContactSearchModeProvider);
      if (isSearchMode) {
        // 搜索模式：加载更多搜索结果
        ref.read(contactSearchProvider.notifier).loadMore();
      } else {
        // 默认视图：加载更多联系人
        ref.read(apiContactListProvider.notifier).loadMore();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);
    final isSearchMode = ref.watch(isContactSearchModeProvider);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: _buildAppBar(colors),
      body: Column(
        children: [
          _buildSearchBar(colors),
          Expanded(
            child: isSearchMode
                ? _buildSearchView(colors)
                : _buildDefaultView(colors),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // AppBar
  // ===========================================================================

  PreferredSizeWidget _buildAppBar(ImColorScheme colors) {
    final l10n = AppLocalizations.of(context);
    return AppBar(
      backgroundColor: colors.surface,
      elevation: 0,
      title: Text(
        l10n.contacts,
        style: TextStyle(
          color: colors.textPrimary,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
      ),
      centerTitle: true,
    );
  }

  // ===========================================================================
  // 搜索栏
  // ===========================================================================

  Widget _buildSearchBar(ImColorScheme colors) {
    final l10n = AppLocalizations.of(context);
    final searchState = ref.watch(contactSearchProvider);

    return Container(
      color: colors.surface,
      padding: const EdgeInsets.all(12),
      child: TextField(
        controller: _searchController,
        decoration: InputDecoration(
          hintText: l10n.searchContacts,
          hintStyle: TextStyle(color: colors.textTertiary),
          prefixIcon: Icon(Icons.search, color: colors.textTertiary),
          suffixIcon: searchState.keyword.isNotEmpty
              ? IconButton(
                  icon: Icon(Icons.clear, color: colors.textTertiary),
                  onPressed: _clearSearch,
                )
              : null,
          filled: true,
          fillColor: colors.surfaceVariant,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide.none,
          ),
          contentPadding: const EdgeInsets.symmetric(vertical: 0),
        ),
        style: TextStyle(color: colors.textPrimary),
        onChanged: _onSearchChanged,
      ),
    );
  }

  void _onSearchChanged(String value) {
    ref.read(contactSearchProvider.notifier).setKeyword(value);
  }

  void _clearSearch() {
    _searchController.clear();
    ref.read(contactSearchProvider.notifier).clear();
  }

  // ===========================================================================
  // 默认视图（API 分页）
  // ===========================================================================

  Widget _buildDefaultView(ImColorScheme colors) {
    final state = ref.watch(apiContactListProvider);

    // 首次加载
    if (state.isLoading && state.contacts.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    // 错误状态
    if (state.hasError && state.contacts.isEmpty) {
      return _buildErrorView(state.error!, colors, onRetry: () {
        ref.read(apiContactListProvider.notifier).refresh();
      });
    }

    // 空状态
    if (state.isEmpty) {
      return _buildEmptyView(colors, isSearch: false);
    }

    // 按首字母分组
    final grouped = _groupByLetter(state.contacts);
    final letters = grouped.keys.toList();

    return RefreshIndicator(
      onRefresh: () => ref.read(apiContactListProvider.notifier).refresh(),
      child: Stack(
        children: [
          ListView.builder(
            controller: _scrollController,
            padding: EdgeInsets.only(right: letters.isNotEmpty ? 24 : 0),
            itemCount: grouped.length + (state.isLoadingMore ? 1 : 0),
            itemBuilder: (context, index) {
              // 加载更多指示器
              if (index == grouped.length) {
                return const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator()),
                );
              }

              final key = grouped.keys.elementAt(index);
              final contacts = grouped[key]!;
              return _buildSection(key, contacts, colors);
            },
          ),
          // 字母索引
          if (letters.isNotEmpty)
            Positioned(
              right: 4,
              top: 0,
              bottom: 0,
              child: AlphabetIndex(
                letters: letters,
                onLetterTap: _scrollToLetter,
              ),
            ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 搜索视图
  // ===========================================================================

  Widget _buildSearchView(ImColorScheme colors) {
    final state = ref.watch(contactSearchProvider);

    // 首次搜索加载中
    if (state.isSearching && state.results.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    // 错误状态（无结果时）
    if (state.hasError && state.results.isEmpty) {
      return _buildErrorView(state.error!, colors, onRetry: () {
        ref.read(contactSearchProvider.notifier).retry();
      });
    }

    // 空结果
    if (state.isEmpty) {
      return _buildEmptyView(colors, isSearch: true);
    }

    // 搜索结果（扁平列表，不分组）
    final itemCount = state.results.length + (state.isLoadingMore || state.hasMore ? 1 : 0);

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: itemCount,
      itemBuilder: (context, index) {
        // 加载更多指示器 / 触发器
        if (index == state.results.length) {
          if (state.isLoadingMore) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          // 还有更多数据但未在加载，显示占位（滚动会触发加载）
          return const SizedBox(height: 60);
        }

        final contact = state.results[index];
        return ContactTile(
          contact: contact,
          onTap: () => _onContactTap(contact),
        );
      },
    );
  }

  // ===========================================================================
  // 辅助方法
  // ===========================================================================

  /// 按首字母分组
  Map<String, List<ContactInfo>> _groupByLetter(List<ContactInfo> contacts) {
    final grouped = <String, List<ContactInfo>>{};

    for (final contact in contacts) {
      final firstChar = _getFirstLetter(contact.nickname);
      grouped.putIfAbsent(firstChar, () => []).add(contact);
    }

    // 排序：按字母顺序，# 放最后
    final sortedKeys = grouped.keys.toList()
      ..sort((a, b) {
        if (a == '#') return 1;
        if (b == '#') return -1;
        return a.compareTo(b);
      });

    final sortedMap = <String, List<ContactInfo>>{};
    for (final key in sortedKeys) {
      sortedMap[key] = grouped[key]!
        ..sort((a, b) => a.nickname.compareTo(b.nickname));
    }

    return sortedMap;
  }

  /// 获取首字母
  String _getFirstLetter(String name) {
    if (name.isEmpty) return '#';

    final firstChar = name[0].toUpperCase();
    if (RegExp(r'[A-Z]').hasMatch(firstChar)) {
      return firstChar;
    }
    return '#';
  }

  Widget _buildSection(
    String letter,
    List<ContactInfo> contacts,
    ImColorScheme colors,
  ) {
    _sectionKeys.putIfAbsent(letter, () => GlobalKey());

    return Column(
      key: _sectionKeys[letter],
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          color: colors.surfaceVariant,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Text(
            letter,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: colors.textSecondary,
            ),
          ),
        ),
        ...contacts.map(
          (contact) => ContactTile(
            contact: contact,
            onTap: () => _onContactTap(contact),
          ),
        ),
      ],
    );
  }

  void _scrollToLetter(String letter) {
    final key = _sectionKeys[letter];
    if (key?.currentContext != null) {
      Scrollable.ensureVisible(
        key!.currentContext!,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  Future<void> _onContactTap(ContactInfo contact) async {
    if (!mounted) return;

    final checkUseCase = ref.read(checkCanStartConversationUseCaseProvider);
    final (canStart, reason) = checkUseCase.check(contact.uid);

    if (!canStart) {
      AppToast.warning(context, reason ?? '无法发起会话');
      return;
    }

    final conversation =
        await ref.read(getOrCreateConversationProvider(contact).future);

    if (!mounted) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatDetailPage(conversation: conversation),
      ),
    );
  }

  Widget _buildEmptyView(ImColorScheme colors, {required bool isSearch}) {
    final l10n = AppLocalizations.of(context);

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            isSearch ? Icons.search_off : Icons.people_outline,
            size: 64,
            color: colors.textTertiary,
          ),
          const SizedBox(height: 16),
          Text(
            isSearch ? l10n.noContactsFound : l10n.noContacts,
            style: TextStyle(fontSize: 18, color: colors.textPrimary),
          ),
          const SizedBox(height: 8),
          Text(
            isSearch ? l10n.tryOtherSearch : l10n.contactsAddedAfterChat,
            style: TextStyle(fontSize: 14, color: colors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorView(
    String error,
    ImColorScheme colors, {
    VoidCallback? onRetry,
  }) {
    final l10n = AppLocalizations.of(context);

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.error_outline,
            size: 64,
            color: colors.error,
          ),
          const SizedBox(height: 16),
          Text(
            l10n.loadFailed,
            style: TextStyle(fontSize: 18, color: colors.textPrimary),
          ),
          const SizedBox(height: 8),
          Text(
            error,
            style: TextStyle(fontSize: 14, color: colors.textSecondary),
            textAlign: TextAlign.center,
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: onRetry,
              child: Text(l10n.retry),
            ),
          ],
        ],
      ),
    );
  }
}
