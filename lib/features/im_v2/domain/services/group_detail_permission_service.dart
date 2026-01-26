/// 群详情页权限服务
///
/// 将 [GroupDetailPage] 中散落的权限判断逻辑提取到独立服务中，
/// 消除页面对 [DataSourceMode] 的直接依赖。
///
/// 设计原则：
/// - 纯函数：输入 [GroupDetailPermissionContext]，输出 [GroupDetailPermission]
/// - 无副作用：不访问数据库、不调用 API
/// - 可测试：易于单元测试
///
/// 权限判断规则：
/// - 班级群：禁用所有成员管理和群操作
/// - 公告群：禁用所有成员管理和群操作
/// - 社区群：禁用所有成员管理和群操作（通过社区管理）
/// - hybridClassId 模式：服务器不支持群管理操作，禁用建群/成员管理/群设置
/// - apiIncremental 模式：使用业务管理员身份，支持完整群管理功能
///
/// @see GroupDetailPermissionProvider Provider 集成
/// @see PermissionService 业务管理操作权限（异步）
/// @see ConversationPermission 聊天页 UI 权限（同步）
library;

import '../../data/features/conversations/datasources/data_source_mode.dart';
import '../entities/group.dart' show GroupRole;

/// 群详情权限上下文（输入）
///
/// 封装所有影响权限判断的因素，作为 [GroupDetailPermissionService.evaluate] 的输入。
class GroupDetailPermissionContext {
  const GroupDetailPermissionContext({
    required this.mode,
    required this.classId,
    required this.isCommunityGroup,
    required this.isAnnouncementGroup,
    required this.isBusinessAdmin,
    required this.xmppRole,
  });

  /// 当前数据源模式
  final DataSourceMode mode;

  /// 班级 ID（非 null 表示班级群）
  final int? classId;

  /// 是否为社区群（communityId != null）
  final bool isCommunityGroup;

  /// 是否为公告群（type=2）
  final bool isAnnouncementGroup;

  /// 是否为业务管理员
  final bool isBusinessAdmin;

  /// XMPP 群角色
  final GroupRole xmppRole;

  /// 是否为班级群
  bool get isClassGroup => classId != null;

  @override
  String toString() => 'GroupDetailPermissionContext('
      'mode: $mode, '
      'classId: $classId, '
      'isCommunityGroup: $isCommunityGroup, '
      'isAnnouncementGroup: $isAnnouncementGroup, '
      'isBusinessAdmin: $isBusinessAdmin, '
      'xmppRole: $xmppRole)';
}

/// 群详情权限结果（输出）
///
/// 包含所有群详情页需要的权限判断结果。
class GroupDetailPermission {
  const GroupDetailPermission({
    required this.canManageMembers,
    required this.canViewMemberDetails,
    required this.canShowGroupActions,
    required this.canDisbandGroup,
    required this.canRefresh,
    required this.canSendAnnouncement,
  });

  /// 默认权限（全部禁用）
  static const GroupDetailPermission none = GroupDetailPermission(
    canManageMembers: false,
    canViewMemberDetails: false,
    canShowGroupActions: false,
    canDisbandGroup: false,
    canRefresh: false,
    canSendAnnouncement: false,
  );

  /// 是否可以管理群成员（添加/删除）
  ///
  /// 规则：
  /// - 班级群：false（通过后台管理）
  /// - 公告群：false（不允许成员管理）
  /// - 社区群：false（通过社区管理）
  /// - hybridClassId：false（服务器不支持）
  /// - apiIncremental：XMPP 群主/管理员 或 业务管理员
  final bool canManageMembers;

  /// 是否可以查看成员详情（点击头像进入详情页）
  ///
  /// 规则：XMPP 群主/管理员 或 业务管理员可查看成员详情
  final bool canViewMemberDetails;

  /// 是否显示群操作按钮（退出/解散）
  ///
  /// 规则：
  /// - 班级群：false
  /// - 公告群：false
  /// - 社区群：false（通过社区管理）
  /// - hybridClassId：false（服务器不支持）
  /// - apiIncremental：true（所有人可退出）
  final bool canShowGroupActions;

  /// 是否可以解散群
  ///
  /// 规则：
  /// - 班级群：false
  /// - 公告群：false
  /// - 社区群：false（通过社区管理）
  /// - hybridClassId：false（服务器不支持）
  /// - apiIncremental：isBusinessAdmin
  final bool canDisbandGroup;

  /// 是否支持下拉刷新
  ///
  /// 规则：apiIncremental 模式或班级群
  final bool canRefresh;

  /// 是否可以发送群公告
  ///
  /// 规则：业务管理员（isBusinessAdmin）可发送
  final bool canSendAnnouncement;

