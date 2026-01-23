/// User Cache Provider
///
/// 用户缓存数据 Provider
///
/// 职责：
/// - 从 VCards (XMPP) 和 ApiUsers (业务 API) 获取用户信息
/// - 提供同步/异步访问接口
/// - 支持 occupant JID 映射
///
/// 重构说明 (P0/P5):
/// - 从 group_members_provider.dart 提取，解决职责混杂问题
/// - 用户缓存与群成员管理是独立的职责
///
/// Provider 选择指南：
/// ┌─────────────────────────────────────────────────────────────────┐
/// │ 场景                           │ 推荐 Provider                  │
/// ├─────────────────────────────────────────────────────────────────┤
/// │ 获取用户信息（通用）           │ cachedApiUserProvider ⭐       │
/// │ 获取群成员信息（支持占位 JID） │ cachedSmartUserCacheProvider   │
/// │ 需要 XMPP vCard 原始数据      │ userCacheByJidProvider @deprecated│
/// └─────────────────────────────────────────────────────────────────┘
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/jid_helper.dart';
import '../../../data/infrastructure/database/app_database.dart' show VCard, ApiUser;
import '../conversation/conversation_provider.dart' show vCardsDaoProvider, apiUsersDaoProvider;
import 'im_session_provider.dart' show imXmppDomainRequiredProvider;

// ===========================================================================
// 用户信息 Provider（从 VCards/XMPP 获取）- 即将废弃
// ===========================================================================

/// 用户缓存 Provider (family, 按 bareJid 查询)
///
/// 从 ImUserCache 表获取用户信息（仅详情，不含关系）
/// 用于 resolveUser 获取发送者昵称和头像
///
/// @deprecated 优先使用 apiUserByJidProvider（业务数据）
///
/// 用法:
/// ```dart
/// final userCache = await ref.read(userCacheByJidProvider(bareJid).future);
/// if (userCache != null) {
///   print('nickname: ${userCache.nickname}');
///   print('avatar: ${userCache.avatar}');
/// }
/// ```
final userCacheByJidProvider =
    FutureProvider.family<VCard?, String>((ref, bareJid) async {
  final dao = ref.watch(vCardsDaoProvider);
  final normalizedJid = JidHelper.normalizeBareJid(bareJid);
  return dao.getByBareJid(normalizedJid);
});

/// 用户缓存（同步版本）
///
/// 避免在 resolveUser 中每次都异步查询
/// 缓存在内存中，首次未命中时返回 null
///
/// @deprecated 优先使用 cachedApiUserProvider（业务数据）
///
/// 用法:
/// ```dart
/// final userCache = ref.read(cachedUserCacheProvider(bareJid));
/// ```
final cachedUserCacheProvider =
    Provider.family<VCard?, String>((ref, bareJid) {
  final asyncValue = ref.watch(userCacheByJidProvider(bareJid));
  return asyncValue.valueOrNull;
});

// ===========================================================================
// 用户信息 Provider（从 ApiUsers/业务 API 获取）- 推荐使用
// ===========================================================================

/// API 用户信息 Provider (family, 按 bareJid 查询)
///
/// 从 ApiUsers 表获取业务用户信息（nickname, avatar, role 等）
/// 优先级：业务数据（ApiUsers）> XMPP 数据（VCards）
///
/// v25.3: 改为 StreamProvider，支持数据库更新后自动刷新 UI
///
/// 用法:
/// ```dart
/// final apiUser = ref.watch(apiUserByJidProvider(bareJid)).valueOrNull;
/// if (apiUser != null) {
///   print('name: ${apiUser.name}');
///   print('avatar: ${apiUser.avatar}');
/// }
/// ```
final apiUserByJidProvider =
    StreamProvider.family<ApiUser?, String>((ref, bareJid) {
  final dao = ref.watch(apiUsersDaoProvider);
  final normalizedJid = JidHelper.normalizeBareJid(bareJid);

  // 🔍 Debug: 追踪 Stream 数据变化
  return dao.watchByBareJid(normalizedJid).map((user) {
    assert(() {
      // ignore: avoid_print
      print('[apiUserByJidProvider] Stream emit: jid=$normalizedJid, '
          'user=${user != null ? "found" : "null"}, '
          'name=${user?.name ?? "null"}');
      return true;
    }());
    return user;
  });
});

