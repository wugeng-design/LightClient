/// 群成员列表页 - 显示群成员，支持搜索和管理操作
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/i18n/app_localizations.dart';
import '../../../../../core/utils/error_utils.dart';
import '../../../../../shared/widgets/common/async_value_builder.dart';
import '../../../../../shared/widgets/overlay/app_toast.dart';
import '../../../../../shared/widgets/overlay/overlay.dart';
import '../../../core/logging/im_logger.dart';
import '../../../core/utils/jid_helper.dart';
import '../../../domain/entities/contact_info.dart';
import '../../../domain/entities/group.dart' show GroupRole;
import '../../../domain/entities/group_member.dart';
import '../../../domain/usecases/group/invite_member_usecase.dart';
import '../../providers/infrastructure/api_data_providers.dart' show apiGroupsDaoProvider;
import '../../providers/connection/connection_provider.dart' show connectedImJidProvider, connectionProvider;
import '../../providers/infrastructure/coordinator_providers.dart' show dataSyncOrchestratorProvider;
import '../../providers/group/group_members_provider.dart';
import '../../providers/usecase_providers.dart';
import '../../theme/im_design_tokens.dart';
import '../../widgets/business/group_member_tile.dart';
import '../../widgets/business/group_member_actions_sheet.dart';
import '../contact/contact_detail_page.dart';
import '../contact/contact_picker_page.dart';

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
    this.classId,
    this.initialAction = GroupMembersPageAction.view,
  });

  final String groupBareJid;
  final String groupName;

  /// 关联的班级 ID（可选，用于同步成员信息）
  final int? classId;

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
  bool _hasSyncedMembers = false;

  @override
  void initState() {
    super.initState();
    // v2.7.1: 进入成员列表时检查缓存（1分钟策略 - 用户意图强）
    Future.microtask(() => _checkAndSyncMembersIfNeeded());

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

    // ⭐ 班级群禁用管理操作（通过数据库 classId 判断，不使用正则）
    final isClassGroup = widget.classId != null;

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

  /// 检查并同步群成员（1分钟缓存策略 - 用户意图强）
  Future<void> _checkAndSyncMembersIfNeeded() async {
    // Phase R19: 检查 widget 是否仍然挂载
    if (!mounted) return;
    if (_hasSyncedMembers) return;
    _hasSyncedMembers = true;

    try {
      // v18: 从 ApiGroups 表获取业务字段（classId, syncedAt）
      final apiGroupsDao = ref.read(apiGroupsDaoProvider);
      final apiGroup = await apiGroupsDao?.getGroup(widget.groupBareJid);

      // v2.7.1: 优先使用数据库中的 classId
      final effectiveClassId = apiGroup?.classId ?? widget.classId;
      if (effectiveClassId == null) return; // 非班级群，跳过

      // 检查缓存是否过期（1分钟 = 60秒，用户明确想查看成员）
      // v18: 使用 ApiGroup.syncedAt 替代 memberSyncTime
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final lastSync = apiGroup?.syncedAt.millisecondsSinceEpoch ?? 0;
      final lastSyncSeconds = lastSync ~/ 1000;
      final elapsed = now - lastSyncSeconds;

      if (elapsed >= 60) {
        // 缓存过期，后台同步（不阻塞 UI）
        final orchestrator = ref.read(dataSyncOrchestratorProvider);
        await orchestrator.syncClassGroupMembers(widget.groupBareJid, effectiveClassId);
      }
    } catch (e) {
      // 同步失败，继续显示缓存数据
    }
  }

  void _queryAffiliationsIfNeeded(GroupRole myRole, bool isConnected) {
    if (_hasQueriedAffiliations) return;
    if (!myRole.isAdmin && !myRole.isOwner) return;
    if (!isConnected) return; // ⭐ 等待连接建立

    _hasQueriedAffiliations = true;

    Future.microtask(() {
      // Phase R19: 检查 widget 是否仍然挂载
      if (!mounted) return;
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
    // v18: 班级群判断：使用传入的 widget.classId
    // (ImGroup.classId 已迁移到 ApiGroups，在 build 中使用 widget.classId 作为同步来源)
    final isClassGroup = widget.classId != null;

    // Admin/Owner 时自动查询完整成员列表
    _queryAffiliationsIfNeeded(myRole, connectionState.isConnected);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: _buildAppBar(colors, l10n, myRole, isClassGroup),
      body: Column(
        children: [
          _buildSearchBar(colors, l10n),
          Expanded(
            child: AsyncValueBuilder<List<ImGroupMember>>(
              value: membersAsync,
              onRetry: () => ref.invalidate(groupMembersProvider(widget.groupBareJid)),
              builder: (members) => _buildMemberList(members, myRole, isClassGroup, colors, l10n),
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
    bool isClassGroup,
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
        // ⭐ 班级群禁用邀请成员功能（通过数据库 classId 判断）
        if (myRole.canInviteMember && !isClassGroup)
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
    bool isClassGroup,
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

    // v2.7.1: 添加下拉刷新支持（用户明确想查看成员）
    // v2.8: 刷新失败时显示 Toast 提示
    return RefreshIndicator(
      onRefresh: () async {
        // v18: 从 ApiGroups 表读取 classId（业务字段）
        final apiGroupsDao = ref.read(apiGroupsDaoProvider);
        final apiGroup = await apiGroupsDao?.getGroup(widget.groupBareJid);
        final effectiveClassId = apiGroup?.classId ?? widget.classId;

        imLog('下拉刷新触发 - classId=$effectiveClassId, groupBareJid=${widget.groupBareJid}', tag: 'GroupMembersPage');
        if (effectiveClassId != null) {
          try {
            final orchestrator = ref.read(dataSyncOrchestratorProvider);
            final count = await orchestrator.syncClassGroupMembers(widget.groupBareJid, effectiveClassId);
            imLogSuccess('刷新完成 - 同步了 $count 个成员', tag: 'GroupMembersPage');
          } catch (e, stack) {
            imLogError('刷新失败', tag: 'GroupMembersPage', error: e, stackTrace: stack);
            // 如果有旧数据，显示 toast 提示
            if (filteredMembers.isNotEmpty && mounted) {
              final message = ErrorUtils.extractMessage(e, fallback: l10n.networkError);
              AppToast.error(context, message);
            }
          }
        } else {
          imLogWarn('classId 为 null，跳过刷新', tag: 'GroupMembersPage');
        }
      },
      child: ListView.builder(
        itemCount: filteredMembers.length,
        itemBuilder: (context, index) {
          final member = filteredMembers[index];
          return GroupMemberTile(
            member: member,
            showManageButton: _canManageMember(myRole, member, isClassGroup),
            groupBareJid: widget.groupBareJid,
            onTap: () => _onMemberTap(member),
            onManagePressed: () => _onManagePressed(member, myRole),
          );
        },
      ),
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
      // v13: 不使用 JID localpart，nickname 为空时用空字符串（保持原始顺序）
      final nameA = a.nickname.toLowerCase();
      final nameB = b.nickname.toLowerCase();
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
  bool _canManageMember(GroupRole myRole, ImGroupMember member, bool isClassGroup) {
    // ⭐ 班级群禁用成员管理（通过数据库 classId 判断）
    if (isClassGroup) return false;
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

    // v2.7.1: 直接从 member 构造 ContactInfo（已包含 uid, nickname, avatar）
    final contact = ContactInfo(
      uid: member.uid ?? 0, // 从 GroupMembers 表获取
      userBareJid: bareJid,
      nickname: member.nickname, // 为空时不显示，避免暴露技术 ID
      avatar: member.avatar,
      gender: Gender.unknown,
      email: null,
      role: UserRole.student, // 默认值，详情页会更新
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
}
