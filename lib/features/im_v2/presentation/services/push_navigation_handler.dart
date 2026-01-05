/// 推送导航处理器
///
/// 处理推送通知点击后的页面跳转逻辑，支持：
/// - 聊天消息跳转到对话页面
/// - 系统通知跳转到通知中心
/// - 深链接跳转
/// - 自定义数据处理
///
/// 使用示例:
/// ```dart
/// // 在应用启动时初始化
/// PushNavigationHandler.initialize(router);
///
/// // 处理通知点击
/// PushNavigationHandler.handleNotificationTap(pushMessage);
/// ```

import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';

import '../../data/services/push/push_message.dart';

/// 推送导航处理器
class PushNavigationHandler {
  PushNavigationHandler._();

  /// GoRouter 实例
  static GoRouter? _router;

  /// 待处理的通知（应用启动前收到的）
  static PushMessage? _pendingNotification;

  /// 是否已初始化
  static bool _initialized = false;

  /// 初始化导航处理器
  ///
  /// 在应用启动后、GoRouter 创建后调用
  ///
  /// [router] GoRouter 实例
  static void initialize(GoRouter router) {
    _router = router;
    _initialized = true;

    // 处理待处理的通知
    if (_pendingNotification != null) {
      final notification = _pendingNotification;
      _pendingNotification = null;
      handleNotificationTap(notification!);
    }

    debugPrint('推送导航处理器初始化完成');
  }

  /// 处理通知点击
  ///
  /// 根据推送消息内容跳转到对应页面
  ///
  /// [message] 推送消息
  static void handleNotificationTap(PushMessage message) {
    // 如果 router 未初始化，暂存消息等待初始化后处理
    if (!_initialized || _router == null) {
      debugPrint('Router 未初始化，暂存通知待处理');
      _pendingNotification = message;
      return;
    }

    debugPrint('处理推送通知点击: ${message.title}');
    debugPrint('通知数据: ${message.data}');

    try {
      final notificationType = message.data['type'] as String?;

      switch (notificationType) {
        case 'chat_message':
          _handleChatMessage(message);
          break;

        case 'system_notification':
          _handleSystemNotification(message);
          break;

        case 'deep_link':
          _handleDeepLink(message);
          break;

        case 'conversation':
          _handleConversation(message);
          break;

        default:
          _handleDefault(message);
      }
    } catch (e) {
      debugPrint('处理推送通知跳转失败: $e');
      // 降级处理：跳转到首页
      _router?.go('/');
    }
  }

  /// 处理聊天消息通知
  ///
  /// 跳转到指定的聊天会话
  static void _handleChatMessage(PushMessage message) {
    final conversationJid = message.data['conversation_jid'] as String?;
    final conversationId = message.data['conversation_id'] as String?;
    final messageId = message.data['message_id'] as String?;

    if (conversationJid != null || conversationId != null) {
      final id = conversationJid ?? conversationId!;
      debugPrint('跳转到聊天会话: $id');

      // 跳转到聊天页面，可选定位到具体消息
      if (messageId != null) {
        _router?.push('/chat/$id?message_id=$messageId');
      } else {
        _router?.push('/chat/$id');
      }
    } else {
      debugPrint('聊天消息通知缺少 conversation_jid/conversation_id');
      _router?.go('/conversations');
    }
  }

  /// 处理系统通知
  ///
  /// 跳转到通知中心
  static void _handleSystemNotification(PushMessage message) {
    final notificationId = message.data['notification_id'] as String?;

    debugPrint('跳转到系统通知: $notificationId');

    if (notificationId != null) {
      _router?.push('/notifications?id=$notificationId');
    } else {
      _router?.push('/notifications');
    }
  }

  /// 处理深链接
  ///
  /// 根据深链接 URL 跳转
  static void _handleDeepLink(PushMessage message) {
    final deepLink = message.data['deep_link'] as String?;
    final url = message.data['url'] as String?;

    final targetUrl = deepLink ?? url;

    if (targetUrl != null) {
      debugPrint('跳转到深链接: $targetUrl');

      // 验证深链接格式
      if (targetUrl.startsWith('/')) {
        _router?.push(targetUrl);
      } else {
        debugPrint('无效的深链接格式: $targetUrl');
        _router?.go('/');
      }
    } else {
      debugPrint('深链接通知缺少 deep_link/url');
      _router?.go('/');
    }
  }

  /// 处理会话通知
  ///
  /// 跳转到会话列表或指定会话
  static void _handleConversation(PushMessage message) {
    final conversationJid = message.data['conversation_jid'] as String?;

    if (conversationJid != null) {
      debugPrint('跳转到会话: $conversationJid');
      _router?.push('/chat/$conversationJid');
    } else {
      debugPrint('跳转到会话列表');
      _router?.go('/conversations');
    }
  }

  /// 默认处理
  ///
  /// 无法识别类型时的降级处理
  static void _handleDefault(PushMessage message) {
    debugPrint('未识别的通知类型，跳转到首页');

    // 如果有 conversation_jid，尝试跳转到聊天
    final conversationJid = message.data['conversation_jid'] as String?;
    if (conversationJid != null) {
      _router?.push('/chat/$conversationJid');
      return;
    }

    // 否则跳转到首页
    _router?.go('/');
  }

  /// 重置处理器（用于测试或重启）
  static void reset() {
    _router = null;
    _pendingNotification = null;
    _initialized = false;
    debugPrint('推送导航处理器已重置');
  }
}

/// 推送消息数据结构定义
///
/// 服务端推送的数据格式约定
class PushMessageData {
  /// 通知类型
  ///
  /// 可选值:
  /// - chat_message: 聊天消息
  /// - system_notification: 系统通知
  /// - deep_link: 深链接
  /// - conversation: 会话通知
  static const String keyType = 'type';

  /// 会话 JID
  static const String keyConversationJid = 'conversation_jid';

  /// 会话 ID
  static const String keyConversationId = 'conversation_id';

  /// 消息 ID
  static const String keyMessageId = 'message_id';

  /// 通知 ID
  static const String keyNotificationId = 'notification_id';

  /// 深链接 URL
  static const String keyDeepLink = 'deep_link';

  /// URL
  static const String keyUrl = 'url';
}

/// 推送消息类型枚举
enum PushMessageType {
  /// 聊天消息
  chatMessage('chat_message'),

  /// 系统通知
  systemNotification('system_notification'),

  /// 深链接
  deepLink('deep_link'),

  /// 会话通知
  conversation('conversation'),

  /// 未知类型
  unknown('unknown');

  const PushMessageType(this.value);

  final String value;

  /// 从字符串解析
  static PushMessageType fromString(String? value) {
    switch (value) {
      case 'chat_message':
        return PushMessageType.chatMessage;
      case 'system_notification':
        return PushMessageType.systemNotification;
      case 'deep_link':
        return PushMessageType.deepLink;
      case 'conversation':
        return PushMessageType.conversation;
      default:
        return PushMessageType.unknown;
    }
  }
}
