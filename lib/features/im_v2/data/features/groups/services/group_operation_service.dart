import '../../conversations/datasources/data_source_mode.dart';

/// 群管理操作服务抽象接口
///
/// 提供统一的群管理操作接口，支持两种数据源模式：
/// - hybridClassId: 生产/预发环境，服务器不支持群管理操作
/// - apiIncremental: 开发环境，支持完整群管理功能
///
/// 使用场景（仅 apiIncremental 模式支持）：
/// - 创建群组
/// - 邀请/移除成员
/// - 修改群信息
/// - 设置成员角色
/// - 解散/退出群组
///
/// 使用方式：
/// ```dart
/// final service = ref.watch(groupOperationServiceProvider);
/// final result = await service.createGroup(
///   name: '测试群',
///   memberJids: ['user1@example.com'],
/// );
/// ```
abstract class GroupOperationService {
  /// 数据源模式
  DataSourceMode get mode;

  // ===========================================================================
  // 群组生命周期
  // ===========================================================================

  /// 创建群组
  ///
  /// [name] 群名称
  /// [memberJids] 初始成员 bareJid 列表（XMPP 模式使用）
  /// [memberUserIds] 初始成员 userId 列表（API 模式使用）
  /// [description] 群描述（可选）
  ///
  /// 注意：API 模式优先使用 memberUserIds，XMPP 模式使用 memberJids
  ///
  /// 返回创建结果，包含 roomBareJid
  Future<CreateGroupResult> createGroup({
    required String name,
    List<String> memberJids = const [],
    List<int> memberUserIds = const [],
    String? description,
  });

  /// 加入群组
  ///
  /// [roomBareJid] 群 JID
  /// [nickname] 在群内的昵称
  /// [password] 群密码（如果需要）
  Future<JoinGroupResult> joinGroup({
    required String roomBareJid,
    required String nickname,
    String? password,
  });

  /// 退出群组
  ///
  /// [roomBareJid] 群 JID
  ///
  /// 注意：群主不能直接退出，需要先转让或解散
  Future<LeaveGroupResult> leaveGroup(String roomBareJid);

  /// 解散群组
  ///
  /// [roomBareJid] 群 JID
  /// [reason] 解散原因（可选）
  ///
  /// 仅群主可执行
  Future<DisbandGroupResult> disbandGroup(String roomBareJid, {String? reason});

  // ===========================================================================
  // 成员管理
  // ===========================================================================

  /// 邀请成员
  ///
  /// [roomBareJid] 群 JID
  /// [memberJids] 要邀请的成员 bareJid 列表（XMPP 模式使用）
  /// [memberUserIds] 要邀请的成员 userId 列表（API 模式使用）
  /// [reason] 邀请原因（可选）
  ///
  /// 注意：API 模式优先使用 memberUserIds，XMPP 模式使用 memberJids
  Future<InviteMembersResult> inviteMembers({
    required String roomBareJid,
    List<String> memberJids = const [],
    List<int> memberUserIds = const [],
    String? reason,
  });

  /// 移除成员
  ///
  /// [roomBareJid] 群 JID
  /// [memberJid] 要移除的成员 bareJid
  /// [memberUserId] 成员的数字用户 ID（API 模式优先使用）
  /// [reason] 移除原因（可选）
  ///
  /// 注意：不能移除群主，管理员只能移除普通成员
  /// API 模式优先使用 memberUserId，XMPP 模式使用 memberJid
  Future<RemoveMemberResult> removeMember({
    required String roomBareJid,
    required String memberJid,
    int? memberUserId,
    String? reason,
  });

  /// 批量移除成员
  ///
  /// [roomBareJid] 群 JID
  /// [memberUserIds] 要移除的成员 userId 列表（1-100个）
  ///
  /// 注意：一次最多移除 100 个成员
  /// 成员不存在时自动跳过，不影响其他成员删除
  Future<RemoveMembersBatchResult> removeMembersBatch({
    required String roomBareJid,
    required List<int> memberUserIds,
  });

  /// 设置成员角色
  ///
  /// [roomBareJid] 群 JID
  /// [memberJid] 成员 bareJid
  /// [memberUserId] 成员的数字用户 ID（API 模式优先使用）
  /// [role] 目标角色
  ///
  /// 注意：只有群主可以设置管理员
  /// API 模式优先使用 memberUserId，XMPP 模式使用 memberJid
  Future<SetMemberRoleResult> setMemberRole({
    required String roomBareJid,
    required String memberJid,
    int? memberUserId,
    required GroupMemberRole role,
  });

