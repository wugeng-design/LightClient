import '../../../../domain/entities/conversation.dart';
import '../../../../domain/usecases/conversation/conversation_permission.dart';

/// 会话数据传输对象
///
/// 用于数据源层与业务层之间的数据传输
/// 包含 API 返回的完整字段，比 Domain Conversation 更丰富
///
/// API 响应字段映射：
/// - id: 业务系统群组ID（非 XMPP JID）
/// - communityId: 社区ID
/// - name: 群名称
/// - type: 会话类型 (0-单聊 1-普通群 2-公告群)
/// - source: 会话来源 (0-普通单聊 1-班级群 2-临时群 3-社区群 4-系统单聊)
/// - sourceId: 来源ID（班级ID/系统账号类型ID/社区ID）
/// - roomBareJid: XMPP JID
/// - memberVersion: 成员版本号（增量同步）
/// - myRole: 我的角色 (0-成员 1-管理员 2-群主)
/// - muteAll: 是否全员禁言
/// - myMuted: 我是否被禁言
class ConversationDto {
  const ConversationDto({
    required this.id,
    this.communityId,
    required this.name,
    required this.type,
    required this.source,
    this.sourceId,
    this.avatar,
    this.memberCount,
    this.memberVersion,
    required this.roomBareJid,
    this.muteAll = false,
    this.myRole = 0,
    this.myMuted = false,
    this.lastMessage,
    this.lastMessageTime,
    this.unreadCount = 0,
    this.isPinned = false,
    this.draft,
  });

  /// 业务系统群组ID（非 XMPP JID）
  final int id;

  /// 社区ID（临时群/单聊为 null）
  final int? communityId;

  /// 群名称
  final String name;

  /// 会话类型
  /// - 0: 单聊
  /// - 1: 普通群
  /// - 2: 公告群
  final int type;

  /// 会话来源
  /// - 0: 无来源（普通用户单聊）
  /// - 1: 班级群
  /// - 2: 临时群
  /// - 3: 社区群
  /// - 4: 系统消息单聊
  final int source;

  /// 来源ID
  /// - 班级群: 班级ID
  /// - 系统单聊: 系统账号类型ID
  /// - 社区群: 社区ID
  final int? sourceId;

  /// 群头像
  final String? avatar;

  /// 成员数量
  final int? memberCount;

  /// 成员版本号（用于增量同步）
  final int? memberVersion;

  /// XMPP 群 JID
  final String roomBareJid;

  /// 是否全员禁言
  final bool muteAll;

  /// 我的角色
  /// - 0: 普通成员
  /// - 1: 管理员
  /// - 2: 群主（保留字段）
  final int myRole;

  /// 我是否被禁言
  final bool myMuted;

  /// 最后一条消息（本地数据）
  final String? lastMessage;

  /// 最后消息时间（本地数据）
  final DateTime? lastMessageTime;

  /// 未读数（本地数据）
  final int unreadCount;

  /// 是否置顶（本地数据）
  final bool isPinned;

  /// 草稿（本地数据）
  final String? draft;

  // ===========================================================================
  // 便捷属性
  // ===========================================================================

  /// 是否为群聊
  bool get isGroup => type != ConversationType.singleChat.value;

  /// 是否为单聊
  bool get isSingleChat => type == ConversationType.singleChat.value;

  /// 是否为班级群
  bool get isClassGroup => source == ConversationSource.classGroup.value;

  /// 是否为临时群
  bool get isTempGroup => source == ConversationSource.tempGroup.value;

  /// 是否为社区群
  bool get isCommunityGroup => source == ConversationSource.communityGroup.value;

  /// 是否为系统单聊
  bool get isSystemChat => source == ConversationSource.systemChat.value;

  /// 是否为公告群
  bool get isAnnouncementGroup => type == ConversationType.announcement.value;

  /// 班级ID（仅班级群有效）
  int? get classId => isClassGroup ? sourceId : null;

  /// 是否为管理员或群主
  bool get isAdmin => myRole >= 1;

  /// 是否为群主
  bool get isOwner => myRole == 2;

  // ===========================================================================
  // 转换方法
  // ===========================================================================

  /// 转换为 Domain Conversation 实体
  ///
  /// 用于 UI 展示，丢弃业务扩展字段
  Conversation toDomain() {
    // 使用 ConversationPermission 计算权限
    final permission = ConversationPermission(this);

    return Conversation(
      id: roomBareJid,
      name: name,
      avatarUrl: avatar,
      lastMessage: lastMessage,
      lastMessageTime: lastMessageTime ?? DateTime.fromMillisecondsSinceEpoch(0),
      unreadCount: unreadCount,
      isPinned: isPinned,
      isMuted: myMuted || muteAll, // 被禁言或全员禁言都视为免打扰
      isGroup: isGroup,
      draft: draft,
      // 权限相关字段
      showInputBar: permission.showInputBar,
      canSpeak: permission.canSpeak,
      cannotSpeakReason: permission.cannotSpeakReason,
    );
  }

