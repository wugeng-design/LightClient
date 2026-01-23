/// IM 用户信息 Provider
///
/// 提供统一的用户信息服务和昵称解析能力
///
/// 职责：
/// - 注入 ImUserInfoService 实例
/// - 提供统一的昵称解析 Provider
/// - 简化消息、会话列表的发送者显示
///
/// 使用场景：
/// - 消息气泡显示发送者昵称/头像
/// - 会话列表显示 lastMessage 发送者
/// - 群成员列表显示
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/im_config.dart' show ImConfig;
import '../../../core/utils/jid_helper.dart';
import '../../../core/logging/im_logger.dart' show imLog, imLogWarn;
import '../../../core/config/progressive_display_config.dart' show ProgressiveDisplayConfig;
import '../../../data/infrastructure/database/app_database.dart' show ApiUser;
import '../../../domain/entities/group_member.dart';
import '../../services/im_user_info_service.dart' show ImUserInfoService, SyncMode;
import '../../services/group_member_sync_trigger.dart' show groupMemberSyncTriggerProvider;
import '../infrastructure/api_data_providers.dart'
    show apiGroupsDaoRequiredProvider, apiGroupMembersDaoRequiredProvider;
import '../conversation/conversation_provider.dart'
    show imConfigProvider, apiUsersDaoProvider;
import '../infrastructure/coordinator_providers.dart' show apiDependencyProvider;
import '../connection/im_module_provider.dart' show imEventBusProvider;
import '../group/group_members_provider.dart'
    show groupMemberMapProvider, cachedApiUserProvider;
import 'im_session_provider.dart'
    show imSessionProvider, imXmppDomainRequiredProvider;

// ===========================================================================
// ImUserInfoService Provider
// ===========================================================================

/// ImUserInfoService Provider
///
/// 提供统一的用户信息管理服务
/// 支持缓存优先、批量获取、班级群同步
///
/// 依赖：
/// - ApiUsersDao: 本地用户缓存（业务用户数据）
/// - ApiGroupsDao: 群组信息（用于判断班级群）
/// - ApiGroupMembersDao: 群成员信息
/// - ImConfig: IM 配置
/// - API Fetchers: 班级成员/批量用户 API（可选）
///
/// 生命周期：监听 imUserBareJidProvider 确保业务用户切换时重建
/// 避免旧用户的待处理请求残留
final imUserInfoServiceProvider = Provider<ImUserInfoService>((ref) {
  // 监听业务用户变化，用户切换时 Service 会被重建
  // 此时 onDispose 会被调用，清理旧的 Timer 和 Completer 队列
  final xmppDomain = ref.watch(imXmppDomainRequiredProvider);

  final userCacheDao = ref.watch(apiUsersDaoProvider);
  final apiGroupsDao = ref.watch(apiGroupsDaoRequiredProvider);
  final apiGroupMembersDao = ref.watch(apiGroupMembersDaoRequiredProvider);

  // 获取 API 依赖（可能为 null）
  final apiDeps = ref.watch(apiDependencyProvider);

  // v25.3: 获取 EventBus 用于发送用户信息更新事件
  final eventBus = ref.watch(imEventBusProvider);

  final service = ImUserInfoService(
    userCacheDao: userCacheDao,
    apiGroupsDao: apiGroupsDao,
    apiGroupMembersDao: apiGroupMembersDao,
    xmppDomain: xmppDomain,
    classMembersFetcher: apiDeps?.classMembersFetcher,
    batchUsersFetcher: apiDeps?.batchUsersFetcher,
    batchUsersByJidsFetcher: apiDeps?.batchUsersByJidsFetcher, // v2.7.1: 新增
    eventBus: eventBus, // v25.3: 用于发送 UserInfoUpdated 事件
  );

  // 生命周期管理：Provider 失效时清理资源
  // 触发场景：用户切换、依赖变化（如 config/apiDeps 变化）
  ref.onDispose(() {
    service.dispose();
  });

  return service;
});

// ===========================================================================
// 统一昵称解析 Provider
// ===========================================================================

/// 昵称解析参数
typedef NicknameResolveParams = ({
  String conversationBareJid,
  String authorId,
  bool isGroupChat,
});