  /// 转让群主
  ///
  /// [roomBareJid] 群 JID
  /// [newOwnerJid] 新群主 bareJid
  /// [newOwnerUserId] 新群主的数字用户 ID（API 模式优先使用）
  ///
  /// 仅群主可执行，转让后原群主变为管理员
  /// API 模式优先使用 newOwnerUserId，XMPP 模式使用 newOwnerJid
  Future<TransferOwnerResult> transferOwner({
    required String roomBareJid,
    required String newOwnerJid,
    int? newOwnerUserId,
  });

  // ===========================================================================
  // 群信息修改
  // ===========================================================================

  /// 修改群名称
  ///
  /// [roomBareJid] 群 JID
  /// [newName] 新名称
  Future<UpdateGroupResult> updateGroupName({
    required String roomBareJid,
    required String newName,
  });

  /// 设置群公告
  ///
  /// [roomBareJid] 群 JID
  /// [announcement] 公告内容（空字符串表示清除）
  Future<UpdateGroupResult> setAnnouncement({
    required String roomBareJid,
    required String announcement,
  });

  /// 发送群公告
  ///
  /// [roomBareJid] 群 JID
  /// [title] 公告标题（最大100字符）
  /// [content] 公告内容（最大5000字符）
  ///
  /// 发送后会向群内发送通知消息
  Future<SendAnnouncementResult> sendAnnouncement({
    required String roomBareJid,
    required String title,
    required String content,
  });

  /// 设置全员禁言
  ///
  /// [roomBareJid] 群 JID
  /// [muteAll] 是否全员禁言
  ///
  /// 仅管理员可执行
  Future<UpdateGroupResult> setMuteAll({
    required String roomBareJid,
    required bool muteAll,
  });

  /// 禁言成员
  ///
  /// [roomBareJid] 群 JID
  /// [memberJid] 成员 bareJid
  /// [memberUserId] 成员的数字用户 ID（API 模式优先使用）
  /// [muted] 是否禁言
  /// [duration] 禁言时长（秒），0 表示永久
  ///
  /// 仅管理员可执行
  /// API 模式优先使用 memberUserId，XMPP 模式使用 memberJid
  Future<UpdateGroupResult> muteMember({
    required String roomBareJid,
    required String memberJid,
    int? memberUserId,
    required bool muted,
    int? duration,
  });

  /// 修改群内昵称
  ///
  /// [roomBareJid] 群 JID
  /// [nickname] 新昵称
  Future<UpdateGroupResult> updateMyNickname({
    required String roomBareJid,
    required String nickname,
  });

  // ===========================================================================
  // 生命周期
  // ===========================================================================

  /// 释放资源
  void dispose();
}

// ===========================================================================
// 结果类型
// ===========================================================================

/// 群管理操作的成员角色
///
/// 专用于群管理操作（设置角色、转让群主等），映射为 API 字符串值：
/// - owner → 'owner'
/// - admin → 'admin'
/// - member → 'member'
/// - visitor → 'visitor'
///
/// **与 MemberRole 的区别**：
///
/// | 枚举 | 位置 | 用途 | 值类型 |
/// |------|------|------|--------|
/// | MemberRole | conversation_dto.dart | API 响应解析 (myRole) | int (0/1/2) |
/// | GroupMemberRole | 本文件 | 群管理操作 | 字符串 |
///
/// 两者分开定义的原因：
/// 1. MemberRole 用于解析 API 返回的 myRole 字段（int 类型）
/// 2. GroupMemberRole 用于群管理 API 请求（字符串类型）
/// 3. GroupMemberRole 多了 visitor 角色（MemberRole 没有）
/// 4. 避免 features.dart 导出时的 ambiguous_export 冲突
enum GroupMemberRole {
  /// 群主
  owner,

  /// 管理员
  admin,

  /// 普通成员
  member,

  /// 访客（只能看不能发言）
  visitor,
}

/// 操作结果基类
abstract class GroupOperationResult {
  const GroupOperationResult({
    required this.success,
    this.errorCode,
    this.errorMessage,
  });

