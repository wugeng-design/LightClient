/// 群信息 DTO
///
/// 用于跨数据源的群信息数据传输对象
/// 统一了 Groups 表（XMPP）和 ApiGroups 表（业务）的字段
///
/// 字段来源说明：
/// | 字段 | XMPP (Groups) | 业务 (ApiGroups) |
/// |------|---------------|------------------|
/// | roomBareJid | ✓ | ✓ |
/// | name | Groups.name | ApiGroups.title |
/// | subject | Groups.subject | - |
/// | description | Groups.description | - |
/// | avatarUrl | - | - (暂无) |
/// | memberCount | - | - (暂无) |
/// | classId (int?) | - | ApiGroups.classId |
/// | communityId | - | ApiGroups.communityId |
/// | communityName | - | ApiGroups.communityName |
/// | memberVersion | - | ApiGroups.memberVersion |
/// | myRole | Groups.myRole | ApiGroups.myBusinessRole |
/// | status | - | ApiGroups.status |
/// | isJoined | Groups.isJoined | - |
/// | lastActiveAt | Groups.lastActiveAt | - |
class GroupInfoDto {
  const GroupInfoDto({
    required this.roomBareJid,
    this.name,
    this.subject,
    this.description,
    this.avatarUrl,
    this.memberCount,
    this.classId,
    this.communityId,
    this.communityName,
    this.memberVersion,
    this.myRole,
    this.status,
    this.isJoined,
    this.lastActiveAt,
  });

  /// 群 JID（主键）
  final String roomBareJid;

  /// 群名称
  /// - XMPP 模式：Groups.name
  /// - Hybrid/API 模式：ApiGroups.title（优先）或 Groups.name（兜底）
  final String? name;

  /// 群主题（仅 XMPP）
  final String? subject;

  /// 群描述（仅 XMPP）
  final String? description;

  /// 群头像 URL
  final String? avatarUrl;

  /// 成员数量
  final int? memberCount;

  /// 班级 ID（仅业务数据）
  final int? classId;

  /// 社区 ID（仅业务数据）
  ///
  /// API 返回 int 类型，0 或 null 表示非社区群
  final int? communityId;

  /// 社区名称（仅业务数据）
  final String? communityName;

  /// 成员版本号（用于增量同步，仅业务数据）
  final int? memberVersion;

  /// 我的角色
  /// - XMPP 模式：Groups.myRole（owner/admin/member 等）
  /// - Hybrid/API 模式：ApiGroups.myBusinessRole
  final String? myRole;

  /// 群状态（仅业务数据）
  /// - active: 正常
  /// - frozen: 冻结
  /// - hidden: 隐藏
  final String? status;

  /// 是否已加入（仅 XMPP）
  final bool? isJoined;

  /// 最后活跃时间（仅 XMPP）
  final DateTime? lastActiveAt;

  /// 创建副本
  GroupInfoDto copyWith({
    String? roomBareJid,
    String? name,
    String? subject,
    String? description,
    String? avatarUrl,
    int? memberCount,
    int? classId,
    int? communityId,
    String? communityName,
    int? memberVersion,
    String? myRole,
    String? status,
    bool? isJoined,
    DateTime? lastActiveAt,
  }) {
    return GroupInfoDto(
      roomBareJid: roomBareJid ?? this.roomBareJid,
      name: name ?? this.name,
      subject: subject ?? this.subject,
      description: description ?? this.description,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      memberCount: memberCount ?? this.memberCount,
      classId: classId ?? this.classId,
      communityId: communityId ?? this.communityId,
      communityName: communityName ?? this.communityName,
      memberVersion: memberVersion ?? this.memberVersion,
      myRole: myRole ?? this.myRole,
      status: status ?? this.status,
      isJoined: isJoined ?? this.isJoined,
      lastActiveAt: lastActiveAt ?? this.lastActiveAt,
    );
  }

  @override
  String toString() {
    return 'GroupInfoDto(roomBareJid: $roomBareJid, name: $name, myRole: $myRole)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is GroupInfoDto &&
        other.roomBareJid == roomBareJid &&
        other.name == name &&
        other.subject == subject &&
        other.description == description &&
        other.avatarUrl == avatarUrl &&
        other.memberCount == memberCount &&
        other.classId == classId &&
        other.communityId == communityId &&
        other.communityName == communityName &&
        other.memberVersion == memberVersion &&
        other.myRole == myRole &&
        other.status == status &&
        other.isJoined == isJoined &&
        other.lastActiveAt == lastActiveAt;
  }

  @override
  int get hashCode {
    return Object.hash(
      roomBareJid,
      name,
      subject,
      description,
      avatarUrl,
      memberCount,
      classId,
      communityId,
      communityName,
      memberVersion,
      myRole,
      status,
      isJoined,
      lastActiveAt,
    );
  }
}