/// 统一昵称解析 Provider
///
/// 根据 authorId 类型自动选择解析策略：
/// - bareJid (如 `user@domain`) → 直接查 ImUserCache
/// - occupantFullJid (如 `room@conference/nickname`) → 解析群成员
///
/// 用于消息气泡、会话列表等需要显示发送者昵称的场景
///
/// 用法:
/// ```dart
/// final nickname = ref.watch(resolveNicknameProvider((
///   conversationBareJid: 'group@conference.domain',
///   authorId: 'group@conference.domain/user123',
///   isGroupChat: true,
/// )));
/// ```
final resolveNicknameProvider =
    Provider.family<String, NicknameResolveParams>((ref, params) {
  final config = ref.watch(imConfigProvider);

  // 1. 尝试从 authorId 解析
  if (params.isGroupChat && JidHelper.isOccupantFullJid(params.authorId)) {
    // 群聊 occupant JID：从 nickname 推断 bareJid
    return _resolveGroupMemberNickname(ref, params, config);
  }

  // 2. 普通 bareJid：直接查缓存
  return _resolveBareJidNickname(ref, params.authorId, config);
});

/// 解析群成员昵称
String _resolveGroupMemberNickname(
  Ref ref,
  NicknameResolveParams params,
  ImConfig config,
) {
  final xmppNickname = JidHelper.getNickname(params.authorId);
  if (xmppNickname == null || xmppNickname.isEmpty) {
    return _extractFallbackNickname(params.authorId);
  }

  // Watch 群成员列表，确保成员同步后自动刷新
  final membersMapAsync =
      ref.watch(groupMemberMapProvider(params.conversationBareJid));

  return membersMapAsync.when(
    data: (membersMap) {
      // 方式 1: 通过 memberJid 的 localpart 匹配
      for (final member in membersMap.values) {
        final memberLocalpart = JidHelper.getJidLocalpart(member.memberXmppJid);
        if (memberLocalpart == xmppNickname) {
          return _getMemberDisplayName(ref, member, config);
        }
      }

      // 方式 2: 通过 nickname 字段匹配（兼容旧数据）
      for (final member in membersMap.values) {
        if (member.nickname == xmppNickname) {
          return _getMemberDisplayName(ref, member, config);
        }
      }

      // 未找到：推断 bareJid 并触发群成员同步（带防抖和节流）
      // 场景：新邀请的成员发送消息，但成员列表尚未同步
      final session = ref.read(imSessionProvider);
      if (session == null) return xmppNickname;
      final inferredBareJid = session.buildJid(xmppNickname);

      // 触发群成员同步，传入具体的成员 JID 用于追踪
      _triggerGroupMemberSyncIfNeeded(
        ref,
        params.conversationBareJid,
        memberBareJid: inferredBareJid,
      );

      // 从 xmppNickname 推断 bareJid 并查缓存
      return _resolveBareJidNickname(ref, inferredBareJid, config);
    },
    loading: () => xmppNickname,
    error: (_, __) => xmppNickname,
  );
}

/// 获取群成员显示名称
///
/// v13: member.nickname 已从 ImUserCache 获取（DAO LEFT JOIN），直接使用
/// 为空时返回空字符串（不 fallback 到 JID localpart）
String _getMemberDisplayName(Ref ref, ImGroupMember member, ImConfig config) {
  // v13: 直接使用 member.nickname（已包含 ImUserCache 数据）
  return member.nickname; // 为空时显示空字符串
}

/// 解析 bareJid 的昵称（查 ImUserCache）
///
/// v2.7.1 优化：缓存未命中时触发懒加载（使用 batch-jid API）
/// - 不再显示 JID localpart（用户不需要看到技术细节）
/// - 缓存未命中时显示空字符串，触发懒加载
/// - API 返回后会更新缓存，UI 自动刷新
///
/// v25.3: 移除硬编码，所有用户（包括系统账号）都通过 API 获取昵称
String _resolveBareJidNickname(Ref ref, String bareJid, ImConfig config) {
  final normalizedJid = JidHelper.normalizeBareJid(bareJid);

  // ⭐ 使用业务数据源（ApiUsers）而不是已废弃的 VCards
  final apiUser = ref.watch(cachedApiUserProvider(normalizedJid));
  final nickname = apiUser?.name;

  // 🔍 Debug: 追踪缓存查询结果（始终输出）
  imLog(
    '_resolveBareJidNickname: jid=$normalizedJid, '
    'hasCache=${apiUser != null}, name=${nickname ?? "null"}',
    tag: 'ImUserInfoProvider',
  );

  if (nickname != null && nickname.isNotEmpty) {
    // 缓存命中，直接返回
    return nickname;
  }

  // 缓存未命中或 name 为空：触发懒加载（使用 batch-jid）
  imLog(
    '_resolveBareJidNickname: 缓存未命中，触发懒加载 $normalizedJid',
    tag: 'ImUserInfoProvider',
  );
  _triggerLazyLoadIfNeeded(ref, normalizedJid);

  return '';
}