  /// 是否成功
  final bool success;

  /// 错误码（失败时）
  final String? errorCode;

  /// 错误信息（失败时）
  final String? errorMessage;
}

/// 创建群结果
class CreateGroupResult extends GroupOperationResult {
  const CreateGroupResult({
    required super.success,
    super.errorCode,
    super.errorMessage,
    this.roomBareJid,
    this.conversationId,
  });

  /// 创建的群 JID（XMPP 模式）
  final String? roomBareJid;

  /// 创建的会话 ID（API 模式）
  final String? conversationId;

  factory CreateGroupResult.success({
    required String roomBareJid,
    String? conversationId,
  }) {
    return CreateGroupResult(
      success: true,
      roomBareJid: roomBareJid,
      conversationId: conversationId,
    );
  }

  factory CreateGroupResult.failure({
    required String errorCode,
    required String errorMessage,
  }) {
    return CreateGroupResult(
      success: false,
      errorCode: errorCode,
      errorMessage: errorMessage,
    );
  }
}

/// 加入群结果
class JoinGroupResult extends GroupOperationResult {
  const JoinGroupResult({
    required super.success,
    super.errorCode,
    super.errorMessage,
  });

  factory JoinGroupResult.success() {
    return const JoinGroupResult(success: true);
  }

  factory JoinGroupResult.failure({
    required String errorCode,
    required String errorMessage,
  }) {
    return JoinGroupResult(
      success: false,
      errorCode: errorCode,
      errorMessage: errorMessage,
    );
  }
}

/// 退出群结果
class LeaveGroupResult extends GroupOperationResult {
  const LeaveGroupResult({
    required super.success,
    super.errorCode,
    super.errorMessage,
  });

  factory LeaveGroupResult.success() {
    return const LeaveGroupResult(success: true);
  }

  factory LeaveGroupResult.failure({
    required String errorCode,
    required String errorMessage,
  }) {
    return LeaveGroupResult(
      success: false,
      errorCode: errorCode,
      errorMessage: errorMessage,
    );
  }
}

/// 解散群结果
class DisbandGroupResult extends GroupOperationResult {
  const DisbandGroupResult({
    required super.success,
    super.errorCode,
    super.errorMessage,
  });

  factory DisbandGroupResult.success() {
    return const DisbandGroupResult(success: true);
  }

  factory DisbandGroupResult.failure({
    required String errorCode,
    required String errorMessage,
  }) {
    return DisbandGroupResult(
      success: false,
      errorCode: errorCode,
      errorMessage: errorMessage,
    );
  }
}

/// 邀请成员结果
class InviteMembersResult extends GroupOperationResult {
  const InviteMembersResult({
    required super.success,
    super.errorCode,
    super.errorMessage,
    this.invitedCount = 0,
    this.failedJids = const [],
  });

  /// 成功邀请的数量
  final int invitedCount;

  /// 邀请失败的 JID 列表
  final List<String> failedJids;

  factory InviteMembersResult.success({
    required int invitedCount,
    List<String> failedJids = const [],
  }) {
    return InviteMembersResult(
      success: true,
      invitedCount: invitedCount,
      failedJids: failedJids,
    );
  }

  factory InviteMembersResult.failure({
    required String errorCode,
    required String errorMessage,
  }) {
    return InviteMembersResult(
      success: false,
      errorCode: errorCode,
      errorMessage: errorMessage,
    );
  }
}

/// 移除成员结果
class RemoveMemberResult extends GroupOperationResult {
  const RemoveMemberResult({
    required super.success,
    super.errorCode,
    super.errorMessage,
  });

  factory RemoveMemberResult.success() {
    return const RemoveMemberResult(success: true);
  }

  factory RemoveMemberResult.failure({
    required String errorCode,
    required String errorMessage,
  }) {
    return RemoveMemberResult(
      success: false,
      errorCode: errorCode,
      errorMessage: errorMessage,
    );
  }
}

/// 批量移除成员结果
class RemoveMembersBatchResult extends GroupOperationResult {
  const RemoveMembersBatchResult({
    required super.success,
    super.errorCode,
    super.errorMessage,
  });

  factory RemoveMembersBatchResult.success() {
    return const RemoveMembersBatchResult(success: true);
  }

