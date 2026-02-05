/// 推送导航处理器
///
/// 处理推送通知点击后的页面跳转逻辑，支持：
/// - 聊天消息：切换到消息 Tab
/// - 系统通知：跳转首页 + 弹窗显示通知内容
/// - 深链接跳转（App内页面或外部网页）
///
/// 使用示例:
/// ```dart
/// // 在应用启动时初始化
/// PushNavigationHandler.initialize(router, navigatorKey);
///
/// // 处理通知点击
/// PushNavigationHandler.handleNotificationTap(pushMessage);
/// ```

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/logging/logger.dart';
import '../../data/services/push/push_message.dart';

/// 推送导航处理器
class PushNavigationHandler {
  PushNavigationHandler._();

  /// GoRouter 实例
  static GoRouter? _router;

  /// Navigator Key（用于显示弹窗）
  static GlobalKey<NavigatorState>? _navigatorKey;

  /// 待处理的通知（应用启动前收到的）
  static PushMessage? _pendingNotification;

  /// 是否已初始化
  static bool _initialized = false;

  /// 标记通知已读的回调
  static Future<bool> Function(int notificationId)? _markAsReadCallback;

  /// 初始化导航处理器
  ///
  /// 在应用启动后、GoRouter 创建后调用
  ///
  /// [router] GoRouter 实例
  /// [navigatorKey] Navigator Key，用于显示弹窗
  /// [markAsReadCallback] 标记通知已读的回调函数
  static void initialize(
    GoRouter router, {
    GlobalKey<NavigatorState>? navigatorKey,
    Future<bool> Function(int notificationId)? markAsReadCallback,
  }) {
    _router = router;
    _navigatorKey = navigatorKey;
    _markAsReadCallback = markAsReadCallback;
    _initialized = true;

    // 处理待处理的通知
    if (_pendingNotification != null) {
      final notification = _pendingNotification;
      _pendingNotification = null;
      handleNotificationTap(notification!);
    }

    Logger.info('📬 推送导航处理器初始化完成');
  }

  /// 打印推送通知的详细信息
  static void _logPushNotification(PushMessage message) {
    final buffer = StringBuffer();
    buffer.writeln('═══════════════════════════════════════════════════════════');
    buffer.writeln('📬 收到推送通知');
    buffer.writeln('───────────────────────────────────────────────────────────');
    buffer.writeln('标题: ${message.title ?? "(无)"}');
    buffer.writeln('内容: ${message.body ?? "(无)"}');
    buffer.writeln('───────────────────────────────────────────────────────────');
    buffer.writeln('📦 extras 数据:');
    if (message.data.isEmpty) {
      buffer.writeln('  (空)');
    } else {
      message.data.forEach((key, value) {
        buffer.writeln('  $key: $value');
      });
    }
    buffer.writeln('───────────────────────────────────────────────────────────');
    final type = message.data['type'] as String? ?? 'unknown';
    buffer.writeln('通知类型: $type');
    buffer.write('═══════════════════════════════════════════════════════════');

    Logger.info(buffer.toString());
  }

  /// 处理通知点击
  ///
  /// 根据推送消息内容跳转到对应页面
  ///
  /// [message] 推送消息
  static void handleNotificationTap(PushMessage message) {
    Logger.info('📬 ========== handleNotificationTap 被调用 ==========');
    Logger.info('📬 _initialized: $_initialized');
    Logger.info('📬 _router: ${_router != null ? "已设置" : "null"}');
    Logger.info('📬 _navigatorKey: ${_navigatorKey != null ? "已设置" : "null"}');

    // 如果 router 未初始化，暂存消息等待初始化后处理
    if (!_initialized || _router == null) {
      Logger.info('📬 ⚠️ Router 未初始化，暂存通知待处理');
      _pendingNotification = message;
      return;
    }

    // 打印详细的推送通知信息
    _logPushNotification(message);

    try {
      final notificationType = message.data['type'] as String?;
      Logger.info('📬 通知类型 (type): $notificationType');

      switch (notificationType) {
        case 'chat_message':
          Logger.info('📬 → 处理聊天消息');
          _handleChatMessage(message);
          break;

        case 'system_notification':
          Logger.info('📬 → 处理系统通知');
          _handleSystemNotification(message);
          break;

        case 'deep_link':
          Logger.info('📬 → 处理深链接');
          _handleDeepLink(message);
          break;

        default:
          Logger.info('📬 → 未知类型，使用默认处理');
          _handleDefault(message);
      }
    } catch (e) {
      Logger.error('📬 ❌ 处理推送通知跳转失败', error: e);
      // 降级处理：跳转到首页
      _router?.go('/');
    }
  }

