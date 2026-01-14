import '../../../../../core/logging/logger.dart';

/// 统一推送消息模型
///
/// 将各平台的消息格式统一为此模型，便于业务层统一处理。
/// 支持的推送来源：
/// - APNs (iOS/macOS)
/// - Pushy (Android)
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

  /// 从 APNs 消息转换（通过 MethodChannel 传递）
  ///
  /// APNs 消息格式:
  /// ```
  /// {
  ///   'title': '标题',
  ///   'body': '内容',
  ///   'type': 'chat_message',
  ///   'conversationId': '123456',
  ///   ...
  /// }
  /// ```
  factory PushMessage.fromApns(Map<String, dynamic> data) {
    Logger.info('═══════════════════════════════════════════════════════════');
    Logger.info('🔍 fromApns 开始解析');
    Logger.debug('🔍 data: $data');
    Logger.debug('🔍 data.keys: ${data.keys.toList()}');
    Logger.info('═══════════════════════════════════════════════════════════');

    return PushMessage(
      title: data['title'] as String?,
      body: data['body'] as String?,
      data: data,
      collapseKey: null,
      sentTime: DateTime.now(),
    );
  }

  /// 从 Pushy 消息转换
  ///
  /// Pushy 消息格式:
  /// ```
  /// {
  ///   'title': '标题',
  ///   'message': '内容',  // Pushy 使用 'message' 而非 'body'
  ///   'type': 'chat_message',
  ///   'conversationId': '123456',
  ///   ...
  /// }
  /// ```
  factory PushMessage.fromPushy(Map<String, dynamic> data) {
    Logger.info('═══════════════════════════════════════════════════════════');
    Logger.info('🔍 fromPushy 开始解析');
    Logger.debug('🔍 data: $data');
    Logger.debug('🔍 data.keys: ${data.keys.toList()}');
    Logger.debug('🔍 data.length: ${data.length}');
    Logger.debug('🔍 type 字段值: ${data['type']}');
    Logger.info('═══════════════════════════════════════════════════════════');

    // Pushy 使用 'message' 字段存储消息内容
    final body = data['message'] as String? ?? data['body'] as String?;

    return PushMessage(
      title: data['title'] as String?,
      body: body,
      data: data,
      collapseKey: null,
      sentTime: DateTime.now(),
    );
  }

  /// 从通用 Map 转换（兼容旧代码）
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
