/// 联系人选择器页面
///
/// 群聊功能增强 Phase 2
///
/// 用于选择联系人邀请到群组，支持：
/// - 多选联系人
/// - API 分页加载
/// - API 搜索（支持分页）
/// - 排除已在群组中的成员
/// - 显示选中数量
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/i18n/app_localizations.dart';
import '../../../../../shared/widgets/overlay/overlay.dart';
import '../../../core/utils/jid_helper.dart';
import '../../../domain/entities/contact_info.dart';
import '../../providers/contact/api_contact_list_provider.dart';
import '../../theme/im_design_tokens.dart';
import '../../widgets/base/im_avatar.dart';

/// 联系人选择器页面
///
/// [excludeJids] 要排除的 JID 列表（如已在群组中的成员）
/// [maxSelection] 最大选择数量，0 表示不限制
///
/// 返回值：选中的 `List<ContactInfo>`（包含完整联系人信息和 UID）
class ContactPickerPage extends ConsumerStatefulWidget {
  const ContactPickerPage({
    super.key,
    this.excludeJids = const [],
    this.maxSelection = 0,
  });

  /// 要排除的 JID 列表
  final List<String> excludeJids;

  /// 最大选择数量，0 表示不限制
  final int maxSelection;

  @override
  ConsumerState<ContactPickerPage> createState() => _ContactPickerPageState();
}

class _ContactPickerPageState extends ConsumerState<ContactPickerPage> {
  /// 选中的联系人（JID -> ContactInfo 映射）
  final Map<String, ContactInfo> _selectedContacts = {};
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  /// 规范化后的排除 JID 集合（用于快速查找）
  late final Set<String> _normalizedExcludeJids;

