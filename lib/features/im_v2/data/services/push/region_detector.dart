import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'push_channel.dart';

/// 地区检测器
///
/// 用于检测用户所在地区，决定使用哪个推送通道：
/// - iOS 用户: APNs (直接走苹果推送)
/// - Android 国内用户: 极光推送 (JPush)
/// - Android 海外用户: FCM
///
/// 检测优先级：
/// 1. 平台检测 (iOS 直接使用 APNs)
/// 2. 用户手动设置（如有）
/// 3. 设备地区设置
/// 4. 时区检测
class RegionDetector {
  /// SharedPreferences key
  static const String _pushRegionKey = 'push_region';

  /// 中国大陆地区代码
  static const String _chinaRegionCode = 'CN';

  /// 检测是否在中国大陆
  ///
  /// 返回 true 表示用户在中国大陆，Android 应使用极光推送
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
  /// 根据平台和用户地区返回推荐的推送通道：
  /// - iOS: 始终使用 APNs
  /// - Android 国内: 极光推送
  /// - Android 海外: FCM（如已配置），否则回退到极光
  static Future<PushChannel> detectPushChannel() async {
    // iOS 直接使用 APNs
    if (Platform.isIOS) {
      return PushChannel.apns;
    }

    // Android 根据地区选择
    final isChina = await isMainlandChina();

    if (isChina) {
      return PushChannel.jpush;
    }

    // 海外设备：优先使用 FCM，但 Debug 模式下如果没有配置 Firebase，使用极光
    // 注意：生产环境应该配置 google-services.json
    if (kDebugMode) {
      // Debug 模式下，暂时使用极光推送以便测试
      // TODO: 配置 Firebase 后可移除此逻辑
      debugPrint('Debug 模式：Android 海外设备使用极光推送进行测试');
      return PushChannel.jpush;
    }

    return PushChannel.fcm;
  }

  /// 手动设置地区
  ///
  /// 允许用户手动选择推送通道（仅对 Android 有效）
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
