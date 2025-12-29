/// 应用配置存储
///
/// 功能职责：
/// - 存储应用基本配置信息
/// - 语言设置、主题设置、字体设置等
/// - 使用SharedPreferences进行持久化存储
/// - 提供简单的读写接口

import 'package:shared_preferences/shared_preferences.dart';

/// 应用配置存储类
class AppConfigStorage {
  static SharedPreferences? _prefs;

  /// 初始化存储
  static Future<void> init() async {
    _prefs ??= await SharedPreferences.getInstance();
  }

  /// 确保存储已初始化
  static Future<SharedPreferences> get _prefsInstance async {
    if (_prefs == null) {
      await init();
    }
    return _prefs!;
  }

  // ============================================================================
  // 语言设置
  // ============================================================================

  /// 保存语言设置
  static Future<void> saveLanguage(String languageCode) async {
    final prefs = await _prefsInstance;
    await prefs.setString('app_language', languageCode);
  }

  /// 获取语言设置
  static Future<String?> getLanguage() async {
    final prefs = await _prefsInstance;
    return prefs.getString('app_language');
  }

  /// 清除语言设置
  static Future<void> clearLanguage() async {
    final prefs = await _prefsInstance;
    await prefs.remove('app_language');
  }

  // ============================================================================
  // 主题设置
  // ============================================================================

  /// 保存主题设置
  static Future<void> saveTheme(String themeMode) async {
    final prefs = await _prefsInstance;
    await prefs.setString('app_theme', themeMode);
  }

  /// 获取主题设置
  static Future<String?> getTheme() async {
    final prefs = await _prefsInstance;
    return prefs.getString('app_theme');
  }

  /// 清除主题设置
  static Future<void> clearTheme() async {
    final prefs = await _prefsInstance;
    await prefs.remove('app_theme');
  }

  // ============================================================================
  // 字体设置
  // ============================================================================

  /// 保存字体大小设置
  static Future<void> saveFontSize(double fontSize) async {
    final prefs = await _prefsInstance;
    await prefs.setDouble('app_font_size', fontSize);
  }

  /// 获取字体大小设置
  static Future<double?> getFontSize() async {
    final prefs = await _prefsInstance;
    return prefs.getDouble('app_font_size');
  }

  /// 保存字体族设置
  static Future<void> saveFontFamily(String fontFamily) async {
    final prefs = await _prefsInstance;
    await prefs.setString('app_font_family', fontFamily);
  }

  /// 获取字体族设置
  static Future<String?> getFontFamily() async {
    final prefs = await _prefsInstance;
    return prefs.getString('app_font_family');
  }

  /// 清除字体设置
  static Future<void> clearFontSettings() async {
    final prefs = await _prefsInstance;
    await prefs.remove('app_font_size');
    await prefs.remove('app_font_family');
  }

  // ============================================================================
  // 协议同意状态
  // ============================================================================

  /// 保存用户协议同意状态
  static Future<void> saveAgreementAccepted(bool accepted) async {
    final prefs = await _prefsInstance;
    await prefs.setBool('app_agreement_accepted', accepted);
  }

  /// 获取用户协议同意状态
  static Future<bool> getAgreementAccepted() async {
    final prefs = await _prefsInstance;
    return prefs.getBool('app_agreement_accepted') ?? false;
  }

  // ============================================================================
  // 环境切换设置 (仅 Debug/Profile 模式有效)
  // ============================================================================

  static const String _keyRuntimeEnv = 'debug_runtime_env';

  /// 保存运行时环境
  ///
  /// 仅在 Debug/Profile 模式下有效
  /// 值: dev, staging, production
  static Future<void> saveRuntimeEnvironment(String envKey) async {
    final prefs = await _prefsInstance;
    await prefs.setString(_keyRuntimeEnv, envKey);
  }

  /// 获取运行时环境
  ///
  /// 返回 null 表示使用编译时环境
  static Future<String?> getRuntimeEnvironment() async {
    final prefs = await _prefsInstance;
    return prefs.getString(_keyRuntimeEnv);
  }

  /// 清除运行时环境（恢复使用编译时环境）
  static Future<void> clearRuntimeEnvironment() async {
    final prefs = await _prefsInstance;
    await prefs.remove(_keyRuntimeEnv);
  }

  // ============================================================================
  // 其他应用设置
  // ============================================================================

  /// 保存是否首次启动
  static Future<void> saveIsFirstLaunch(bool isFirst) async {
    final prefs = await _prefsInstance;
    await prefs.setBool('app_first_launch', isFirst);
  }

  /// 获取是否首次启动
  static Future<bool> getIsFirstLaunch() async {
    final prefs = await _prefsInstance;
    return prefs.getBool('app_first_launch') ?? true;
  }

  /// 保存通知设置
  static Future<void> saveNotificationEnabled(bool enabled) async {
    final prefs = await _prefsInstance;
    await prefs.setBool('app_notification_enabled', enabled);
  }

  /// 获取通知设置
  static Future<bool> getNotificationEnabled() async {
    final prefs = await _prefsInstance;
    return prefs.getBool('app_notification_enabled') ?? true;
  }

  /// 保存自动更新设置
  static Future<void> saveAutoUpdateEnabled(bool enabled) async {
    final prefs = await _prefsInstance;
    await prefs.setBool('app_auto_update_enabled', enabled);
  }

  /// 获取自动更新设置
  static Future<bool> getAutoUpdateEnabled() async {
    final prefs = await _prefsInstance;
    return prefs.getBool('app_auto_update_enabled') ?? true;
  }

  // ============================================================================
  // 通用方法
  // ============================================================================

  /// 保存字符串配置
  static Future<void> saveString(String key, String value) async {
    final prefs = await _prefsInstance;
    await prefs.setString(key, value);
  }

  /// 获取字符串配置
  static Future<String?> getString(String key) async {
    final prefs = await _prefsInstance;
    return prefs.getString(key);
  }

  /// 保存布尔配置
  static Future<void> saveBool(String key, bool value) async {
    final prefs = await _prefsInstance;
    await prefs.setBool(key, value);
  }

  /// 获取布尔配置
  static Future<bool?> getBool(String key) async {
    final prefs = await _prefsInstance;
    return prefs.getBool(key);
  }

  /// 保存数字配置
  static Future<void> saveDouble(String key, double value) async {
    final prefs = await _prefsInstance;
    await prefs.setDouble(key, value);
  }

  /// 获取数字配置
  static Future<double?> getDouble(String key) async {
    final prefs = await _prefsInstance;
    return prefs.getDouble(key);
  }

  /// 清除指定配置
  static Future<void> remove(String key) async {
    final prefs = await _prefsInstance;
    await prefs.remove(key);
  }

  /// 清除所有配置
  static Future<void> clearAll() async {
    final prefs = await _prefsInstance;
    await prefs.clear();
  }

  /// 获取所有配置键
  static Future<Set<String>> getAllKeys() async {
    final prefs = await _prefsInstance;
    return prefs.getKeys();
  }
}
