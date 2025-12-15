import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/theme_extension.dart';
import '../state/theme_provider.dart';

/// 主题访问API
class AppTheme {
  AppTheme._(); // 禁止实例化

  /// 获取当前主题扩展
  static AppThemeExtension of(WidgetRef ref) {
    return ref.watch(currentThemeExtensionProvider);
  }

  /// 切换主题
  static void toggle(WidgetRef ref) {
    ref.read(themeProvider.notifier).toggleTheme();
  }

  /// 设置主题模式
  static void setMode(WidgetRef ref, ThemeMode mode) {
    ref.read(themeProvider.notifier).setThemeMode(mode);
  }

  /// 检查是否为暗色模式
  static bool isDark(WidgetRef ref) {
    return ref.watch(isDarkModeProvider);
  }

  /// 📊 检查是否为亮色模式
  static bool isLight(WidgetRef ref) {
    return ref.watch(isLightModeProvider);
  }

  /// 📊 检查是否跟随系统主题
  static bool isSystem(WidgetRef ref) {
    return ref.watch(isSystemThemeProvider);
  }
}
