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
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../../core/config/dist_config.dart';
import '../../../../../../shared/utils/role_utils.dart' show isStudentProvider;
import '../../../../../../core/i18n/app_localizations.dart';
import '../../../../../../core/utils/error_utils.dart';
import '../../../../../../shared/widgets/common/async_value_builder.dart';
import '../../../../../../shared/widgets/overlay/app_toast.dart';
import '../../../../../../shared/widgets/overlay/overlay.dart';
import '../../../../core/logging/im_logger.dart';
import '../../../../core/utils/jid_helper.dart';
import '../../../../data/infrastructure/database/app_database.dart' show GroupsCompanion;
import '../../../../domain/entities/contact_info.dart';
import '../../../../domain/entities/group_member.dart';
import '../../../../domain/entities/group.dart' show GroupRole;
import '../../../../data/features/groups/services/group_operation_service_provider.dart';
import '../../../providers/infrastructure/api_data_providers.dart' show apiGroupsDaoProvider;
import '../../../../data/features/conversations/datasources/data_source_mode.dart';
import '../../../../data/features/conversations/datasources/conversation_list_data_source_provider.dart'
    show conversationListDataSourceModeProvider, conversationApiDatasourceProvider, apiGroupSyncServiceProvider;
import '../../../providers/group/unified_group_info_provider.dart';
import '../../../../core/monitoring/im_metrics.dart' show apiCallMetricsProvider, ApiEndpoint;
import '../../../providers/group/bookmark_provider.dart';
import '../../../providers/connection/connection_provider.dart' show connectedImJidProvider, connectionProvider;
import '../../../providers/conversation/conversation_provider.dart' show conversationByIdProvider, conversationOperationsProvider, conversationRepositoryProvider, groupsDaoProvider;
import '../../../providers/infrastructure/coordinator_providers.dart' show dataSyncOrchestratorProvider, mucManagerProvider;
import '../../../../core/async/cancellation_token.dart';
import '../../../providers/group/group_members_provider.dart';
import '../../../theme/im_design_tokens.dart';
import '../../../widgets/business/group_detail/group_detail_widgets.dart';
import '../announcement_edit_page.dart';
import '../send_announcement_page.dart';
import '../../contact/class_contacts_page.dart';
import '../../contact/contact_detail_page.dart';
import '../../contact/contact_picker_page.dart';
import '../group_members_page.dart';
import '../member_remove_page.dart';
import '../../../providers/group/group_detail_permission_provider.dart';
import '../../chat/message_search_page.dart';
import 'group_detail_actions.dart';
import 'group_detail_dialogs.dart';

/// 群详情页
///
/// ⭐ 阶段3优化：只需传入 groupBareJid，其他数据通过 Provider 获取
class GroupDetailPage extends ConsumerStatefulWidget {
  const GroupDetailPage({
    super.key,
    required this.groupBareJid,
  });

  /// 群 JID（必需）
  final String groupBareJid;

  @override
  ConsumerState<GroupDetailPage> createState() => _GroupDetailPageState();
}

