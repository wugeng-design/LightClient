/// 推送通道枚举
///
/// 定义支持的推送服务通道：
/// - [fcm]: Firebase Cloud Messaging (海外用户)
/// - [jpush]: 极光推送 (国内用户)
enum PushChannel {
  /// Firebase Cloud Messaging
  ///
  /// 适用于海外用户，通过 Google 服务推送
  fcm,

  /// 极光推送
  ///
  /// 适用于国内用户，国内网络环境更稳定
  jpush,
}

/// PushChannel 扩展方法
extension PushChannelExtension on PushChannel {
  /// 获取通道名称
  String get name {
    switch (this) {
      case PushChannel.fcm:
        return 'fcm';
      case PushChannel.jpush:
        return 'jpush';
    }
  }

  /// 获取通道显示名称
  String get displayName {
    switch (this) {
      case PushChannel.fcm:
        return 'Firebase Cloud Messaging';
      case PushChannel.jpush:
        return '极光推送';
    }
  }

  /// 从字符串解析通道
  static PushChannel? fromString(String? value) {
    switch (value) {
      case 'fcm':
        return PushChannel.fcm;
      case 'jpush':
        return PushChannel.jpush;
      default:
        return null;
    }
  }
}
