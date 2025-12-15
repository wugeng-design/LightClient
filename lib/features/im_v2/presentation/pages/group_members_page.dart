/// 群成员列表页 - 显示群成员，支持搜索和管理操作
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_localizations.dart';
import '../../../../shared/widgets/overlay/overlay.dart';
import '../../core/jid_helper.dart';
import '../../domain/entities/contact_info.dart';
import '../../domain/entities/group.dart' show GroupRole;
import '../../domain/entities/group_member.dart';
import '../../domain/usecases/invite_member_usecase.dart';
import '../providers/connection_provider.dart' show connectedImJidProvider, connectionProvider;
import '../providers/group_members_provider.dart';
import '../providers/usecase_providers.dart';
import '../theme/im_design_tokens.dart';
import '../widgets/business/group_member_tile.dart';
import '../widgets/business/group_member_actions_sheet.dart';
import 'contact_detail_page.dart';
import 'contact_picker_page.dart';

/// 群成员页面初始操作
enum GroupMembersPageAction {
  /// 仅查看成员列表
  view,

  /// 打开后立即触发邀请成员
  invite,

  /// 打开后立即触发移除成员选择
  remove,
}

/// 群成员列表页
class GroupMembersPage extends ConsumerStatefulWidget {
  const GroupMembersPage({
    super.key,
    required this.groupBareJid,
    required this.groupName,
    this.initialAction = GroupMembersPageAction.view,
  });

  final String groupBareJid;
  final String groupName;

  /// 进入页面后的初始操作
  final GroupMembersPageAction initialAction;

  @override
  ConsumerState<GroupMembersPage> createState() => _GroupMembersPageState();
}

class _GroupMembersPageState extends ConsumerState<GroupMembersPage> {
  final _searchController = TextEditingController();
  String _searchQuery = '';
  bool _hasQueriedAffiliations = false;
  bool _hasExecutedInitialAction = false;

