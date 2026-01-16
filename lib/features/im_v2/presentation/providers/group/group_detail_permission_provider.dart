/// 群详情权限 Provider
///
/// 为 [GroupDetailPage] 提供响应式权限判断。
///
/// 设计：
/// - [groupDetailPermissionServiceProvider]：单例服务实例
/// - [isAnnouncementGroupProvider]：异步获取公告群状态
/// - [groupDetailPermissionProvider]：根据群 JID 获取权限结果
///
/// 使用方式：
/// ```dart
/// final permission = ref.watch(groupDetailPermissionProvider(
///   GroupDetailPermissionParams(
///     groupBareJid: widget.groupBareJid,
///     classId: widget.classId,
///   ),
/// ));
///
/// if (permission?.canManageMembers == true) {
///   // 显示管理成员按钮
/// }
/// ```
///
/// @see GroupDetailPermissionService 权限服务实现
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../features/auth/presentation/providers/auth_provider.dart';
import '../../../core/utils/jid_helper.dart';
import '../../../data/features/conversations/datasources/conversation_list_data_source_provider.dart'
    show conversationListDataSourceModeProvider, conversationApiDatasourceProvider;
import '../../../data/features/conversations/datasources/data_source_mode.dart';
import '../../../domain/entities/group.dart' show GroupRole;
import '../../../domain/services/group_detail_permission_service.dart';
export '../../../domain/services/group_detail_permission_service.dart'
    show GroupDetailPermission, GroupDetailPermissionContext;
import 'unified_group_info_provider.dart';

// ===========================================================================
// 参数类
// ===========================================================================

/// 群详情权限参数
///
/// 用于 [groupDetailPermissionProvider] 的 family 参数。
class GroupDetailPermissionParams {
  const GroupDetailPermissionParams({
    required this.groupBareJid,
    this.classId,
  });

  /// 群组 JID
  final String groupBareJid;

  /// 班级 ID（可选，用于识别班级群）
  final int? classId;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GroupDetailPermissionParams &&
          runtimeType == other.runtimeType &&
          groupBareJid == other.groupBareJid &&
          classId == other.classId;

  @override
  int get hashCode => Object.hash(groupBareJid, classId);

  @override
  String toString() =>
      'GroupDetailPermissionParams(groupBareJid: $groupBareJid, classId: $classId)';
}

// ===========================================================================
// Service Provider
// ===========================================================================

/// 群详情权限服务 Provider
///
/// 提供单例 [GroupDetailPermissionService] 实例。
final groupDetailPermissionServiceProvider =
    Provider<GroupDetailPermissionService>((ref) {
  return const GroupDetailPermissionService();
});

// ===========================================================================
// Async Data Providers
// ===========================================================================

/// 公告群状态 Provider
///
/// 异步从 API 获取会话类型，判断是否为公告群。
///
/// 规则：
/// - 仅 apiIncremental 模式需要从 API 获取
/// - 其他模式返回 false（不支持公告群判断）
/// - 获取失败返回 false（安全降级）
///
/// 使用方式：
/// ```dart
/// final isAnnouncementAsync = ref.watch(isAnnouncementGroupProvider(groupBareJid));
/// final isAnnouncement = isAnnouncementAsync.valueOrNull ?? false;
/// ```
final isAnnouncementGroupProvider =
    FutureProvider.family<bool, String>((ref, groupBareJid) async {
  final mode = ref.watch(conversationListDataSourceModeProvider);

  // 仅 apiIncremental 模式支持公告群判断
  if (mode != DataSourceMode.apiIncremental) {
    return false;
  }

  try {
    final apiDatasource = ref.read(conversationApiDatasourceProvider);
    final normalizedJid = JidHelper.normalizeBareJid(groupBareJid);
    final conversation = await apiDatasource.getConversationByJid(normalizedJid);
    return conversation?.isAnnouncementGroup ?? false;
  } catch (e) {
    // 获取失败，安全降级为非公告群
    return false;
  }
});

// ===========================================================================
// Permission Context Provider
// ===========================================================================

/// 群详情权限上下文 Provider
///
/// 聚合所有权限判断所需的上下文数据。
///
/// 返回 null 的情况：
/// - 公告群状态还在加载中
/// - 群信息还在加载中
///
/// 使用方式：
/// ```dart
/// final context = ref.watch(groupDetailPermissionContextProvider(params));
/// if (context == null) {
///   // 数据加载中
///   return LoadingWidget();
/// }
/// ```
final groupDetailPermissionContextProvider = Provider.family<
    GroupDetailPermissionContext?, GroupDetailPermissionParams>((ref, params) {
  // 获取数据源模式
  final mode = ref.watch(conversationListDataSourceModeProvider);

  // 获取认证状态（业务管理员判断）
  final authState = ref.watch(authProvider);
  final isBusinessAdmin = authState.user?.isAdmin ?? false;

  // ⭐ 使用统一群信息 Provider 获取角色和 classId
  final unifiedGroup = ref.watch(unifiedGroupInfoProvider(params.groupBareJid)).valueOrNull;
  final xmppRole = unifiedGroup?.myRole ?? GroupRole.member;

  // ⭐ 优先使用统一 Provider 中的 classId
  final effectiveClassId = unifiedGroup?.classId ?? params.classId;

  // 获取公告群状态（异步）
  final isAnnouncementAsync =
      ref.watch(isAnnouncementGroupProvider(params.groupBareJid));

  // 等待异步数据加载完成
  if (!isAnnouncementAsync.hasValue) {
    return null;
  }

  return GroupDetailPermissionContext(
    mode: mode,
    classId: effectiveClassId,
    isCommunityGroup: unifiedGroup?.isCommunityGroup ?? false,
    isAnnouncementGroup: isAnnouncementAsync.valueOrNull ?? false,
    isBusinessAdmin: isBusinessAdmin,
    xmppRole: xmppRole,
  );
});

// ===========================================================================
// Permission Result Provider
// ===========================================================================

/// 群详情权限 Provider
///
/// 根据群 JID 和班级 ID 获取权限判断结果。
///
/// 返回 null 的情况：
/// - 上下文数据还在加载中
///
/// 使用方式：
/// ```dart
/// final permission = ref.watch(groupDetailPermissionProvider(
///   GroupDetailPermissionParams(
///     groupBareJid: widget.groupBareJid,
///     classId: widget.classId,
///   ),
/// ));
///
/// // 使用权限结果
/// if (permission?.canManageMembers == true) {
///   // 显示管理成员按钮
/// }
///
/// if (permission?.canShowGroupActions == true) {
///   // 显示群操作区域
/// }
/// ```
final groupDetailPermissionProvider =
    Provider.family<GroupDetailPermission?, GroupDetailPermissionParams>(
        (ref, params) {
  // 获取权限上下文
  final context = ref.watch(groupDetailPermissionContextProvider(params));

  // 上下文未就绪，返回 null
  if (context == null) {
    return null;
  }

  // 计算权限
  final service = ref.watch(groupDetailPermissionServiceProvider);
  return service.evaluate(context);
});
