/// 创建群聊页面 - Phase 13
///
/// 选择成员并设置群名称来创建新群聊
///
/// 功能:
/// - 搜索和选择联系人
/// - 设置群名称
/// - 创建群聊
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/i18n/app_localizations.dart';
import '../../../../../shared/widgets/overlay/overlay.dart';
import '../../../data/features/conversations/services/conversation_data_ensurer_provider.dart';
import '../../../data/features/groups/services/group_operation_service_provider.dart';
import '../../providers/connection/connection_provider.dart' show connectedImJidProvider;
import '../../providers/conversation/conversation_provider.dart'
    show conversationsDaoProvider;
import '../../services/im_navigation_service.dart';
import '../../theme/im_design_tokens.dart';
import '../../widgets/base/im_avatar.dart';

/// 可选联系人
class SelectableContact {
  const SelectableContact({
    required this.userBareJid,
    required this.name,
    this.userId,
    this.avatarUrl,
  });

  /// 用户 bareJid（用于 XMPP 群组成员标识）
  final String userBareJid;

  /// 用户 ID（用于 API 模式添加成员）
  final int? userId;

  final String name;
  final String? avatarUrl;
}

/// 创建群聊页面
class CreateGroupPage extends ConsumerStatefulWidget {
  const CreateGroupPage({
    super.key,
    required this.contacts,
  });

  /// 可选联系人列表
  final List<SelectableContact> contacts;

  @override
  ConsumerState<CreateGroupPage> createState() => _CreateGroupPageState();
}

class _CreateGroupPageState extends ConsumerState<CreateGroupPage> {
  /// 群名称控制器
  final _groupNameController = TextEditingController();

  /// 已选择的成员 JID 列表
  final Set<String> _selectedMembers = {};

  /// 搜索关键词
  String _searchQuery = '';

  /// 是否正在创建
  bool _isCreating = false;