  @override
  void initState() {
    super.initState();
    // 延迟执行初始操作，等待 UI 构建完成
    if (widget.initialAction != GroupMembersPageAction.view) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _executeInitialAction();
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// 执行初始操作
  void _executeInitialAction() {
    if (_hasExecutedInitialAction) return;
    _hasExecutedInitialAction = true;

    // ⭐ 班级群禁用管理操作
    final isClassGroup = JidHelper.isClassGroupJid(widget.groupBareJid);

    final l10n = AppLocalizations.of(context);
    switch (widget.initialAction) {
      case GroupMembersPageAction.invite:
        if (!isClassGroup) _onInviteMembers(l10n);
      case GroupMembersPageAction.remove:
        // 暂不实现，移除成员可以在列表中操作
        break;
      case GroupMembersPageAction.view:
        break;
    }
  }

  void _queryAffiliationsIfNeeded(GroupRole myRole, bool isConnected) {
    if (_hasQueriedAffiliations) return;
    if (!myRole.isAdmin && !myRole.isOwner) return;
    if (!isConnected) return; // ⭐ 等待连接建立

    _hasQueriedAffiliations = true;

    Future.microtask(() {
      ref.read(queryGroupAffiliationsProvider(widget.groupBareJid).future);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);
    final l10n = AppLocalizations.of(context);
    final membersAsync = ref.watch(groupMembersProvider(widget.groupBareJid));
    final groupAsync = ref.watch(groupInfoProvider(widget.groupBareJid));
    final connectionState = ref.watch(connectionProvider);

    final myRole = groupAsync.valueOrNull?.myRole ?? GroupRole.member;

    // Admin/Owner 时自动查询完整成员列表
    _queryAffiliationsIfNeeded(myRole, connectionState.isConnected);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: _buildAppBar(colors, l10n, myRole),
      body: Column(
        children: [
          _buildSearchBar(colors, l10n),
          Expanded(
            child: membersAsync.when(
              data: (members) => _buildMemberList(members, myRole, colors, l10n),
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, s) => Center(
                child: Text(l10n.loadFailed, style: TextStyle(color: colors.error)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(
    ImColorScheme colors,
    AppLocalizations l10n,
    GroupRole myRole,
  ) {
    return AppBar(
      backgroundColor: colors.surface,
      elevation: 0,
      leading: IconButton(
        icon: Icon(Icons.arrow_back_ios, color: colors.textPrimary),
        onPressed: () => Navigator.of(context).pop(),
      ),
      title: Text(
        l10n.groupMembers,
        style: TextStyle(
          color: colors.textPrimary,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
      ),
      centerTitle: true,
      actions: [
        // ⭐ 班级群禁用邀请成员功能
        if (myRole.canInviteMember && !JidHelper.isClassGroupJid(widget.groupBareJid))
          IconButton(
            icon: Icon(Icons.person_add_outlined, color: colors.textPrimary),
            onPressed: () => _onInviteMembers(l10n),
            tooltip: l10n.inviteMembers,
          ),
      ],
    );
  }

  Widget _buildSearchBar(ImColorScheme colors, AppLocalizations l10n) {
    return Container(
      color: colors.surface,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: TextField(
        controller: _searchController,
        onChanged: (value) => setState(() => _searchQuery = value.toLowerCase()),
        decoration: InputDecoration(
          hintText: l10n.searchMembers,
          hintStyle: TextStyle(color: colors.textTertiary, fontSize: 15),
          prefixIcon: Icon(Icons.search, color: colors.textTertiary, size: 20),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  icon: Icon(Icons.clear, color: colors.textTertiary, size: 18),
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  },
                )
              : null,
          filled: true,
          fillColor: colors.background,
          contentPadding: const EdgeInsets.symmetric(vertical: 8),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide.none,
          ),
        ),
        style: TextStyle(color: colors.textPrimary, fontSize: 15),
      ),
    );
  }

  /// 成员列表
  Widget _buildMemberList(
    List<ImGroupMember> members,
    GroupRole myRole,
    ImColorScheme colors,
    AppLocalizations l10n,
  ) {
    // 过滤搜索结果
    final filteredMembers = _searchQuery.isEmpty
        ? members
        : members.where((m) {
            final name = m.nickname.toLowerCase();
            final memberBareJid = m.memberXmppJid.toLowerCase();
            return name.contains(_searchQuery) || memberBareJid.contains(_searchQuery);
          }).toList();

    // 排序
    _sortMembers(filteredMembers);

    if (filteredMembers.isEmpty) {
      return Center(
        child: Text(
          _searchQuery.isEmpty ? l10n.noMembers : l10n.noMembersFound,
          style: TextStyle(color: colors.textSecondary),
        ),
      );
    }

    return ListView.builder(
      itemCount: filteredMembers.length,
      itemBuilder: (context, index) {
        final member = filteredMembers[index];
        return GroupMemberTile(
          member: member,
          showManageButton: _canManageMember(myRole, member),
          groupBareJid: widget.groupBareJid,
          onTap: () => _onMemberTap(member),
          onManagePressed: () => _onManagePressed(member, myRole),
        );
      },
    );
  }

  /// 排序成员列表
  void _sortMembers(List<ImGroupMember> members) {
    members.sort((a, b) {
      // 1. 先按身份排序
      final orderA = _getMemberSortOrder(a);
      final orderB = _getMemberSortOrder(b);
      if (orderA != orderB) {
        return orderA.compareTo(orderB);
      }

      // 2. 同身份按字母排序
      final nameA = (a.nickname.isNotEmpty ? a.nickname : _extractName(a.memberXmppJid)).toLowerCase();
      final nameB = (b.nickname.isNotEmpty ? b.nickname : _extractName(b.memberXmppJid)).toLowerCase();
      return nameA.compareTo(nameB);
    });
  }

  /// 获取成员排序优先级
  int _getMemberSortOrder(ImGroupMember member) {
    if (member.isAnonymous) return 4;
    return switch (member.role) {
      GroupRole.owner => 0,
      GroupRole.admin => 1,
      GroupRole.member => 2,
      GroupRole.visitor => 3,
      GroupRole.unknown => 5, // 未知角色排最后
    };
  }

  /// 判断是否可以管理该成员
  bool _canManageMember(GroupRole myRole, ImGroupMember member) {
    // ⭐ 班级群禁用成员管理
    if (JidHelper.isClassGroupJid(widget.groupBareJid)) return false;
    if (_isCurrentUser(member.memberXmppJid)) return false;
    if (myRole.isOwner) return true;
    if (myRole.isAdmin && member.role == GroupRole.member) return true;
    return false;
  }

  /// 检查是否是当前用户
  bool _isCurrentUser(String memberJid) {
    final currentUserBareJid = ref.read(connectedImJidProvider) ?? '';
    return JidHelper.equalsBareJid(memberJid, currentUserBareJid);
  }

  /// 点击成员
  void _onMemberTap(ImGroupMember member) {
    final bareJid = JidHelper.normalizeBareJid(member.memberXmppJid);

    final contact = ContactInfo.fromJid(bareJid).copyWith(
      nickname: member.nickname.isNotEmpty ? member.nickname : null,
      avatar: member.avatar,
    );

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ContactDetailPage(contact: contact),
      ),
    );
  }

  /// 点击管理按钮
  void _onManagePressed(ImGroupMember member, GroupRole myRole) {
    showGroupMemberActionsSheet(
      context: context,
      ref: ref,
      groupBareJid: widget.groupBareJid,
      member: member,
      myRole: myRole,
    );
  }

  /// 邀请成员
  Future<void> _onInviteMembers(AppLocalizations l10n) async {
    final membersAsync = ref.read(groupMembersProvider(widget.groupBareJid));
    final existingJids = membersAsync.valueOrNull
            ?.map((m) => JidHelper.normalizeBareJid(m.memberXmppJid))
            .toList() ??
        [];

    final selectedJids = await Navigator.of(context).push<List<String>>(
      MaterialPageRoute(
        builder: (_) => ContactPickerPage(excludeJids: existingJids),
      ),
    );

    if (selectedJids == null || selectedJids.isEmpty || !mounted) return;

    final useCase = ref.read(inviteMemberUseCaseProvider);
    final result = await useCase.execute(InviteMemberRequest(
      groupBareJid: widget.groupBareJid,
      memberJids: selectedJids,
    ));

    if (!mounted) return;

    if (result.success) {
      ref.invalidate(groupMembersProvider(widget.groupBareJid));
      AppToast.success(context, '${l10n.inviteSuccess} (${result.invitedCount})');
    } else {
      AppToast.error(context, result.errorMessage ?? l10n.operationFailed);
    }
  }

  /// 从 JID 提取显示名
  String _extractName(String memberBareJid) => JidHelper.getJidLocalpart(memberBareJid) ?? memberBareJid;
}
