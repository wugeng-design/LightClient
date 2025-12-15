/// 数据持久化操作
///
/// 这些是从 Processor 到 Repository 的命令对象，
/// 告诉数据库层应该执行什么操作。
///
/// 使用场景:
/// ```dart
/// // Processor 处理消息后返回
/// (IMEvent event, PersistenceAction? action) processMessage(...) {
///   final message = ImMessage(...);
///   return (
///     MessageReceived(message),  // 通知UI
///     SaveMessage(message),      // 存数据库
///   );
/// }
///
/// // Repository 执行操作
/// void execute(PersistenceAction action) {
///   switch (action) {
///     case SaveMessage(:final message):
///       _db.messages.insert(message.toJson());
///     case UpdateMessageStatus(:final messageId, :final status):
///       _db.messages.update(messageId, {'status': status});
///     // ... 其他操作
///   }
/// }
/// ```
library;

import 'package:arise_edx/features/im_v2/domain/entities/im_message.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_presence.dart';

/// 持久化操作基类
///
/// Sealed class 支持穷尽匹配，确保所有操作都被处理
sealed class PersistenceAction {
  const PersistenceAction();
}

// =============================================================================
// 消息相关操作
// =============================================================================

/// 保存新消息到数据库
class SaveMessage extends PersistenceAction {
  final ImMessage message;

  const SaveMessage(this.message);

  @override
  String toString() => 'SaveMessage(id: ${message.id})';
}

/// 保存消息并增加未读数（原子操作）
///
/// 解决的问题：
/// - MAM 同步时，已存在的消息会被跳过保存
/// - 但分开的 IncrementUnreadCount 仍会执行，导致未读数重复增加
///
/// 此 action 将两个操作合并：
/// - 先检查消息是否已存在
/// - 只有消息是新的（成功保存）时才增加未读数
class SaveMessageWithUnread extends PersistenceAction {
  final ImMessage message;
  final String conversationBareJid;

  const SaveMessageWithUnread({
    required this.message,
    required this.conversationBareJid,
  });

  @override
  String toString() =>
      'SaveMessageWithUnread(id: ${message.id}, conv: $conversationBareJid)';
}

/// 更新消息状态（发送中 → 已发送 → 已送达 → 已读）
class UpdateMessageStatus extends PersistenceAction {
  final String messageId;
  final MessageStatus newStatus;
  final String? errorMessage; // 失败时的错误信息

  const UpdateMessageStatus({
    required this.messageId,
    required this.newStatus,
    this.errorMessage,
  });

  @override
  String toString() =>
      'UpdateMessageStatus(id: $messageId, status: ${newStatus.name})';
}

/// 标记消息为已读
class MarkMessageAsRead extends PersistenceAction {
  final String messageId;

  const MarkMessageAsRead(this.messageId);

  @override
  String toString() => 'MarkMessageAsRead(id: $messageId)';
}

/// 批量标记会话中的消息为已读
class MarkConversationAsRead extends PersistenceAction {
  final String conversationBareJid;

  const MarkConversationAsRead(this.conversationBareJid);

  @override
  String toString() => 'MarkConversationAsRead(jid: $conversationBareJid)';
}

/// 更新消息内容（编辑消息）
class UpdateMessageContent extends PersistenceAction {
  final String messageId;
  final String newBody;
  final DateTime editedAt;

  const UpdateMessageContent({
    required this.messageId,
    required this.newBody,
    required this.editedAt,
  });

  @override
  String toString() => 'UpdateMessageContent(id: $messageId)';
}

/// 更新消息媒体信息（上传完成后更新远程 URL）
///
/// 用于乐观发送场景：
/// 1. 发送时先用本地路径创建占位消息
/// 2. 上传成功后更新为远程 URL
class UpdateMessageMedia extends PersistenceAction {
  final String messageId;
  final String fileUrl;
  final String? thumbnailUrl;

  const UpdateMessageMedia({
    required this.messageId,
    required this.fileUrl,
    this.thumbnailUrl,
  });

  @override
  String toString() => 'UpdateMessageMedia(id: $messageId, url: $fileUrl)';
}

/// 撤回消息
class RetractMessage extends PersistenceAction {
  final String messageId;

  const RetractMessage(this.messageId);

  @override
  String toString() => 'RetractMessage(id: $messageId)';
}

/// 删除消息
class DeleteMessage extends PersistenceAction {
  final String messageId;

  const DeleteMessage(this.messageId);

  @override
  String toString() => 'DeleteMessage(id: $messageId)';
}

/// 删除会话中的所有消息
class DeleteConversationMessages extends PersistenceAction {
  final String conversationBareJid;

  const DeleteConversationMessages(this.conversationBareJid);

