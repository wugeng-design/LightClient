import 'dart:io';

import 'push_channel.dart';

/// 推送通道检测器
///
/// 根据平台检测使用哪个推送通道：
/// - iOS/macOS: APNs (苹果推送服务)
/// - Android: Pushy (独立于 Google 服务的推送)
///
/// 注意: Pushy 在国内外网络环境均可用，无需区分地区。
class RegionDetector {
  RegionDetector._();

  /// 检测推送通道
  ///
  /// 根据平台返回对应的推送通道：
  /// - iOS/macOS: APNs
  /// - Android: Pushy
  static Future<PushChannel> detectPushChannel() async {
    // iOS/macOS 使用 APNs
    if (Platform.isIOS || Platform.isMacOS) {
      return PushChannel.apns;
    }

    // Android 统一使用 Pushy
    // Pushy 不依赖 Google 服务，国内外均可用
    return PushChannel.pushy;
  }
}
