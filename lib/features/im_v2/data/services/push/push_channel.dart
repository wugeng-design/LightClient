/// 推送通道枚举
///
/// 定义支持的推送服务通道：
/// - [apns]: Apple Push Notification service (iOS)
/// - [fcm]: Firebase Cloud Messaging (Android 海外用户)
/// - [jpush]: 极光推送 (Android 国内用户)
enum PushChannel {
  /// Apple Push Notification service
  ///
  /// 适用于 iOS 用户，直接走苹果推送服务
  apns,

  /// Firebase Cloud Messaging
  ///
  /// 适用于 Android 海外用户，通过 Google 服务推送
  fcm,

  /// 极光推送
  ///
  /// 适用于 Android 国内用户，国内网络环境更稳定
  jpush,
}

/// PushChannel 扩展方法
extension PushChannelExtension on PushChannel {
  /// 获取通道名称
  String get name {
    switch (this) {
      case PushChannel.apns:
        return 'apns';
      case PushChannel.fcm:
        return 'fcm';
      case PushChannel.jpush:
        return 'jpush';
    }
  }

  /// 获取通道显示名称
  String get displayName {
    switch (this) {
      case PushChannel.apns:
        return 'Apple Push Notification';
      case PushChannel.fcm:
        return 'Firebase Cloud Messaging';
      case PushChannel.jpush:
        return '极光推送';
    }
  }

  /// 从字符串解析通道
  static PushChannel? fromString(String? value) {
    switch (value) {
      case 'apns':
        return PushChannel.apns;
      case 'fcm':
        return PushChannel.fcm;
      case 'jpush':
        return PushChannel.jpush;
      default:
        return null;
    }
  }
}
