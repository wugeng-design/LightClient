/// 联系人列表页 - Phase 16.1 / Phase 22
///
/// 通讯录风格的联系人列表，支持：
/// - 按角色/班级/首字母分组显示
/// - 右侧字母索引快速跳转（仅首字母模式）
/// - 搜索联系人
/// - 点击进入聊天
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_localizations.dart';
import '../../../../core/utils/error_utils.dart';
import '../../../../shared/widgets/overlay/overlay.dart';
import '../../domain/entities/contact_info.dart';
import '../providers/contact_list_provider.dart';
import '../providers/im_permission_provider.dart';
import '../theme/im_design_tokens.dart';
import '../widgets/business/alphabet_index.dart';
import '../widgets/business/contact_tile.dart';
import 'chat_detail_page.dart';

// TODO: 按班级/按角色分组暂未实现，以下代码暂时注释
// /// 获取分组类型显示名称
// String _getGroupTypeLabel(BuildContext context, ContactGroupType type) {
//   final l10n = AppLocalizations.of(context);
//   switch (type) {
//     case ContactGroupType.role:
//       return l10n.groupByRole;
//     case ContactGroupType.className:
//       return l10n.groupByClass;
//     case ContactGroupType.letter:
//       return l10n.groupByLetter;
//   }
// }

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
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: _buildAppBar(colors),
      body: Column(
        children: [
          _buildSearchBar(colors),
          // TODO: 按班级/按角色分组暂未实现，只保留按字母
          Expanded(child: _buildLetterGroupedList(colors)),
        ],
      ),
    );
  }

  // TODO: 按班级/按角色分组暂未实现，以下代码暂时注释
  // Widget _buildGroupTypeSelector(ImColorScheme colors, ContactGroupType type) {
  //   return Container(
  //     color: colors.surface,
  //     padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
  //     child: SegmentedButton<ContactGroupType>(
  //       segments: ContactGroupType.values.map((t) {
  //         return ButtonSegment(
  //           value: t,
  //           label: Text(_getGroupTypeLabel(context, t)),
  //         );
  //       }).toList(),
  //       selected: {type},
  //       onSelectionChanged: (selected) {
  //         ref.read(contactGroupTypeProvider.notifier).state = selected.first;
  //       },
  //       style: ButtonStyle(
  //         visualDensity: VisualDensity.compact,
  //         textStyle: WidgetStatePropertyAll(TextStyle(fontSize: 13)),
  //       ),
  //     ),
  //   );
  // }

  // Widget _buildGroupedList(ImColorScheme colors, ContactGroupType groupType) {
  //   switch (groupType) {
  //     case ContactGroupType.role:
  //       return _buildRoleGroupedList(colors);
  //     case ContactGroupType.className:
  //       return _buildClassGroupedList(colors);
  //     case ContactGroupType.letter:
  //       return _buildLetterGroupedList(colors);
  //   }
  // }

  // Widget _buildRoleGroupedList(ImColorScheme colors) {
  //   final groupedAsync = ref.watch(contactsByRoleGroupedProvider);
  //   return groupedAsync.when(
  //     data: (grouped) => _buildGroupedContacts(grouped, colors, showIndex: false),
  //     loading: () => const Center(child: CircularProgressIndicator()),
  //     error: (error, _) => _buildErrorView(error, colors),
  //   );
  // }

  // Widget _buildClassGroupedList(ImColorScheme colors) {
  //   final groupedAsync = ref.watch(contactsByClassProvider);
  //   return groupedAsync.when(
  //     data: (grouped) => _buildGroupedContacts(grouped, colors, showIndex: false),
  //     loading: () => const Center(child: CircularProgressIndicator()),
  //     error: (error, _) => _buildErrorView(error, colors),
  //   );
  // }

  Widget _buildLetterGroupedList(ImColorScheme colors) {
    final groupedAsync = ref.watch(groupedContactsProvider);
    final availableLetters = ref.watch(availableLettersProvider);
    return groupedAsync.when(
      data: (grouped) => _buildGroupedContacts(
        grouped,
        colors,
        showIndex: true,
        letters: availableLetters,
      ),
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => _buildErrorView(error, colors),
    );
  }

  Widget _buildGroupedContacts(
    Map<String, List<ContactInfo>> grouped,
    ImColorScheme colors, {
    bool showIndex = false,
    List<String>? letters,
  }) {
    if (grouped.isEmpty) return _buildEmptyView(colors);

    for (final key in grouped.keys) {
      _sectionKeys.putIfAbsent(key, () => GlobalKey());
    }

    return Stack(
      children: [
        ListView.builder(
          controller: _scrollController,
          padding: EdgeInsets.only(right: showIndex ? 24 : 0),
          itemCount: grouped.length,
          itemBuilder: (context, index) {
            final key = grouped.keys.elementAt(index);
            final contacts = grouped[key]!;
            return _buildSection(key, contacts, colors);
          },
        ),
        if (showIndex && letters != null && letters.isNotEmpty)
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
    );
  }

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

  Widget _buildSearchBar(ImColorScheme colors) {
    final l10n = AppLocalizations.of(context);
    return Container(
      color: colors.surface,
      padding: const EdgeInsets.all(12),
      child: TextField(
        controller: _searchController,
        decoration: InputDecoration(
          hintText: l10n.searchContacts,
          hintStyle: TextStyle(color: colors.textTertiary),
          prefixIcon: Icon(Icons.search, color: colors.textTertiary),
          suffixIcon: _searchController.text.isNotEmpty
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

  void _clearSearch() {
    _searchController.clear();
    ref.read(contactSearchQueryProvider.notifier).state = '';
  }

  void _onSearchChanged(String value) {
    ref.read(contactSearchQueryProvider.notifier).state = value;
    setState(() {});
  }

  Widget _buildSection(
    String letter,
    List<ContactInfo> contacts,
    ImColorScheme colors,
  ) {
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

  Widget _buildEmptyView(ImColorScheme colors) {
    final l10n = AppLocalizations.of(context);
    final query = ref.watch(contactSearchQueryProvider);
    final isSearching = query.isNotEmpty;

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            isSearching ? Icons.search_off : Icons.people_outline,
            size: 64,
            color: colors.textTertiary,
          ),
          const SizedBox(height: 16),
          Text(
            isSearching ? l10n.noContactsFound : l10n.noContacts,
            style: TextStyle(fontSize: 18, color: colors.textPrimary),
          ),
          const SizedBox(height: 8),
          Text(
            isSearching ? l10n.tryOtherSearch : l10n.contactsAddedAfterChat,
            style: TextStyle(fontSize: 14, color: colors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorView(Object error, ImColorScheme colors) {
    final l10n = AppLocalizations.of(context);
    final message = ErrorUtils.extractMessage(error, fallback: l10n.networkError);

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.error_outline, size: 64, color: colors.error),
          const SizedBox(height: 16),
          Text(
            l10n.loadFailed,
            style: TextStyle(fontSize: 18, color: colors.textPrimary),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Text(
              message,
              style: TextStyle(fontSize: 14, color: colors.textSecondary),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 16),
          TextButton.icon(
            onPressed: () => ref.invalidate(groupedContactsProvider),
            icon: Icon(Icons.refresh, color: colors.primary),
            label: Text(l10n.retry, style: TextStyle(color: colors.primary)),
          ),
        ],
      ),
    );
  }
}
