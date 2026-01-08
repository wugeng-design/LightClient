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
///
/// 🔧 Phase R24: 优雅关闭 - 区分关键操作和可恢复操作
/// - 关键操作：用户主动发送、本地操作，关闭时必须写入
/// - 可恢复操作：接收消息、状态更新，可通过 MAM 或重连恢复
sealed class PersistenceAction {
  const PersistenceAction();

  /// 是否是关键操作（关闭时不能丢弃）
  ///
  /// **关键操作**（丢失不可恢复）：
  /// - 用户正在发送的消息（未确认送达）
  /// - 用户的主动操作（标记已读、删除、编辑、撤回）
  /// - 本地状态变更
  ///
  /// **可恢复操作**（可以安全丢弃）：
  /// - 接收到的消息 → MAM 重新拉取
  /// - 在线状态更新 → 重连后重新获取
  /// - 会话元数据更新 → 重新计算
  /// - 群成员变更 → 重新查询
  bool get isCritical {
    return switch (this) {
      // ===== 关键操作（用户主动触发，丢失不可恢复）=====

      // 用户发送且未送达的消息
      SaveMessage(:final message) =>
        message.isSentByMe && message.status != MessageStatus.sent,

      // 发送状态更新
      UpdateMessageStatus() => true,

      // 用户主动标记已读
      MarkMessageAsRead() => true,
      MarkConversationAsRead() => true,

      // 用户编辑/上传/撤回/删除消息
      UpdateMessageContent() => true,
      UpdateMessageMedia() => true,
      RetractMessage() => true,
      DeleteMessage() => true,
      DeleteConversationMessages() => true,

      // 用户删除会话
      DeleteConversation() => true,

      // 用户接受/拒绝群邀请
      DeleteMucInvitation() => true,

      // 批量操作：检查内部是否有关键操作
      BatchActions(:final actions) => actions.any((a) => a.isCritical),

      // ===== 可恢复操作（服务器数据，可通过 MAM 或重连恢复）=====

      // 接收消息（MAM 可恢复）
      SaveMessageWithUnread() => false,

      // 会话元数据（可重新计算）
      UpdateConversationMetadata() => false,
      IncrementUnreadCount() => false,
      UpsertConversation() => false,

      // 在线状态（重连后更新）
      SavePresence() => false,
      DeletePresence() => false,

      // 联系人（重新查询 Roster）
      SaveRosterItem() => false,
      DeleteRosterItem() => false,
      UpdateRosterItemName() => false,

      // 群聊（重新查询）
      SaveGroupInfo() => false,
      SaveGroupMember() => false,
      UpdateGroupMyRole() => false,
      DeleteGroupMember() => false,
      SetGroupMemberOffline() => false,
      DeleteGroup() => false,
      UpdateGroupSubject() => false,
      UpdateGroupMemberNickname() => false,

      // MUC 邀请（可能重新收到）
      SaveMucInvitation() => false,

      // VCard（重新查询）
      SaveVCard() => false,

      // MAM 同步标记（可重新拉取）
      RecordOnlineStanzaId() => false,
    };
  }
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
  final int? classId; // v2.7.1: 班级群的 classId

  const GroupInfo({
    required this.roomBareJid,
    this.name,
    this.subject,
    this.description,
    this.memberCount,
    this.classId,
  });

  Map<String, dynamic> toJson() {
    return {
      'roomBareJid': roomBareJid,
      if (name != null) 'name': name,
      if (subject != null) 'subject': subject,
      if (description != null) 'description': description,
      if (memberCount != null) 'memberCount': memberCount,
      if (classId != null) 'classId': classId,
    };
  }
}

/// 群成员数据来源
///
/// 决定持久化策略：
/// - Presence: XMPP 在线状态（设置 isOnline=true，无 uid）
/// - Affiliations: XMPP 成员列表（保持 isOnline 不变，无 uid）
/// - BusinessApi: 业务 API 成员列表（完整信息，有 uid/nickname/avatar）
///
/// v2.7.1: 新增 businessApi 来源，支持业务 API 数据合并
enum GroupMemberSource {
  /// 来自 Presence 事件（在线状态）
  /// - 提供：jid, nickname, role, affiliation
  /// - 缺失：uid, joinedAt
  /// - 策略：设置 isOnline=true
  presence,

  /// 来自 Affiliations 查询（完整成员列表）
  /// - 提供：jid, nickname, role, affiliation
  /// - 缺失：uid, joinedAt
  /// - 策略：保持 isOnline 不变
  affiliations,

  /// 来自业务 API（/api/v1/classes/{id}/members）
  /// - 提供：uid, jid, nickname, role
  /// - 缺失：affiliation（默认 member）
  /// - 策略：完整更新（包括 uid）
  businessApi,
}

