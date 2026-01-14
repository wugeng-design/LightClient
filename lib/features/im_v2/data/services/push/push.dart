/// 推送服务模块
///
/// 提供统一的推送通知服务，支持：
/// - APNs (Apple Push Notification) - iOS/macOS 用户
/// - Pushy - Android 用户（不依赖 Google 服务）
/// - 本地通知 - 前台消息展示
///
/// 使用示例:
/// ```dart
/// // 检测推送通道
/// final channel = await RegionDetector.detectPushChannel();
///
/// // 创建推送服务
/// final pushService = PushServiceFactory.create(channel);
/// await pushService.initialize();
///
/// // 监听消息
/// pushService.onMessage.listen((message) {
///   print('收到消息: ${message.title}');
/// });
/// ```
library;

export 'push_channel.dart';
export 'push_message.dart';
export 'push_notification_service.dart';
export 'apns_push_service.dart';
export 'pushy_push_service.dart';
export 'region_detector.dart';
export 'push_service_factory.dart';
export 'local_notification_service_impl.dart';
export 'notification_permission_service.dart';
