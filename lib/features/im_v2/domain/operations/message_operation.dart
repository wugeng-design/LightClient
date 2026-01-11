/// 消息操作类型定义
///
/// 用于统一处理各种消息操作后的会话同步。
/// 每种操作类型携带必要的信息，供 [ConversationSyncHandler] 判断
/// 是否需要更新会话的 lastMessage。
///
/// 支持的操作：
/// - [SendOperation] - 发送消息
/// - [EditOperation] - 编辑消息
/// - [RetractOperation] - 撤回消息
/// - [DeleteOperation] - 删除消息
/// - [ForwardOperation] - 转发消息
library;

import '../entities/im_message.dart';

/// 消息操作基类
///
/// 所有消息操作都继承自此类，携带会话 JID 信息。
sealed class MessageOperation {
  const MessageOperation();

  /// 操作关联的会话 bare JID
  String get conversationBareJid;

  /// 是否可能影响会话的 lastMessage
  ///
  /// 某些操作（如标记已读）不会影响 lastMessage，
  /// 可以跳过会话同步逻辑。
  bool get affectsLastMessage => true;
}

/// 发送消息操作
///
/// 发送新消息后，需要更新会话的 lastMessage 为该消息。
class SendOperation extends MessageOperation {
  /// 发送的消息实体
  final ImMessage message;

  @override
  String get conversationBareJid => message.conversationBareJid;

  const SendOperation({required this.message});
}

/// 编辑消息操作
///
/// 编辑消息后，如果编辑的是会话的 lastMessage，
/// 需要更新会话预览为编辑后的内容。
class EditOperation extends MessageOperation {
  /// 被编辑的消息 ID
  final String messageId;

  /// 编辑后的新内容
  final String newBody;

  @override
  final String conversationBareJid;

  const EditOperation({
    required this.messageId,
    required this.newBody,
    required this.conversationBareJid,
  });
}

/// 撤回消息操作
///
/// 撤回消息后，如果撤回的是会话的 lastMessage，
/// 需要刷新会话 lastMessage 为次新消息。
class RetractOperation extends MessageOperation {
  /// 被撤回的消息 ID
  final String messageId;

  @override
  final String conversationBareJid;

  const RetractOperation({
    required this.messageId,
    required this.conversationBareJid,
  });
}

/// 删除消息操作
///
/// 删除消息后，如果删除的是会话的 lastMessage，
/// 需要刷新会话 lastMessage 为次新消息。
class DeleteOperation extends MessageOperation {
  /// 被删除的消息 ID
  final String messageId;

  @override
  final String conversationBareJid;

  const DeleteOperation({
    required this.messageId,
    required this.conversationBareJid,
  });
}

/// 转发消息操作
///
/// 转发消息到目标会话后，需要更新目标会话的 lastMessage。
class ForwardOperation extends MessageOperation {
  /// 转发的消息实体（新创建的消息）
  final ImMessage message;

  /// 目标会话 bare JID
  final String targetBareJid;

  /// 转发操作影响的是目标会话，而非源会话
  @override
  String get conversationBareJid => targetBareJid;

  const ForwardOperation({
    required this.message,
    required this.targetBareJid,
  });
}
