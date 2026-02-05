/// 群成员列表页 - 显示群成员，支持搜索和管理操作
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/i18n/app_localizations.dart';
import '../../../../../core/utils/error_utils.dart';
import '../../../../../shared/widgets/common/async_value_builder.dart';
import '../../../../../shared/widgets/overlay/app_toast.dart';
import '../../../../../shared/widgets/overlay/overlay.dart';
import '../../../core/logging/im_logger.dart';
import '../../../core/monitoring/im_metrics.dart' show apiCallMetricsProvider, ApiEndpoint;
import '../../../core/utils/jid_helper.dart';
import '../../../domain/entities/contact_info.dart';
import '../../../domain/entities/group.dart' show GroupRole;
import '../../../domain/entities/group_member.dart';
import '../../../data/features/groups/services/group_operation_service_provider.dart';
import '../../../data/features/conversations/datasources/conversation_list_data_source_provider.dart'
    show conversationListDataSourceModeProvider, conversationApiDatasourceProvider, apiGroupSyncServiceProvider;
import '../../../data/features/conversations/datasources/data_source_mode.dart';
import '../../providers/infrastructure/api_data_providers.dart'
    show apiGroupsDaoProvider;
import '../../providers/connection/connection_provider.dart' show connectedImJidProvider, connectionProvider;
import '../../providers/infrastructure/coordinator_providers.dart' show dataSyncOrchestratorProvider;
import '../../providers/group/group_members_provider.dart';
import '../../providers/group/unified_group_info_provider.dart';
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
///
/// ⭐ 阶段3优化：只需传入 groupBareJid，其他数据通过 Provider 获取
class GroupMembersPage extends ConsumerStatefulWidget {
  const GroupMembersPage({
    super.key,
    required this.groupBareJid,
    this.initialAction = GroupMembersPageAction.view,
  });

  /// 群 JID（必需）
  final String groupBareJid;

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

    // ⭐ 班级群禁用管理操作（通过 Provider 获取 classId）
    final isClassGroup = ref.read(isClassGroupProvider(widget.groupBareJid));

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

    imLog('========== 进入成员页面，检查同步 ==========', tag: 'GroupMembersPage');