class _GroupDetailPageState extends ConsumerState<GroupDetailPage>
    with GroupDetailDialogs, GroupDetailActions {
  bool? _localMuted;
  bool? _localPinned;
  bool _isBookmarkLoading = false;
  bool _hasQueriedAffiliations = false;
  bool _hasSyncedMembers = false;

  @override
  void initState() {
    super.initState();
    // v2.7.1: 进入群详情时检查成员缓存（5分钟策略）
    Future.microtask(() => _checkAndSyncMembersIfNeeded());
    // 🔧 修复：从数据库加载真实的置顶状态
    Future.microtask(() => _loadInitialPinState());
  }

  /// 🔧 修复：从数据库加载初始置顶状态
  ///
  /// 原因：conversationByIdProvider 可能返回 null（会话不在列表中）
  ///       导致 isPinned 显示为 false，即使数据库中是 true
  Future<void> _loadInitialPinState() async {
    if (!mounted) return;
    try {
      final repository = ref.read(conversationRepositoryProvider);
      final conversation = await repository.getConversationByJid(widget.groupBareJid);
      if (mounted && conversation != null && _localPinned == null) {
        setState(() {
          _localPinned = conversation.isPinned;
        });
      }
    } catch (e) {
      // 加载失败，使用默认值
    }
  }

  /// 检查并同步群成员（5分钟缓存策略）
  ///
  /// 进入群详情页时检查成员缓存是否过期：
  /// - 缓存有效（< 5分钟）: 不同步，直接使用缓存
  /// - 缓存过期（≥ 5分钟）: 后台同步，不阻塞 UI
  /// - 同步失败: 继续显示缓存数据
  Future<void> _checkAndSyncMembersIfNeeded() async {
    // Phase R19: 检查 widget 是否仍然挂载
    if (!mounted) return;
    if (_hasSyncedMembers) return;
    _hasSyncedMembers = true;

    try {
      // v18: 从 ApiGroups 表获取业务字段（classId, syncedAt）
      final apiGroupsDao = ref.read(apiGroupsDaoProvider);
      final apiGroup = await apiGroupsDao?.getGroup(widget.groupBareJid);

      // v2.7.1: 使用数据库中的 classId
      final effectiveClassId = apiGroup?.classId;
      if (effectiveClassId == null) return; // 非班级群，跳过

      // 检查缓存是否过期（5分钟 = 300秒）
      // v18: 使用 ApiGroup.syncedAt 替代 memberSyncTime
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final lastSync = apiGroup?.syncedAt.millisecondsSinceEpoch ?? 0;
      final lastSyncSeconds = lastSync ~/ 1000;
      final elapsed = now - lastSyncSeconds;

      if (elapsed >= 300) {
        // 缓存过期，后台同步（不阻塞 UI）
        final orchestrator = ref.read(dataSyncOrchestratorProvider);
        await orchestrator.syncClassGroupMembers(widget.groupBareJid, effectiveClassId);
      }
    } catch (e) {
      // 同步失败，继续显示缓存数据
    }
  }

  /// ⭐ Phase 27: Admin/Owner 进入群详情时自动查询完整成员列表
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
    // ⭐ 使用统一群信息 Provider（聚合 XMPP + API 数据）
    final unifiedGroupAsync = ref.watch(unifiedGroupInfoProvider(widget.groupBareJid));
    final conversation = ref.watch(conversationByIdProvider(widget.groupBareJid));
    final isBookmarked = ref.watch(isGroupBookmarkedProvider(widget.groupBareJid));
    final connectionState = ref.watch(connectionProvider);
    // 获取当前用户是否是学员（用于隐藏成员数和群成员部分）
    final isStudent = ref.watch(isStudentProvider);

    // ⭐ 从统一 Provider 获取数据（自动合并 XMPP + API）
    final unifiedGroup = unifiedGroupAsync.valueOrNull;
    // ⭐ 阶段3优化：群名从 unifiedGroupInfoProvider 获取
    final displayGroupName = unifiedGroup?.name ?? '';

    final isMuted = _localMuted ?? conversation?.isMuted ?? false;
    final isPinned = _localPinned ?? conversation?.isPinned ?? false;

    final myRole = unifiedGroup?.myRole ?? GroupRole.member;

    // ⭐ 班级群判断：从统一 Provider 中获取 classId
    final effectiveClassId = unifiedGroup?.classId;

    // v2.11: 使用 GroupDetailPermissionService 统一权限判断
    final permissionParams = GroupDetailPermissionParams(
      groupBareJid: widget.groupBareJid,
      classId: effectiveClassId,
    );
    final permission = ref.watch(groupDetailPermissionProvider(permissionParams));

    // 🔧 DEBUG: 检查群公告权限
    final permissionContext = ref.watch(groupDetailPermissionContextProvider(permissionParams));
    imLog(
      '🔧 群公告权限检查: isBusinessAdmin=${permissionContext?.isBusinessAdmin}, '
      'canSendAnnouncement=${permission?.canSendAnnouncement}',
      tag: 'GroupDetailPage',
    );

    // ⭐ Phase 27: Admin/Owner 自动查询 Affiliations，获取完整成员列表
    _queryAffiliationsIfNeeded(myRole, connectionState.isConnected);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: _buildAppBar(colors, l10n),
      body: AsyncValueBuilder<List<ImGroupMember>>(
        value: membersAsync,
        onRetry: () => ref.invalidate(groupMembersProvider(widget.groupBareJid)),
        builder: (members) => _buildContent(
          members,
          unifiedGroup?.subject,
          colors,
          l10n,
          displayGroupName: displayGroupName,
          isMuted: isMuted,
          isPinned: isPinned,
          isBookmarked: isBookmarked,
          myRole: myRole,
          effectiveClassId: effectiveClassId,
          permission: permission,
          isStudent: isStudent,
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
        if (DistConfig.shouldShowDebugFeatures)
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
    required String displayGroupName,
    required bool isMuted,
    required bool isPinned,
    required bool isBookmarked,
    required GroupRole myRole,
    required int? effectiveClassId,
    required GroupDetailPermission? permission,
    required bool isStudent,
  }) {
    // v2.11: 使用 GroupDetailPermissionService 统一权限判断
    final Widget listView = ListView(
      children: [
        GroupInfoCard(
          groupBareJid: widget.groupBareJid,
          groupName: displayGroupName,
          colors: colors,
          // 学员不显示成员数
          memberCountText: isStudent ? null : l10n.groupMembersCount(members.length),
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
          // TODO: 班级成员入口暂时隐藏，后续恢复
          // onClassContactsTap: effectiveClassId != null ? () => _navigateToClassContacts(effectiveClassId) : null,
          // classContactsText: effectiveClassId != null ? l10n.viewClassMembers : null,
          // 群公告（仅业务管理员可见）
          onAnnouncementTap: permission?.canSendAnnouncement == true
              ? () => _navigateToSendAnnouncement(l10n)
              : null,
          announcementText: permission?.canSendAnnouncement == true
              ? l10n.groupAnnouncement
              : null,
        ),
        // 学员不显示群成员部分
        if (!isStudent) ...[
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
            onViewAllTap: () => _navigateToMemberList(),
            // v2.12: 仅群主/管理员可点击成员头像进入详情页
            onMemberTap: permission?.canViewMemberDetails == true
                ? _onMemberTap
                : null,
            // v2.11: 仅群主/管理员可管理成员（添加/删除）
            onAddMemberTap: permission?.canManageMembers == true
                ? () => _onInviteMembers(l10n)
                : null,
            onRemoveMemberTap: permission?.canManageMembers == true
                ? () => _onRemoveMembers(l10n)
                : null,
          ),
        ],
        // v2.11: 使用 GroupDetailPermissionService 统一权限判断
        if (permission?.canShowGroupActions == true) ...[
          const SizedBox(height: 12),
          GroupActionSection(
            colors: colors,
            leaveGroupText: l10n.leaveGroup,
            onLeaveGroup: () => _handleLeaveGroup(l10n),
            isOwner: permission?.canDisbandGroup ?? false,
            disbandGroupText: l10n.disbandGroup,
            onDisbandGroup: () => _handleDisbandGroup(l10n),
          ),
        ],
      ],
    );

    // v2.11: 使用 GroupDetailPermissionService 统一权限判断
    if (permission?.canRefresh == true) {
      return RefreshIndicator(
        onRefresh: () => _onRefresh(effectiveClassId, l10n),
        child: listView,
      );
    }

    return listView;
  }

  // ===========================================================================
  // v2.9.1: 下拉刷新
  // ===========================================================================

  /// 下拉刷新处理
  ///
  /// 根据数据源模式执行不同的刷新逻辑：
  /// - apiIncremental: 调用 v2 API 刷新群信息和成员
  /// - hybridClassId (班级群): 同步班级群成员
  Future<void> _onRefresh(int? effectiveClassId, AppLocalizations l10n) async {
    final mode = ref.read(conversationListDataSourceModeProvider);
    final normalizedJid = JidHelper.normalizeBareJid(widget.groupBareJid);

    imLog('下拉刷新触发 - mode=$mode, groupBareJid=$normalizedJid', tag: 'GroupDetailPage');

    if (mode == DataSourceMode.apiIncremental) {
      // apiIncremental 模式：调用 v2 API 刷新
      await _refreshFromApiIncremental(normalizedJid, l10n);
    } else if (effectiveClassId != null) {
      // hybridClassId 模式且是班级群：同步班级群成员
      await _refreshClassGroupMembers(effectiveClassId, l10n);
    } else {
      // 其他情况：仅提示暂无刷新支持
      imLog('当前模式不支持刷新: mode=$mode', tag: 'GroupDetailPage');
    }
  }

  /// apiIncremental 模式下的刷新逻辑
  ///
  /// 1. 调用 by-jid API 获取最新群信息
  /// 2. 同步到 ApiGroups 表
  /// 3. 同步群成员到 ApiGroupMembers 表
  Future<void> _refreshFromApiIncremental(String normalizedJid, AppLocalizations l10n) async {
    final apiDatasource = ref.read(conversationApiDatasourceProvider);
    final apiGroupSyncService = ref.read(apiGroupSyncServiceProvider);
    final apiMetrics = ref.read(apiCallMetricsProvider);

    try {
      // 1. 调用 by-jid API 获取群信息
      imLog('📡 调用 by-jid API 刷新群信息', tag: 'GroupDetailPage');
      final stopwatch = Stopwatch()..start();

      final conversation = await apiDatasource.getConversationByJid(normalizedJid);
      stopwatch.stop();

      // 记录 API 调用
      apiMetrics.recordCall(
        ApiEndpoint.conversationByJid,
        stopwatch,
        param: normalizedJid,
        error: conversation == null ? 'not_found' : null,
      );

      if (conversation == null) {
        imLogWarn('by-jid API 未找到会话: $normalizedJid', tag: 'GroupDetailPage');
        if (mounted) {
          AppToast.info(context, '群信息暂无更新');
        }
        return;
      }

      // 2. 同步群信息到数据库
      await apiGroupSyncService.syncConversationsToLocal([conversation]);
      imLogSuccess('群信息已同步: name=${conversation.name}', tag: 'GroupDetailPage');

      // 3. 同步群成员
      final result = await apiGroupSyncService.syncGroupMembers(
        conversationId: conversation.id,
        roomBareJid: normalizedJid,
      );

      // 记录成员 API 调用
      apiMetrics.recordCall(ApiEndpoint.members, stopwatch, param: normalizedJid);

      imLogSuccess('群成员已同步: ${result.total} 个成员', tag: 'GroupDetailPage');

      if (mounted) {
        // 通知 groupMembersProvider 刷新
        ref.invalidate(groupMembersProvider(normalizedJid));
        AppToast.success(context, '刷新成功');
      }
    } catch (e, stack) {
      imLogError('apiIncremental 刷新失败', tag: 'GroupDetailPage', error: e, stackTrace: stack);
      if (mounted) {
        final message = ErrorUtils.extractMessage(e, fallback: l10n.networkError);
        AppToast.error(context, message);
      }
    }
  }

  /// 班级群成员刷新逻辑
  Future<void> _refreshClassGroupMembers(int classId, AppLocalizations l10n) async {
    try {
      final orchestrator = ref.read(dataSyncOrchestratorProvider);
      final count = await orchestrator.syncClassGroupMembers(widget.groupBareJid, classId);
      imLogSuccess('刷新完成 - 同步了 $count 个成员', tag: 'GroupDetailPage');
    } catch (e, stack) {
      imLogError('刷新失败', tag: 'GroupDetailPage', error: e, stackTrace: stack);
      if (mounted) {
        final message = ErrorUtils.extractMessage(e, fallback: l10n.networkError);
        AppToast.error(context, message);
      }
    }
  }

  // ===========================================================================
  // 设置操作
  // ===========================================================================

  /// Phase 8: 使用 conversationOperationsProvider 替代直接 Repository 调用
  Future<void> _onMutedChanged(bool value) async {
    setState(() => _localMuted = value);
    try {
      final ops = ref.read(conversationOperationsProvider);
      await ops.setMuted(widget.groupBareJid, value);
      if (mounted) setState(() => _localMuted = null);
    } catch (e) {
      if (mounted) {
        setState(() => _localMuted = !value);
        showErrorSnackBar(context, AppLocalizations.of(context));
      }
    }
  }

  /// Phase 8: 使用 conversationOperationsProvider 替代直接 Repository 调用
  ///
  /// 🔧 修复：使用 togglePin 的返回值来设置 _localPinned
  /// 原因：UI 的初始状态可能与数据库不一致（conversationByIdProvider 返回 null 时）
  ///       直接使用返回值确保 UI 显示与数据库状态一致
  Future<void> _onPinnedChanged(bool value) async {
    setState(() => _localPinned = value); // 乐观更新
    try {
      final ops = ref.read(conversationOperationsProvider);
      // 🔧 修复：使用返回值（实际的新置顶状态）
      final newPinnedState = await ops.togglePin(widget.groupBareJid);
      if (mounted) {
        setState(() {
          _localPinned = newPinnedState; // 使用实际结果，而不是假设值
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _localPinned = !value);
        showErrorSnackBar(context, AppLocalizations.of(context));
      }
    }
  }

  Future<void> _onBookmarkChanged(bool value) async {
    setState(() => _isBookmarkLoading = true);
    // ⭐ 阶段3优化：从 Provider 获取群名
    final groupName = ref.read(groupNameProvider(widget.groupBareJid));
    final result = await ref.read(bookmarkActionsProvider).toggle(
          rawGroupBareJid: widget.groupBareJid,
          groupName: groupName,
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
        builder: (_) => GroupMembersPage(
          groupBareJid: widget.groupBareJid,
        ),
      ),
    );
  }

  void _navigateToClassContacts(int effectiveClassId) {
    // ⭐ 阶段3优化：从 Provider 获取群名/社区名
    final unifiedGroup = ref.read(unifiedGroupInfoProvider(widget.groupBareJid)).valueOrNull;
    final className = unifiedGroup?.communityName ?? unifiedGroup?.name ?? '';
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ClassContactsPage(
          classId: effectiveClassId,
          className: className,
        ),
      ),
    );
  }

  void _navigateToSendAnnouncement(AppLocalizations l10n) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SendAnnouncementPage(
          groupBareJid: widget.groupBareJid,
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

    // v2.7.1: 直接从 member 和 userCache 构造 ContactInfo
    final contact = ContactInfo(
      uid: member.uid ?? 0, // 从 GroupMembers 表获取
      userBareJid: bareJid,
      nickname: member.nickname, // v13: 直接使用，已从 ImUserCache 获取（无 fallback）
      avatar: userCache?.avatar ?? member.avatar,
      gender: Gender.unknown,
      email: null,
      role: UserRole.student, // 默认值，详情页会更新
    );
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ContactDetailPage(contact: contact)),
    );
  }

  // ===========================================================================
  // 群操作
  // ===========================================================================

  /// 邀请成员（直接跳转到联系人选择页）
  ///
  /// v2.10: 使用 GroupOperationService，根据 DataSourceMode 自动选择实现：
  /// - apiIncremental: API (POST /api/v2/im/conversations/:id/members)
  /// - xmpp: XMPP (MUC invite)
  Future<void> _onInviteMembers(AppLocalizations l10n) async {
    // 获取现有成员 JID 列表，用于排除
    // 使用 watch 确保获取最新数据，然后提取 JID 列表
    final membersAsync = ref.read(groupMembersProvider(widget.groupBareJid));
    final existingJids = membersAsync.whenOrNull(
      data: (members) => members
          .map((m) => JidHelper.normalizeBareJid(m.memberXmppJid))
          .toList(),
    ) ?? [];

    imLog(
      '邀请成员 - 排除已有成员: ${existingJids.length} 人',
      tag: 'GroupDetailPage',
    );

    // 跳转到联系人选择页，返回 List<ContactInfo>
    final selectedContacts = await Navigator.of(context).push<List<ContactInfo>>(
      MaterialPageRoute(
        builder: (_) => ContactPickerPage(excludeJids: existingJids),
      ),
    );

    if (selectedContacts == null || selectedContacts.isEmpty || !mounted) return;

    // 从选中的联系人提取 JID 和 UID
    final memberJids = selectedContacts.map((c) => c.userBareJid).toList();
    final memberUserIds = selectedContacts.map((c) => c.uid).toList();

    // 执行邀请操作
    final service = ref.read(groupOperationServiceProvider);
    final result = await service.inviteMembers(
      roomBareJid: widget.groupBareJid,
      memberJids: memberJids,
      memberUserIds: memberUserIds,
    );

    if (!mounted) return;

    if (result.success) {
      AppToast.success(context, '${l10n.inviteSuccess} (${result.invitedCount})');
      // 延时 500ms 后同步成员列表，等待后端处理完成
      Future.delayed(const Duration(milliseconds: 500), () async {
        if (!mounted) return;
        await _syncMembersAfterInvite();
      });
    } else {
      AppToast.error(context, result.errorMessage ?? l10n.operationFailed);
    }
  }

  /// 邀请成员后同步成员列表
  ///
  /// 根据数据源模式执行不同的同步逻辑：
  /// - apiIncremental: 调用 v2 API 同步成员到本地数据库
  /// - 其他模式: 直接 invalidate provider
  Future<void> _syncMembersAfterInvite() async {
    final mode = ref.read(conversationListDataSourceModeProvider);
    final normalizedJid = JidHelper.normalizeBareJid(widget.groupBareJid);

    if (mode == DataSourceMode.apiIncremental) {
      try {
        // 获取 conversationId
        final apiGroupsDao = ref.read(apiGroupsDaoProvider);
        final apiGroup = await apiGroupsDao?.getGroup(normalizedJid);
        final conversationId = apiGroup?.conversationId;

        if (conversationId != null) {
          // 调用 API 同步成员
          final apiGroupSyncService = ref.read(apiGroupSyncServiceProvider);
          await apiGroupSyncService.syncGroupMembers(
            conversationId: conversationId,
            roomBareJid: normalizedJid,
          );
          imLogSuccess('邀请后成员同步完成', tag: 'GroupDetailPage');
        } else {
          imLogWarn('无 conversationId，跳过成员同步', tag: 'GroupDetailPage');
        }
      } catch (e) {
        imLogError('邀请后成员同步失败: $e', tag: 'GroupDetailPage');
      }
    }

    // 刷新 UI
    if (mounted) {
      ref.invalidate(groupMembersProvider(normalizedJid));
    }
  }

  /// 移除群成员
  ///
  /// 跳转到批量移除成员页面
  Future<void> _onRemoveMembers(AppLocalizations l10n) async {
    final removedCount = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => MemberRemovePage(
          groupBareJid: widget.groupBareJid,
        ),
      ),
    );

    // 如果有成员被移除，刷新成员列表
    if (removedCount != null && removedCount > 0 && mounted) {
      ref.invalidate(groupMembersProvider(widget.groupBareJid));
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

  /// 点击群标题时打印群信息到控制台（仅非审核非 Release 模式）
  void _printGroupDebugInfo(List<ImGroupMember> members, GroupRole displayedMyRole) {
    if (DistConfig.shouldHideDebugFeatures) return;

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

  void _showDebugInfo(ImColorScheme colors) async {
    final groupAsync = ref.read(groupInfoProvider(widget.groupBareJid));
    final membersAsync = ref.read(groupMembersProvider(widget.groupBareJid));
    final conversation = ref.read(conversationByIdProvider(widget.groupBareJid));
    final isBookmarked = ref.read(isGroupBookmarkedProvider(widget.groupBareJid));

    final group = groupAsync.valueOrNull;
    final members = membersAsync.valueOrNull ?? [];

    // ⭐ 获取原始数据库记录（用于调试）
    final groupsDao = ref.read(groupsDaoProvider);
    final rawDbGroup = await groupsDao.getGroup(widget.groupBareJid);

    // v18: 获取 ApiGroups 表中的业务数据
    final apiGroupsDao = ref.read(apiGroupsDaoProvider);
    final apiGroup = await apiGroupsDao?.getGroup(widget.groupBareJid);

    // 找到自己在群成员列表中的记录
    // 使用 connectedImJidProvider（真实 XMPP JID）
    final currentUserBareJid = ref.read(connectedImJidProvider) ?? '';
    final selfMember = members.where((m) {
      return JidHelper.equalsBareJid(m.memberXmppJid, currentUserBareJid);
    }).firstOrNull;

    // 保存页面 context，用于对话框关闭后显示 Toast
    final pageContext = context;
    if (!mounted) return;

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
              // 🔍 Occupant JID 分析（用于调试 user_73 问题）
              Builder(builder: (context) {
                final expectedNickname = JidHelper.getJidLocalpart(currentUserBareJid) ?? 'user';
                final actualNickname = rawDbGroup?.myNickname ?? group?.myNickname;
                final occupantJid = actualNickname != null
                    ? '${widget.groupBareJid}/$actualNickname'
                    : 'N/A (无 nickname)';
                final isMatch = actualNickname == expectedNickname;
                return _debugSection('🔍 Occupant JID Analysis', [
                  '📍 My Occupant JID:',
                  '   $occupantJid',
                  '',
                  '📊 Nickname 对比:',
                  '   Expected (from bareJid): $expectedNickname',
                  '   Actual (in DB): ${actualNickname ?? "null"}',
                  '   Match: ${isMatch ? "✅ YES" : "❌ NO"}',
                  '',
                  if (!isMatch && actualNickname != null)
                    '⚠️ Nickname 不匹配！可能是服务器创建群时使用了不同格式',
                  if (actualNickname == null)
                    '⚠️ 尚未加入群组，无 nickname 记录',
                ], colors);
              }),
              const SizedBox(height: 16),
              _debugSection('班级群识别', [
                // ⭐ 阶段3优化：classId 从 ApiGroups 表获取，不再通过 widget 传递
                'apiGroup.classId (DB): ${apiGroup?.classId ?? "null"}',
                '→ 是否班级群: ${apiGroup?.classId != null ? "✅ 是" : "❌ 否"}',
                '→ 下拉刷新可用: ${apiGroup?.classId != null ? "✅ 是" : "❌ 否"}',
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
              // ⭐ 原始数据库记录（XMPP Groups 表）
              _debugSection('📦 Raw DB Record (Groups表 - XMPP)', [
                if (rawDbGroup == null)
                  '❌ 数据库中不存在此群记录!'
                else ...[
                  'roomBareJid: ${rawDbGroup.roomBareJid}',
                  'name: ${rawDbGroup.name}',
                  'myRole: ${rawDbGroup.myRole ?? "null"}',
                  'myNickname: ${rawDbGroup.myNickname ?? "null"}',
                  'isJoined: ${rawDbGroup.isJoined}',
                  'subject: ${rawDbGroup.subject ?? "null"}',
                  'description: ${rawDbGroup.description ?? "null"}',
                  'createdAt: ${rawDbGroup.createdAt?.toIso8601String() ?? "null"}',
                  'lastActiveAt: ${rawDbGroup.lastActiveAt?.toIso8601String() ?? "null"}',
                  'syncedAt: ${rawDbGroup.syncedAt.toIso8601String()}',
                ],
              ], colors),
              const SizedBox(height: 16),
              // v18: ApiGroups 表中的业务数据
              _debugSection('📦 Raw DB Record (ApiGroups表 - 业务)', [
                if (apiGroup == null)
                  '❌ ApiGroups 表中不存在此群记录!'
                else ...[
                  'roomBareJid: ${apiGroup.roomBareJid}',
                  'title: ${apiGroup.title}',
                  '⭐ classId: ${apiGroup.classId ?? "null"}',
                  'communityId: ${apiGroup.communityId ?? "null"}',
                  'memberVersion: ${apiGroup.memberVersion}',
                  'myBusinessRole: ${apiGroup.myBusinessRole}',
                  'status: ${apiGroup.status}',
                  'syncedAt: ${apiGroup.syncedAt.toIso8601String()}',
                ],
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
          // 🔧 DEBUG: 重新加入群聊（用于测试 MUC nickname）
          TextButton(
            onPressed: () async {
              Navigator.of(dialogContext).pop();
              await _handleRejoinRoom(pageContext);
            },
            child: Text('Rejoin', style: TextStyle(color: colors.error)),
          ),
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
              // ⭐ 阶段3优化：从 Provider 获取群名
              final groupName = ref.read(groupNameProvider(widget.groupBareJid));
              final result = await ref.read(bookmarkActionsProvider).toggle(
                    rawGroupBareJid: widget.groupBareJid,
                    groupName: groupName,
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

  /// 🔧 DEBUG: 重新加入群聊
  ///
  /// 用于测试 MUC nickname 更新：
  /// 1. 离开群聊（发送 unavailable presence）
  /// 2. 等待服务器处理
  /// 3. 使用当前 bareJid 的 localpart 作为新 nickname 重新加入
  Future<void> _handleRejoinRoom(BuildContext pageContext) async {
    final normalizedJid = JidHelper.normalizeBareJid(widget.groupBareJid);
    final mucManager = ref.read(mucManagerProvider);
    final currentUserBareJid = ref.read(connectedImJidProvider);

    if (currentUserBareJid == null) {
      if (mounted) {
        AppToast.error(pageContext, '未连接，无法重新加入');
      }
      return;
    }

    // 从当前用户 JID 提取 localpart 作为 nickname
    final nickname = JidHelper.getJidLocalpart(currentUserBareJid) ?? 'user';

    AppToast.info(pageContext, '🔄 正在重新加入群聊...\nnickname: $nickname');
    imLog('🔧 DEBUG: 开始重新加入群聊', tag: 'GroupDetailPage');
    imLog('   roomBareJid: $normalizedJid', tag: 'GroupDetailPage');
    imLog('   currentUserBareJid: $currentUserBareJid', tag: 'GroupDetailPage');
    imLog('   new nickname: $nickname', tag: 'GroupDetailPage');

    try {
      // Step 1: 离开群聊
      imLog('🔧 Step 1: 离开群聊...', tag: 'GroupDetailPage');
      await mucManager.leaveRoom(normalizedJid);

      // Step 2: 等待服务器处理
      imLog('🔧 Step 2: 等待服务器处理 (1秒)...', tag: 'GroupDetailPage');
      await Future.delayed(const Duration(seconds: 1));

      // Step 3: 重新加入
      imLog('🔧 Step 3: 重新加入群聊，nickname=$nickname', tag: 'GroupDetailPage');
      final token = CancellationToken();
      // ⭐ 阶段3优化：从 Provider 获取群名
      final groupName = ref.read(groupNameProvider(widget.groupBareJid)) ?? '';
      final success = await mucManager.joinSingleRoom(
        normalizedJid,
        groupName,
        nickname,
        token,
      );

      if (mounted) {
        if (success) {
          AppToast.success(pageContext, '✅ 已重新加入\nnickname: $nickname');
          imLogSuccess('🔧 DEBUG: 重新加入成功', tag: 'GroupDetailPage');
        } else {
          AppToast.warning(pageContext, '⚠️ 加入超时，但可能已成功\nnickname: $nickname');
          imLogWarn('🔧 DEBUG: 重新加入超时', tag: 'GroupDetailPage');
        }
        // 刷新群信息
        ref.invalidate(groupInfoProvider(normalizedJid));
      }
    } catch (e, stack) {
      imLogError('🔧 DEBUG: 重新加入失败', tag: 'GroupDetailPage', error: e, stackTrace: stack);
      if (mounted) {
        AppToast.error(pageContext, '❌ 重新加入失败: $e');
      }
    }
  }
}
