/// 联系人选择器页面
///
/// 群聊功能增强 Phase 2
///
/// 用于选择联系人邀请到群组，支持：
/// - 多选联系人
/// - 搜索过滤
/// - 排除已在群组中的成员
/// - 显示选中数量
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_localizations.dart';
import '../../../../shared/widgets/overlay/overlay.dart';
import '../../core/jid_helper.dart';
import '../../domain/entities/contact_info.dart';
import '../providers/contact_list_provider.dart';
import '../widgets/base/im_avatar.dart';

/// 联系人选择器页面
///
/// [excludeJids] 要排除的 JID 列表（如已在群组中的成员）
/// [maxSelection] 最大选择数量，0 表示不限制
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
  final Set<String> _selectedJids = {};
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final contactsAsync = ref.watch(filteredContactsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.selectContacts),
        actions: [
          TextButton(
            onPressed: _selectedJids.isEmpty ? null : _onConfirm,
            child: Text(
              _selectedJids.isEmpty
                  ? l10n.confirm
                  : '${l10n.confirm}(${_selectedJids.length})',
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // 搜索栏
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: l10n.searchContacts,
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          ref.read(contactSearchQueryProvider.notifier).state =
                              '';
                        },
                      )
                    : null,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              ),
              onChanged: (value) {
                ref.read(contactSearchQueryProvider.notifier).state = value;
              },
            ),
          ),
          // 已选中提示
          if (_selectedJids.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: theme.colorScheme.primaryContainer.withAlpha(50),
              child: Row(
                children: [
                  Icon(
                    Icons.check_circle,
                    size: 16,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${l10n.selected} ${_selectedJids.length} ${l10n.people}',
                    style: TextStyle(
                      color: theme.colorScheme.primary,
                      fontSize: 13,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        _selectedJids.clear();
                      });
                    },
                    child: Text(l10n.clearSelection),
                  ),
                ],
              ),
            ),
          // 联系人列表
          Expanded(
            child: contactsAsync.when(
              data: (contacts) {
                // 过滤掉已排除的联系人（使用 JidHelper 进行规范化比较）
                final availableContacts = contacts.where((c) {
                  final contactJid = JidHelper.normalizeBareJid(c.userBareJid);
                  return !widget.excludeJids.any(
                    (excludeJid) => JidHelper.equalsBareJid(contactJid, excludeJid),
                  );
                }).toList();

                if (availableContacts.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.person_off,
                          size: 48,
                          color: theme.colorScheme.outline,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          l10n.noContactsToInvite,
                          style: TextStyle(color: theme.colorScheme.outline),
                        ),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  itemCount: availableContacts.length,
                  itemBuilder: (context, index) {
                    final contact = availableContacts[index];
                    return _ContactTile(
                      contact: contact,
                      isSelected: _selectedJids.contains(contact.userBareJid),
                      onTap: () => _toggleSelection(contact),
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 48,
                      color: theme.colorScheme.error,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      l10n.loadFailed,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => ref.invalidate(allContactsProvider),
                      child: Text(l10n.retry),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _toggleSelection(ContactInfo contact) {
    setState(() {
      if (_selectedJids.contains(contact.userBareJid)) {
        _selectedJids.remove(contact.userBareJid);
      } else {
        // 检查最大选择数量
        if (widget.maxSelection > 0 &&
            _selectedJids.length >= widget.maxSelection) {
          AppToast.warning(
            context,
            '${AppLocalizations.of(context).maxSelectionReached} ${widget.maxSelection}',
          );
          return;
        }
        _selectedJids.add(contact.userBareJid);
      }
    });
  }

  void _onConfirm() {
    Navigator.of(context).pop(_selectedJids.toList());
  }
}

/// 联系人列表项
class _ContactTile extends StatelessWidget {
  const _ContactTile({
    required this.contact,
    required this.isSelected,
    required this.onTap,
  });

  final ContactInfo contact;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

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
                  color: theme.colorScheme.primary,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: theme.colorScheme.surface,
                    width: 2,
                  ),
                ),
                child: Icon(
                  Icons.check,
                  size: 10,
                  color: theme.colorScheme.onPrimary,
                ),
              ),
            ),
        ],
      ),
      title: Text(contact.nickname),
      subtitle: Text(
        contact.subtitle,
        style: TextStyle(
          fontSize: 12,
          color: theme.colorScheme.outline,
        ),
      ),
      trailing: isSelected
          ? Icon(Icons.check_circle, color: theme.colorScheme.primary)
          : Icon(Icons.circle_outlined, color: theme.colorScheme.outline),
      onTap: onTap,
    );
  }
}
