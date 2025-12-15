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

import '../../core/im_config.dart' show ImConfig;
import '../../core/jid_helper.dart';
import '../../data/database/app_database.dart' show ImUserCacheData;
import '../../domain/entities/group_member.dart';
import '../services/im_user_info_service.dart';
import 'conversation_provider.dart'
    show imConfigProvider, imUserCacheDaoProvider, groupsDaoProvider;
import 'coordinator_providers.dart' show apiDependencyProvider;
import 'group_members_provider.dart'
    show groupMemberMapProvider, cachedUserCacheProvider;
import 'im_session_provider.dart' show imUserBareJidProvider;

// ===========================================================================
// ImUserInfoService Provider
// ===========================================================================

/// ImUserInfoService Provider
///
/// 提供统一的用户信息管理服务
/// 支持缓存优先、批量获取、班级群同步
///
/// 依赖：
/// - ImUserCacheDao: 本地用户缓存
/// - GroupsDao: 群组信息（用于判断班级群）
/// - ImConfig: IM 配置
/// - API Fetchers: 班级成员/批量用户 API（可选）
///
/// 生命周期：监听 imUserBareJidProvider 确保业务用户切换时重建
/// 避免旧用户的待处理请求残留
final imUserInfoServiceProvider = Provider<ImUserInfoService>((ref) {
  // 监听业务用户变化，用户切换时 Service 会被重建
  // 此时 onDispose 会被调用，清理旧的 Timer 和 Completer 队列
  ref.watch(imUserBareJidProvider);

  final userCacheDao = ref.watch(imUserCacheDaoProvider);
  final groupsDao = ref.watch(groupsDaoProvider);
  final config = ref.watch(imConfigProvider);

  // 获取 API 依赖（可能为 null）
  final apiDeps = ref.watch(apiDependencyProvider);

  final service = ImUserInfoService(
    userCacheDao: userCacheDao,
    groupsDao: groupsDao,
    config: config,
    classMembersFetcher: apiDeps?.classMembersFetcher,
    batchUsersFetcher: apiDeps?.batchUsersFetcher,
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

      // 未找到：从 xmppNickname 推断 bareJid 并查缓存
      final inferredBareJid = config.buildJid(xmppNickname);
      return _resolveBareJidNickname(ref, inferredBareJid, config);
    },
    loading: () => xmppNickname,
    error: (_, _) => xmppNickname,
  );
}

/// 获取群成员显示名称
///
/// 优先级：
/// 1. 非匿名成员 → 从 ImUserCache 获取业务昵称
/// 2. 成员 nickname 字段
/// 3. memberJid 的 localpart
String _getMemberDisplayName(Ref ref, ImGroupMember member, ImConfig config) {
  // 非匿名成员：尝试获取业务昵称
  if (!member.isAnonymous) {
    final resolvedBareJid = _resolveMemberBareJid(member, config);
    if (resolvedBareJid != null) {
      final userCache = ref.watch(cachedUserCacheProvider(resolvedBareJid));
      final nickname = userCache?.nickname;
      if (nickname != null && nickname.isNotEmpty) {
        return nickname;
      }
    }
  }

  // 兜底：使用群成员的 nickname 字段
  if (member.nickname.isNotEmpty) {
    return member.nickname;
  }

  // 最后兜底：memberJid 的 localpart
  return JidHelper.getJidLocalpart(member.memberXmppJid) ?? member.memberXmppJid;
}

/// 从群成员推断 bareJid
String? _resolveMemberBareJid(ImGroupMember member, ImConfig config) {
  // 如果 memberXmppJid 是 bareJid，直接返回
  if (JidHelper.isBareJid(member.memberXmppJid)) {
    return JidHelper.normalizeBareJid(member.memberXmppJid);
  }

  // 如果是 occupantFullJid，从 nickname 推断
  if (JidHelper.isOccupantFullJid(member.memberXmppJid)) {
    final nickname = JidHelper.getNickname(member.memberXmppJid);
    if (nickname != null && nickname.isNotEmpty) {
      return JidHelper.normalizeBareJid(config.buildJid(nickname));
    }
  }

  return null;
}

/// 解析 bareJid 的昵称（查 ImUserCache）
///
/// 优化：缓存未命中时触发懒加载
/// - 假设 localpart 是 uid，调用 batch API 验证
/// - API 返回后会更新缓存，下次渲染时自动刷新
String _resolveBareJidNickname(Ref ref, String bareJid, ImConfig config) {
  final normalizedJid = JidHelper.normalizeBareJid(bareJid);
  final userCache = ref.watch(cachedUserCacheProvider(normalizedJid));
  final nickname = userCache?.nickname;

  if (nickname != null && nickname.isNotEmpty) {
    return nickname;
  }

  // 缓存未命中：触发懒加载
  _triggerLazyLoadIfNeeded(ref, normalizedJid);

  // 兜底：从 JID 提取 localpart
  return _extractFallbackNickname(normalizedJid);
}

/// 触发懒加载用户信息（如果条件满足）
///
/// 策略：
/// - 从 bareJid 提取 localpart，假设是 uid
/// - 只有 localpart 是纯数字且 > 0 时才触发
/// - 调用 Service 的 queueUserInfoFetch，带上期望的 bareJid
/// - API 返回后会验证 bareJid 是否匹配
void _triggerLazyLoadIfNeeded(Ref ref, String normalizedBareJid) {
  // 从 bareJid 提取 localpart（假设是 uid）
  final localpart = JidHelper.getJidLocalpart(normalizedBareJid);
  if (localpart == null || localpart.isEmpty) {
    return;
  }

  // 尝试解析为 uid（只有纯数字才有效）
  final possibleUid = int.tryParse(localpart);
  if (possibleUid == null || possibleUid <= 0) {
    return;
  }

  // 触发懒加载
  final service = ref.read(imUserInfoServiceProvider);
  service.queueUserInfoFetch(possibleUid, normalizedBareJid);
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

  // 从 bareJid 提取 localpart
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
    FutureProvider.family<ImUserCacheData?, String>((ref, jidOrOccupantJid) async {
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
/// 用法:
/// ```dart
/// // 进入群聊时
/// await ref.read(ensureGroupMembersInfoProvider(roomBareJid).future);
/// ```
final ensureGroupMembersInfoProvider =
    FutureProvider.family<int, String>((ref, roomBareJid) async {
  final service = ref.watch(imUserInfoServiceProvider);
  return service.ensureGroupMembersInfo(roomBareJid);
});
