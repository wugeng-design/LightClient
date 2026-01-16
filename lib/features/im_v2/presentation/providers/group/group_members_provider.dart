/// Group Members Provider
///
/// 群组成员数据 Provider
///
/// Phase 13: 群聊功能
/// Phase 20: 群公告功能
///
/// 职责：
/// - 缓存当前群聊的成员列表
/// - 提供成员昵称查找
/// - 响应式监听成员变化
/// - 提供群组信息（包含公告/subject）
///
/// 使用场景：
/// - ChatDetailPage: resolveUser 查找发送者昵称
/// - GroupDetailPage: 显示成员列表、群公告
/// - @提及功能: 弹出成员选择
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/jid_helper.dart';
import '../../../data/features/conversations/datasources/data_source_mode.dart';
import '../../../data/features/conversations/datasources/conversation_list_data_source_provider.dart'
    show conversationListDataSourceModeProvider;
import '../../../data/infrastructure/database/app_database.dart' show VCard, ApiUser;
import '../../../data/models/business_role.dart';
import '../../../domain/entities/group.dart';
import '../../../domain/entities/group_member.dart';
import '../conversation/conversation_provider.dart' show vCardsDaoProvider, apiUsersDaoProvider;
import '../infrastructure/api_data_providers.dart' show localGroupMemberDataSourceProvider;
import '../infrastructure/coordinator_providers.dart';
import '../user/im_session_provider.dart' show imXmppDomainRequiredProvider;
import '../usecase_providers.dart';

/// 群组成员 Provider (family, 按 groupBareJid 区分)
///
/// v2.9.1: 根据数据源模式选择数据来源
/// - apiIncremental: 从 ApiGroupMembers 表读取
/// - 其他模式: 从 GroupMembers 表读取（XMPP 数据）
///
/// 用法:
/// ```dart
/// final members = ref.watch(groupMembersProvider(groupBareJid));
/// ```
final groupMembersProvider =
    StreamProvider.family<List<ImGroupMember>, String>((ref, groupBareJid) {
  final mode = ref.watch(conversationListDataSourceModeProvider);

  if (mode == DataSourceMode.apiIncremental) {
    // apiIncremental 模式: 从 ApiGroupMembers 表读取
    final localDataSource = ref.watch(localGroupMemberDataSourceProvider);
    if (localDataSource != null) {
      return localDataSource.watchActiveMembers(groupBareJid).map((apiMembers) {
        // 转换 ApiGroupMemberInfo → ImGroupMember
        return apiMembers.map((m) => ImGroupMember(
          roomBareJid: groupBareJid,
          memberXmppJid: m.memberJid,
          nickname: m.nickname ?? '',
          uid: m.uid,
          role: _businessRoleToGroupRole(m.businessRole),
          avatar: m.avatarUrl,
          joinedAt: m.joinedAt,
        )).toList();
      });
    }
    // localDataSource 为 null 时（IM 模块未初始化），回退到 XMPP 数据源
  }

  // 其他模式: 从 GroupMembers 表读取（XMPP 数据）
  final useCase = ref.watch(getGroupMembersUseCaseProvider);
  return useCase.watch(groupBareJid);
});

/// 将 BusinessRole 转换为 GroupRole
GroupRole _businessRoleToGroupRole(BusinessRole businessRole) {
  switch (businessRole) {
    case BusinessRole.admin:
      return GroupRole.admin;
    case BusinessRole.teacher:
    case BusinessRole.student:
    case BusinessRole.member:
      return GroupRole.member;
  }
}

/// 群组成员 Map Provider (优化查找性能)
///
/// 将成员列表转换为 `Map<memberJid, ImGroupMember>`
/// 用于快速查找成员信息
///
/// 用法:
/// ```dart
/// final membersMap = ref.watch(groupMemberMapProvider(groupBareJid));
/// final member = membersMap.value?['user@domain.com'];
/// ```
final groupMemberMapProvider =
    Provider.family<AsyncValue<Map<String, ImGroupMember>>, String>(
        (ref, groupBareJid) {
  final membersAsync = ref.watch(groupMembersProvider(groupBareJid));
  return membersAsync.whenData((members) {
    return {for (final m in members) m.memberXmppJid: m};
  });
});

/// 查找群成员昵称
///
/// 用于 resolveUser 快速获取成员显示名
/// 如果找不到成员，返回 JID 的 local part
///
/// 用法:
/// ```dart
/// final nickname = ref.read(groupMemberNicknameProvider((
///   groupBareJid: 'group@conference.domain.com',
///   memberJid: 'user@domain.com',
/// )));
/// ```
final groupMemberNicknameProvider =
    Provider.family<String, ({String groupBareJid, String memberJid})>((ref, args) {
  final membersMapAsync = ref.watch(groupMemberMapProvider(args.groupBareJid));

  return membersMapAsync.when(
    data: (membersMap) {
      final member = membersMap[args.memberJid];
      // v13: 只使用 ImUserCache.nickname，无 fallback（防止暴露技术 ID）
      if (member != null) {
        return member.nickname; // 可能为空字符串，UI 应显示空白
      }
      return '';
    },
    loading: () => '', // v13: 加载中不显示 JID，留空
    error: (e, s) => '', // v13: 错误时不显示 JID，留空
  );
});

/// 群组信息 Provider (family, 按 groupBareJid 区分)
///
/// Phase 20: 提供群组详细信息，包含公告(subject)
///
/// 修复说明（P0 Bug Fix）:
/// - 从 FutureProvider 改为 StreamProvider
/// - 实时响应群组信息变化（如 myRole 变更）
/// - 解决用户加入群组后 myRole 不更新的问题
///
/// 用法:
/// ```dart
/// final groupAsync = ref.watch(groupInfoProvider(groupBareJid));
/// groupAsync.when(
///   data: (group) => Text(group?.subject ?? '暂无公告'),
///   loading: () => CircularProgressIndicator(),
///   error: (e, s) => Text('加载失败'),
/// );
/// ```
final groupInfoProvider =
    StreamProvider.family<ImGroup?, String>((ref, groupBareJid) {
  final repository = ref.watch(groupRepositoryProvider);
  return repository.watchGroup(groupBareJid);
});

/// 查询群成员 Affiliations Provider
///
/// 仅 admin/owner 可使用，用于获取完整成员列表（包括离线成员）
///
/// 用法:
/// ```dart
/// // 在 admin/owner 进入群成员页时调用
/// await ref.read(queryGroupAffiliationsProvider(groupBareJid).future);
/// ```
final queryGroupAffiliationsProvider =
    FutureProvider.family<void, String>((ref, groupBareJid) async {
  final sendCoordinator = ref.watch(sendCoordinatorProvider);

  debugPrint('📥 查询群成员 affiliations: $groupBareJid');

  try {
    await sendCoordinator.queryAllRoomAffiliations(groupBareJid);
    debugPrint('✅ 群成员 affiliations 查询已发送: $groupBareJid');
  } catch (e) {
    debugPrint('❌ 查询群成员 affiliations 失败: $e');
    rethrow;
  }
});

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
/// 用法:
/// ```dart
/// final apiUser = await ref.read(apiUserByJidProvider(bareJid).future);
/// if (apiUser != null) {
///   print('name: ${apiUser.name}');
///   print('avatar: ${apiUser.avatar}');
/// }
/// ```
final apiUserByJidProvider =
    FutureProvider.family<ApiUser?, String>((ref, bareJid) async {
  final dao = ref.watch(apiUsersDaoProvider);
  final normalizedJid = JidHelper.normalizeBareJid(bareJid);
  return dao.getByBareJid(normalizedJid);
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
