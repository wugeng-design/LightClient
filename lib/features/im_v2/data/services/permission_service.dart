/// 权限服务接口
///
/// **职责：业务管理操作权限**
///
/// 用于判断用户是否有权执行群管理操作，需要异步查询数据库。
///
/// 适用场景：
/// - 发起单聊（班级群内点击成员头像）
/// - 群管理（修改群信息、解散群）
/// - 成员管理（添加/移除成员、修改角色）
/// - 群状态检查（frozen/hidden）
///
/// 重要：权限判断使用业务角色（BusinessRole），**不使用 XMPP affiliation**
/// - 老师不一定是群管理员
/// - 权限由业务系统决定
///
/// 与 [ConversationPermission] 的区别：
/// - 本服务：异步查询数据库，用于业务管理操作
/// - ConversationPermission：同步读取 DTO 字段，用于聊天页 UI 渲染
///
/// @see ConversationPermission 聊天页 UI 权限（输入栏显示、禁言提示）
library;

import '../models/business_role.dart';

/// 权限服务接口
///
/// 职责：
/// - 查询用户在群中的业务角色
/// - 判断用户是否有权执行特定操作
abstract class PermissionService {
  /// 获取当前用户在群中的业务角色
  ///
  /// [roomBareJid] 群组 JID
  /// 返回业务角色，默认 member
  Future<BusinessRole> getMyRole(String roomBareJid);

  /// 检查是否可以发起单聊
  ///
  /// 规则：仅管理员可与其他成员发起单聊
  ///
  /// [roomBareJid] 群组 JID
  Future<bool> canStartDirectChat(String roomBareJid);

  /// 检查是否可以管理群
  ///
  /// 包括：修改群信息、解散群等
  ///
  /// [roomBareJid] 群组 JID
  Future<bool> canManageGroup(String roomBareJid);

  /// 检查是否可以管理成员
  ///
  /// 包括：添加/移除成员、修改成员角色
  ///
  /// [roomBareJid] 群组 JID
  Future<bool> canManageMembers(String roomBareJid);

  /// 检查是否可以发送消息
  ///
  /// 活跃群成员都可以发送消息
  ///
  /// [roomBareJid] 群组 JID
  Future<bool> canSendMessage(String roomBareJid);

  /// 检查是否可以查看成员列表
  ///
  /// 所有群成员都可以查看
  ///
  /// [roomBareJid] 群组 JID
  Future<bool> canViewMembers(String roomBareJid);
}

/// 权限检查结果
class PermissionCheckResult {
  /// 是否有权限
  final bool allowed;

  /// 拒绝原因（allowed=false 时有值）
  final String? denyReason;

  /// 需要的最低角色
  final BusinessRole? requiredRole;

  const PermissionCheckResult({
    required this.allowed,
    this.denyReason,
    this.requiredRole,
  });

  /// 允许
  const PermissionCheckResult.allow()
      : allowed = true,
        denyReason = null,
        requiredRole = null;

  /// 拒绝
  const PermissionCheckResult.deny(String reason, {BusinessRole? required})
      : allowed = false,
        denyReason = reason,
        requiredRole = required;

  @override
  String toString() {
    if (allowed) return 'PermissionCheckResult.allow';
    return 'PermissionCheckResult.deny($denyReason)';
  }
}