    try {
      final mode = ref.read(conversationListDataSourceModeProvider);
      imLog('当前模式: $mode', tag: 'GroupMembersPage');

      // v18: 从 ApiGroups 表获取业务字段（classId, syncedAt）
      final apiGroupsDao = ref.read(apiGroupsDaoProvider);
      final apiGroup = await apiGroupsDao?.getGroup(widget.groupBareJid);

      imLog('ApiGroup 信息: conversationId=${apiGroup?.conversationId}, classId=${apiGroup?.classId}, syncedAt=${apiGroup?.syncedAt}', tag: 'GroupMembersPage');

      // 检查缓存是否过期（1分钟 = 60秒，用户明确想查看成员）
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final lastSync = apiGroup?.syncedAt.millisecondsSinceEpoch ?? 0;
      final lastSyncSeconds = lastSync ~/ 1000;
      final elapsed = now - lastSyncSeconds;

      // 缓存未过期，跳过同步
      if (elapsed < 60) {
        imLog('成员缓存未过期 (${elapsed}s < 60s)，跳过同步', tag: 'GroupMembersPage');
        return;
      }

      imLog('缓存已过期 (${elapsed}s >= 60s)，开始同步...', tag: 'GroupMembersPage');

      // ⭐ 根据模式选择同步方式
      final effectiveClassId = apiGroup?.classId;

      if (mode == DataSourceMode.apiIncremental) {
        // v2 API 模式：使用 ApiGroupSyncService
        final conversationId = apiGroup?.conversationId;
        imLog('v2 API 模式，conversationId=$conversationId', tag: 'GroupMembersPage');
        if (conversationId != null) {
          final apiGroupSyncService = ref.read(apiGroupSyncServiceProvider);
          final result = await apiGroupSyncService.syncGroupMembers(
            conversationId: conversationId,
            roomBareJid: widget.groupBareJid,
          );
          // 刷新 UI
          ref.invalidate(groupMembersProvider(widget.groupBareJid));
          imLogSuccess('v2 API 成员自动同步完成，共 ${result.total} 个成员', tag: 'GroupMembersPage');
        } else {
          imLogWarn('conversationId 为空，无法同步', tag: 'GroupMembersPage');
        }
      } else if (effectiveClassId != null) {
        // hybridClassId 模式 + 班级群：使用班级 API
        imLog('hybridClassId 模式 + 班级群，classId=$effectiveClassId', tag: 'GroupMembersPage');
        final orchestrator = ref.read(dataSyncOrchestratorProvider);
        final count = await orchestrator.syncClassGroupMembers(widget.groupBareJid, effectiveClassId);
        // 刷新 UI
        ref.invalidate(groupMembersProvider(widget.groupBareJid));
        imLogSuccess('班级成员自动同步完成，共 $count 个成员', tag: 'GroupMembersPage');
      } else {
        // hybridClassId 模式 + 非班级群：依赖 XMPP presence，不主动同步
        imLog('hybridClassId 模式 + 非班级群，不主动同步', tag: 'GroupMembersPage');
      }
    } catch (e, stack) {
      // 同步失败，继续显示缓存数据
      imLogError('成员自动同步失败: $e', tag: 'GroupMembersPage', stackTrace: stack);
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
    // ⭐ 使用统一群信息 Provider
    final unifiedGroup = ref.watch(unifiedGroupInfoProvider(widget.groupBareJid)).valueOrNull;
    final connectionState = ref.watch(connectionProvider);

    final myRole = unifiedGroup?.myRole ?? GroupRole.member;
    // ⭐ 阶段3优化：完全通过 Provider 获取 classId
    final isClassGroup = unifiedGroup?.isClassGroup ?? false;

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

    // v2.9: 始终包装 RefreshIndicator，支持空列表刷新
    return RefreshIndicator(
      onRefresh: () => _refreshMembers(l10n),
      child: filteredMembers.isEmpty
          ? _buildEmptyState(colors, l10n)
          : ListView.builder(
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

  /// 空状态视图（支持下拉刷新）
  Widget _buildEmptyState(ImColorScheme colors, AppLocalizations l10n) {
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.people_outline,
                  size: 64,
                  color: colors.textTertiary,
                ),
                const SizedBox(height: 16),
                Text(
                  _searchQuery.isEmpty ? l10n.noMembers : l10n.noMembersFound,
                  style: TextStyle(color: colors.textSecondary),
                ),
                const SizedBox(height: 8),
                Text(
                  '下拉刷新获取成员',
                  style: TextStyle(
                    color: colors.textTertiary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// 刷新成员（分模式处理）
  Future<void> _refreshMembers(AppLocalizations l10n) async {
    final mode = ref.read(conversationListDataSourceModeProvider);

    imLog(
      '下拉刷新触发 - mode=$mode, groupBareJid=${widget.groupBareJid}',
      tag: 'GroupMembersPage',
    );

    try {
      switch (mode) {
        case DataSourceMode.apiIncremental:
          // v2 API 模式：使用 ApiGroupSyncService
          await _refreshMembersFromV2Api();

        case DataSourceMode.hybridClassId:
          // 混合模式：班级群用班级 API，非班级群用 XMPP
          await _refreshMembersHybrid();
      }

      // 刷新 UI
      ref.invalidate(groupMembersProvider(widget.groupBareJid));
      imLogSuccess('成员刷新完成', tag: 'GroupMembersPage');
    } catch (e, stack) {
      imLogError('成员刷新失败', tag: 'GroupMembersPage', error: e, stackTrace: stack);
      if (mounted) {
        final message = ErrorUtils.extractMessage(e, fallback: l10n.networkError);
        AppToast.error(context, message);
      }
    }
  }

  /// v2 API 模式刷新成员
  ///
  /// 优化：
  /// 1. 先从本地读取 conversationId，避免每次都调用 by-jid 接口
  /// 2. 如果本地没有，检查防抖（10秒内不重复调用 by-jid）
  /// 3. 记录 API 调用到监控系统
  Future<void> _refreshMembersFromV2Api() async {
    final apiDatasource = ref.read(conversationApiDatasourceProvider);
    final apiGroupSyncService = ref.read(apiGroupSyncServiceProvider);
    final apiGroupsDao = ref.read(apiGroupsDaoProvider);
    final apiMetrics = ref.read(apiCallMetricsProvider);
    final normalizedJid = JidHelper.normalizeBareJid(widget.groupBareJid);

    // 1. 先从本地缓存读取 conversationId
    int? conversationId;
    final apiGroup = await apiGroupsDao?.getGroup(normalizedJid);
    conversationId = apiGroup?.conversationId;

    // 2. 本地没有，需要调用 by-jid 接口获取
    if (conversationId == null) {
      // ⭐ 防抖检查：10秒内不重复调用 by-jid
      const debounceDuration = Duration(seconds: 10);
      if (apiMetrics.shouldDebounce(ApiEndpoint.conversationByJid, normalizedJid, debounceDuration)) {
        final remainingMs = apiMetrics.getDebounceRemainingMs(
          ApiEndpoint.conversationByJid, normalizedJid, debounceDuration,
        );
        imLog(
          '⏳ by-jid 防抖中，剩余 ${remainingMs}ms，使用缓存数据',
          tag: 'GroupMembersPage',
        );
        if (mounted) {
          AppToast.info(context, '请稍后再刷新');
        }
        return;
      }

      imLog('本地无 conversationId，调用 by-jid 获取', tag: 'GroupMembersPage');

      // 记录 API 调用
      final stopwatch = Stopwatch()..start();
      try {
        final conversation = await apiDatasource.getConversationByJid(normalizedJid);
        stopwatch.stop();
        apiMetrics.recordCall(
          ApiEndpoint.conversationByJid,
          stopwatch,
          param: normalizedJid,
        );

        if (conversation == null) {
          // API 返回失败（可能不是群成员、群不存在等）
          imLogWarn(
            'v2 API 获取会话失败，可能不是群成员或群不存在',
            tag: 'GroupMembersPage',
          );
          if (mounted) {
            AppToast.info(context, '无法获取成员列表，可能您不是该群成员');
          }
          return;
        }
        conversationId = conversation.id;
      } catch (e) {
        stopwatch.stop();
        apiMetrics.recordCall(
          ApiEndpoint.conversationByJid,
          stopwatch,
          param: normalizedJid,
          error: e.toString(),
        );
        rethrow;
      }
    } else {
      imLog('使用本地缓存的 conversationId=$conversationId', tag: 'GroupMembersPage');
    }

    // 3. 调用 ApiGroupSyncService 同步成员（带监控）
    final membersStopwatch = Stopwatch()..start();
    try {
      final result = await apiGroupSyncService.syncGroupMembers(
        conversationId: conversationId,
        roomBareJid: normalizedJid,
      );
      membersStopwatch.stop();
      apiMetrics.recordCall(
        ApiEndpoint.members,
        membersStopwatch,
        param: 'conversationId=$conversationId',
      );

      imLog(
        'v2 API 成员同步完成 - ${result.total} 个成员，version=${result.version}',
        tag: 'GroupMembersPage',
      );
    } catch (e) {
      membersStopwatch.stop();
      apiMetrics.recordCall(
        ApiEndpoint.members,
        membersStopwatch,
        param: 'conversationId=$conversationId',
        error: e.toString(),
      );
      rethrow;
    }
  }

  /// 混合模式刷新成员
  ///
  /// - 班级群（有 classId）：使用班级成员 API
  /// - 非班级群：使用 XMPP 获取成员
  Future<void> _refreshMembersHybrid() async {
    // 从 ApiGroups 表读取 classId
    final apiGroupsDao = ref.read(apiGroupsDaoProvider);
    final apiGroup = await apiGroupsDao?.getGroup(widget.groupBareJid);
    final effectiveClassId = apiGroup?.classId;

    if (effectiveClassId != null) {
      // 班级群：使用班级成员 API
      final orchestrator = ref.read(dataSyncOrchestratorProvider);
      final count = await orchestrator.syncClassGroupMembers(
        widget.groupBareJid,
        effectiveClassId,
      );
      imLog('班级成员同步完成 - $count 个成员', tag: 'GroupMembersPage');
    } else {
      // 非班级群：fallback 到 XMPP
      imLog('非班级群，使用 XMPP 获取成员', tag: 'GroupMembersPage');
      await _refreshMembersFromXmpp();
    }
  }

  /// XMPP 模式刷新成员
  ///
  /// 通过 XMPP MUC 协议获取群成员：
  /// 1. 查询所有 affiliations (owner/admin/member)
  /// 2. 成员信息会通过 XMPP 事件更新到本地数据库
  ///
  /// 注意：XEP-0045 协议限制
  /// - 只有 admin/owner 能查询完整 affiliations 列表
  /// - 普通成员只能看到当前在线的 occupants（通过 presence）
  Future<void> _refreshMembersFromXmpp() async {
    imLog('通过 XMPP 获取群成员: ${widget.groupBareJid}', tag: 'GroupMembersPage');

    // 检查当前用户角色（使用统一 Provider）
    final myRole = ref.read(myGroupRoleProvider(widget.groupBareJid));

    if (myRole.isAdmin || myRole.isOwner) {
      // Admin/Owner: 可以查询完整 affiliations 列表
      try {
        await ref.read(queryGroupAffiliationsProvider(widget.groupBareJid).future);
        imLog('XMPP affiliations 查询完成', tag: 'GroupMembersPage');
      } catch (e) {
        imLogWarn('XMPP affiliations 查询失败: $e', tag: 'GroupMembersPage');
        // 查询失败时显示提示
        if (mounted) {
          AppToast.info(context, '成员列表查询失败，显示缓存数据');
        }
      }
    } else {
      // 普通成员: 只能看到通过 presence 同步的在线成员
      imLog('普通成员角色，无权限查询完整成员列表', tag: 'GroupMembersPage');

      // 显示友好提示
      if (mounted) {
        AppToast.info(context, '仅显示在线成员，完整列表需管理员权限');
      }
    }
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
    // ⭐ hybridClassId 模式下服务器不支持群成员管理
    final mode = ref.read(conversationListDataSourceModeProvider);
    if (mode == DataSourceMode.hybridClassId) return false;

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
  ///
  /// v2.10: 使用 GroupOperationService，根据 DataSourceMode 自动选择实现：
  /// - apiIncremental: API (POST /api/v2/im/conversations/:id/members)
  /// - xmpp: XMPP (MUC invite)
  Future<void> _onInviteMembers(AppLocalizations l10n) async {
    // 获取现有成员 JID 列表，用于排除
    final membersAsync = ref.read(groupMembersProvider(widget.groupBareJid));
    final existingJids = membersAsync.whenOrNull(
      data: (members) => members
          .map((m) => JidHelper.normalizeBareJid(m.memberXmppJid))
          .toList(),
    ) ?? [];

    imLog(
      '邀请成员 - 排除已有成员: ${existingJids.length} 人',
      tag: 'GroupMembersPage',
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
          imLogSuccess('邀请后成员同步完成', tag: 'GroupMembersPage');
        } else {
          imLogWarn('无 conversationId，跳过成员同步', tag: 'GroupMembersPage');
        }
      } catch (e) {
        imLogError('邀请后成员同步失败: $e', tag: 'GroupMembersPage');
      }
    }

    // 刷新 UI
    if (mounted) {
      ref.invalidate(groupMembersProvider(normalizedJid));
    }
  }
}