/// API 用户信息（同步版本）
///
/// 用于 Widget 构建，避免 await
/// 首次未命中时返回 null，数据加载后自动刷新
///
/// 注意：内部会先 normalize bareJid，确保不同格式的 JID 访问同一个 provider 实例
///
/// 用法:
/// ```dart
/// final apiUser = ref.watch(cachedApiUserProvider(bareJid));
/// final name = apiUser?.name ?? conversation.name;
/// ```
final cachedApiUserProvider =
    Provider.family<ApiUser?, String>((ref, bareJid) {
  // 先 normalize，确保大小写不同的 JID 访问同一个 provider 实例
  final normalizedJid = JidHelper.normalizeBareJid(bareJid);
  final asyncValue = ref.watch(apiUserByJidProvider(normalizedJid));
  return asyncValue.valueOrNull;
});

// ===========================================================================
// Occupant JID → bareJid 映射逻辑
// ===========================================================================

/// 从 memberXmppJid 推断可能的业务 bareJid
///
/// 映射规则：
/// 1. bareJid (如 `123@domain.com`) → 直接返回
/// 2. occupantFullJid (如 `room@conference/nickname`)
///    → 提取 nickname → 构造 `{nickname}@{xmppDomain}`
///
/// [memberXmppJid] 群成员的 XMPP JID（可能是 bareJid 或 occupantFullJid）
/// [xmppDomain] XMPP 域名（从当前用户 JID 获取）
///
/// 返回推断的 bareJid，如果无法推断则返回 null
String? resolveBareJidFromMemberXmppJid(String memberXmppJid, String xmppDomain) {
  // 1. 如果是 bareJid → 直接返回
  if (JidHelper.isBareJid(memberXmppJid)) {
    return JidHelper.normalizeBareJid(memberXmppJid);
  }

  // 2. 如果是 occupantFullJid → 从 nickname 推断
  if (JidHelper.isOccupantFullJid(memberXmppJid)) {
    final nickname = JidHelper.getNickname(memberXmppJid);
    if (nickname != null && nickname.isNotEmpty) {
      // 构造 bareJid: {nickname}@{xmppDomain}
      final inferredBareJid = '$nickname@$xmppDomain';
      return JidHelper.normalizeBareJid(inferredBareJid);
    }
  }

  return null;
}

/// 智能用户缓存 Provider (支持 occupant JID 映射)
///
/// 增强版的用户缓存查询：
/// - bareJid → 直接查询 ImUserCache
/// - occupantFullJid → 从 nickname 推断 bareJid → 查询 ImUserCache
///
/// 返回包含 bareJid 和 userCache 的元组，方便 Debug 页面显示
///
/// 用法:
/// ```dart
/// final result = ref.watch(smartUserCacheProvider(member.memberXmppJid));
/// // result.resolvedBareJid: 推断出的 bareJid（可能为 null）
/// // result.userCache: VCard（可能为 null）
/// ```
final smartUserCacheProvider = FutureProvider.family<
    ({String? resolvedBareJid, VCard? userCache}), String>(
  (ref, memberXmppJid) async {
    final xmppDomain = ref.watch(imXmppDomainRequiredProvider);
    final dao = ref.watch(vCardsDaoProvider);

    // 推断 bareJid
    final resolvedBareJid = resolveBareJidFromMemberXmppJid(memberXmppJid, xmppDomain);

    if (resolvedBareJid == null) {
      return (resolvedBareJid: null, userCache: null);
    }

    // 查询 ImUserCache
    final userCache = await dao.getByBareJid(resolvedBareJid);

    return (resolvedBareJid: resolvedBareJid, userCache: userCache);
  },
);

/// 智能用户缓存（同步版本）
///
/// 用于 Widget 构建，避免 await
final cachedSmartUserCacheProvider = Provider.family<
    ({String? resolvedBareJid, VCard? userCache})?, String>(
  (ref, memberXmppJid) {
    final asyncValue = ref.watch(smartUserCacheProvider(memberXmppJid));
    return asyncValue.valueOrNull;
  },
);