/// 触发懒加载用户信息（如果条件满足）
///
/// v2.7.1 优化：使用 batch-jid API，支持非纯数字 JID
/// - 不再假设 localpart 是 uid
/// - 直接使用 bareJid 调用 batch-jid API
void _triggerLazyLoadIfNeeded(Ref ref, String normalizedBareJid) {
  // 🔍 Debug: 追踪懒加载触发
  if (ProgressiveDisplayConfig.enableMetrics) {
    imLogWarn('触发懒加载: $normalizedBareJid', tag: 'ImUserInfoProvider');
  }
  final service = ref.read(imUserInfoServiceProvider);
  service.queueUserInfoFetchByJid(normalizedBareJid);
}

/// 触发群成员同步（如果条件满足）
///
/// 当消息中出现未知成员时调用，自动同步群成员列表
/// 带防抖（2秒）和节流（30秒）机制，避免频繁同步
///
/// [roomBareJid] 群 JID
/// [memberBareJid] 触发同步的成员 JID（用于追踪已知缺失成员）
void _triggerGroupMemberSyncIfNeeded(
  Ref ref,
  String roomBareJid, {
  String? memberBareJid,
}) {
  final trigger = ref.read(groupMemberSyncTriggerProvider);
  trigger.queueMemberSync(roomBareJid, memberBareJid: memberBareJid);
}

/// 提取兜底昵称（从 JID 或 occupant JID）
String _extractFallbackNickname(String jidOrOccupantJid) {
  // 如果是 occupant JID，提取 nickname
  if (jidOrOccupantJid.contains('/')) {
    final parts = jidOrOccupantJid.split('/');
    if (parts.length > 1 && parts[1].isNotEmpty) {
      return parts[1];
    }
  }

  // 兜底：业务 API 已实现（ImUserInfoService），此处仅作为缓存未命中时的 fallback
  // 从 bareJid 提取 localpart 作为临时显示名
  return JidHelper.getJidLocalpart(jidOrOccupantJid) ?? jidOrOccupantJid;
}

// ===========================================================================
// 便捷 Provider
// ===========================================================================

/// 用户信息 Provider（单个用户）
///
/// 从 ImUserCache 获取用户信息
/// 支持 bareJid 和 occupantFullJid 两种输入
///
/// 用法:
/// ```dart
/// final userInfo = await ref.read(userInfoProvider(bareJid).future);
/// ```
final userInfoProvider =
    FutureProvider.family<ApiUser?, String>((ref, jidOrOccupantJid) async {
  final service = ref.watch(imUserInfoServiceProvider);

  if (JidHelper.isOccupantFullJid(jidOrOccupantJid)) {
    // occupant JID：推断 bareJid 后查询
    final result = await service.getUserInfoFromOccupantJid(jidOrOccupantJid);
    return result.userInfo;
  } else {
    // bareJid：直接查询
    return service.getUserInfo(jidOrOccupantJid);
  }
});

/// 确保群组成员信息可用 Provider
///
/// 进入群聊时调用，确保群成员的用户信息已加载
///
/// 确保群组成员信息可用（主动同步）
///
/// 用于进入群聊详情页时主动同步群成员信息
/// 缓存策略：1 分钟内不重复同步
///
/// 用法:
/// ```dart
/// // 进入群聊时
/// await ref.read(ensureGroupMembersInfoProvider(roomBareJid).future);
/// ```
final ensureGroupMembersInfoProvider =
    FutureProvider.family<int, String>((ref, roomBareJid) async {
  final service = ref.watch(imUserInfoServiceProvider);
  return service.ensureGroupMembersInfo(
    roomBareJid,
    mode: SyncMode.active, // 主动同步：1 分钟缓存
  );
});