  /// 从 API JSON 创建
  factory ConversationDto.fromJson(Map<String, dynamic> json) {
    return ConversationDto(
      id: json['id'] as int,
      communityId: json['communityId'] as int?,
      name: json['name'] as String? ?? '',
      type: json['type'] as int? ?? 1,
      source: json['source'] as int? ?? 0,
      sourceId: json['sourceId'] as int?,
      avatar: json['avatar'] as String?,
      memberCount: json['memberCount'] as int?,
      memberVersion: json['memberVersion'] as int?,
      roomBareJid: json['roomBareJid'] as String? ?? '',
      muteAll: json['muteAll'] as bool? ?? false,
      myRole: json['myRole'] as int? ?? 0,
      myMuted: json['myMuted'] as bool? ?? false,
    );
  }

  /// 转换为 JSON（用于调试）
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'communityId': communityId,
      'name': name,
      'type': type,
      'source': source,
      'sourceId': sourceId,
      'avatar': avatar,
      'memberCount': memberCount,
      'memberVersion': memberVersion,
      'roomBareJid': roomBareJid,
      'muteAll': muteAll,
      'myRole': myRole,
      'myMuted': myMuted,
      'lastMessage': lastMessage,
      'lastMessageTime': lastMessageTime?.toIso8601String(),
      'unreadCount': unreadCount,
      'isPinned': isPinned,
      'draft': draft,
    };
  }

  /// 复制并修改部分字段
  ConversationDto copyWith({
    int? id,
    int? communityId,
    String? name,
    int? type,
    int? source,
    int? sourceId,
    String? avatar,
    int? memberCount,
    int? memberVersion,
    String? roomBareJid,
    bool? muteAll,
    int? myRole,
    bool? myMuted,
    String? lastMessage,
    DateTime? lastMessageTime,
    int? unreadCount,
    bool? isPinned,
    String? draft,
  }) {
    return ConversationDto(
      id: id ?? this.id,
      communityId: communityId ?? this.communityId,
      name: name ?? this.name,
      type: type ?? this.type,
      source: source ?? this.source,
      sourceId: sourceId ?? this.sourceId,
      avatar: avatar ?? this.avatar,
      memberCount: memberCount ?? this.memberCount,
      memberVersion: memberVersion ?? this.memberVersion,
      roomBareJid: roomBareJid ?? this.roomBareJid,
      muteAll: muteAll ?? this.muteAll,
      myRole: myRole ?? this.myRole,
      myMuted: myMuted ?? this.myMuted,
      lastMessage: lastMessage ?? this.lastMessage,
      lastMessageTime: lastMessageTime ?? this.lastMessageTime,
      unreadCount: unreadCount ?? this.unreadCount,
      isPinned: isPinned ?? this.isPinned,
      draft: draft ?? this.draft,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ConversationDto &&
          runtimeType == other.runtimeType &&
          roomBareJid == other.roomBareJid;

  @override
  int get hashCode => roomBareJid.hashCode;

  @override
  String toString() => 'ConversationDto(id: $id, name: $name, jid: $roomBareJid)';
}

// =============================================================================
// 枚举定义
// =============================================================================

/// 会话类型
enum ConversationType {
  /// 单聊
  singleChat(0),

  /// 普通群
  normalGroup(1),

  /// 公告群
  announcement(2);

  const ConversationType(this.value);
  final int value;

  static ConversationType fromValue(int value) {
    return ConversationType.values.firstWhere(
      (e) => e.value == value,
      orElse: () => ConversationType.normalGroup,
    );
  }
}

/// 会话来源
enum ConversationSource {
  /// 无来源（普通用户单聊）
  none(0),

  /// 班级群
  classGroup(1),

  /// 临时群
  tempGroup(2),

  /// 社区群
  communityGroup(3),

  /// 系统消息单聊
  systemChat(4);

  const ConversationSource(this.value);
  final int value;

  static ConversationSource fromValue(int value) {
    return ConversationSource.values.firstWhere(
      (e) => e.value == value,
      orElse: () => ConversationSource.none,
    );
  }

  String get displayName {
    switch (this) {
      case ConversationSource.none:
        return '普通单聊';
      case ConversationSource.classGroup:
        return '班级群';
      case ConversationSource.tempGroup:
        return '临时群';
      case ConversationSource.communityGroup:
        return '社区群';
      case ConversationSource.systemChat:
        return '系统消息';
    }
  }
}

/// 成员角色
enum MemberRole {
  /// 普通成员
  member(0),

  /// 管理员
  admin(1),

  /// 群主（保留字段）
  owner(2);

  const MemberRole(this.value);
  final int value;

  static MemberRole fromValue(int value) {
    return MemberRole.values.firstWhere(
      (e) => e.value == value,
      orElse: () => MemberRole.member,
    );
  }

  String get displayName {
    switch (this) {
      case MemberRole.member:
        return '成员';
      case MemberRole.admin:
        return '管理员';
      case MemberRole.owner:
        return '群主';
    }
  }
}
