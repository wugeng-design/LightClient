import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/theme_extension.dart';

/// 主题状态数据类
@immutable
class ThemeState {
  /// 当前主题模式
  final ThemeMode themeMode;

  /// 是否为暗色模式
  final bool isDarkMode;

  /// 是否跟随系统主题
  final bool isSystemTheme;

  const ThemeState({required this.themeMode, required this.isDarkMode, this.isSystemTheme = false});

  ThemeState copyWith({ThemeMode? themeMode, bool? isDarkMode, bool? isSystemTheme}) {
    return ThemeState(
      themeMode: themeMode ?? this.themeMode,
      isDarkMode: isDarkMode ?? this.isDarkMode,
      isSystemTheme: isSystemTheme ?? this.isSystemTheme,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ThemeState &&
        other.themeMode == themeMode &&
        other.isDarkMode == isDarkMode &&
        other.isSystemTheme == isSystemTheme;
  }

  @override
  int get hashCode {
    return Object.hash(themeMode, isDarkMode, isSystemTheme);
  }

  @override
  String toString() {
    return 'ThemeState(themeMode: $themeMode, isDarkMode: $isDarkMode, isSystemTheme: $isSystemTheme)';
  }
}

/// 🚀 主题状态管理器
///
/// 设计理念：
/// - 使用Riverpod进行状态管理
/// - 支持自动刷新和精确重建
/// - 类型安全的状态操作
/// - 支持复杂的主题逻辑
///
/// 为什么需要这个类？
/// - 管理主题状态的变化
/// - 提供主题切换的方法
/// - 确保状态变化时UI自动更新
/// - 处理复杂的主题逻辑（如系统主题检测）
class ThemeNotifier extends StateNotifier<ThemeState> {
  ThemeNotifier() : super(const ThemeState(themeMode: ThemeMode.light, isDarkMode: false, isSystemTheme: false));

  /// 切换主题模式
  void toggleTheme() {
    final newThemeMode = state.themeMode == ThemeMode.light ? ThemeMode.dark : ThemeMode.light;

    // 更新状态，清除系统主题设置
    state = state.copyWith(themeMode: newThemeMode, isDarkMode: newThemeMode == ThemeMode.dark, isSystemTheme: false);
  }

  /// 设置主题模式
  ///
  /// 注意：这个方法需要BuildContext参数来正确判断系统主题
  /// 但由于StateNotifier的限制，这里暂时使用简化版本
  /// 系统主题的判断将在Provider层面处理
  void setThemeMode(ThemeMode mode) {
    if (state.themeMode != mode) {
      state = state.copyWith(
        themeMode: mode,
        isDarkMode: _getIsDarkModeSimplified(mode),
        isSystemTheme: mode == ThemeMode.system,
      );
    }
  }

  /// 简化的暗色模式判断（用于StateNotifier内部）
  ///
  /// 注意：这个方法不处理ThemeMode.system的情况
  /// 系统主题的判断将在Provider层面通过BuildContext处理
  bool _getIsDarkModeSimplified(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return false;
      case ThemeMode.dark:
        return true;
      case ThemeMode.system:
        // 对于系统主题，这里返回false作为默认值
        // 实际的系统主题判断将在Provider层面处理
        return false;
    }
  }

  void setLightTheme() {
    setThemeMode(ThemeMode.light);
  }

  void setDarkTheme() {
    setThemeMode(ThemeMode.dark);
  }

  void setSystemTheme() {
    setThemeMode(ThemeMode.system);
  }

  /// 重置为默认主题
  void resetToDefault() {
    state = const ThemeState(themeMode: ThemeMode.light, isDarkMode: false, isSystemTheme: false);
  }
}

/// 🎯 主题提供者
///
/// 为什么需要这个Provider？
/// - 这是整个主题系统的核心Provider
/// - 管理主题状态的变化
/// - 当主题状态改变时，所有依赖的Widget都会自动重建
/// - 提供类型安全的状态访问
///
/// 使用方式：
/// ```dart
/// final themeState = ref.watch(themeProvider);
/// final themeNotifier = ref.read(themeProvider.notifier);
/// ```
final themeProvider = StateNotifierProvider<ThemeNotifier, ThemeState>((ref) {
  return ThemeNotifier();
});

