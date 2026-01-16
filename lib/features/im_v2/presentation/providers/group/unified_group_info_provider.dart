/// 统一群信息 Provider
///
/// 聚合 XMPP (Groups 表) 和业务 API (ApiGroups 表) 的群信息
///
/// ## 设计背景
///
/// IM 模块存在两套群信息数据源：
/// - **XMPP 数据源** (`groupInfoProvider`): 从 Groups 表读取，提供实时更新的
///   XMPP 相关字段（myRole, myNickname, subject, isJoined）
/// - **业务 API 数据源** (`groupInfoStreamProvider`): 从 ApiGroups 表读取，
///   提供业务字段（name, classId, communityId, memberVersion）
///
/// ## 合并策略
///
/// | 字段 | 数据源 | 说明 |
/// |------|--------|------|
/// | name | 优先 ApiGroups | 业务群名更准确 |
/// | myRole | 优先 Groups | XMPP 实时更新 |
/// | subject | 仅 Groups | XMPP 动态公告 |
/// | isJoined | 仅 Groups | XMPP 加入状态 |
/// | classId | 仅 ApiGroups | 业务班级 ID |
/// | communityId | 仅 ApiGroups | 业务社区 ID |
/// | memberVersion | 仅 ApiGroups | 成员增量同步 |
///
/// ## 使用方式
///
/// ```dart
/// // 在页面中
/// final groupInfo = ref.watch(unifiedGroupInfoProvider(groupBareJid));
///
/// groupInfo.when(
///   data: (info) {
///     if (info == null) return Text('群不存在');
///     return Column(
///       children: [
///         Text(info.displayName), // 自动优先使用业务群名
///         Text('角色: ${info.myRole.name}'), // 实时 XMPP 角色
///         if (info.isClassGroup) Text('班级群'),
///       ],
///     );
///   },
///   loading: () => CircularProgressIndicator(),
///   error: (e, s) => Text('加载失败'),
/// );
/// ```
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/features/groups/datasources/group_info_data_source_provider.dart'
    show groupInfoStreamProvider;
import '../../../domain/entities/group.dart' show GroupRole;
import '../../../domain/entities/unified_group_info.dart';
import 'group_members_provider.dart' show groupInfoProvider;

// ===========================================================================
// 统一群信息 Provider
// ===========================================================================

/// 统一群信息 Provider
///
/// 聚合 XMPP 和业务 API 两个数据源，提供完整的群信息
///
/// 特点：
/// - 响应式：任一数据源变化都会触发更新
/// - 容错：任一数据源失败不影响另一个
/// - 合并策略：业务数据优先（群名），XMPP 优先（角色）
///
/// 返回 null 的情况：
/// - 两个数据源都未找到该群
final unifiedGroupInfoProvider =
    Provider.family<AsyncValue<UnifiedGroupInfo?>, String>((ref, groupBareJid) {
  // 监听 XMPP 数据源（Groups 表）
  final xmppGroupAsync = ref.watch(groupInfoProvider(groupBareJid));

  // 监听业务 API 数据源（ApiGroups 表）
  final apiGroupAsync = ref.watch(groupInfoStreamProvider(groupBareJid));

  // 如果任一数据源正在加载，返回 loading 状态
  if (xmppGroupAsync.isLoading || apiGroupAsync.isLoading) {
    // 但如果另一个数据源有数据，可以先显示部分数据
    final xmppGroup = xmppGroupAsync.valueOrNull;
    final apiGroup = apiGroupAsync.valueOrNull;
    if (xmppGroup != null || apiGroup != null) {
      return AsyncValue.data(_mergeGroupInfo(groupBareJid, xmppGroup, apiGroup));
    }
    return const AsyncValue.loading();
  }

  // 如果两个数据源都出错，返回第一个错误
  if (xmppGroupAsync.hasError && apiGroupAsync.hasError) {
    return AsyncValue.error(
      xmppGroupAsync.error!,
      xmppGroupAsync.stackTrace ?? StackTrace.current,
    );
  }

  // 合并数据
  final xmppGroup = xmppGroupAsync.valueOrNull;
  final apiGroup = apiGroupAsync.valueOrNull;

  return AsyncValue.data(_mergeGroupInfo(groupBareJid, xmppGroup, apiGroup));
});