  factory RemoveMembersBatchResult.failure({
    required String errorCode,
    required String errorMessage,
  }) {
    return RemoveMembersBatchResult(
      success: false,
      errorCode: errorCode,
      errorMessage: errorMessage,
    );
  }
}

/// 设置成员角色结果
class SetMemberRoleResult extends GroupOperationResult {
  const SetMemberRoleResult({
    required super.success,
    super.errorCode,
    super.errorMessage,
  });

  factory SetMemberRoleResult.success() {
    return const SetMemberRoleResult(success: true);
  }

  factory SetMemberRoleResult.failure({
    required String errorCode,
    required String errorMessage,
  }) {
    return SetMemberRoleResult(
      success: false,
      errorCode: errorCode,
      errorMessage: errorMessage,
    );
  }
}

/// 转让群主结果
class TransferOwnerResult extends GroupOperationResult {
  const TransferOwnerResult({
    required super.success,
    super.errorCode,
    super.errorMessage,
  });

  factory TransferOwnerResult.success() {
    return const TransferOwnerResult(success: true);
  }

  factory TransferOwnerResult.failure({
    required String errorCode,
    required String errorMessage,
  }) {
    return TransferOwnerResult(
      success: false,
      errorCode: errorCode,
      errorMessage: errorMessage,
    );
  }
}

/// 更新群信息结果
class UpdateGroupResult extends GroupOperationResult {
  const UpdateGroupResult({
    required super.success,
    super.errorCode,
    super.errorMessage,
  });

  factory UpdateGroupResult.success() {
    return const UpdateGroupResult(success: true);
  }

  factory UpdateGroupResult.failure({
    required String errorCode,
    required String errorMessage,
  }) {
    return UpdateGroupResult(
      success: false,
      errorCode: errorCode,
      errorMessage: errorMessage,
    );
  }
}

/// 发送群公告结果
class SendAnnouncementResult extends GroupOperationResult {
  const SendAnnouncementResult({
    required super.success,
    super.errorCode,
    super.errorMessage,
  });

  factory SendAnnouncementResult.success() {
    return const SendAnnouncementResult(success: true);
  }

  factory SendAnnouncementResult.failure({
    required String errorCode,
    required String errorMessage,
  }) {
    return SendAnnouncementResult(
      success: false,
      errorCode: errorCode,
      errorMessage: errorMessage,
    );
  }
}

// ===========================================================================
// 错误码定义
// ===========================================================================

/// 群操作错误码
class GroupOperationErrorCodes {
  GroupOperationErrorCodes._();

  // 通用错误
  static const String unknown = 'UNKNOWN';
  static const String networkError = 'NETWORK_ERROR';
  static const String timeout = 'TIMEOUT';
  static const String notConnected = 'NOT_CONNECTED';

  // 权限错误
  static const String notInGroup = 'NOT_IN_GROUP';
  static const String notAdmin = 'NOT_ADMIN';
  static const String notOwner = 'NOT_OWNER';
  static const String insufficientPermission = 'INSUFFICIENT_PERMISSION';

  // 业务错误
  static const String groupNotFound = 'GROUP_NOT_FOUND';
  static const String memberNotFound = 'MEMBER_NOT_FOUND';
  static const String alreadyMember = 'ALREADY_MEMBER';
  static const String cannotRemoveOwner = 'CANNOT_REMOVE_OWNER';
  static const String ownerCannotLeave = 'OWNER_CANNOT_LEAVE';
  static const String cannotModifyOwnerRole = 'CANNOT_MODIFY_OWNER_ROLE';
  static const String invalidGroupName = 'INVALID_GROUP_NAME';
  static const String maxMembersReached = 'MAX_MEMBERS_REACHED';

  // XMPP 错误
  static const String roomNotFound = 'ROOM_NOT_FOUND';
  static const String roomConflict = 'ROOM_CONFLICT';
  static const String registrationRequired = 'REGISTRATION_REQUIRED';
  static const String forbidden = 'FORBIDDEN';

  // API 错误
  static const String apiError = 'API_ERROR';
  static const String invalidResponse = 'INVALID_RESPONSE';

  // 模式限制
  /// hybridClassId 模式下服务器不支持此操作
  static const String modeNotSupported = 'MODE_NOT_SUPPORTED';
}