  @override
  void dispose() {
    _groupNameController.dispose();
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
          // 群名称输入
          _buildGroupNameInput(colors),
          const SizedBox(height: 8),
          // 已选成员预览
          if (_selectedMembers.isNotEmpty) _buildSelectedMembers(colors),
          // 搜索框
          _buildSearchBar(colors),
          // 联系人列表
          Expanded(child: _buildContactList(colors)),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(ImColorScheme colors) {
    return AppBar(
      backgroundColor: colors.surface,
      elevation: 0,
      leading: IconButton(
        icon: Icon(Icons.close, color: colors.textPrimary),
        onPressed: () => Navigator.of(context).pop(),
      ),
      title: Text(
        AppLocalizations.of(context).createGroup,
        style: TextStyle(
          color: colors.textPrimary,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
      ),
      centerTitle: true,
      actions: [
        // 创建按钮
        TextButton(
          onPressed: _canCreate() ? _onCreate : null,
          child: Text(
            AppLocalizations.of(context).create,
            style: TextStyle(
              color: _canCreate() ? colors.primary : colors.textTertiary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  /// 群名称输入
  Widget _buildGroupNameInput(ImColorScheme colors) {
    final l10n = AppLocalizations.of(context);
    // 选择多人时显示必填提示，单人时显示可选提示
    final isGroupChat = _selectedMembers.length > 1;
    final showError = isGroupChat && _groupNameController.text.trim().isEmpty;

    return Container(
      color: colors.surface,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _groupNameController,
            decoration: InputDecoration(
              hintText: l10n.groupNameRequired,
              hintStyle: TextStyle(color: colors.textTertiary),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(
                  color: showError ? colors.error : colors.divider,
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(
                  color: showError ? colors.error : colors.divider,
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(
                  color: showError ? colors.error : colors.primary,
                ),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
            ),
            style: TextStyle(color: colors.textPrimary),
            onChanged: (_) => setState(() {}),
          ),
          // 选择多人且未输入群名称时显示提示
          if (showError) ...[
            const SizedBox(height: 4),
            Text(
              l10n.groupNameRequiredHint,
              style: TextStyle(
                color: colors.error,
                fontSize: 12,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// 已选成员预览
  Widget _buildSelectedMembers(ImColorScheme colors) {
    final selectedContacts = widget.contacts
        .where((c) => _selectedMembers.contains(c.userBareJid))
        .toList();

    return Container(
      height: 80,
      color: colors.surface,
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: selectedContacts.length,
        itemBuilder: (context, index) {
          final contact = selectedContacts[index];
          return _buildSelectedMemberChip(contact, colors);
        },
      ),
    );
  }

  /// 已选成员 chip
  Widget _buildSelectedMemberChip(
    SelectableContact contact,
    ImColorScheme colors,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            children: [
              ImAvatar(
                bareJid: contact.userBareJid,
                name: contact.name,
                avatarUrl: contact.avatarUrl,
                size: 44,
              ),
              // 删除按钮
              Positioned(
                right: -4,
                top: -4,
                child: GestureDetector(
                  onTap: () => _toggleMember(contact.userBareJid),
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: colors.error,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.close,
                      size: 12,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          SizedBox(
            width: 50,
            child: Text(
              contact.name,
              style: TextStyle(
                fontSize: 11,
                color: colors.textSecondary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }

  /// 搜索框
  Widget _buildSearchBar(ImColorScheme colors) {
    return Container(
      color: colors.surface,
      padding: const EdgeInsets.all(12),
      child: TextField(
        decoration: InputDecoration(
          hintText: AppLocalizations.of(context).searchContacts,
          hintStyle: TextStyle(color: colors.textTertiary),
          prefixIcon: Icon(Icons.search, color: colors.textTertiary),
          filled: true,
          fillColor: colors.surfaceVariant,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide.none,
          ),
          contentPadding: const EdgeInsets.symmetric(vertical: 0),
        ),
        style: TextStyle(color: colors.textPrimary),
        onChanged: (value) => setState(() => _searchQuery = value),
      ),
    );
  }

  /// 联系人列表
  Widget _buildContactList(ImColorScheme colors) {
    final filteredContacts = _filterContacts();

    if (filteredContacts.isEmpty) {
      return Center(
        child: Text(
          AppLocalizations.of(context).noContactsFound,
          style: TextStyle(color: colors.textSecondary),
        ),
      );
    }

    return ListView.builder(
      itemCount: filteredContacts.length,
      itemBuilder: (context, index) {
        final contact = filteredContacts[index];
        return _buildContactTile(contact, colors);
      },
    );
  }

  /// 联系人列表项
  Widget _buildContactTile(SelectableContact contact, ImColorScheme colors) {
    final isSelected = _selectedMembers.contains(contact.userBareJid);

    return ListTile(
      leading: ImAvatar(
        bareJid: contact.userBareJid,
        name: contact.name,
        avatarUrl: contact.avatarUrl,
        size: 44,
      ),
      title: Text(
        contact.name,
        style: TextStyle(
          fontSize: 15,
          color: colors.textPrimary,
        ),
      ),
      trailing: _buildCheckbox(isSelected, colors),
      onTap: () => _toggleMember(contact.userBareJid),
    );
  }

  /// 复选框
  Widget _buildCheckbox(bool isSelected, ImColorScheme colors) {
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isSelected ? colors.primary : Colors.transparent,
        border: Border.all(
          color: isSelected ? colors.primary : colors.textTertiary,
          width: 2,
        ),
      ),
      child: isSelected
          ? const Icon(Icons.check, size: 16, color: Colors.white)
          : null,
    );
  }

  /// 过滤联系人
  List<SelectableContact> _filterContacts() {
    if (_searchQuery.isEmpty) {
      return widget.contacts;
    }
    final query = _searchQuery.toLowerCase();
    return widget.contacts
        .where((c) =>
            c.name.toLowerCase().contains(query) ||
            c.userBareJid.toLowerCase().contains(query))
        .toList();
  }

  /// 切换成员选择
  void _toggleMember(String userBareJid) {
    setState(() {
      if (_selectedMembers.contains(userBareJid)) {
        _selectedMembers.remove(userBareJid);
      } else {
        _selectedMembers.add(userBareJid);
      }
    });
  }

  /// 是否可以创建
  ///
  /// - 1 人: 创建单聊（不需要群名称）
  /// - 2+ 人: 创建群聊（必须输入群名称）
  bool _canCreate() {
    if (_isCreating) return false;
    if (_selectedMembers.isEmpty) return false;

    // 单人时创建单聊，不需要群名称
    if (_selectedMembers.length == 1) return true;

    // 多人时创建群聊，必须输入群名称
    return _groupNameController.text.trim().isNotEmpty;
  }

  /// 创建会话
  ///
  /// - 1 人: 创建单聊（直接导航到聊天页）
  /// - 2+ 人: 创建群聊（根据 DataSourceMode 自动选择方式）
  Future<void> _onCreate() async {
    if (!_canCreate()) return;

    setState(() => _isCreating = true);

    final l10n = AppLocalizations.of(context);

    // 单人时创建单聊
    if (_selectedMembers.length == 1) {
      await _createSingleChat();
      return;
    }

    // 多人时创建群聊
    await _createGroupChat(l10n);
  }

  /// 创建单聊
  ///
  /// 流程：
  /// 1. 创建本地会话记录（确保会话立即出现在列表中）
  /// 2. 导航到聊天页面
  ///
  /// 注意：联系人信息（ApiUsers）已在通讯录同步时保存，无需重复保存
  Future<void> _createSingleChat() async {
    // 获取选中的联系人
    final selectedJid = _selectedMembers.first;
    final contact = widget.contacts.firstWhere(
      (c) => c.userBareJid == selectedJid,
      orElse: () => SelectableContact(
        userBareJid: selectedJid,
        name: selectedJid.split('@').first,
      ),
    );

    if (!mounted) return;

    // 1. 创建本地会话记录（确保会话立即出现在列表中）
    final conversationsDao = ref.read(conversationsDaoProvider);
    await conversationsDao.ensureExists(contact.userBareJid);

    if (!mounted) return;

    // 2. 导航到私聊页面
    final success = await ImNavigationService.openPrivateChat(
      context: context,
      ref: ref,
      userBareJid: contact.userBareJid,
      userName: contact.name,
      avatarUrl: contact.avatarUrl,
    );

    if (!mounted) return;
    setState(() => _isCreating = false);

    // 成功打开聊天后关闭创建页面
    if (success) {
      Navigator.of(context).pop();
    }
  }

  /// 创建群聊
  ///
  /// 根据 DataSourceMode 自动选择创建方式：
  /// - xmpp: 使用 XMPP 协议 (XEP-0045)
  /// - hybridClassId/apiIncremental: 使用业务 API
  Future<void> _createGroupChat(AppLocalizations l10n) async {
    final service = ref.read(groupOperationServiceProvider);

    // 获取当前用户 JID（创建者）
    final currentUserJid = ref.read(connectedImJidProvider);
    if (currentUserJid == null) {
      setState(() => _isCreating = false);
      AppToast.error(context, l10n.networkError);
      return;
    }

    // 群名称：如果用户未输入，生成默认名称
    final groupName = _groupNameController.text.trim().isNotEmpty
        ? _groupNameController.text.trim()
        : l10n.defaultGroupName(_selectedMembers.length + 1);

    // 成员列表：包含选择的成员 + 创建者自己
    final allMemberJids = [..._selectedMembers, currentUserJid];

    // 提取选中成员的 userId（用于 API 模式）
    final selectedContacts = widget.contacts
        .where((c) => _selectedMembers.contains(c.userBareJid))
        .toList();
    final memberUserIds = selectedContacts
        .map((c) => c.userId)
        .whereType<int>()
        .toList();

    final result = await service.createGroup(
      name: groupName,
      memberJids: allMemberJids,
      memberUserIds: memberUserIds,
    );

    if (!mounted) return;
    setState(() => _isCreating = false);

    if (result.success && result.roomBareJid != null) {
      // 同步新群数据到本地 ApiGroups 表
      // 这样后续进入群详情时可以从本地获取完整数据
      final dataEnsurer = ref.read(conversationDataEnsurerProvider);
      await dataEnsurer.ensureGroupData(result.roomBareJid!);

      if (!mounted) return;
      Navigator.of(context).pop(result.roomBareJid);
      AppToast.success(context, l10n.groupCreatedSuccess);
    } else {
      AppToast.error(context, result.errorMessage ?? l10n.createFailed);
    }
  }
}
