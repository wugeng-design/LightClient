/// 推送通道枚举
///
/// 定义支持的推送服务通道：
/// - [apns]: Apple Push Notification service (iOS/macOS)
/// - [pushy]: Pushy.me (Android)
enum PushChannel {
  /// Apple Push Notification service
  ///
  /// 适用于 iOS/macOS 用户，直接走苹果推送服务
  apns,

  /// Pushy.me 推送服务
  ///
  /// 适用于 Android 用户，不依赖 Google 服务
  /// 使用 MQTT 协议，国内外网络环境均可用
  pushy,
}

/// PushChannel 扩展方法
extension PushChannelExtension on PushChannel {
  /// 获取通道名称
  String get name {
    switch (this) {
      case PushChannel.apns:
        return 'apns';
      case PushChannel.pushy:
        return 'pushy';
    }
  }

  /// 获取通道显示名称
  String get displayName {
    switch (this) {
      case PushChannel.apns:
        return 'Apple Push Notification';
      case PushChannel.pushy:
        return 'Pushy';
    }
  }

  /// 从字符串解析通道
  static PushChannel? fromString(String? value) {
    switch (value) {
      case 'apns':
        return PushChannel.apns;
      case 'pushy':
        return PushChannel.pushy;
      default:
        return null;
    }
  }
}
