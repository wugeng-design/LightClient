import 'push_channel.dart';
import 'push_notification_service.dart';
import 'apns_push_service.dart';
import 'fcm_push_service.dart';
import 'jpush_service.dart';

/// 推送服务工厂
///
/// 根据推送通道创建对应的推送服务实例。
/// 使用工厂模式封装服务创建逻辑，方便扩展和测试。
///
/// 支持的推送服务：
/// - APNs: iOS 平台直接使用苹果推送
/// - FCM: Android 海外用户使用 Firebase
/// - JPush: Android 国内用户使用极光
///
/// 使用示例:
/// ```dart
/// final channel = await RegionDetector.detectPushChannel();
/// final pushService = PushServiceFactory.create(channel);
/// await pushService.initialize();
/// ```
class PushServiceFactory {
  PushServiceFactory._();

  /// 创建推送服务实例
  ///
  /// [channel] 推送通道类型
  /// 返回对应的推送服务实现
  static PushNotificationService create(PushChannel channel) {
    switch (channel) {
      case PushChannel.apns:
        return ApnsPushService();
      case PushChannel.fcm:
        return FcmPushService();
      case PushChannel.jpush:
        return JPushService();
    }
  }
}
