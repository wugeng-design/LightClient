part of 'im_event.dart';

// =============================================================================
// 联系人/好友列表事件
// =============================================================================
//
// 使用场景:
// - RosterUpdated: 联系人列表变化（添加/删除/修改好友）
// - BlockListUpdated: 黑名单管理（屏蔽/取消屏蔽）
//
// XMPP订阅关系:
// - none: 无订阅关系
// - to: 我订阅对方（能看到对方在线状态）
// - from: 对方订阅我（对方能看到我的在线状态）
// - both: 互相订阅（好友关系）
//
// 典型流程:
// 1. 我发起添加好友 → RosterUpdated(contactAdded, subscription: 'none')
// 2. 对方同意 → RosterUpdated(subscriptionApproved, subscription: 'to')
// 3. 我同意对方请求 → RosterUpdated(contactUpdated, subscription: 'both')
// 4. 屏蔽用户 → BlockListUpdated(blocked)
// =============================================================================

/// Roster/contact list changed
class RosterUpdated extends IMEvent {
  final RosterUpdateType updateType;
  final String contactBareJid;
  final String? name;
  final String? subscription; // 'none', 'to', 'from', 'both'
  final DateTime _timestamp;

  RosterUpdated(this.updateType, this.contactBareJid, {this.name, this.subscription})
      : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() => 'RosterUpdated(type: $updateType, contactBareJid: $contactBareJid)';
}

/// Roster update types
enum RosterUpdateType {
  contactAdded,
  contactRemoved,
  contactUpdated,
  subscriptionRequest, // 对方请求订阅你
  subscriptionApproved, // 你的订阅请求被批准
}

/// Contact blocked/unblocked (XEP-0191)
class BlockListUpdated extends IMEvent {
  final BlockAction action;
  final String contactBareJid;
  final DateTime _timestamp;

  BlockListUpdated(this.action, this.contactBareJid) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() => 'BlockListUpdated(action: $action, contactBareJid: $contactBareJid)';
}

/// Block actions
enum BlockAction {
  blocked,
  unblocked,
}
