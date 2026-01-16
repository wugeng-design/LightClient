/// 群成员 API 请求参数
///
/// 用于 v2 API: /api/v2/im/conversations/:id/members

/// 获取群成员参数
///
/// API: GET /api/v2/im/conversations/:conversationId/members
class GetMembersParams {
  const GetMembersParams({
    required this.conversationId,
    this.version,
    this.page = 1,
    this.pageSize = 20,
  });

  /// 会话业务 ID（路径参数）
  final String conversationId;

  /// 版本号（用于增量同步，null 返回全量）
  final int? version;

  /// 页码（默认 1）
  final int page;

  /// 每页数量（默认 20）
  final int pageSize;
}

/// 邀请成员参数
///
/// API: POST /api/v2/im/conversations/:conversationId/members
class InviteMembersParams {
  const InviteMembersParams({
    required this.conversationId,
    required this.userIds,
  });

  /// 会话业务 ID（路径参数）
  final String conversationId;

  /// 要邀请的用户 ID 列表（业务系统 ID）
  final List<int> userIds;
}

/// 移除成员参数
///
/// API: DELETE /api/v2/im/conversations/:conversationId/members/:userId
class RemoveMemberParams {
  const RemoveMemberParams({
    required this.conversationId,
    required this.userId,
    this.reason,
  });

  /// 会话业务 ID（路径参数）
  final String conversationId;

  /// 要移除的用户 ID（业务系统 ID）
  final int userId;

  /// 移除原因（可选）
  final String? reason;
}

/// 批量移除成员参数
///
/// API: DELETE /api/v2/im/conversations/:conversationId/members/batch
class RemoveMembersBatchParams {
  const RemoveMembersBatchParams({
    required this.conversationId,
    required this.userIds,
  });

  /// 会话业务 ID（路径参数）
  final String conversationId;

  /// 要移除的用户 ID 列表（1-100个）
  final List<int> userIds;
}

/// 设置成员角色参数
///
/// API: PUT /api/v2/im/conversations/:conversationId/members/:userId/role
class SetMemberRoleParams {
  const SetMemberRoleParams({
    required this.conversationId,
    required this.userId,
    required this.role,
  });

  /// 会话业务 ID（路径参数）
  final String conversationId;

  /// 用户 ID（业务系统 ID）
  final int userId;

  /// 角色（0=普通成员, 1=管理员, 2=群主）
  final int role;
}

/// 禁言成员参数
///
/// API: PUT /api/v2/im/conversations/:conversationId/members/:userId/mute
class MuteMemberParams {
  const MuteMemberParams({
    required this.conversationId,
    required this.userId,
    required this.muted,
    this.duration,
  });

  /// 会话业务 ID（路径参数）
  final String conversationId;

  /// 用户 ID（业务系统 ID）
  final int userId;

  /// 是否禁言
  final bool muted;

  /// 禁言时长（秒，可选）
  final int? duration;
}
