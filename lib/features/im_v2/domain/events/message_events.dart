part of 'im_event.dart';

// =============================================================================
// 消息相关事件
// =============================================================================
//
// 使用场景:
// - MessageReceived: 收到新消息时触发，UI滚动到底部、播放提示音
// - MessageStatusUpdated: 消息状态变化（发送中→已发送→已送达→已读）
// - MessageEdited: 消息被编辑，更新UI显示
// - MessageRetracted: 消息被撤回，替换为"消息已撤回"
// - MessageProcessingError: 解析/处理消息失败，记录日志或显示错误
//
// 典型流程:
// 1. 用户发送消息 → MessageReceived (via Carbons) + MessageStatusUpdated(sent)
// 2. 对方收到 → MessageStatusUpdated(delivered)
// 3. 对方阅读 → MessageStatusUpdated(read)
// =============================================================================

/// New message received (incoming or outgoing via Carbons)
class MessageReceived extends IMEvent {
  final ImMessage message;

  MessageReceived(this.message);

  @override
  DateTime get timestamp => message.timestamp;

  @override
  String toString() =>
      'MessageReceived(id: ${message.id}, from: ${message.fromJid})';
}

/// Message delivery/read status updated (XEP-0184)
class MessageStatusUpdated extends IMEvent {
  final String messageId;
  final String newStatus; // 'sent', 'delivered', 'read', 'failed'
  final String? errorMessage;
  final DateTime _timestamp;

  MessageStatusUpdated(
    this.messageId,
    this.newStatus, {
    this.errorMessage,
  }) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() =>
      'MessageStatusUpdated(id: $messageId, status: $newStatus)';
}

/// Message content was edited (XEP-0308)
class MessageEdited extends IMEvent {
  final String originalMessageId;
  final String newBody;
  final DateTime editedAt;
  final DateTime _timestamp;

  MessageEdited(this.originalMessageId, this.newBody, {DateTime? editedAt})
      : editedAt = editedAt ?? DateTime.now(),
        _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() => 'MessageEdited(id: $originalMessageId)';
}

/// Message was retracted/recalled (XEP-0424)
class MessageRetracted extends IMEvent {
  final String messageId;
  final DateTime _timestamp;

  MessageRetracted(this.messageId) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() => 'MessageRetracted(id: $messageId)';
}

/// Error occurred during message processing
class MessageProcessingError extends IMEvent {
  final String? messageId;
  final String errorCode;
  final String errorMessage;
  final DateTime _timestamp;

  MessageProcessingError(this.errorCode, this.errorMessage, {this.messageId})
      : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() =>
      'MessageProcessingError(code: $errorCode, message: $errorMessage)';
}

/// Receipt requested for a message (XEP-0184)
///
/// 当收到带有回执请求的消息时触发。
/// Repository 层应监听此事件并发送 `<received/>` stanza。
class ReceiptRequested extends IMEvent {
  /// 需要发送回执的消息 ID
  final String messageId;

  /// 回执接收者（原消息发送者）
  final String toJid;

  final DateTime _timestamp;

  ReceiptRequested(this.messageId, this.toJid) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() => 'ReceiptRequested(id: $messageId, to: $toJid)';
}