/// 合并 XMPP 和 API 群信息
UnifiedGroupInfo? _mergeGroupInfo(
  String groupBareJid,
  dynamic xmppGroup, // ImGroup?
  dynamic apiGroup, // GroupInfoDto?
) {
  // 两个数据源都为空，返回 null
  if (xmppGroup == null && apiGroup == null) {
    return null;
  }

  return UnifiedGroupInfo(
    roomBareJid: groupBareJid,
    // 群名：优先 ApiGroups（业务数据更准确）
    name: _firstNonEmpty([
      apiGroup?.name as String?,
      xmppGroup?.name as String?,
    ]) ?? '',
    // 主题：仅 XMPP 有
    subject: xmppGroup?.subject as String?,
    // 角色：优先 Groups（XMPP 实时更新）
    myRole: (xmppGroup?.myRole as GroupRole?) ?? _parseBusinessRole(apiGroup?.myRole as String?),
    // 昵称：仅 XMPP 有
    myNickname: xmppGroup?.myNickname as String?,
    // 加入状态：仅 XMPP 有
    isJoined: (xmppGroup?.isJoined as bool?) ?? false,
    // 班级 ID：仅 ApiGroups 有
    classId: apiGroup?.classId as int?,
    // 社区 ID：仅 ApiGroups 有
    communityId: apiGroup?.communityId as String?,
    // 社区名称：仅 ApiGroups 有
    communityName: apiGroup?.communityName as String?,
    // 成员版本号：仅 ApiGroups 有
    memberVersion: apiGroup?.memberVersion as int?,
    // 成员数量：优先 XMPP（更实时）
    memberCount: (xmppGroup?.memberCount as int?) ?? (apiGroup?.memberCount as int?),
    // 最后活跃时间：优先 XMPP（更实时）
    lastActiveAt: (xmppGroup?.lastActiveAt as DateTime?) ?? (apiGroup?.lastActiveAt as DateTime?),
  );
}

/// 获取第一个非空非空白的字符串
String? _firstNonEmpty(List<String?> values) {
  for (final value in values) {
    if (value != null && value.trim().isNotEmpty) {
      return value;
    }
  }
  return null;
}

/// 将业务角色字符串转换为 GroupRole
///
/// 业务角色映射：
/// - admin → GroupRole.admin
/// - owner → GroupRole.owner
/// - 其他 → GroupRole.member
GroupRole _parseBusinessRole(String? businessRole) {
  if (businessRole == null || businessRole.isEmpty) {
    return GroupRole.member;
  }
  switch (businessRole.toLowerCase()) {
    case 'owner':
      return GroupRole.owner;
    case 'admin':
      return GroupRole.admin;
    default:
      return GroupRole.member;
  }
}

// ===========================================================================
// 便捷访问 Provider
// ===========================================================================

/// 群名称 Provider（同步访问）
///
/// 用于 Widget 构建时快速获取群名，避免 async/await
///
/// ```dart
/// final groupName = ref.watch(groupNameProvider(groupBareJid));
/// return Text(groupName ?? '群聊');
/// ```
final groupNameProvider = Provider.family<String?, String>((ref, groupBareJid) {
  final groupInfo = ref.watch(unifiedGroupInfoProvider(groupBareJid));
  return groupInfo.valueOrNull?.name;
});

/// 我的群角色 Provider（同步访问）
///
/// 用于权限判断时快速获取角色
///
/// ```dart
/// final myRole = ref.watch(myGroupRoleProvider(groupBareJid));
/// if (myRole.isAdmin) {
///   // 显示管理功能
/// }
/// ```
final myGroupRoleProvider = Provider.family<GroupRole, String>((ref, groupBareJid) {
  final groupInfo = ref.watch(unifiedGroupInfoProvider(groupBareJid));
  return groupInfo.valueOrNull?.myRole ?? GroupRole.member;
});

/// 是否为班级群 Provider（同步访问）
///
/// ```dart
/// final isClassGroup = ref.watch(isClassGroupProvider(groupBareJid));
/// if (isClassGroup) {
///   // 显示班级相关功能
/// }
/// ```
final isClassGroupProvider = Provider.family<bool, String>((ref, groupBareJid) {
  final groupInfo = ref.watch(unifiedGroupInfoProvider(groupBareJid));
  return groupInfo.valueOrNull?.isClassGroup ?? false;
});

/// 班级 ID Provider（同步访问）
///
/// ```dart
/// final classId = ref.watch(groupClassIdProvider(groupBareJid));
/// if (classId != null) {
///   // 调用班级相关 API
/// }
/// ```
final groupClassIdProvider = Provider.family<int?, String>((ref, groupBareJid) {
  final groupInfo = ref.watch(unifiedGroupInfoProvider(groupBareJid));
  return groupInfo.valueOrNull?.classId;
});