  @override
  String toString() => 'DeleteConversationMessages(jid: $conversationBareJid)';
}

// =============================================================================
// 会话相关操作
// =============================================================================

/// 更新会话元数据（最后消息、未读数等）
class UpdateConversationMetadata extends PersistenceAction {
  final String conversationBareJid;
  final String? lastMessagePreview;
  final DateTime? lastMessageTime;
  final int? unreadCount; // 绝对值，不是增量

  const UpdateConversationMetadata({
    required this.conversationBareJid,
    this.lastMessagePreview,
    this.lastMessageTime,
    this.unreadCount,
  });

  @override
  String toString() =>
      'UpdateConversationMetadata(jid: $conversationBareJid, unread: $unreadCount)';
}

/// 增加会话未读数
class IncrementUnreadCount extends PersistenceAction {
  final String conversationBareJid;
  final int delta; // 增加的数量，默认 1

  const IncrementUnreadCount(this.conversationBareJid, {this.delta = 1});

  @override
  String toString() =>
      'IncrementUnreadCount(jid: $conversationBareJid, delta: $delta)';
}

/// 删除会话（包括消息）
class DeleteConversation extends PersistenceAction {
  final String conversationBareJid;

  const DeleteConversation(this.conversationBareJid);

  @override
  String toString() => 'DeleteConversation(jid: $conversationBareJid)';
}

/// 创建或更新会话（确保会话存在）
///
/// 用于在收到 Bookmarks 或 Roster 时创建会话条目，
/// 即使没有消息也能在会话列表显示。
class UpsertConversation extends PersistenceAction {
  final String conversationBareJid;
  final String? displayName; // 可选的显示名称（群名或联系人名）

  const UpsertConversation({
    required this.conversationBareJid,
    this.displayName,
  });

  @override
  String toString() =>
      'UpsertConversation(jid: $conversationBareJid, name: $displayName)';
}

// =============================================================================
// 在线状态相关操作
// =============================================================================

/// 保存或更新在线状态
class SavePresence extends PersistenceAction {
  final ImPresence presence;

  const SavePresence(this.presence);

  @override
  String toString() => 'SavePresence(from: ${presence.from})';
}

/// 删除在线状态（用户下线）
class DeletePresence extends PersistenceAction {
  final String userBareJid;

  const DeletePresence(this.userBareJid);

  @override
  String toString() => 'DeletePresence(userBareJid: $userBareJid)';
}

// =============================================================================
// 联系人相关操作
// =============================================================================

/// 联系人信息
class RosterItem {
  final String contactBareJid;
  final String? name;
  final String subscription; // 'none', 'to', 'from', 'both'
  final List<String> groups;

  const RosterItem({
    required this.contactBareJid,
    this.name,
    required this.subscription,
    this.groups = const [],
  });

  Map<String, dynamic> toJson() {
    return {
      'jid': contactBareJid,
      if (name != null) 'name': name,
      'subscription': subscription,
      'groups': groups,
    };
  }
}

/// 保存或更新联系人
class SaveRosterItem extends PersistenceAction {
  final RosterItem item;

  const SaveRosterItem(this.item);

  @override
  String toString() => 'SaveRosterItem(contactBareJid: ${item.contactBareJid})';
}

/// 删除联系人
class DeleteRosterItem extends PersistenceAction {
  final String contactBareJid;

  const DeleteRosterItem(this.contactBareJid);

  @override
  String toString() => 'DeleteRosterItem(contactBareJid: $contactBareJid)';
}

/// 更新联系人备注名
class UpdateRosterItemName extends PersistenceAction {
  final String contactBareJid;
  final String name;

  const UpdateRosterItemName(this.contactBareJid, this.name);

  @override
  String toString() => 'UpdateRosterItemName(contactBareJid: $contactBareJid, name: $name)';
}

// =============================================================================
// 群聊相关操作
// =============================================================================

/// 群聊信息
class GroupInfo {
  final String roomBareJid;
  final String? name;
  final String? subject;
  final String? description;
  final int? memberCount;

  const GroupInfo({
    required this.roomBareJid,
    this.name,
    this.subject,
    this.description,
    this.memberCount,
  });

  Map<String, dynamic> toJson() {
    return {
      'roomBareJid': roomBareJid,
      if (name != null) 'name': name,
      if (subject != null) 'subject': subject,
      if (description != null) 'description': description,
      if (memberCount != null) 'memberCount': memberCount,
    };
  }
}

/// 群成员数据来源
///
/// 决定如何处理 isOnline 字段：
/// - Presence: 设置 isOnline=true（在线状态）
/// - Affiliations: 不修改 isOnline（保持现有状态）
enum GroupMemberSource {
  /// 来自 Presence 事件（在线状态）
  presence,

