/// IM Debug 页面辅助类
///
/// 包含：
/// - DebugLogEntry: 日志条目
/// - MockPersistenceQueue: Mock 持久化队列
/// - DebugEventFormatter: 事件格式化
library;

import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/storage/persistence_queue.dart';
import 'package:arise_edx/features/im_v2/domain/actions/persistence_action.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';

/// 日志条目
class DebugLogEntry {
  final DateTime time;
  final String type;
  final String details;
  final String? conversationBareJid;

  DebugLogEntry({
    required this.time,
    required this.type,
    required this.details,
    this.conversationBareJid,
  });

  /// 格式化为字符串（用于复制）
  String toFormattedString() {
    return '${time.toIso8601String()} [$type] $details';
  }
}

/// Mock PersistenceQueue（用于调试，不做实际持久化）
class MockPersistenceQueue implements PersistenceQueue {
  @override
  Future<void> enqueue(List<PersistenceAction> actions) async {}

  @override
  void enqueueAsync(List<PersistenceAction> actions) {}

  @override
  Future<void> flush() async {}

  @override
  void clear() {}

  @override
  int get pendingCount => 0;

  @override
  bool get isProcessing => false;

  @override
  bool get isDatabaseAvailable => true;

  @override
  void resetDatabaseAvailability() {}

  @override
  int get queueLength => 0;

  @override
  Future<void> prepareShutdown() async {}

  @override
  void dispose() {}
}

/// 事件格式化工具
class DebugEventFormatter {
  const DebugEventFormatter._();

  /// 格式化事件详情
  static String formatEventDetails(IMEvent event) {
    switch (event) {
      case ConnectionStateChanged():
        final err = event.errorMessage;
        return 'state: ${event.state}${err != null ? ', error: $err' : ''}';
      case MessageReceived():
        return 'from: ${event.message.fromJid}, body: ${event.message.body}';
      case MessageStatusUpdated():
        return 'id: ${event.messageId}, status: ${event.newStatus}';
      case ChatStateChanged():
        return 'conversationBareJid: ${event.conversationBareJid}, state: ${event.state}';
      case PresenceChanged():
        return 'userBareJid: ${event.userBareJid}, show: ${event.presence.show}';
      case SystemError():
        return 'source: ${event.source}, error: ${event.error}';
      default:
        return event.toString();
    }
  }

  /// 获取事件关联的会话 JID
  static String? getEventConversation(IMEvent event) {
    switch (event) {
      case MessageReceived():
        final msg = event.message;
        return JidHelper.toBareJid(msg.isSentByMe ? msg.toJid : msg.fromJid);
      case ChatStateChanged():
        return JidHelper.toBareJid(event.conversationBareJid);
      case PresenceChanged():
        return JidHelper.toBareJid(event.userBareJid);
      default:
        return null;
    }
  }

  /// 创建日志条目
  static DebugLogEntry createLogEntry(IMEvent event) {
    return DebugLogEntry(
      time: DateTime.now(),
      type: event.runtimeType.toString(),
      details: formatEventDetails(event),
      conversationBareJid: getEventConversation(event),
    );
  }
}