/// 主题模式提供者
final themeModeProvider = Provider<ThemeMode>((ref) {
  return ref.watch(themeProvider).themeMode;
});

/// 是否跟随系统主题提供者
final isSystemThemeProvider = Provider<bool>((ref) {
  return ref.watch(themeProvider).themeMode == ThemeMode.system;
});

/// 系统主题感知的暗色模式提供者
final isDarkModeProvider = Provider<bool>((ref) {
  final themeState = ref.watch(themeProvider);

  switch (themeState.themeMode) {
    case ThemeMode.light:
      return false;
    case ThemeMode.dark:
      return true;
    case ThemeMode.system:
      // 对于系统主题，这里返回themeState.isDarkMode作为默认值
      // 实际的系统主题判断需要在Widget中通过BuildContext处理
      return themeState.isDarkMode;
  }
});

/// 亮色模式提供者
final isLightModeProvider = Provider<bool>((ref) {
  final themeState = ref.watch(themeProvider);
  return !themeState.isDarkMode;
});

/// 当前主题提供者
final currentThemeProvider = Provider<ThemeData>((ref) {
  final themeState = ref.watch(themeProvider);

  // 根据主题模式返回对应的主题数据
  switch (themeState.themeMode) {
    case ThemeMode.light:
      return AppThemeData.light;
    case ThemeMode.dark:
      return AppThemeData.dark;
    case ThemeMode.system:
      // 对于系统主题，这里返回themeState.isDarkMode对应的主题
      // 实际的系统主题判断会在Widget中通过BuildContext处理
      return themeState.isDarkMode ? AppThemeData.dark : AppThemeData.light;
  }
});

/// 当前主题扩展提供者
final currentThemeExtensionProvider = Provider<AppThemeExtension>((ref) {
  final themeState = ref.watch(themeProvider);

  // 根据主题模式返回对应的主题扩展
  switch (themeState.themeMode) {
    case ThemeMode.light:
      return AppThemeExtension.light;
    case ThemeMode.dark:
      return AppThemeExtension.dark;
    case ThemeMode.system:
      // 对于系统主题，这里返回themeState.isDarkMode对应的主题
      // 实际的系统主题判断会在Widget中通过BuildContext处理
      return themeState.isDarkMode ? AppThemeExtension.dark : AppThemeExtension.light;
  }
});

/// 系统主题感知的暗色模式提供者（需要BuildContext）
///
/// ✅ 修复：这个Provider可以正确判断系统主题
/// - 当主题模式为system时，通过BuildContext获取系统主题信息
/// - 当主题模式为light或dark时，直接返回对应值
///
/// 使用方式：
/// ```dart
/// final isDark = ref.watch(isDarkModeWithContextProvider(context));
/// ```
Provider<bool> isDarkModeWithContextProvider(BuildContext context) {
  return Provider<bool>((ref) {
    final themeState = ref.watch(themeProvider);

    switch (themeState.themeMode) {
      case ThemeMode.light:
        return false;
      case ThemeMode.dark:
        return true;
      case ThemeMode.system:
        // ✅ 修复：正确判断系统主题
        return MediaQuery.of(context).platformBrightness == Brightness.dark;
    }
  });
}

/// 🎨 应用主题配置
///
/// 设计理念：
/// - 完整的Material 3主题配置
/// - 集成自定义主题扩展
/// - 支持亮色和暗色主题
/// - 优化的颜色方案和字体
class AppThemeData {
  /// 亮色主题
  static ThemeData get light {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      extensions: const <ThemeExtension<dynamic>>[AppThemeExtension.light],
      fontFamily: 'PingFang SC',
    );
  }

  /// 暗色主题
  static ThemeData get dark {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      extensions: const <ThemeExtension<dynamic>>[AppThemeExtension.dark],
      fontFamily: 'PingFang SC',
    );
  }
}
