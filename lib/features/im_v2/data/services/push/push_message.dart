import '../../../../../core/logging/logger.dart';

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
  ///   data: Map<String, dynamic>  // 自定义数据直接在这里
  ///   collapseKey: String?
  ///   sentTime: DateTime?
  /// }
  /// ```
  ///
  /// 与极光推送的区别：
  /// - FCM 的自定义数据直接在 data 字段中
  /// - 不需要从嵌套的 Map 中提取
  /// - 数据结构更简洁
  factory PushMessage.fromFcmData({
    String? title,
    String? body,
    required Map<String, dynamic> data,
    String? collapseKey,
    DateTime? sentTime,
  }) {
    Logger.info('═══════════════════════════════════════════════════════════');
    Logger.info('🔍 fromFcmData 开始解析');
    Logger.debug('🔍 title: $title');
    Logger.debug('🔍 body: $body');
    Logger.debug('🔍 data: $data');
    Logger.debug('🔍 data.keys: ${data.keys.toList()}');
    Logger.debug('🔍 data.length: ${data.length}');
    Logger.debug('🔍 type 字段值: ${data['type']}');
    Logger.info('═══════════════════════════════════════════════════════════');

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
  ///   'extras': {...},  // 自定义数据（旧格式）
  ///   'cn.jpush.android.EXTRA': {...}  // 自定义数据（Android 新格式）
  /// }
  /// ```
  factory PushMessage.fromJPush(Map<String, dynamic> message) {
    // 极光推送的数据结构：
    // onOpenNotification 回调中，message 结构为：
    // {
    //   'alert': '通知内容',
    //   'title': '通知标题',
    //   'extras': {
    //     'cn.jpush.android.ALERT_TYPE': -1,
    //     'cn.jpush.android.MSG_ID': '...',
    //     'cn.jpush.android.NOTIFICATION_ID': '...',
    //     'cn.jpush.android.EXTRA': {
    //       'notificationId': '...',
    //       'type': 'system_notification',
    //       'category': '...',
    //       ...
    //     }
    //   }
    // }

    Logger.info('═══════════════════════════════════════════════════════════');
    Logger.info('🔍 fromJPush 开始解析');

    // 将自定义数据转换为 Map<String, dynamic>
    final data = <String, dynamic>{};

    // 极光的自定义数据在 extras['cn.jpush.android.EXTRA'] 中
    final extras = message['extras'];
    if (extras != null && extras is Map) {
      Logger.debug('🔍 找到 extras 字段');

      // 尝试从 extras['cn.jpush.android.EXTRA'] 获取自定义数据
      final androidExtra = extras['cn.jpush.android.EXTRA'];
      if (androidExtra != null && androidExtra is Map) {
        Logger.info('✅ 使用 extras["cn.jpush.android.EXTRA"] 解析自定义数据');
        for (final entry in androidExtra.entries) {
          final key = entry.key.toString();
          final value = entry.value;
          data[key] = value;
          Logger.debug('  $key = $value');
        }
      } else {
        Logger.debug('⚠️ extras["cn.jpush.android.EXTRA"] 不存在或不是 Map，使用 extras 所有字段');
        // 降级：直接使用 extras 的所有字段
        for (final entry in extras.entries) {
          // 跳过极光的内部字段
          final key = entry.key.toString();
          if (!key.startsWith('cn.jpush.android.')) {
            data[key] = entry.value;
          }
        }
      }
    } else {
      Logger.debug('⚠️ extras 不存在或不是 Map');
    }

    Logger.info('🔍 解析完成！');
    Logger.info('🔍 最终 data: $data');
    Logger.info('🔍 data.keys: ${data.keys.toList()}');
    Logger.info('🔍 type 字段值: ${data['type']}');
    Logger.info('═══════════════════════════════════════════════════════════');

    return PushMessage(
      title: message['title'] as String?,
      body: message['alert'] as String?,
      data: data,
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