  /// 处理聊天消息通知
  ///
  /// 切换到消息 Tab
  ///
  /// extras 示例:
  /// ```json
  /// {
  ///   "type": "chat_message",
  ///   "notificationId": "10001",
  ///   "conversationId": "123456",
  ///   "conversationType": "1",
  ///   "senderId": "789",
  ///   "senderName": "张三"
  /// }
  /// ```
  static void _handleChatMessage(PushMessage message) {
    final conversationId = message.data['conversationId'] as String?;
    final senderName = message.data['senderName'] as String?;

    Logger.debug('收到聊天消息通知: conversationId=$conversationId, sender=$senderName');

    // 切换到消息 Tab（index = 1）
    _router?.go('/', extra: {'tab': 1});
  }

  /// 处理系统通知
  ///
  /// 跳转到首页并弹出通知弹窗
  ///
  /// extras 示例:
  /// ```json
  /// {
  ///   "type": "system_notification",
  ///   "notificationId": "10002",
  ///   "category": "system",
  ///   "priority": "2"
  /// }
  /// ```
  static void _handleSystemNotification(PushMessage message) {
    final notificationId = message.data['notificationId'] as String?;
    final category = message.data['category'] as String?;

    Logger.info('📬 ========== 处理系统通知 ==========');
    Logger.info('📬 notificationId: $notificationId');
    Logger.info('📬 category: $category');
    Logger.info('📬 title: ${message.title}');
    Logger.info('📬 body: ${message.body}');
    Logger.debug('📬 data: ${message.data}');

    // 先跳转到首页
    Logger.info('📬 跳转到首页...');
    _router?.go('/');

    // 延迟显示弹窗，确保页面已加载
    Logger.info('📬 300ms 后显示弹窗...');
    Future.delayed(const Duration(milliseconds: 300), () {
      Logger.info('📬 延迟结束，准备显示弹窗');
      _showSystemNotificationDialog(message);
    });
  }