  @override
  void initState() {
    super.initState();
    // 预处理排除 JID 列表
    _normalizedExcludeJids = widget.excludeJids
        .map((jid) => JidHelper.normalizeBareJid(jid))
        .toSet();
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
        ref.read(contactSearchProvider.notifier).loadMore();
      } else {
        ref.read(apiContactListProvider.notifier).loadMore();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = ImDesignTokens.colorSchemeOf(context);
    final isSearchMode = ref.watch(isContactSearchModeProvider);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: _buildAppBar(colors, l10n),
      body: Column(
        children: [
          _buildSearchBar(colors, l10n),
          if (_selectedContacts.isNotEmpty) _buildSelectionBar(colors, l10n),
          Expanded(
            child: isSearchMode
                ? _buildSearchView(colors, l10n)
                : _buildDefaultView(colors, l10n),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // AppBar
  // ===========================================================================

  PreferredSizeWidget _buildAppBar(ImColorScheme colors, AppLocalizations l10n) {
    return AppBar(
      backgroundColor: colors.surface,
      elevation: 0,
      leading: IconButton(
        icon: Icon(Icons.arrow_back_ios, color: colors.textPrimary),
        onPressed: () => Navigator.of(context).pop(),
      ),
      title: Text(
        l10n.selectContacts,
        style: TextStyle(
          color: colors.textPrimary,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
      ),
      centerTitle: true,
      actions: [
        TextButton(
          onPressed: _selectedContacts.isEmpty ? null : _onConfirm,
          child: Text(
            _selectedContacts.isEmpty
                ? l10n.confirm
                : '${l10n.confirm}(${_selectedContacts.length})',
            style: TextStyle(
              color: _selectedContacts.isEmpty
                  ? colors.textTertiary
                  : colors.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // 搜索栏
  // ===========================================================================

  Widget _buildSearchBar(ImColorScheme colors, AppLocalizations l10n) {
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
  // 已选中提示栏
  // ===========================================================================

  Widget _buildSelectionBar(ImColorScheme colors, AppLocalizations l10n) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: colors.primary.withAlpha(20),
      child: Row(
        children: [
          Icon(
            Icons.check_circle,
            size: 16,
            color: colors.primary,
          ),
          const SizedBox(width: 8),
          Text(
            '${l10n.selected} ${_selectedContacts.length} ${l10n.people}',
            style: TextStyle(
              color: colors.primary,
              fontSize: 13,
            ),
          ),
          const Spacer(),
          TextButton(
            onPressed: () {
              setState(() {
                _selectedContacts.clear();
              });
            },
            child: Text(
              l10n.clearSelection,
              style: TextStyle(color: colors.primary),
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 默认视图（API 分页）
  // ===========================================================================

  Widget _buildDefaultView(ImColorScheme colors, AppLocalizations l10n) {
    final state = ref.watch(apiContactListProvider);

    // 首次加载
    if (state.isLoading && state.contacts.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    // 错误状态
    if (state.hasError && state.contacts.isEmpty) {
      return _buildErrorView(state.error!, colors, l10n, onRetry: () {
        ref.read(apiContactListProvider.notifier).refresh();
      });
    }

    // 过滤排除的联系人
    final availableContacts = _filterExcludedContacts(state.contacts);

    // 空状态
    if (availableContacts.isEmpty && !state.hasMore) {
      return _buildEmptyView(colors, l10n, isSearch: false);
    }

    return RefreshIndicator(
      onRefresh: () => ref.read(apiContactListProvider.notifier).refresh(),
      child: ListView.builder(
        controller: _scrollController,
        itemCount: availableContacts.length + (state.isLoadingMore || state.hasMore ? 1 : 0),
        itemBuilder: (context, index) {
          // 加载更多指示器
          if (index == availableContacts.length) {
            if (state.isLoadingMore) {
              return const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            return const SizedBox(height: 60);
          }

          final contact = availableContacts[index];
          return _ContactTile(
            contact: contact,
            isSelected: _selectedContacts.containsKey(contact.userBareJid),
            onTap: () => _toggleSelection(contact),
            colors: colors,
          );
        },
      ),
    );
  }

  // ===========================================================================
  // 搜索视图
  // ===========================================================================

  Widget _buildSearchView(ImColorScheme colors, AppLocalizations l10n) {
    final state = ref.watch(contactSearchProvider);

    // 首次搜索加载中
    if (state.isSearching && state.results.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    // 错误状态（无结果时）
    if (state.hasError && state.results.isEmpty) {
      return _buildErrorView(state.error!, colors, l10n, onRetry: () {
        ref.read(contactSearchProvider.notifier).retry();
      });
    }

    // 过滤排除的联系人
    final availableContacts = _filterExcludedContacts(state.results);

    // 空结果
    if (availableContacts.isEmpty && !state.hasMore && !state.isSearching) {
      return _buildEmptyView(colors, l10n, isSearch: true);
    }

    final itemCount = availableContacts.length + (state.isLoadingMore || state.hasMore ? 1 : 0);

    return ListView.builder(
      controller: _scrollController,
      itemCount: itemCount,
      itemBuilder: (context, index) {
        // 加载更多指示器
        if (index == availableContacts.length) {
          if (state.isLoadingMore) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          return const SizedBox(height: 60);
        }

        final contact = availableContacts[index];
        return _ContactTile(
          contact: contact,
          isSelected: _selectedContacts.containsKey(contact.userBareJid),
          onTap: () => _toggleSelection(contact),
          colors: colors,
        );
      },
    );
  }

  // ===========================================================================
  // 辅助方法
  // ===========================================================================

  /// 过滤掉已排除的联系人
  List<ContactInfo> _filterExcludedContacts(List<ContactInfo> contacts) {
    if (_normalizedExcludeJids.isEmpty) {
      return contacts;
    }
    return contacts.where((c) {
      final normalizedJid = JidHelper.normalizeBareJid(c.userBareJid);
      return !_normalizedExcludeJids.contains(normalizedJid);
    }).toList();
  }

  void _toggleSelection(ContactInfo contact) {
    final l10n = AppLocalizations.of(context);
    setState(() {
      if (_selectedContacts.containsKey(contact.userBareJid)) {
        _selectedContacts.remove(contact.userBareJid);
      } else {
        // 检查最大选择数量
        if (widget.maxSelection > 0 &&
            _selectedContacts.length >= widget.maxSelection) {
          AppToast.warning(
            context,
            '${l10n.maxSelectionReached} ${widget.maxSelection}',
          );
          return;
        }
        _selectedContacts[contact.userBareJid] = contact;
      }
    });
  }

  void _onConfirm() {
    Navigator.of(context).pop(_selectedContacts.values.toList());
  }

  Widget _buildEmptyView(ImColorScheme colors, AppLocalizations l10n, {required bool isSearch}) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            isSearch ? Icons.search_off : Icons.person_off,
            size: 64,
            color: colors.textTertiary,
          ),
          const SizedBox(height: 16),
          Text(
            isSearch ? l10n.noContactsFound : l10n.noContactsToInvite,
            style: TextStyle(fontSize: 18, color: colors.textPrimary),
          ),
          if (isSearch) ...[
            const SizedBox(height: 8),
            Text(
              l10n.tryOtherSearch,
              style: TextStyle(fontSize: 14, color: colors.textSecondary),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildErrorView(
    String error,
    ImColorScheme colors,
    AppLocalizations l10n, {
    VoidCallback? onRetry,
  }) {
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

/// 联系人列表项
class _ContactTile extends StatelessWidget {
  const _ContactTile({
    required this.contact,
    required this.isSelected,
    required this.onTap,
    required this.colors,
  });

  final ContactInfo contact;
  final bool isSelected;
  final VoidCallback onTap;
  final ImColorScheme colors;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Stack(
        children: [
          ImAvatar(
            bareJid: contact.userBareJid,
            name: contact.nickname,
            avatarUrl: contact.avatar,
            size: 40,
          ),
          if (isSelected)
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  color: colors.primary,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: colors.surface,
                    width: 2,
                  ),
                ),
                child: Icon(
                  Icons.check,
                  size: 10,
                  color: colors.surface,
                ),
              ),
            ),
        ],
      ),
      title: Text(
        contact.nickname,
        style: TextStyle(color: colors.textPrimary),
      ),
      subtitle: Text(
        contact.subtitle,
        style: TextStyle(
          fontSize: 12,
          color: colors.textSecondary,
        ),
      ),
      trailing: isSelected
          ? Icon(Icons.check_circle, color: colors.primary)
          : Icon(Icons.circle_outlined, color: colors.textTertiary),
      onTap: onTap,
    );
  }
}
