/// 群详情页
///
/// 显示群信息和成员列表，支持管理操作
///
/// 功能:
/// - 群名称和头像
/// - 群公告
/// - 群设置（静音、置顶、Bookmark、搜索、清空记录）
/// - 成员列表
/// - 退出/解散群按钮
/// - 群主/管理员特殊操作
import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../auth/presentation/providers/auth_provider.dart';
import '../../../../../core/i18n/app_localizations.dart';
import '../../../../../shared/widgets/overlay/overlay.dart';
import '../../../core/jid_helper.dart';
import '../../../data/database/app_database.dart' show GroupsCompanion;
import '../../../domain/entities/contact_info.dart';
import '../../../domain/entities/group_member.dart';
import '../../../domain/entities/group.dart' show GroupRole;
import '../../../domain/usecases/invite_member_usecase.dart';
import '../../providers/bookmark_provider.dart';
import '../../providers/connection_provider.dart' show connectedImJidProvider, connectionProvider;
import '../../providers/conversation_provider.dart' show conversationByIdProvider, conversationRepositoryProvider, groupsDaoProvider;
import '../../providers/group_members_provider.dart';
import '../../theme/im_design_tokens.dart';
import '../../widgets/business/group_detail/group_detail_widgets.dart';
import '../announcement_edit_page.dart';
import '../class_contacts_page.dart';
import '../contact_detail_page.dart';
import '../contact_picker_page.dart';
import '../group_members_page.dart';
import '../message_search_page.dart';
import '../../providers/usecase_providers.dart';
import 'group_detail_actions.dart';
import 'group_detail_dialogs.dart';

/// 群详情页
class GroupDetailPage extends ConsumerStatefulWidget {
  const GroupDetailPage({
    super.key,
    required this.groupBareJid,
    required this.groupName,
    this.classId,
    this.className,
  });

  final String groupBareJid;
  final String groupName;

  /// 关联的班级 ID（可选，用于显示"查看班级成员"入口）
  final int? classId;

  /// 关联的班级名称
  final String? className;

  @override
  ConsumerState<GroupDetailPage> createState() => _GroupDetailPageState();
}

