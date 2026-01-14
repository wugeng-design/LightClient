/// 群邀请 Provider - Phase 21
///
/// 提供群邀请列表和操作功能
/// 通过 EventBus 监听 GroupInvitationReceived 事件
///
/// 支持自动接受群邀请（当 discoverAffiliatedGroups 配置启用时）
/// - 被动监听 MUC 邀请消息 (XEP-0249)
/// - 自动加入群组，无需用户手动确认
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:whixp/whixp.dart' show ConferenceBookmark;

import '../../../core/events/event_bus.dart';
import '../../../core/config/im_config.dart';
import '../../../core/logging/im_logger.dart';
import '../../../core/utils/jid_helper.dart';
import '../../../domain/entities/group_invitation.dart';
import '../../../domain/events/im_event.dart';
import '../../../data/features/conversations/datasources/conversation_list_data_source_provider.dart'
    show conversationListDataSourceModeProvider, conversationApiDatasourceProvider, apiGroupSyncServiceProvider;
import '../connection/connection_provider.dart' show connectedImJidProvider;
import '../infrastructure/coordinator_providers.dart'; // sendCoordinatorProvider, dataSyncOrchestratorProvider
import '../connection/im_module_provider.dart' show imEventBusRequiredProvider;
import '../conversation/conversation_provider.dart' show groupsDaoProvider;
import '../infrastructure/repository_providers.dart' show groupRepositoryProvider;

/// 是否启用自动接受群邀请
///
/// 当 ImConfig.discoverAffiliatedGroups 为 true 时：
/// - 收到 MUC 邀请后自动加入群组
/// - 不显示待处理邀请列表
final _autoAcceptEnabledProvider = Provider<bool>((ref) {
  final config = ref.watch(imConfigProvider);
  return config.discoverAffiliatedGroups;
});

/// 群邀请列表 Provider（内存存储）
///
/// 监听 EventBus 的 GroupInvitationReceived 事件
/// 自动添加新邀请到列表
///
/// 注意：当 discoverAffiliatedGroups 启用时，邀请会被自动接受，
/// 不会添加到此列表中
final groupInvitationsProvider =
    StateNotifierProvider<GroupInvitationsNotifier, AsyncValue<List<GroupInvitation>>>((ref) {
  final eventBus = ref.watch(imEventBusRequiredProvider);
  final autoAccept = ref.watch(_autoAcceptEnabledProvider);
  return GroupInvitationsNotifier(ref, eventBus, autoAccept: autoAccept);
});

/// 群邀请列表 Notifier
class GroupInvitationsNotifier extends StateNotifier<AsyncValue<List<GroupInvitation>>> {
  GroupInvitationsNotifier(
    this._ref,
    this._eventBus, {
    required bool autoAccept,
  })  : _autoAccept = autoAccept,
        super(const AsyncValue.data([])) {
    _initialize();
  }

  final Ref _ref;
  final EventBus _eventBus;
  final bool _autoAccept;
  StreamSubscription? _subscription;

  void _initialize() {
    // 监听 GroupInvitationReceived 事件
    _subscription = _eventBus.on<GroupInvitationReceived>().listen((event) {
      imLog('收到群邀请 - ${event.roomBareJid}', tag: 'GroupInvitation');

      if (_autoAccept) {
        // 自动接受模式：直接加入群组
        _autoAcceptInvitation(event);
      } else {
        // 手动模式：添加到待处理列表
        _addInvitation(event);
      }
    });

    if (_autoAccept) {
      imLog('群邀请自动接受模式已启用 (discoverAffiliatedGroups=true)',
          tag: 'GroupInvitation');
    }
  }

