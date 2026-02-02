import 'package:flutter/foundation.dart';

import '../../../../core/utils/jid_helper.dart';
import '../../../../domain/entities/conversation.dart';
import '../../../../domain/usecases/conversation/conversation_permission.dart';

/// 会话数据传输对象
///
/// 用于数据源层与业务层之间的数据传输
/// 包含 API 返回的完整字段，比 Domain Conversation 更丰富
///
/// API 响应字段映射 (V7)：
/// - id: 业务系统群组ID（非 XMPP JID）
/// - communityId: 社区ID（社区群聚合用）
/// - name: 群名称
/// - type: 会话类型
///   - 0: 普通单聊
///   - 1: 普通群聊（临时群/社区群）
///   - 2: 公告群聊
///   - 3: 班级群聊 (sourceId=classId)
///   - 4: 系统单聊 (sourceId=系统账号类型ID)
/// - sourceId: 来源ID（仅 type=3/4 时有效）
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

  /// 会话类型 (V7)
  /// - 0: 普通单聊
  /// - 1: 普通群聊（临时群/社区群）
  /// - 2: 公告群聊
  /// - 3: 班级群聊
  /// - 4: 系统单聊
  final int type;

  /// 来源ID（仅 type=3/4 时有效）
  /// - type=3 (班级群聊): classId
  /// - type=4 (系统单聊): 系统账号类型ID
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
  // 便捷属性 (V7 type 定义)
  // ===========================================================================

  /// 是否为群聊（type=1/2/3）
  bool get isGroup =>
      type == ConversationType.normalGroup.value ||
      type == ConversationType.announcement.value ||
      type == ConversationType.classGroup.value;

  /// 是否为单聊（type=0/4）
  bool get isSingleChat =>
      type == ConversationType.singleChat.value ||
      type == ConversationType.systemChat.value;

  /// 是否为班级群（type=3）
  bool get isClassGroup => type == ConversationType.classGroup.value;

  /// 是否为社区群（通过 communityId 判断）
  bool get isCommunityGroup => communityId != null;

  /// 是否为系统单聊（type=4）
  bool get isSystemChat => type == ConversationType.systemChat.value;

  /// 是否为公告群（type=2）
  bool get isAnnouncementGroup => type == ConversationType.announcement.value;

  /// 班级ID（仅 type=3 班级群有效）
  int? get classId => isClassGroup ? sourceId : null;

  /// 系统账号类型ID（仅 type=4 系统单聊有效）
  int? get systemAccountTypeId => isSystemChat ? sourceId : null;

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

    // 🔍 调试日志：检查会话类型
    debugPrint('[ConversationDto] toDomain - name: $name, type: $type, isAnnouncementGroup: $isAnnouncementGroup');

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
      isSystemChat: isSystemChat,
      isAnnouncementGroup: isAnnouncementGroup,
      draft: draft,
      // 权限相关字段
      showInputBar: permission.showInputBar,
      canSpeak: permission.canSpeak,
      cannotSpeakReason: permission.cannotSpeakReason,
    );
  }

  /// 从本地 Conversation 实体创建
  ///
  /// 用于 API 失败时回退到本地数据的场景。
  /// 由于没有 API 业务信息，以下字段使用默认值：
  /// - id: 0（无业务ID）
  /// - communityId: null
  /// - memberVersion: null
  /// - myRole: 0（普通成员）
  /// - muteAll: false
  /// - myMuted: 由 isMuted 推断
  ///
  /// 注意：type 从 isGroup 推断（群聊=1, 单聊=0），可能不完全准确
  factory ConversationDto.fromLocal(Conversation local) {
    return ConversationDto(
      id: 0, // 无业务ID，仅用于本地展示
      communityId: null,
      name: local.name,
      type: local.isGroup ? ConversationType.normalGroup.value : ConversationType.singleChat.value,
      sourceId: null,
      avatar: local.avatarUrl,
      memberCount: null,
      memberVersion: null,
      roomBareJid: local.id,
      muteAll: false,
      myRole: 0,
      myMuted: local.isMuted,
      lastMessage: local.lastMessage,
      lastMessageTime: local.lastMessageTime,
      unreadCount: local.unreadCount,
      isPinned: local.isPinned,
      draft: local.draft,
    );
  }

  /// 从 API JSON 创建 (V7)
  ///
  /// 注意：roomBareJid 会被规范化为小写，确保与本地数据库一致
  factory ConversationDto.fromJson(Map<String, dynamic> json) {
    // 规范化 JID：转为小写以匹配本地数据库
    final rawJid = json['roomBareJid'] as String? ?? '';
    final normalizedJid = rawJid.isNotEmpty
        ? JidHelper.normalizeBareJid(rawJid)
        : '';

    return ConversationDto(
      id: json['id'] as int,
      communityId: json['communityId'] as int?,
      name: json['name'] as String? ?? '',
      type: json['type'] as int? ?? 1,
      sourceId: json['sourceId'] as int?,
      avatar: json['avatar'] as String?,
      memberCount: json['memberCount'] as int?,
      memberVersion: json['memberVersion'] as int?,
      roomBareJid: normalizedJid,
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
// 枚举定义 (V7)
// =============================================================================

/// 会话类型 (V7)
///
/// API V7 统一了类型定义，不再使用 type + source 组合
enum ConversationType {
  /// 普通单聊（用户间私聊）
  singleChat(0),

  /// 普通群聊（临时群/社区群）
  normalGroup(1),

  /// 公告群聊（仅管理员可发言）
  announcement(2),

  /// 班级群聊（sourceId=classId）
  classGroup(3),

  /// 系统单聊（sourceId=系统账号类型ID，只收不发）
  systemChat(4);

  const ConversationType(this.value);
  final int value;

  static ConversationType fromValue(int value) {
    return ConversationType.values.firstWhere(
      (e) => e.value == value,
      orElse: () => ConversationType.normalGroup,
    );
  }

  String get displayName {
    switch (this) {
      case ConversationType.singleChat:
        return '单聊';
      case ConversationType.normalGroup:
        return '群聊';
      case ConversationType.announcement:
        return '公告群';
      case ConversationType.classGroup:
        return '班级群';
      case ConversationType.systemChat:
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