class _GroupDetailPageState extends ConsumerState<GroupDetailPage>
    with GroupDetailDialogs, GroupDetailActions {
  bool? _localMuted;
  bool? _localPinned;
  bool _isBookmarkLoading = false;
  bool _hasQueriedAffiliations = false;

  /// ⭐ Phase 27: Admin/Owner 进入群详情时自动查询完整成员列表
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
    final conversation = ref.watch(conversationByIdProvider(widget.groupBareJid));
    final isBookmarked = ref.watch(isGroupBookmarkedProvider(widget.groupBareJid));
    final connectionState = ref.watch(connectionProvider);
    // ⭐ 业务管理员权限检查：只有业务管理员才能看到群成员列表
    final authState = ref.watch(authProvider);
    final isBusinessAdmin = authState.user?.isAdmin ?? false;

    final isMuted = _localMuted ?? conversation?.isMuted ?? false;
    final isPinned = _localPinned ?? conversation?.isPinned ?? false;

    final groupValue = groupAsync.valueOrNull;
    final myRole = groupValue?.myRole ?? GroupRole.member;

    // ⭐ Phase 27: Admin/Owner 自动查询 Affiliations，获取完整成员列表
    _queryAffiliationsIfNeeded(myRole, connectionState.isConnected);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: _buildAppBar(colors, l10n),
      body: membersAsync.when(
        data: (members) => _buildContent(
          members,
          groupAsync.valueOrNull?.subject,
          colors,
          l10n,
          isMuted: isMuted,
          isPinned: isPinned,
          isBookmarked: isBookmarked,
          myRole: myRole, // ⭐ 使用已计算的 myRole
          isBusinessAdmin: isBusinessAdmin, // ⭐ 业务管理员权限
        ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, s) => Center(
          child: Text(l10n.loadFailed, style: TextStyle(color: colors.error)),
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(ImColorScheme colors, AppLocalizations l10n) {
    return AppBar(
      backgroundColor: colors.surface,
      elevation: 0,
      leading: IconButton(
        icon: Icon(Icons.arrow_back_ios, color: colors.textPrimary),
        onPressed: () => Navigator.of(context).pop(),
      ),
      title: Text(
        l10n.groupDetail,
        style: TextStyle(
          color: colors.textPrimary,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
      ),
      centerTitle: true,
      actions: [
        IconButton(
          icon: Icon(Icons.bug_report, color: colors.textSecondary),
          onPressed: () => _showDebugInfo(colors),
          tooltip: 'Debug Info',
        ),
      ],
    );
  }

  Widget _buildContent(
    List<ImGroupMember> members,
    String? announcement,
    ImColorScheme colors,
    AppLocalizations l10n, {
    required bool isMuted,
    required bool isPinned,
    required bool isBookmarked,
    required GroupRole myRole,
    required bool isBusinessAdmin,
  }) {
    return ListView(
      children: [
        GroupInfoCard(
          groupBareJid: widget.groupBareJid,
          groupName: widget.groupName,
          members: members,
          colors: colors,
          memberCountText: l10n.groupMembersCount(members.length),
          onTap: () => _printGroupDebugInfo(members, myRole),
        ),
        // TODO: 群公告功能暂未实现，暂时隐藏
        // const SizedBox(height: 12),
        // GroupAnnouncementCard(
        //   announcement: announcement,
        //   colors: colors,
        //   title: l10n.groupAnnouncement,
        //   emptyText: l10n.noAnnouncement,
        //   canEdit: myRole.isAdmin,
        //   onEditTap: () => _navigateToAnnouncementEdit(announcement),
        // ),
        const SizedBox(height: 12),
        GroupSettingsSection(
          colors: colors,
          isMuted: isMuted,
          isPinned: isPinned,
          isBookmarked: isBookmarked,
          isBookmarkLoading: _isBookmarkLoading,
          onMutedChanged: _onMutedChanged,
          onPinnedChanged: _onPinnedChanged,
          onBookmarkChanged: _onBookmarkChanged,
          onSearchTap: _onSearchTap,
          onClearHistoryTap: () => _handleClearHistory(l10n),
          muteText: l10n.muteNotifications,
          pinText: l10n.pinChat,
          bookmarkText: l10n.saveToContacts,
          searchText: l10n.searchChatHistory,
          clearHistoryText: l10n.clearChatHistory,
          // 班级成员入口（仅当有 classId 时显示）
          onClassContactsTap: widget.classId != null ? _navigateToClassContacts : null,
          classContactsText: widget.classId != null ? l10n.viewClassMembers : null,
        ),
        const SizedBox(height: 12),
        GroupMemberSection(
          members: members,
          colors: colors,
          sectionTitle: l10n.groupMembers,
          viewAllText: l10n.viewAllMembers(members.length),
          ownerLabel: l10n.groupOwner,
          adminLabel: l10n.groupAdmin,
          anonymousLabel: l10n.anonymous,
          myRole: myRole,
          onViewAllTap: _navigateToMemberList,
          onMemberTap: _onMemberTap,
          // ⭐ 群成员管理按钮：只有业务管理员才能看到，班级群禁用
          onAddMemberTap: widget.classId == null && isBusinessAdmin && myRole.canInviteMember
              ? () => _onInviteMembers(l10n)
              : null,
          onRemoveMemberTap: widget.classId == null && isBusinessAdmin && myRole.canRemoveMember
              ? _navigateToMemberList
              : null,
        ),
        // ⭐ 退出/解散群按钮：只有业务管理员才能看到，班级群完全隐藏（通过后台管理）
        if (isBusinessAdmin && widget.classId == null) ...[
          const SizedBox(height: 12),
          GroupActionSection(
            colors: colors,
            leaveGroupText: l10n.leaveGroup,
            onLeaveGroup: () => _handleLeaveGroup(l10n),
            isOwner: myRole.isOwner,
            disbandGroupText: l10n.disbandGroup,
            onDisbandGroup: () => _handleDisbandGroup(l10n),
          ),
        ],
      ],
    );
  }

  // ===========================================================================
  // 设置操作
  // ===========================================================================

  Future<void> _onMutedChanged(bool value) async {
    setState(() => _localMuted = value);
    try {
      await ref.read(conversationRepositoryProvider).setMuted(widget.groupBareJid, value);
      if (mounted) setState(() => _localMuted = null);
    } catch (e) {
      if (mounted) {
        setState(() => _localMuted = !value);
        showErrorSnackBar(context, AppLocalizations.of(context));
      }
    }
  }

  Future<void> _onPinnedChanged(bool value) async {
    setState(() => _localPinned = value);
    try {
      await ref.read(conversationRepositoryProvider).togglePin(widget.groupBareJid);
      if (mounted) setState(() => _localPinned = null);
    } catch (e) {
      if (mounted) {
        setState(() => _localPinned = !value);
        showErrorSnackBar(context, AppLocalizations.of(context));
      }
    }
  }

  Future<void> _onBookmarkChanged(bool value) async {
    setState(() => _isBookmarkLoading = true);
    final result = await ref.read(bookmarkActionsProvider).toggle(
          rawGroupBareJid: widget.groupBareJid,
          groupName: widget.groupName,
        );
    if (mounted) {
      setState(() => _isBookmarkLoading = false);
      if (!result.success) {
        final l10n = AppLocalizations.of(context);
        AppToast.error(context, value ? l10n.saveToContactsFailed : l10n.removeFromContactsFailed);
      }
    }
  }

  void _onSearchTap() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => MessageSearchPage(conversationBareJid: widget.groupBareJid)),
    );
  }

  void _handleClearHistory(AppLocalizations l10n) {
    showClearHistoryDialog(
      l10n: l10n,
      onConfirm: () async {
        final result = await clearChatHistory(widget.groupBareJid);
        if (!mounted) return;
        result.success
            ? showSuccessSnackBar(context, l10n.chatHistoryCleared)
            : showErrorSnackBar(context, l10n);
      },
    );
  }

  // ===========================================================================
  // 导航
  // ===========================================================================

  void _navigateToAnnouncementEdit(String? announcement) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AnnouncementEditPage(
          groupBareJid: widget.groupBareJid,
          currentAnnouncement: announcement,
        ),
      ),
    );
  }

  void _navigateToMemberList() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GroupMembersPage(groupBareJid: widget.groupBareJid, groupName: widget.groupName),
      ),
    );
  }

  void _navigateToClassContacts() {
    if (widget.classId == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ClassContactsPage(
          classId: widget.classId!,
          className: widget.className ?? widget.groupName,
        ),
      ),
    );
  }

  void _onMemberTap(ImGroupMember member) {
    // 智能获取成员信息（支持 occupant JID → bareJid 映射）
    final smartCache = ref.read(cachedSmartUserCacheProvider(member.memberXmppJid));
    final userCache = smartCache?.userCache;
    final resolvedBareJid = smartCache?.resolvedBareJid;

    // 使用推断的 bareJid，fallback 到直接规范化
    final bareJid = resolvedBareJid ?? JidHelper.normalizeBareJid(member.memberXmppJid);

    // 优先使用业务信息，fallback 到 GroupMembers 表的信息
    final contact = ContactInfo.fromJid(bareJid).copyWith(
      nickname: (userCache?.nickname?.isNotEmpty ?? false)
          ? userCache!.nickname
          : (member.nickname.isNotEmpty ? member.nickname : null),
      avatar: userCache?.avatar ?? member.avatar,
    );
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ContactDetailPage(contact: contact)),
    );
  }

  // ===========================================================================
  // 群操作
  // ===========================================================================

  /// 邀请成员（直接跳转到联系人选择页）
  Future<void> _onInviteMembers(AppLocalizations l10n) async {
    // 获取现有成员 JID 列表，用于排除
    final membersAsync = ref.read(groupMembersProvider(widget.groupBareJid));
    final existingJids = membersAsync.valueOrNull
            ?.map((m) => JidHelper.normalizeBareJid(m.memberXmppJid))
            .toList() ??
        [];

    // 直接跳转到联系人选择页
    final selectedJids = await Navigator.of(context).push<List<String>>(
      MaterialPageRoute(
        builder: (_) => ContactPickerPage(excludeJids: existingJids),
      ),
    );

    if (selectedJids == null || selectedJids.isEmpty || !mounted) return;

    // 执行邀请操作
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

  void _handleLeaveGroup(AppLocalizations l10n) {
    showLeaveGroupDialog(
      l10n: l10n,
      onConfirm: () async {
        final result = await leaveGroup(widget.groupBareJid);
        if (!mounted) return;
        if (result.success) {
          Navigator.of(context).popUntil((route) => route.isFirst);
          showSuccessSnackBar(context, l10n.leftGroup);
        } else {
          showErrorSnackBar(context, l10n, result.errorMessage);
        }
      },
    );
  }

  void _handleDisbandGroup(AppLocalizations l10n) {
    showDisbandGroupDialog(
      l10n: l10n,
      onConfirm: () async {
        final result = await disbandGroup(widget.groupBareJid);
        if (!mounted) return;
        if (result.success) {
          Navigator.of(context).popUntil((route) => route.isFirst);
          showSuccessSnackBar(context, l10n.disbandGroupSuccess);
        } else {
          showErrorSnackBar(context, l10n, result.errorMessage);
        }
      },
    );
  }

  // ===========================================================================
  // 调试信息
  // ===========================================================================

  /// 点击群标题时打印群信息到控制台（仅非 Release 模式）
  void _printGroupDebugInfo(List<ImGroupMember> members, GroupRole displayedMyRole) {
    if (kReleaseMode) return;

    final groupAsync = ref.read(groupInfoProvider(widget.groupBareJid));
    final currentUserBareJid = ref.read(connectedImJidProvider) ?? '';
    final group = groupAsync.valueOrNull;

    // 找到自己在群成员列表中的记录
    final selfMember = members.where((m) {
      return JidHelper.equalsBareJid(m.memberXmppJid, currentUserBareJid);
    }).firstOrNull;

    // 简化输出：关键信息一行
    debugPrint('[GroupDebug] ${widget.groupBareJid}: '
        'myRole=${group?.myRole.name ?? "null"}, '
        'members=${members.length}, '
        'selfInMembers=${selfMember != null}, '
        'displayRole=${displayedMyRole.name}');
  }

  void _showDebugInfo(ImColorScheme colors) {
    final groupAsync = ref.read(groupInfoProvider(widget.groupBareJid));
    final membersAsync = ref.read(groupMembersProvider(widget.groupBareJid));
    final conversation = ref.read(conversationByIdProvider(widget.groupBareJid));
    final isBookmarked = ref.read(isGroupBookmarkedProvider(widget.groupBareJid));

    final group = groupAsync.valueOrNull;
    final members = membersAsync.valueOrNull ?? [];

    // 找到自己在群成员列表中的记录
    // 使用 connectedImJidProvider（真实 XMPP JID）
    final currentUserBareJid = ref.read(connectedImJidProvider) ?? '';
    final selfMember = members.where((m) {
      return JidHelper.equalsBareJid(m.memberXmppJid, currentUserBareJid);
    }).firstOrNull;

    // 保存页面 context，用于对话框关闭后显示 Toast
    final pageContext = context;

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: colors.surface,
        title: Row(
          children: [
            Icon(Icons.bug_report, color: colors.primary),
            const SizedBox(width: 8),
            Text('Debug Info', style: TextStyle(color: colors.textPrimary)),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _debugSection('Group Info', [
                'JID: ${widget.groupBareJid}',
                'Name: ${group?.name ?? "null"}',
                'myRole: ${group?.myRole} (${group?.myRole.name ?? "N/A"})',
                'myNickname: ${group?.myNickname ?? "null"}',
                'isJoined: ${group?.isJoined ?? "null"}',
                'memberCount: ${group?.memberCount ?? members.length}',
              ], colors),
              const SizedBox(height: 16),
              _debugSection('Self in Members', [
                if (selfMember != null) ...[
                  'memberXmppJid: ${selfMember.memberXmppJid}',
                  'nickname: ${selfMember.nickname}',
                  'role: ${selfMember.role.name}',
                  'isAnonymous: ${selfMember.isAnonymous}',
                ] else
                  '❌ Not found in members list',
                '',
                'currentUserBareJid: $currentUserBareJid',
              ], colors),
              const SizedBox(height: 16),
              _debugSection('Conversation', [
                'exists: ${conversation != null}',
                'isMuted: ${conversation?.isMuted ?? "N/A"}',
                'isPinned: ${conversation?.isPinned ?? "N/A"}',
                'isBookmarked: $isBookmarked',
              ], colors),
              const SizedBox(height: 16),
              _debugSection('UI State', [
                'myRole.isOwner: ${group?.myRole.isOwner ?? false}',
                'myRole.isAdmin: ${group?.myRole.isAdmin ?? false}',
                '→ Shows disband button: ${group?.myRole.isOwner ?? false}',
                '→ Can edit announcement: ${group?.myRole.isAdmin ?? false}',
              ], colors),
              const SizedBox(height: 16),
              // Debug: 保存到通讯录（Bookmark）
              _buildBookmarkDebugSection(colors, isBookmarked, pageContext),
              const SizedBox(height: 16),
              // Debug: 伪装角色（写入数据库）
              _buildRoleDebugSection(colors, group?.myRole),
            ],
          ),
        ),
        actions: [
          // 从服务器拉取群成员
          TextButton(
            onPressed: () async {
              Navigator.of(dialogContext).pop();
              AppToast.info(pageContext, '正在从服务器拉取群成员...');
              try {
                // 主动查询群成员 affiliations（会触发服务器响应）
                await ref.read(queryGroupAffiliationsProvider(widget.groupBareJid).future);
                // 等待一段时间让数据写入数据库
                await Future.delayed(const Duration(milliseconds: 500));
                // 刷新本地数据
                ref.invalidate(groupInfoProvider(widget.groupBareJid));
                ref.invalidate(groupMembersProvider(widget.groupBareJid));
                if (mounted) {
                  AppToast.success(pageContext, '群成员已刷新');
                }
              } catch (e) {
                if (mounted) {
                  AppToast.error(pageContext, '拉取失败: $e');
                }
              }
            },
            child: Text('Fetch Server', style: TextStyle(color: colors.warning)),
          ),
          TextButton(
            onPressed: () {
              // 刷新本地缓存数据
              ref.invalidate(groupInfoProvider(widget.groupBareJid));
              ref.invalidate(groupMembersProvider(widget.groupBareJid));
              Navigator.of(dialogContext).pop();
              AppToast.success(pageContext, 'Refreshed');
            },
            child: Text('Refresh', style: TextStyle(color: colors.primary)),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text('Close', style: TextStyle(color: colors.textSecondary)),
          ),
        ],
      ),
    );
  }

  Widget _debugSection(String title, List<String> items, ImColorScheme colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            color: colors.primary,
            fontWeight: FontWeight.bold,
            fontSize: 14,
          ),
        ),
        const SizedBox(height: 4),
        ...items.map((item) => Padding(
              padding: const EdgeInsets.only(left: 8, top: 2),
              child: Text(
                item,
                style: TextStyle(
                  color: colors.textSecondary,
                  fontSize: 12,
                  fontFamily: 'monospace',
                ),
              ),
            )),
      ],
    );
  }

  /// 构建 Bookmark 调试区域
  Widget _buildBookmarkDebugSection(ImColorScheme colors, bool isBookmarked, BuildContext pageContext) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isBookmarked ? colors.primary.withValues(alpha: 0.1) : colors.surfaceVariant,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isBookmarked ? colors.primary : colors.border,
        ),
      ),
      child: Row(
        children: [
          Icon(
            isBookmarked ? Icons.bookmark : Icons.bookmark_border,
            color: isBookmarked ? colors.primary : colors.textSecondary,
            size: 20,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '📌 保存到通讯录',
              style: TextStyle(
                color: colors.textPrimary,
                fontWeight: FontWeight.w500,
                fontSize: 13,
              ),
            ),
          ),
          Switch.adaptive(
            value: isBookmarked,
            activeTrackColor: colors.primary.withValues(alpha: 0.5),
            activeThumbColor: colors.primary,
            onChanged: (value) async {
              Navigator.of(context).pop(); // 关闭对话框
              setState(() => _isBookmarkLoading = true);
              final result = await ref.read(bookmarkActionsProvider).toggle(
                    rawGroupBareJid: widget.groupBareJid,
                    groupName: widget.groupName,
                  );
              if (mounted) {
                setState(() => _isBookmarkLoading = false);
                if (result.success) {
                  AppToast.success(
                    pageContext,
                    value ? '已保存到通讯录' : '已从通讯录移除',
                  );
                } else {
                  AppToast.error(
                    pageContext,
                    value ? '保存失败' : '移除失败',
                  );
                }
              }
            },
          ),
        ],
      ),
    );
  }

  /// 构建角色调试区域
  Widget _buildRoleDebugSection(ImColorScheme colors, GroupRole? currentRole) {
    final isOwner = currentRole?.isOwner ?? false;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isOwner ? colors.warning.withValues(alpha: 0.1) : colors.surfaceVariant,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isOwner ? colors.warning : colors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isOwner ? Icons.admin_panel_settings : Icons.person,
                color: isOwner ? colors.warning : colors.textSecondary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                '🎭 伪装角色（写入数据库）',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w500,
                  fontSize: 13,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '当前角色: ${currentRole?.name ?? "unknown"}',
            style: TextStyle(color: colors.textSecondary, fontSize: 11),
          ),
          const SizedBox(height: 12),
          // 角色按钮行
          Row(
            children: [
              _buildRoleButton('owner', '群主', colors, currentRole),
              const SizedBox(width: 8),
              _buildRoleButton('admin', '管理员', colors, currentRole),
              const SizedBox(width: 8),
              _buildRoleButton('member', '成员', colors, currentRole),
            ],
          ),
        ],
      ),
    );
  }

  /// 构建角色切换按钮
  Widget _buildRoleButton(String role, String label, ImColorScheme colors, GroupRole? currentRole) {
    final isSelected = currentRole?.name == role;
    final buttonColor = switch (role) {
      'owner' => colors.warning,
      'admin' => colors.primary,
      _ => colors.textSecondary,
    };

    return Expanded(
      child: OutlinedButton(
        onPressed: () => _setDebugRole(role),
        style: OutlinedButton.styleFrom(
          backgroundColor: isSelected ? buttonColor.withValues(alpha: 0.1) : null,
          side: BorderSide(color: isSelected ? buttonColor : colors.border),
          padding: const EdgeInsets.symmetric(vertical: 8),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? buttonColor : colors.textSecondary,
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }

  /// 设置调试角色（写入数据库）
  Future<void> _setDebugRole(String role) async {
    Navigator.of(context).pop(); // 关闭对话框

    try {
      final groupsDao = ref.read(groupsDaoProvider);
      await groupsDao.updateGroup(
        widget.groupBareJid,
        GroupsCompanion(myRole: Value(role)),
      );

      // 刷新相关 Provider
      ref.invalidate(groupInfoProvider(widget.groupBareJid));
      ref.invalidate(groupMembersProvider(widget.groupBareJid));

      if (mounted) {
        AppToast.success(context, '🎭 已伪装为 $role');
      }
    } catch (e) {
      if (mounted) {
        AppToast.error(context, '设置失败: $e');
      }
    }
  }
}