  @override
  String toString() => 'GroupDetailPermission('
      'canManageMembers: $canManageMembers, '
      'canViewMemberDetails: $canViewMemberDetails, '
      'canShowGroupActions: $canShowGroupActions, '
      'canDisbandGroup: $canDisbandGroup, '
      'canRefresh: $canRefresh)';
}

/// 群详情权限服务
///
/// 纯函数实现，根据上下文计算权限结果。
///
/// 使用方式：
/// ```dart
/// final service = GroupDetailPermissionService();
/// final context = GroupDetailPermissionContext(...);
/// final permission = service.evaluate(context);
///
/// if (permission.canManageMembers) {
///   // 显示管理成员按钮
/// }
/// ```
class GroupDetailPermissionService {
  const GroupDetailPermissionService();

  /// 计算群详情权限
  ///
  /// [context] 权限判断上下文
  /// 返回计算后的权限结果
  GroupDetailPermission evaluate(GroupDetailPermissionContext context) {
    return GroupDetailPermission(
      canManageMembers: _canManageMembers(context),
      canViewMemberDetails: _canViewMemberDetails(context),
      canShowGroupActions: _canShowGroupActions(context),
      canDisbandGroup: _canDisbandGroup(context),
      canRefresh: _canRefresh(context),
      canSendAnnouncement: _canSendAnnouncement(context),
    );
  }

  /// 判断是否可以管理群成员（添加/删除）
  ///
  /// 规则：XMPP 群主/管理员 或 业务管理员可管理，且不适用于特殊群类型
  bool _canManageMembers(GroupDetailPermissionContext ctx) {
    // 班级群：不允许在 App 中管理
    if (ctx.isClassGroup) return false;
    // 公告群：不允许管理成员
    if (ctx.isAnnouncementGroup) return false;
    // 社区群：不允许管理成员（通过社区管理）
    if (ctx.isCommunityGroup) return false;

    // XMPP 群主/管理员 或 业务管理员可管理成员
    final isXmppOwnerOrAdmin = ctx.xmppRole.isOwner || ctx.xmppRole.isAdmin;
    final hasPermission = isXmppOwnerOrAdmin || ctx.isBusinessAdmin;
    if (!hasPermission) return false;

    return switch (ctx.mode) {
      // apiIncremental 模式：有权限者可管理
      DataSourceMode.apiIncremental => true,
      // hybridClassId 模式：服务器不支持群成员管理
      DataSourceMode.hybridClassId => false,
    };
  }

  /// 判断是否可以查看成员详情
  ///
  /// 规则：XMPP 群主/管理员 或 业务管理员可点击成员头像进入详情页
  bool _canViewMemberDetails(GroupDetailPermissionContext ctx) {
    return ctx.xmppRole.isOwner || ctx.xmppRole.isAdmin || ctx.isBusinessAdmin;
  }

  /// 判断是否显示群操作按钮
  bool _canShowGroupActions(GroupDetailPermissionContext ctx) {
    // 班级群：不允许在 App 中退出/解散
    if (ctx.isClassGroup) return false;
    // 公告群：不允许退出/解散
    if (ctx.isAnnouncementGroup) return false;
    // 社区群：不允许退出/解散（通过社区管理）
    if (ctx.isCommunityGroup) return false;

    return switch (ctx.mode) {
      // apiIncremental 模式：普通群始终显示操作按钮（所有人可退出）
      DataSourceMode.apiIncremental => true,
      // hybridClassId 模式：服务器不支持群操作
      DataSourceMode.hybridClassId => false,
    };
  }

  /// 判断是否可以解散群
  bool _canDisbandGroup(GroupDetailPermissionContext ctx) {
    // 班级群/公告群/社区群：不允许解散
    if (ctx.isClassGroup) return false;
    if (ctx.isAnnouncementGroup) return false;
    if (ctx.isCommunityGroup) return false;

    return switch (ctx.mode) {
      // apiIncremental 模式：业务管理员可解散
      DataSourceMode.apiIncremental => ctx.isBusinessAdmin,
      // hybridClassId 模式：服务器不支持解散群
      DataSourceMode.hybridClassId => false,
    };
  }

  /// 判断是否支持下拉刷新
  bool _canRefresh(GroupDetailPermissionContext ctx) {
    // apiIncremental 模式或班级群支持下拉刷新
    return ctx.mode == DataSourceMode.apiIncremental || ctx.isClassGroup;
  }

  /// 判断是否可以发送群公告
  ///
  /// 规则：业务管理员（isBusinessAdmin）可发送
  bool _canSendAnnouncement(GroupDetailPermissionContext ctx) {
    // 仅业务管理员可发送
    return ctx.isBusinessAdmin;
  }
}
