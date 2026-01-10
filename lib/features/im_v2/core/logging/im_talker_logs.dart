/// IM 模块自定义 Talker 日志类型
///
/// 扩展 TalkerLog 提供 IM 专用的结构化日志
/// 便于在 TalkerScreen 中按类型过滤
///
/// 使用方式:
/// ```dart
/// TalkerLoggerAdapter.instance.log(
///   ImMessageLog(
///     messageId: 'msg_123',
///     action: 'send',
///     message: '发送消息成功',
///   ),
/// );
/// ```
library;

import 'package:talker_flutter/talker_flutter.dart';

import 'im_log_tags.dart';

/// IM 消息日志
///
/// 记录消息相关操作: 发送、接收、删除等
class ImMessageLog extends TalkerLog {
  ImMessageLog({
    required this.messageId,
    required this.action,
    required String message,
    this.conversationId,
    this.extra,
  }) : super(message);

  /// 消息 ID
  final String messageId;

  /// 操作类型: send, receive, delete, retract, read
  final String action;

  /// 会话 ID (可选)
  final String? conversationId;

  /// 额外信息
  final Map<String, dynamic>? extra;

  @override
  String get title => 'IM Message';

  @override
  String get key => 'im_message';

  @override
  AnsiPen get pen => AnsiPen()..green();

  @override
  String generateTextMessage({TimeFormat? timeFormat}) {
    final buffer = StringBuffer();
    buffer.write('[${ImLogTags.message}] ');
    buffer.write('[$action] ');
    buffer.write('id=$messageId ');
    if (conversationId != null) {
      buffer.write('conv=$conversationId ');
    }
    buffer.write(message);
    return buffer.toString();
  }
}

/// IM 连接日志
///
/// 记录连接状态变化
class ImConnectionLog extends TalkerLog {
  ImConnectionLog({
    required this.state,
    required String message,
    this.errorData,
  }) : super(message);

  /// 连接状态: connecting, connected, disconnected, error
  final String state;

  /// 错误信息 (如果有)
  final Error? errorData;

  @override
  String get title => 'IM Connection';

  @override
  String get key => 'im_connection';

  @override
  AnsiPen get pen {
    return switch (state) {
      'connected' => AnsiPen()..green(),
      'connecting' => AnsiPen()..yellow(),
      'disconnected' => AnsiPen()..gray(),
      'error' => AnsiPen()..red(),
      _ => AnsiPen()..white(),
    };
  }

  @override
  String generateTextMessage({TimeFormat? timeFormat}) {
    final buffer = StringBuffer();
    buffer.write('[${ImLogTags.connection}] ');
    buffer.write('[$state] ');
    buffer.write(message);
    if (errorData != null) {
      buffer.write(' | error: $errorData');
    }
    return buffer.toString();
  }
}

/// IM MAM 同步日志
///
/// 记录消息归档同步操作
class ImMamLog extends TalkerLog {
  ImMamLog({
    required this.action,
    required String message,
    this.conversationId,
    this.count,
    this.complete,
  }) : super(message);

  /// 操作类型: start, progress, complete, error
  final String action;

  /// 会话 ID
  final String? conversationId;

  /// 同步数量
  final int? count;

  /// 是否完成
  final bool? complete;

  @override
  String get title => 'IM MAM';

  @override
  String get key => 'im_mam';

  @override
  AnsiPen get pen => AnsiPen()..cyan();

  @override
  String generateTextMessage({TimeFormat? timeFormat}) {
    final buffer = StringBuffer();
    buffer.write('[${ImLogTags.mam}] ');
    buffer.write('[$action] ');
    if (conversationId != null) {
      buffer.write('conv=$conversationId ');
    }
    if (count != null) {
      buffer.write('count=$count ');
    }
    buffer.write(message);
    return buffer.toString();
  }
}

/// IM 会话日志
///
/// 记录会话相关操作
class ImConversationLog extends TalkerLog {
  ImConversationLog({
    required this.conversationId,
    required this.action,
    required String message,
    this.extra,
  }) : super(message);

  /// 会话 ID
  final String conversationId;

  /// 操作类型: create, update, delete, pin, mute, read
  final String action;

  /// 额外信息
  final Map<String, dynamic>? extra;

  @override
  String get title => 'IM Conversation';

  @override
  String get key => 'im_conversation';

  @override
  AnsiPen get pen => AnsiPen()..blue();

  @override
  String generateTextMessage({TimeFormat? timeFormat}) {
    final buffer = StringBuffer();
    buffer.write('[${ImLogTags.conversation}] ');
    buffer.write('[$action] ');
    buffer.write('id=$conversationId ');
    buffer.write(message);
    return buffer.toString();
  }
}

/// IM 群组日志
///
/// 记录群组相关操作
class ImMucLog extends TalkerLog {
  ImMucLog({
    required this.roomId,
    required this.action,
    required String message,
    this.userId,
  }) : super(message);

  /// 群组 ID
  final String roomId;

  /// 操作类型: join, leave, invite, kick, update
  final String action;

  /// 相关用户 ID
  final String? userId;

  @override
  String get title => 'IM MUC';

  @override
  String get key => 'im_muc';

  @override
  AnsiPen get pen => AnsiPen()..magenta();

  @override
  String generateTextMessage({TimeFormat? timeFormat}) {
    final buffer = StringBuffer();
    buffer.write('[${ImLogTags.muc}] ');
    buffer.write('[$action] ');
    buffer.write('room=$roomId ');
    if (userId != null) {
      buffer.write('user=$userId ');
    }
    buffer.write(message);
    return buffer.toString();
  }
}