  /// 自动接受群邀请
  ///
  /// 流程：
  /// 1. 获取用户昵称（从 AuthState）
  /// 2. 加入群组
  /// 3. 添加到 Bookmarks（确保重连后自动加入）
  /// 4. 根据数据源模式同步群信息和成员：
  ///    - apiIncremental: 使用 v2 API 同步
  ///    - 其他模式: 使用 XMPP 查询
  Future<void> _autoAcceptInvitation(GroupInvitationReceived event) async {
    imLog('自动接受群邀请 - ${event.roomBareJid}', tag: 'GroupInvitation');

    try {
      // 获取当前用户 JID 的 localpart 作为昵称
      // 重要：必须使用 JID localpart（如 user52），不能使用业务昵称（如"张三"）
      // 这样才能通过 occupant JID (room@conference/user52) 反向解析出真实 JID
      final currentJid = _ref.read(connectedImJidProvider);
      if (currentJid == null) {
        imLogError('无法自动接受邀请：XMPP 未连接', tag: 'GroupInvitation');
        _addInvitation(event);
        return;
      }

      // 使用 bareJid 的 localpart 作为 nickname（用于群内身份识别）
      // 注意：不能使用业务昵称，因为群聊通过 localpart 反向解析 JID
      final nickname = JidHelper.getJidLocalpart(currentJid) ?? 'user';
      imLog('使用 JID localpart 作为昵称加入群组: $nickname', tag: 'GroupInvitation');

      // 1. 加入群组（XMPP presence）
      final sendCoordinator = _ref.read(sendCoordinatorProvider);
      await sendCoordinator.joinRoom(
        event.roomBareJid,
        nickname,
        maxHistoryStanzas: 50, // 获取最近 50 条历史消息
        password: event.password,
      );

      imLogSuccess('已自动加入群组 - ${event.roomBareJid}', tag: 'GroupInvitation');

      // 2. 添加到 Bookmarks（确保重连后自动加入）
      try {
        final bookmark = ConferenceBookmark(
          jid: JidHelper.normalizeBareJid(event.roomBareJid),
          autojoin: true,
          nick: nickname,
          password: event.password,
        );
        await sendCoordinator.addBookmark(bookmark);
        imLogSuccess('已添加群组到 Bookmarks - ${event.roomBareJid}',
            tag: 'GroupInvitation');
      } catch (e) {
        // Bookmark 添加失败不影响加入群组，仅记录警告
        imLogWarn('添加 Bookmark 失败: $e', tag: 'GroupInvitation');
      }

      // 3. 根据数据源模式同步群信息和成员
      final dataSourceMode = _ref.read(conversationListDataSourceModeProvider);

      if (dataSourceMode == DataSourceMode.apiIncremental) {
        // apiIncremental 模式：使用 v2 API 同步
        await _syncGroupInfoFromApi(event.roomBareJid);
      } else {
        // 其他模式：使用 XMPP 查询
        await _syncGroupInfoFromXmpp(event.roomBareJid, sendCoordinator);
      }
    } catch (e) {
      imLogError('自动接受邀请失败: $e', tag: 'GroupInvitation');
      // 失败时回退：添加到待处理列表供用户手动处理
      _addInvitation(event);
    }
  }

  /// apiIncremental 模式：使用 v2 API 同步群信息和成员
  ///
  /// 流程：
  /// 1. 调用 by-jid API 获取会话信息（包含 conversationId）
  /// 2. 调用 ApiGroupSyncService 同步到数据库
  /// 3. 同步群成员
  Future<void> _syncGroupInfoFromApi(String roomBareJid) async {
    imLog('apiIncremental 模式：使用 v2 API 同步群信息', tag: 'GroupInvitation');

    try {
      final normalizedJid = JidHelper.normalizeBareJid(roomBareJid);
      final apiDatasource = _ref.read(conversationApiDatasourceProvider);

      // 1. 调用 by-jid API 获取会话信息
      final conversation = await apiDatasource.getConversationByJid(normalizedJid);

      if (conversation == null) {
        imLogWarn('v2 API 未找到会话信息: $normalizedJid', tag: 'GroupInvitation');
        return;
      }

      imLog('v2 API 获取会话成功: id=${conversation.id}, name=${conversation.name}',
          tag: 'GroupInvitation');

      // 2. 同步会话信息到 ApiGroups
      final apiGroupSyncService = _ref.read(apiGroupSyncServiceProvider);
      await apiGroupSyncService.syncConversationsToLocal([conversation]);
      imLogSuccess('会话信息已同步到 ApiGroups', tag: 'GroupInvitation');

      // 3. 同步群成员
      final result = await apiGroupSyncService.syncGroupMembers(
        conversationId: conversation.id,
        roomBareJid: normalizedJid,
      );
      imLogSuccess('群成员同步完成: ${result.total} 个成员', tag: 'GroupInvitation');
    } catch (e) {
      imLogWarn('v2 API 同步群信息失败: $e', tag: 'GroupInvitation');
    }
  }

