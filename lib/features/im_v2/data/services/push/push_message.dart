/// 统一推送消息模型
///
/// 将 FCM 和极光的消息格式统一为此模型，
/// 便于业务层统一处理
class PushMessage {
  /// 通知标题
  final String? title;

  /// 通知内容
  final String? body;

  /// 自定义数据
  final Map<String, dynamic> data;

  /// 折叠键（用于消息去重/替换）
  final String? collapseKey;

  /// 发送时间
  final DateTime? sentTime;

  const PushMessage({
    this.title,
    this.body,
    required this.data,
    this.collapseKey,
    this.sentTime,
  });

  /// 从 FCM RemoteMessage 转换
  ///
  /// FCM 消息格式:
  /// ```
  /// RemoteMessage {
  ///   notification: RemoteNotification { title, body }
  ///   data: Map<String, dynamic>
  ///   collapseKey: String?
  ///   sentTime: DateTime?
  /// }
  /// ```
  factory PushMessage.fromFcmData({
    String? title,
    String? body,
    required Map<String, dynamic> data,
    String? collapseKey,
    DateTime? sentTime,
  }) {
    return PushMessage(
      title: title,
      body: body,
      data: data,
      collapseKey: collapseKey,
      sentTime: sentTime,
    );
  }

  /// 从极光消息转换
  ///
  /// 极光消息格式:
  /// ```
  /// {
  ///   'title': '标题',
  ///   'alert': '内容',
  ///   'extras': {...}  // 自定义数据
  /// }
  /// ```
  factory PushMessage.fromJPush(Map<String, dynamic> message) {
    final extras = message['extras'] as Map<String, dynamic>? ?? {};

    return PushMessage(
      title: message['title'] as String?,
      body: message['alert'] as String?,
      data: extras,
      collapseKey: null,
      sentTime: DateTime.now(),
    );
  }

  /// 获取会话 JID（从 data 中提取）
  String? get conversationJid => data['conversation_jid'] as String?;

  /// 获取消息类型
  String? get messageType => data['type'] as String?;

  /// 获取发送者 JID
  String? get senderJid => data['sender_jid'] as String?;

  /// 获取消息 ID
  String? get messageId => data['message_id'] as String?;

  /// 是否为 IM 消息
  bool get isImMessage => messageType == 'im_message';

  @override
  String toString() =>
      'PushMessage(title: $title, body: $body, type: $messageType, data: $data)';

  /// 创建副本
  PushMessage copyWith({
    String? title,
    String? body,
    Map<String, dynamic>? data,
    String? collapseKey,
    DateTime? sentTime,
  }) {
    return PushMessage(
      title: title ?? this.title,
      body: body ?? this.body,
      data: data ?? this.data,
      collapseKey: collapseKey ?? this.collapseKey,
      sentTime: sentTime ?? this.sentTime,
    );
  }
}