  /// 显示系统通知弹窗
  static void _showSystemNotificationDialog(PushMessage message) {
    Logger.info('📬 ========== _showSystemNotificationDialog ==========');
    Logger.info('📬 _navigatorKey: ${_navigatorKey != null ? "已设置" : "null"}');
    Logger.info('📬 _navigatorKey?.currentContext: ${_navigatorKey?.currentContext != null ? "已获取" : "null"}');

    final context = _navigatorKey?.currentContext;
    if (context == null) {
      Logger.info('📬 ❌ 无法获取 context，跳过弹窗显示');
      Logger.info('📬 可能原因: 页面尚未渲染完成或 navigatorKey 未正确设置');
      return;
    }
    Logger.info('📬 ✅ Context 已获取，准备显示弹窗');

    final title = message.title ?? '系统通知';
    final body = message.body ?? '';
    // priority 可能是 int 或 String，统一转为 String
    final priorityValue = message.data['priority'];
    final priority = priorityValue?.toString();

    // 获取 notificationId（可能是 int 或 String）
    final notificationIdValue = message.data['notificationId'];
    int? notificationId;
    if (notificationIdValue != null) {
      if (notificationIdValue is int) {
        notificationId = notificationIdValue;
      } else if (notificationIdValue is String) {
        notificationId = int.tryParse(notificationIdValue);
      }
    }

    Logger.info('📬 弹窗标题: $title');
    Logger.info('📬 弹窗内容: $body');
    Logger.info('📬 通知ID: $notificationId');
    Logger.debug('📬 优先级原始值: $priorityValue (类型: ${priorityValue.runtimeType})');
    Logger.debug('📬 优先级字符串: $priority');

    // 统一的弹窗样式颜色
    const primaryBlue = Color(0xFF166FFF);
    const textDark = Color(0xFF222222);
    const textSecondary = Color(0xFF666666);

    Logger.info('📬 调用 showDialog...');
    showDialog(
      context: context,
      builder: (dialogContext) {
        // 计算最大内容高度：屏幕高度的 50%
        final screenHeight = MediaQuery.of(dialogContext).size.height;
        final maxContentHeight = screenHeight * 0.5;

        return Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          elevation: 0,
          backgroundColor: Colors.white,
          insetPadding: const EdgeInsets.symmetric(horizontal: 40),
          child: SizedBox(
            width: 295, // Figma 设计稿宽度
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 标题区域（固定）
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontFamily: 'PingFang SC',
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: textDark,
                      height: 1.375,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                // 内容区域（自适应高度，超出可滚动）
                if (body.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: maxContentHeight,
                    ),
                    child: Scrollbar(
                      thumbVisibility: true,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Text(
                          body,
                          style: const TextStyle(
                            fontFamily: 'PingFang SC',
                            fontSize: 14,
                            fontWeight: FontWeight.w400,
                            color: textSecondary,
                            height: 1.57,
                          ),
                          textAlign: TextAlign.left,
                        ),
                      ),
                    ),
                  ),
                ],
                // 按钮区域
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: GestureDetector(
                    onTap: () async {
                      Navigator.of(dialogContext).pop();
                      // 标记通知已读
                      if (notificationId != null && _markAsReadCallback != null) {
                        Logger.info('📬 标记通知 $notificationId 为已读...');
                        try {
                          final success = await _markAsReadCallback!(notificationId);
                          if (success) {
                            Logger.info('📬 ✅ 通知 $notificationId 已标记为已读');
                          } else {
                            Logger.debug('📬 ⚠️ 通知 $notificationId 标记已读失败');
                          }
                        } catch (e) {
                          Logger.error('📬 ❌ 标记通知已读时出错', error: e);
                        }
                      } else {
                        if (notificationId == null) {
                          Logger.debug('📬 ⚠️ 通知ID为空，跳过标记已读');
                        }
                        if (_markAsReadCallback == null) {
                          Logger.debug('📬 ⚠️ 标记已读回调未设置');
                        }
                      }
                    },
                    behavior: HitTestBehavior.opaque,
                    child: Container(
                      height: 44,
                      alignment: Alignment.center,
                      child: const Text(
                        '我知道了',
                        style: TextStyle(
                          fontFamily: 'PingFang SC',
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                          color: primaryBlue,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// 处理深链接
  ///
  /// 根据 urlType 跳转到 App 内页面或打开外部网页
  ///
  /// extras 示例:
  /// ```json
  /// {
  ///   "type": "deep_link",
  ///   "notificationId": "10003",
  ///   "url": "/course/detail?id=123",
  ///   "urlType": "page",
  ///   "title": "新课程发布"
  /// }
  /// ```
  static void _handleDeepLink(PushMessage message) {
    final url = message.data['url'] as String?;
    final urlType = message.data['urlType'] as String?;
    final title = message.data['title'] as String?;

    if (url == null || url.isEmpty) {
      Logger.debug('深链接通知缺少 url');
      _router?.go('/');
      return;
    }

    Logger.debug('处理深链接: $url (类型: $urlType, 标题: $title)');

    if (urlType == 'web') {
      // 外部网页：使用 url_launcher 打开
      _openWebUrl(url);
    } else {
      // App 内页面（page 或默认）
      _navigateToPage(url);
    }
  }

  /// 打开外部网页
  static Future<void> _openWebUrl(String url) async {
    try {
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        Logger.debug('无法打开 URL: $url');
        _router?.go('/');
      }
    } catch (e) {
      Logger.debug('打开外部链接失败: $e');
      _router?.go('/');
    }
  }

  /// 导航到 App 内页面
  static void _navigateToPage(String url) {
    // 确保路径以 / 开头
    final path = url.startsWith('/') ? url : '/$url';

    // 验证是否是有效的 App 内路径
    if (_isValidAppPath(path)) {
      Logger.debug('跳转到 App 页面: $path');
      _router?.push(path);
    } else {
      Logger.debug('无效的 App 路径: $path');
      _router?.go('/');
    }
  }

  /// 验证是否是有效的 App 内路径
  static bool _isValidAppPath(String path) {
    // 基本验证：以 / 开头，不包含协议
    if (!path.startsWith('/')) return false;
    if (path.contains('://')) return false;

    // 允许的路径前缀
    const allowedPrefixes = [
      '/course',
      '/chat',
      '/notifications',
      '/messages',
      '/profile',
      '/assignments',
      '/workspace',
      '/about',
      '/feedback',
    ];

    // 检查是否匹配允许的路径
    for (final prefix in allowedPrefixes) {
      if (path.startsWith(prefix)) return true;
    }

    // 根路径也允许
    if (path == '/') return true;

    return false;
  }

  /// 默认处理
  ///
  /// 无法识别类型时的降级处理
  static void _handleDefault(PushMessage message) {
    Logger.debug('未识别的通知类型，跳转到首页');

    // 尝试从 data 中提取可用信息
    final conversationId = message.data['conversationId'] as String?;
    if (conversationId != null) {
      _router?.push('/chat/$conversationId');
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
    Logger.debug('推送导航处理器已重置');
  }
}

/// 推送消息数据字段常量
///
/// 服务端推送的 extras 数据格式约定
class PushMessageData {
  PushMessageData._();

  // ========== 通用字段 ==========

  /// 通知类型
  ///
  /// 可选值:
  /// - chat_message: 聊天消息
  /// - system_notification: 系统通知
  /// - deep_link: 深链接
  static const String keyType = 'type';

  /// 通知记录ID（用于标记已读等操作）
  static const String keyNotificationId = 'notificationId';

  // ========== 聊天消息字段 (chat_message) ==========

  /// 会话 ID
  static const String keyConversationId = 'conversationId';

  /// 会话类型：0-单聊 1-群聊 2-公告群 3-班级群 4-系统单聊
  static const String keyConversationType = 'conversationType';

  /// 发送者用户ID
  static const String keySenderId = 'senderId';

  /// 发送者名称
  static const String keySenderName = 'senderName';

  /// 发送者头像URL
  static const String keySenderAvatar = 'senderAvatar';

  /// 消息类型：text/image/voice/file
  static const String keyMessageType = 'messageType';

  /// 消息预览内容
  static const String keyMessagePreview = 'messagePreview';

  // ========== 系统通知字段 (system_notification) ==========

  /// 通知分类：system/course/assignment/announcement
  static const String keyCategory = 'category';

  /// 优先级：1-普通 2-重要 3-紧急
  static const String keyPriority = 'priority';

  // ========== 深链接字段 (deep_link) ==========

  /// 跳转地址（页面路径或完整URL）
  static const String keyUrl = 'url';

  /// 链接类型：page-App内页面 / web-外部网页
  static const String keyUrlType = 'urlType';

  /// 页面标题（可选）
  static const String keyTitle = 'title';
}

/// 推送消息类型枚举
enum PushMessageType {
  /// 聊天消息 - 收到新消息时推送
  chatMessage('chat_message'),

  /// 系统通知 - 系统公告、账号安全等
  systemNotification('system_notification'),

  /// 深链接 - 课程详情、作业提交、活动页等
  deepLink('deep_link'),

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
      default:
        return PushMessageType.unknown;
    }
  }
}

/// 会话类型枚举
enum ConversationType {
  /// 单聊
  single('0'),

  /// 群聊
  group('1'),

  /// 公告群
  announcement('2'),

  /// 班级群
  classGroup('3'),

  /// 系统单聊
  system('4');

  const ConversationType(this.value);

  final String value;

  static ConversationType fromString(String? value) {
    switch (value) {
      case '0':
        return ConversationType.single;
      case '1':
        return ConversationType.group;
      case '2':
        return ConversationType.announcement;
      case '3':
        return ConversationType.classGroup;
      case '4':
        return ConversationType.system;
      default:
        return ConversationType.single;
    }
  }
}

/// 深链接类型枚举
enum DeepLinkType {
  /// App 内页面
  page('page'),

  /// 外部网页
  web('web');

  const DeepLinkType(this.value);

  final String value;

  static DeepLinkType fromString(String? value) {
    if (value == 'web') {
      return DeepLinkType.web;
    }
    return DeepLinkType.page;
  }
}

/// 通知优先级枚举
enum NotificationPriority {
  /// 普通
  normal('1'),

  /// 重要
  important('2'),

  /// 紧急
  urgent('3');

  const NotificationPriority(this.value);

  final String value;

  static NotificationPriority fromString(String? value) {
    switch (value) {
      case '2':
        return NotificationPriority.important;
      case '3':
        return NotificationPriority.urgent;
      default:
        return NotificationPriority.normal;
    }
  }
}