  /// XMPP 模式：使用 XMPP 查询群信息和成员
  ///
  /// 流程：
  /// 1. 查询房间信息（disco#info）
  /// 2. 查询群成员列表（affiliations）
  /// 3. 如果是班级群，同步成员
  Future<void> _syncGroupInfoFromXmpp(String roomBareJid, dynamic sendCoordinator) async {
    // 1. 查询房间信息（获取群名称）- Phase 3: 使用缓存避免重复查询
    //
    // ⭐ 优化：先检查数据库中是否已有群名，有则跳过 disco#info 查询
    // 这避免了每次加入群组都发送网络请求
    try {
      final groupsDao = _ref.read(groupsDaoProvider);
      final existingGroup = await groupsDao.getGroup(roomBareJid);
      final existingName = existingGroup?.name;

      if (existingName != null && existingName.isNotEmpty) {
        // 已有群名，跳过 disco#info 查询
        imLog('群名已存在于本地 (name=$existingName)，跳过 disco#info 查询',
            tag: 'GroupInvitation');
      } else {
        // 无群名，需要查询
        await sendCoordinator.queryDiscoInfo(roomBareJid);
        imLogSuccess('已查询房间信息 - $roomBareJid', tag: 'GroupInvitation');
      }
    } catch (e) {
      // 查询失败不影响加入群组，仅记录警告
      imLogWarn('查询房间信息失败: $e', tag: 'GroupInvitation');
    }

    // 2. 查询群成员列表（获取成员数）
    try {
      await sendCoordinator.queryAllRoomAffiliations(roomBareJid);
      imLogSuccess('已查询群成员列表 - $roomBareJid', tag: 'GroupInvitation');
    } catch (e) {
      // 查询失败不影响加入群组，仅记录警告
      imLogWarn('查询群成员列表失败: $e', tag: 'GroupInvitation');
    }

    // 3. 检查数据库中是否已有 classId（来自业务 API 同步），如有则同步成员
    // ⭐ 不使用正则匹配，只依赖服务器下发的 classId 映射
    try {
      final groupRepository = _ref.read(groupRepositoryProvider);
      final group = await groupRepository.getGroupByJid(roomBareJid);
      final classId = group?.classId;

      if (classId != null) {
        imLog('检测到班级群 (classId=$classId)，开始同步成员', tag: 'GroupInvitation');
        // 同步班级成员（调用业务 API 获取成员信息）
        final syncOrchestrator = _ref.read(dataSyncOrchestratorProvider);
        final memberCount = await syncOrchestrator.syncClassGroupMembers(
          roomBareJid,
          classId,
        );
        imLogSuccess('班级群成员同步完成: $memberCount 个成员', tag: 'GroupInvitation');
      }
    } catch (e) {
      // 成员同步失败不影响加入群组，仅记录警告
      imLogWarn('同步班级群成员失败: $e', tag: 'GroupInvitation');
    }
  }

  void _addInvitation(GroupInvitationReceived event) {
    final currentList = state.value ?? [];

    // 检查是否已存在相同邀请（避免重复）
    final exists = currentList.any(
      (inv) => JidHelper.equalsBareJid(inv.roomBareJid, event.roomBareJid),
    );
    if (exists) {
      imLog('邀请已存在，跳过 - ${event.roomBareJid}', tag: 'GroupInvitation');
      return;
    }

    final invitation = GroupInvitation(
      roomBareJid: event.roomBareJid,
      inviterBareJid: event.inviterBareJid,
      reason: event.reason,
      password: event.password,
      receivedAt: event.timestamp,
    );

    state = AsyncValue.data([...currentList, invitation]);
    imLog('已添加邀请，当前 ${currentList.length + 1} 个', tag: 'GroupInvitation');
  }

  /// 移除邀请（接受或拒绝后调用）
  void removeInvitation(String roomBareJid) {
    final currentList = state.value ?? [];
    state = AsyncValue.data(
      currentList.where(
        (inv) => !JidHelper.equalsBareJid(inv.roomBareJid, roomBareJid),
      ).toList(),
    );
  }

  /// 清空所有邀请
  void clearAll() {
    state = const AsyncValue.data([]);
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}

/// 群邀请操作 Provider
final groupInvitationActionsProvider = Provider<GroupInvitationActions>((ref) {
  return GroupInvitationActions(ref);
});

/// 当前用户 JID（用于群邀请页面）
final currentUserBareJidForInvitationProvider = Provider<String?>((ref) {
  return ref.watch(connectedImJidProvider);
});

/// 群邀请操作类
class GroupInvitationActions {
  GroupInvitationActions(this._ref);

  final Ref _ref;

  /// 接受群邀请
  ///
  /// [invitation] 邀请信息
  /// [nickname] 在群组中的昵称
  Future<void> acceptInvitation(
    GroupInvitation invitation,
    String nickname,
  ) async {
    imLog('接受邀请 - ${invitation.roomBareJid}', tag: 'GroupInvitation');

    // 1. 调用 XMPP 加入群组
    final sendCoordinator = _ref.read(sendCoordinatorProvider);
    await sendCoordinator.joinRoom(
      invitation.roomBareJid,
      nickname,
      maxHistoryStanzas: 50, // 获取最近 50 条历史消息
      password: invitation.password,
    );

    // 2. 从邀请列表中移除
    _ref.read(groupInvitationsProvider.notifier).removeInvitation(invitation.roomBareJid);

    imLogSuccess('已加入群组 - ${invitation.roomBareJid}', tag: 'GroupInvitation');
  }

  /// 拒绝群邀请
  Future<void> declineInvitation(GroupInvitation invitation) async {
    // TODO: 实现拒绝邀请逻辑
    // 1. 调用 XMPP 拒绝邀请（发送 decline 消息，可选）
    // 2. 从邀请列表中移除

    imLog('拒绝邀请 - ${invitation.roomBareJid}', tag: 'GroupInvitation');

    // 移除邀请
    _ref.read(groupInvitationsProvider.notifier).removeInvitation(invitation.roomBareJid);

    // 拒绝邀请不需要发送 XMPP 消息（可选），直接移除即可
  }
}
