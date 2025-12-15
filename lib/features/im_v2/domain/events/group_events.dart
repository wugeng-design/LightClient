part of 'im_event.dart';

// =============================================================================
// 群聊/MUC 事件 (XEP-0045)
// =============================================================================
//
// 使用场景:
// - GroupEventReceived: 群聊状态变化（成员加入/离开/角色变化等）
// - GroupInvitationReceived: 收到入群邀请，显示邀请对话框
//
// 群聊角色层级:
// - Affiliation (长期): owner > admin > member > none > outcast
// - Role (临时): moderator > participant > visitor
//
// 典型流程:
// 1. 收到邀请 → GroupInvitationReceived
// 2. 加入房间 → GroupEventReceived(memberJoined)
// 3. 有人被踢 → GroupEventReceived(memberKicked)
// 4. 房间配置改变 → GroupEventReceived(configChanged)
// 5. 房间被销毁 → GroupEventReceived(roomDestroyed)
// =============================================================================

/// Group/Room event (XEP-0045)
class GroupEventReceived extends IMEvent {
  final String roomBareJid;
  final GroupEventType groupEventType;
  final Map<String, dynamic> data;
  final DateTime _timestamp;

  GroupEventReceived(this.roomBareJid, this.groupEventType, this.data)
      : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() =>
      'GroupEventReceived(room: $roomBareJid, type: $groupEventType)';
}

/// Group event types
enum GroupEventType {
  roomCreated, // When a new room is created
  memberJoined,
  memberLeft,
  memberKicked,
  memberBanned,
  memberUnbanned,
  nicknameChanged, // When a member changes their nickname
  roleChanged, // moderator, participant, visitor
  affiliationChanged, // owner, admin, member, outcast
  subjectChanged,
  configChanged,
  roomDestroyed,
  invitationReceived,
}

/// Group invitation received (XEP-0045)
class GroupInvitationReceived extends IMEvent {
  final String roomBareJid;
  final String inviterBareJid;
  final String? reason;
  final String? password;
  final DateTime _timestamp;

  GroupInvitationReceived(
    this.roomBareJid,
    this.inviterBareJid, {
    this.reason,
    this.password,
  }) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() =>
      'GroupInvitationReceived(room: $roomBareJid, inviter: $inviterBareJid)';
}
