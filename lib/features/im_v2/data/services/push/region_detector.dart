import 'dart:io';
import 'dart:ui';

import 'package:shared_preferences/shared_preferences.dart';

import 'push_channel.dart';

/// 地区检测器
///
/// 用于检测用户所在地区，决定使用哪个推送通道：
/// - iOS/macOS 用户: APNs (直接走苹果推送)
/// - Android 国内用户: 极光推送 (JPush)
/// - Android 海外用户: FCM
///
/// 检测优先级：
/// 1. 平台检测 (iOS/macOS 直接使用 APNs)
/// 2. 用户手动设置（如有）
/// 3. 设备地区设置（最可靠）
/// 4. 系统语言检测
/// 5. 时区检测（仅作为辅助参考）
class RegionDetector {
  /// SharedPreferences key
  static const String _pushRegionKey = 'push_region';

  /// 中国大陆地区代码
  static const String _chinaRegionCode = 'CN';

  /// 其他使用 UTC+8 但非中国大陆的地区代码
  /// 这些地区应使用 FCM 而非极光推送
  static const Set<String> _nonChinaUtc8Regions = {
    'SG', // 新加坡
    'MY', // 马来西亚
    'PH', // 菲律宾
    'HK', // 香港
    'MO', // 澳门
    'TW', // 台湾
    'BN', // 文莱
    'ID', // 印度尼西亚（部分地区）
    'AU', // 澳大利亚（西澳）
  };

  /// 检测是否在中国大陆
  ///
  /// 返回 true 表示用户在中国大陆，Android 应使用极光推送
  static Future<bool> isMainlandChina() async {
    // 1. 检查用户手动设置（最高优先级）
    final prefs = await SharedPreferences.getInstance();
    final manualRegion = prefs.getString(_pushRegionKey);
    if (manualRegion != null) {
      return manualRegion == _chinaRegionCode;
    }

    // 2. 设备地区设置（最可靠）
    final locale = PlatformDispatcher.instance.locale;
    final countryCode = locale.countryCode;

    // 明确是中国大陆
    if (countryCode == _chinaRegionCode) {
      return true;
    }

    // 明确是其他 UTC+8 地区，使用 FCM
    if (countryCode != null && _nonChinaUtc8Regions.contains(countryCode)) {
      return false;
    }

    // 3. 系统语言检测（辅助判断）
    final languageCode = locale.languageCode;
    // 简体中文 + 未知地区，倾向于中国大陆
    if (languageCode == 'zh' && countryCode == null) {
      // 进一步检查时区
      final timeZoneName = DateTime.now().timeZoneName;
      if (timeZoneName.contains('Asia/Shanghai') ||
          timeZoneName.contains('Asia/Chongqing') ||
          timeZoneName.contains('Asia/Harbin') ||
          timeZoneName.contains('CST')) {
        return true;
      }
    }

    // 4. 时区检测（仅作为最后手段）
    final timeZoneName = DateTime.now().timeZoneName;

    // 仅匹配明确的中国大陆时区名称
    if (timeZoneName.contains('Asia/Shanghai') ||
        timeZoneName.contains('Asia/Chongqing') ||
        timeZoneName.contains('Asia/Harbin')) {
      return true;
    }

    // UTC+8 但无法确定地区时，默认使用 FCM（更通用）
    // 这样可以避免海外用户误用极光推送
    return false;
  }

  /// 检测推送通道
  ///
  /// 根据平台和用户地区返回推荐的推送通道：
  /// - iOS/macOS: 始终使用 APNs
  /// - Android 国内: 极光推送
  /// - Android 海外: FCM
  static Future<PushChannel> detectPushChannel() async {
    // iOS/macOS 直接使用 APNs
    if (Platform.isIOS || Platform.isMacOS) {
      return PushChannel.apns;
    }

    // Android 根据地区选择
    final isChina = await isMainlandChina();
    return isChina ? PushChannel.jpush : PushChannel.fcm;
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
