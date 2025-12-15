import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../logging/logger.dart';

/// 语言状态管理Provider
///
/// 使用Riverpod管理当前语言状态，支持：
/// - 热切换语言（无需重启应用）
/// - 持久化存储用户选择的语言
/// - 自动检测系统语言
class LocaleNotifier extends StateNotifier<Locale> {
  LocaleNotifier() : super(const Locale('zh', 'CN')) {
    _loadSavedLocale();
  }

  /// 支持的语言列表
  static const List<Locale> supportedLocales = [
    Locale('zh', 'CN'), // 中文
    Locale('en', 'US'), // 英文
  ];

  /// 语言存储键
  static const String _localeKey = 'app_locale';

  /// 加载保存的语言设置
  Future<void> _loadSavedLocale() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedLocaleCode = prefs.getString(_localeKey);

      if (savedLocaleCode != null && savedLocaleCode.isNotEmpty) {
        final parts = savedLocaleCode.split('_');
        final languageCode = parts.isNotEmpty ? parts[0] : savedLocaleCode;
        final countryCode = parts.length > 1 ? parts[1] : null;
        final locale = Locale.fromSubtags(
          languageCode: languageCode,
          countryCode: countryCode,
        );

        if (_isLocaleSupported(locale)) {
          state = locale;
        }
      }
    } catch (e) {
      // 如果加载失败，使用默认语言
      Logger.warning('Failed to load saved locale', error: e);
    }
  }

  /// 检查语言是否支持
  bool _isLocaleSupported(Locale locale) {
    return supportedLocales.any((supported) => supported.languageCode == locale.languageCode);
  }

  /// 切换语言
  Future<void> changeLocale(Locale newLocale) async {
    if (!_isLocaleSupported(newLocale)) {
      Logger.warning('Unsupported locale: $newLocale');
      return;
    }

    try {
      // 更新状态
      state = newLocale;

      // 保存到本地存储
      final prefs = await SharedPreferences.getInstance();
      final localeCode = '${newLocale.languageCode}_${newLocale.countryCode ?? ''}';
      await prefs.setString(_localeKey, localeCode);

      Logger.info('Locale changed to: $newLocale');
    } catch (e) {
      Logger.error('Failed to save locale', error: e);
    }
  }

  /// 重置为系统默认语言
  Future<void> resetToSystemDefault() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_localeKey);

      // 使用系统语言或默认中文
      final systemLocale = WidgetsBinding.instance.platformDispatcher.locale;
      final defaultLocale = _isLocaleSupported(systemLocale) ? systemLocale : const Locale('zh', 'CN');

      state = defaultLocale;
      Logger.info('Locale reset to system default: $defaultLocale');
    } catch (e) {
      Logger.error('Failed to reset locale', error: e);
    }
  }

  /// 获取当前语言的显示名称
  String getCurrentLanguageName() {
    switch (state.languageCode) {
      case 'zh':
        return '中文';
      case 'en':
        return 'English';
      default:
        return '中文';
    }
  }

  /// 获取当前语言的国旗emoji
  String getCurrentLanguageFlag() {
    switch (state.languageCode) {
      case 'zh':
        return '🇨🇳';
      case 'en':
        return '🇺🇸';
      default:
        return '🇨🇳';
    }
  }
}

/// 语言状态Provider
final localeProvider = StateNotifierProvider<LocaleNotifier, Locale>((ref) {
  return LocaleNotifier();
});

/// 当前语言显示名称Provider
final currentLanguageNameProvider = Provider<String>((ref) {
  final localeNotifier = ref.watch(localeProvider.notifier);
  return localeNotifier.getCurrentLanguageName();
});

/// 当前语言国旗Provider
final currentLanguageFlagProvider = Provider<String>((ref) {
  final localeNotifier = ref.watch(localeProvider.notifier);
  return localeNotifier.getCurrentLanguageFlag();
});

/// 支持的语言列表Provider
final supportedLocalesProvider = Provider<List<Locale>>((ref) {
  return LocaleNotifier.supportedLocales;
});
