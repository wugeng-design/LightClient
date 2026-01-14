/// 群组操作 API 请求参数
///
/// 用于 v2 API: /api/v2/im/conversations

/// 创建群组参数
///
/// API: POST /api/v2/im/conversations
class CreateGroupParams {
  const CreateGroupParams({
    required this.name,
    this.memberUserIds = const [],
    this.description,
  });

  /// 群名称
  final String name;

  /// 初始成员的用户 ID 列表（业务系统 ID）
  final List<int> memberUserIds;

  /// 群描述（可选）
  final String? description;
}

/// 退出群组参数
///
/// API: POST /api/v2/im/conversations/{conversationId}/quit
class QuitGroupParams {
  const QuitGroupParams({
    required this.conversationId,
  });

  /// 会话业务 ID（路径参数）
  final String conversationId;
}

/// 解散群组参数
///
/// API: DELETE /api/v2/im/conversations/{conversationId}
class DisbandGroupParams {
  const DisbandGroupParams({
    required this.conversationId,
    this.reason,
  });

  /// 会话业务 ID（路径参数）
  final String conversationId;

  /// 解散原因（可选）
  final String? reason;
}

/// 更新群名称参数
///
/// API: PUT /api/v2/im/conversations/{conversationId}
class UpdateGroupNameParams {
  const UpdateGroupNameParams({
    required this.conversationId,
    required this.name,
  });

  /// 会话业务 ID（路径参数）
  final String conversationId;

  /// 新群名称
  final String name;
}

/// 设置群公告参数
///
/// API: PUT /api/v2/im/conversations/{conversationId}
class SetAnnouncementParams {
  const SetAnnouncementParams({
    required this.conversationId,
    required this.announcement,
  });

  /// 会话业务 ID（路径参数）
  final String conversationId;

  /// 群公告内容
  final String announcement;
}

/// 设置全员禁言参数
///
/// API: PUT /api/v2/im/conversations/{conversationId}/mute-all
class SetMuteAllParams {
  const SetMuteAllParams({
    required this.conversationId,
    required this.muteAll,
  });

  /// 会话业务 ID（路径参数）
  final String conversationId;

  /// 是否全员禁言
  final bool muteAll;
}

/// 修改我的群内昵称参数
///
/// API: PUT /api/v2/im/conversations/{conversationId}/my-nickname
class UpdateMyNicknameParams {
  const UpdateMyNicknameParams({
    required this.conversationId,
    required this.nickname,
  });

  /// 会话业务 ID（路径参数）
  final String conversationId;

  /// 新昵称
  final String nickname;
}

/// 转让群主参数
///
/// API: PUT /api/v2/im/conversations/{conversationId}/transfer
class TransferOwnerParams {
  const TransferOwnerParams({
    required this.conversationId,
    required this.newOwnerUserId,
  });

  /// 会话业务 ID（路径参数）
  final String conversationId;

  /// 新群主的用户 ID（业务系统 ID）
  final int newOwnerUserId;
}
