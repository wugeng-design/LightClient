part of 'im_event.dart';

// =============================================================================
// 会话状态事件
// =============================================================================
//
// 使用场景:
// - ConversationUpdated: 会话列表UI更新（最后一条消息预览、未读数）
// - ChatStateChanged: 显示"对方正在输入..."指示器
// - ChatMarkerReceived: 更精细的已读状态（比回执更详细）
//
// ChatState vs ChatMarker:
// - ChatState (XEP-0085): 实时输入状态，composing/paused/active
// - ChatMarker (XEP-0333): 消息级别状态，received/displayed/acknowledged
//
// 典型流程:
// 1. 对方开始输入 → ChatStateChanged(composing)
// 2. 对方停顿 → ChatStateChanged(paused)
// 3. 对方发送消息 → ChatStateChanged(active) + MessageReceived
// 4. 我方查看消息 → 发送ChatMarker(displayed)
// =============================================================================

/// Conversation metadata updated (last message, unread count, etc.)
class ConversationUpdated extends IMEvent {
  final String conversationBareJid;
  final String? lastMessagePreview;
  final int? unreadDelta; // +1 for new message, -N for mark as read
  final DateTime _timestamp;

  ConversationUpdated(
    this.conversationBareJid, {
    this.lastMessagePreview,
    this.unreadDelta,
  }) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() =>
      'ConversationUpdated(jid: $conversationBareJid, unread: $unreadDelta)';
}

/// Contact typing/paused/stopped state changed (XEP-0085)
class ChatStateChanged extends IMEvent {
  final String conversationBareJid;
  final ChatState state;
  final DateTime _timestamp;

  ChatStateChanged(this.conversationBareJid, this.state) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() => 'ChatStateChanged(conversationBareJid: $conversationBareJid, state: $state)';
}

/// Chat marker received (XEP-0333) - more granular than receipts
class ChatMarkerReceived extends IMEvent {
  final String messageId;
  final String fromJid;
  final ChatMarkerType markerType;
  final DateTime _timestamp;

  ChatMarkerReceived(this.messageId, this.fromJid, this.markerType)
      : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() =>
      'ChatMarkerReceived(id: $messageId, type: $markerType)';
}

/// Chat marker types (XEP-0333)
enum ChatMarkerType {
  received, // Message received by client
  displayed, // Message displayed to user
  acknowledged, // User acknowledged reading
}
