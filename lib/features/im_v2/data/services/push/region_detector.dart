import 'dart:ui';

import 'package:shared_preferences/shared_preferences.dart';

import 'push_channel.dart';

/// 地区检测器
///
/// 用于检测用户所在地区，决定使用哪个推送通道：
/// - 国内用户使用极光推送 (JPush)
/// - 海外用户使用 FCM
///
/// 检测优先级：
/// 1. 用户手动设置（如有）
/// 2. 设备地区设置
/// 3. 时区检测
class RegionDetector {
  /// SharedPreferences key
  static const String _pushRegionKey = 'push_region';

  /// 中国大陆地区代码
  static const String _chinaRegionCode = 'CN';

  /// 检测是否在中国大陆
  ///
  /// 返回 true 表示用户在中国大陆，应使用极光推送
  static Future<bool> isMainlandChina() async {
    // 1. 检查用户手动设置
    final prefs = await SharedPreferences.getInstance();
    final manualRegion = prefs.getString(_pushRegionKey);
    if (manualRegion != null) {
      return manualRegion == _chinaRegionCode;
    }

    // 2. 设备地区设置
    final locale = PlatformDispatcher.instance.locale;
    if (locale.countryCode == _chinaRegionCode) {
      return true;
    }

    // 3. 时区检测
    // 中国使用 UTC+8 时区
    final timeZoneName = DateTime.now().timeZoneName;
    final timeZoneOffset = DateTime.now().timeZoneOffset;

    // 检查时区名称
    if (timeZoneName.contains('CST') ||
        timeZoneName.contains('Asia/Shanghai') ||
        timeZoneName.contains('Asia/Chongqing') ||
        timeZoneName.contains('Asia/Harbin') ||
        timeZoneName.contains('Asia/Urumqi')) {
      return true;
    }

    // 检查时区偏移 (UTC+8)
    if (timeZoneOffset.inHours == 8) {
      // 还需要排除其他 UTC+8 地区（新加坡、马来西亚、菲律宾等）
      // 但这些地区也可以使用极光推送，所以暂时不做区分
      return true;
    }

    return false;
  }

  /// 检测推送通道
  ///
  /// 根据用户地区返回推荐的推送通道
  static Future<PushChannel> detectPushChannel() async {
    final isChina = await isMainlandChina();
    return isChina ? PushChannel.jpush : PushChannel.fcm;
  }

  /// 手动设置地区
  ///
  /// 允许用户手动选择推送通道
  /// - [regionCode]: 'CN' 表示中国大陆，其他值表示海外
  static Future<void> setManualRegion(String regionCode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_pushRegionKey, regionCode);
  }

  /// 清除手动设置
  ///
  /// 恢复为自动检测
  static Future<void> clearManualRegion() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_pushRegionKey);
  }

  /// 获取当前手动设置的地区
  ///
  /// 返回 null 表示使用自动检测
  static Future<String?> getManualRegion() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_pushRegionKey);
  }
}