  /// 来自 Affiliations 查询（完整成员列表）
  affiliations,
}

/// 群聊成员信息
class GroupMember {
  final String roomBareJid;
  final String memberBareJid;
  final String? nickname;
  final String role; // 'moderator', 'participant', 'visitor'
  final String affiliation; // 'owner', 'admin', 'member', 'none'
  final bool isAnonymous; // 是否为匿名成员（半匿名群中无法获取真实 JID）
  final GroupMemberSource source; // ⭐ Phase 27: 数据来源

  const GroupMember({
    required this.roomBareJid,
    required this.memberBareJid,
    this.nickname,
    required this.role,
    required this.affiliation,
    this.isAnonymous = false,
    this.source = GroupMemberSource.presence, // 默认来自 Presence（保持兼容）
  });

  Map<String, dynamic> toJson() {
    return {
      'roomBareJid': roomBareJid,
      'memberBareJid': memberBareJid,
      if (nickname != null) 'nickname': nickname,
      'role': role,
      'affiliation': affiliation,
      'isAnonymous': isAnonymous,
    };
  }
}

/// 保存或更新群聊信息
class SaveGroupInfo extends PersistenceAction {
  final GroupInfo info;

  const SaveGroupInfo(this.info);

  @override
  String toString() => 'SaveGroupInfo(room: ${info.roomBareJid})';
}

/// 保存或更新群聊成员
class SaveGroupMember extends PersistenceAction {
  final GroupMember member;

  const SaveGroupMember(this.member);

  @override
  String toString() =>
      'SaveGroupMember(room: ${member.roomBareJid}, member: ${member.memberBareJid})';
}

/// 更新自己在群聊中的角色（收到 self-presence 时调用）
class UpdateGroupMyRole extends PersistenceAction {
  final String roomBareJid;
  final String myRole; // affiliation: owner, admin, member, none
  final String myNickname;

  const UpdateGroupMyRole({
    required this.roomBareJid,
    required this.myRole,
    required this.myNickname,
  });

  @override
  String toString() => 'UpdateGroupMyRole(room: $roomBareJid, role: $myRole)';
}

/// 删除群聊成员
class DeleteGroupMember extends PersistenceAction {
  final String roomBareJid;
  final String memberBareJid;

  const DeleteGroupMember(this.roomBareJid, this.memberBareJid);

  @override
  String toString() => 'DeleteGroupMember(room: $roomBareJid, member: $memberBareJid)';
}

/// 设置群聊成员离线
///
/// ⭐ Phase 27: 用于处理 Presence unavailable
/// - 如果成员有永久身份（affiliation!=none），只设置 isOnline=false
/// - 如果成员是临时访客（affiliation=none），删除该成员
class SetGroupMemberOffline extends PersistenceAction {
  final String roomBareJid;
  final String memberBareJid;

  const SetGroupMemberOffline(this.roomBareJid, this.memberBareJid);

  @override
  String toString() => 'SetGroupMemberOffline(room: $roomBareJid, member: $memberBareJid)';
}

/// 删除群聊（退群或群解散）
class DeleteGroup extends PersistenceAction {
  final String roomBareJid;

  const DeleteGroup(this.roomBareJid);

  @override
  String toString() => 'DeleteGroup(room: $roomBareJid)';
}

/// 更新群聊主题（公告）
///
/// 当收到 subject-only 的 groupchat 消息时触发
class UpdateGroupSubject extends PersistenceAction {
  final String roomBareJid;
  final String subject;

  const UpdateGroupSubject(this.roomBareJid, this.subject);

  @override
  String toString() => 'UpdateGroupSubject(room: $roomBareJid, subject: $subject)';
}

// =============================================================================
// 批量操作
// =============================================================================

/// 批量执行多个操作（事务）
class BatchActions extends PersistenceAction {
  final List<PersistenceAction> actions;

  const BatchActions(this.actions);

  @override
  String toString() => 'BatchActions(count: ${actions.length})';
}

// =============================================================================
// MAM 同步相关操作
// =============================================================================

/// 记录在线接收的消息 stanzaId
///
/// 用于 Gap Detection：
/// - 只记录在线消息的 stanzaId（非 MAM 重放消息）
/// - 更新 ConversationSyncMeta.lastOnlineStanzaId
/// - 后续用于检测是否有消息空洞
class RecordOnlineStanzaId extends PersistenceAction {
  final String conversationBareJid;
  final String stanzaId;

  const RecordOnlineStanzaId({
    required this.conversationBareJid,
    required this.stanzaId,
  });

  @override
  String toString() =>
      'RecordOnlineStanzaId(conv: $conversationBareJid, stanzaId: $stanzaId)';
}