/// 群聊成员信息
///
/// v2.7.1: 新增 uid, joinedAt, leftAt, businessRole 字段
///
/// 重要规则：
/// - nickname: ⚠️ 已废弃，禁止 XMPP 写入（防止 ID 透出）
/// - businessRole: 业务角色（student/teacher），仅 businessApi 来源
/// - affiliation: IM 群角色（owner/admin/member），XMPP 来源
class GroupMember {
  final String roomBareJid;
  final String memberBareJid;

  /// 业务系统用户 ID（仅 businessApi 来源有值）
  final int? uid;

  /// ⚠️ 已废弃：禁止 XMPP 数据写入
  /// - 仅作 fallback，优先使用 ImUserCache.nickname
  /// - 防止 ID 透出（如 XMPP 返回 "user123"）
  final String? nickname;

  /// IM 群角色（XMPP affiliation）
  /// - 值域：'owner', 'admin', 'member', 'visitor'
  /// - 用途：群内权限判断
  final String affiliation;

  /// 业务角色（业务系统定义，仅 businessApi 来源）
  /// - 值域：'student', 'teacher', 'seniorTeacher', 'classMonitor'
  /// - 用途：显示成员身份标签
  final String? businessRole;

  /// XMPP role（已弃用，保留兼容）
  /// - 仅用于构建 GroupMembersCompanion 时映射到 role 字段
  final String role; // 'moderator', 'participant', 'visitor'

  final bool isAnonymous; // 是否为匿名成员（半匿名群中无法获取真实 JID）

  /// 加入时间（仅 businessApi 来源可能有值）
  final DateTime? joinedAt;

  /// 退群时间（软删除标记，null 表示仍在群中）
  /// 用于保留历史消息的发送者信息
  final DateTime? leftAt;

  final GroupMemberSource source; // 数据来源

  const GroupMember({
    required this.roomBareJid,
    required this.memberBareJid,
    this.uid,
    this.nickname,
    required this.role,
    required this.affiliation,
    this.businessRole,
    this.isAnonymous = false,
    this.joinedAt,
    this.leftAt,
    this.source = GroupMemberSource.presence, // 默认来自 Presence（保持兼容）
  });

  Map<String, dynamic> toJson() {
    return {
      'roomBareJid': roomBareJid,
      'memberBareJid': memberBareJid,
      if (uid != null) 'uid': uid,
      if (nickname != null) 'nickname': nickname,
      'role': role,
      'affiliation': affiliation,
      if (businessRole != null) 'businessRole': businessRole,
      'isAnonymous': isAnonymous,
      if (joinedAt != null) 'joinedAt': joinedAt!.toIso8601String(),
      if (leftAt != null) 'leftAt': leftAt!.toIso8601String(),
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

/// 更新群成员昵称
///
/// 当收到 MUC 昵称变更 presence (status code 303) 时触发
class UpdateGroupMemberNickname extends PersistenceAction {
  final String roomBareJid;
  final String memberBareJid;
  final String newNickname;

  const UpdateGroupMemberNickname({
    required this.roomBareJid,
    required this.memberBareJid,
    required this.newNickname,
  });

  @override
  String toString() =>
      'UpdateGroupMemberNickname(room: $roomBareJid, member: $memberBareJid, nick: $newNickname)';
}

// =============================================================================
// MUC 邀请相关操作
// =============================================================================

/// MUC 邀请信息
class MucInvitation {
  final String roomBareJid;
  final String inviterJid;
  final String? reason;
  final String? password;

  const MucInvitation({
    required this.roomBareJid,
    required this.inviterJid,
    this.reason,
    this.password,
  });
}

/// 保存 MUC 邀请
///
/// 当收到群邀请消息时触发，防止重连后丢失
class SaveMucInvitation extends PersistenceAction {
  final MucInvitation invitation;

  const SaveMucInvitation(this.invitation);

  @override
  String toString() =>
      'SaveMucInvitation(room: ${invitation.roomBareJid}, from: ${invitation.inviterJid})';
}

/// 删除 MUC 邀请（接受或拒绝后）
class DeleteMucInvitation extends PersistenceAction {
  final String roomBareJid;

  const DeleteMucInvitation(this.roomBareJid);

  @override
  String toString() => 'DeleteMucInvitation(room: $roomBareJid)';
}

// =============================================================================
// VCard 相关操作
// =============================================================================

/// VCard 信息
class VCardInfo {
  final String bareJid;
  final String? nickname;
  final String? fullName;
  final String? avatarHash;

  const VCardInfo({
    required this.bareJid,
    this.nickname,
    this.fullName,
    this.avatarHash,
  });
}

/// 保存 VCard 信息
///
/// 当收到 VCard IQ 响应时触发
class SaveVCard extends PersistenceAction {
  final VCardInfo vcard;

  const SaveVCard(this.vcard);

  @override
  String toString() =>
      'SaveVCard(jid: ${vcard.bareJid}, nickname: ${vcard.nickname})';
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
