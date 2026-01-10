/// 群组实体
///
/// Phase 13: 群聊功能
///
/// 字段说明:
/// - jid: 群组 JID（格式：room@conference.example.com）
/// - name: 群组名称
/// - description: 群组描述
/// - subject: 群组主题（可动态变更）
/// - myNickname: 我在群组中的昵称
/// - myRole: 我在群组中的角色
/// - isJoined: 是否已加入
/// - createdAt: 群组创建时间
/// - lastActiveAt: 最后活跃时间（最后一条消息）
/// - memberCount: 成员数量（可选，从成员列表计算）
import 'package:equatable/equatable.dart';

import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';

/// 群组角色枚举
///
/// 权限层级：owner > admin > member > visitor > unknown
///
/// ⭐ Phase 27: 添加 unknown 用于区分 "未设置" 和 "member"
/// 避免 null → member 的默默转换导致误判角色变化
enum GroupRole {
  /// 群主（创建者）
  owner,

  /// 管理员
  admin,

  /// 普通成员
  member,

  /// 访客（仅查看，不可发言）
  visitor,

  /// 未知/未设置（用于调试，区分 null 和 member）
  unknown;

  /// 从字符串解析
  ///
  /// ⭐ Phase 27: null 返回 unknown 而非 member，便于调试
  static GroupRole fromString(String? value) {
    if (value == null || value.isEmpty) return GroupRole.unknown;
    switch (value.toLowerCase()) {
      case 'owner':
        return GroupRole.owner;
      case 'admin':
        return GroupRole.admin;
      case 'member':
        return GroupRole.member;
      case 'visitor':
        return GroupRole.visitor;
      default:
        // 未知值也返回 unknown，便于发现服务器返回的异常值
        return GroupRole.unknown;
    }
  }

  /// 转换为字符串
  String toValue() {
    switch (this) {
      case GroupRole.owner:
        return 'owner';
      case GroupRole.admin:
        return 'admin';
      case GroupRole.member:
        return 'member';
      case GroupRole.visitor:
        return 'visitor';
      case GroupRole.unknown:
        return ''; // 存储为空字符串，读取时会转回 unknown
    }
  }

  /// 是否为未知/未设置状态
  bool get isUnknown => this == GroupRole.unknown;

  /// 是否为群主
  bool get isOwner => this == GroupRole.owner;

  /// 是否为管理员（包括群主）
  bool get isAdmin => this == GroupRole.admin || this == GroupRole.owner;

  /// 是否可以发言（非访客）
  bool get canSendMessage => this != GroupRole.visitor;

  /// 是否可以邀请成员（管理员及以上）
  bool get canInviteMember => isAdmin;

  /// 是否可以移除成员（管理员及以上）
  bool get canRemoveMember => isAdmin;

  /// 是否可以修改群信息（管理员及以上）
  bool get canEditGroupInfo => isAdmin;

  /// 是否可以解散群组（仅群主）
  bool get canDisbandGroup => isOwner;
}

/// 群组实体
class ImGroup extends Equatable {
  const ImGroup({
    required this.roomBareJid,
    required this.name,
    this.description,
    this.subject,
    this.myNickname,
    this.myRole = GroupRole.member,
    this.isJoined = false,
    this.createdAt,
    this.lastActiveAt,
    this.memberCount,
    this.memberSyncTime = 0,
    this.classId,
  });

  /// 群组 JID（格式：room@conference.example.com）
  final String roomBareJid;

  /// 群组名称
  final String name;

  /// 群组描述
  final String? description;

  /// 群组主题（可动态变更）
  final String? subject;

  /// 我在群组中的昵称
  final String? myNickname;

  /// 我在群组中的角色
  final GroupRole myRole;

  /// 是否已加入
  final bool isJoined;

  /// 群组创建时间
  final DateTime? createdAt;

  /// 最后活跃时间（最后一条消息）
  final DateTime? lastActiveAt;

  /// 成员数量（可选）
  final int? memberCount;

  /// 成员同步时间（Unix 时间戳，秒）
  ///
  /// - 0: 未同步过
  /// - > 0: 最后一次同步成员的时间戳
  final int memberSyncTime;

  /// 业务系统班级 ID（可选）
  ///
  /// v2.7.1: 用于班级群与业务 API 集成
  /// - 用于调用 /api/v1/classes/{classId}/members 获取班级成员
  /// - 只有班级群才有此字段，普通群为 null
  final int? classId;

  @override
  List<Object?> get props => [
        roomBareJid,
        name,
        description,
        subject,
        myNickname,
        myRole,
        isJoined,
        createdAt,
        lastActiveAt,
        memberCount,
        memberSyncTime,
        classId,
      ];

  /// 复制并修改部分字段
  ImGroup copyWith({
    String? roomBareJid,
    String? name,
    String? description,
    String? subject,
    String? myNickname,
    GroupRole? myRole,
    bool? isJoined,
    DateTime? createdAt,
    DateTime? lastActiveAt,
    int? memberCount,
    int? memberSyncTime,
    int? classId,
  }) {
    return ImGroup(
      roomBareJid: roomBareJid ?? this.roomBareJid,
      name: name ?? this.name,
      description: description ?? this.description,
      subject: subject ?? this.subject,
      myNickname: myNickname ?? this.myNickname,
      myRole: myRole ?? this.myRole,
      isJoined: isJoined ?? this.isJoined,
      createdAt: createdAt ?? this.createdAt,
      lastActiveAt: lastActiveAt ?? this.lastActiveAt,
      memberCount: memberCount ?? this.memberCount,
      memberSyncTime: memberSyncTime ?? this.memberSyncTime,
      classId: classId ?? this.classId,
    );
  }

  /// 从群组 JID 中提取房间名（仅作为技术标识，非显示用）
  ///
  /// 例如：chatroom@conference.example.com → chatroom
  ///
  /// ⚠️ 注意：此字段仅用于技术标识，不应用于 UI 显示！
  /// UI 显示请使用 [displayName]（从业务 API 获取）
  String get roomName => JidHelper.getJidLocalpart(roomBareJid) ?? roomBareJid;

  /// 显示名称（优先使用主题，其次使用名称）
  ///
  /// TODO(business-name): 如果 subject 和 name 都为空，应从业务 API 获取群名
  String get displayName => subject?.isNotEmpty == true ? subject! : name;

  /// 是否为群主
  bool get isOwner => myRole.isOwner;

  /// 是否为管理员（包括群主）
  bool get isAdmin => myRole.isAdmin;

  /// 是否可以发言
  bool get canSendMessage => isJoined && myRole.canSendMessage;
}
