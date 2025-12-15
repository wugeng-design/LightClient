import 'package:flutter/material.dart';
import 'package:theme_tailor_annotation/theme_tailor_annotation.dart';

part 'theme_extension.tailor.dart';

/// 🎨 应用主题扩展 - 使用 Theme Tailor 优化
///
/// 设计理念：
/// - 使用 Theme Tailor 自动生成 ThemeExtension 实现
/// - 减少代码重复，提高可维护性
/// - 类型安全，编译时检查
/// - 专门为 Flutter 主题系统设计
/// - 基于 Figma 设计规范定制颜色系统
@TailorMixin()
class AppThemeExtension extends ThemeExtension<AppThemeExtension>
    with _$AppThemeExtensionTailorMixin {
  const AppThemeExtension({
    required this.primary,
    required this.primaryLight,
    required this.primaryDark,
    required this.secondary,
    required this.secondaryLight,
    required this.secondaryDark,
    required this.background,
    required this.surface,
    required this.surfaceVariant,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.textDisabled,
    required this.success,
    required this.info,
    required this.warning,
    required this.error,
    required this.primaryLighter,
    required this.primaryLightest,
    required this.shadow,
    required this.divider,
    required this.textOnPrimary,
    required this.border,
    required this.courseLive,
    required this.courseRecorded,
    required this.courseArticle,
    required this.courseDiscussion,
    required this.courseAssignment,
    required this.accentRed,
  });

  @override
  final Color primary;
  @override
  final Color primaryLight;
  @override
  final Color primaryDark;
  @override
  final Color secondary;
  @override
  final Color secondaryLight;
  @override
  final Color secondaryDark;
  @override
  final Color background;
  @override
  final Color surface;
  @override
  final Color surfaceVariant;
  @override
  final Color textPrimary;
  @override
  final Color textSecondary;
  @override
  final Color textTertiary;
  @override
  final Color textDisabled;
  @override
  final Color success;
  @override
  final Color info;
  @override
  final Color warning;
  @override
  final Color error;
  @override
  final Color primaryLighter;
  @override
  final Color primaryLightest;
  @override
  final Color shadow;
  @override
  final Color divider;
  @override
  final Color textOnPrimary;
  @override
  final Color border;

  // 课程类型颜色
  @override
  final Color courseLive;
  @override
  final Color courseRecorded;
  @override
  final Color courseArticle;
  @override
  final Color courseDiscussion;
  @override
  final Color courseAssignment;

  // 强调色
  @override
  final Color accentRed;

  // 预定义的亮色主题（基于Figma设计规范）
  static const AppThemeExtension light = AppThemeExtension(
    // 主色 - 蓝色 #166FFF
    primary: Color(0xFF166FFF),
    primaryLight: Color(0xFF42A5F5),
    primaryDark: Color(0xFF0D47A1),

    // 辅助色
    secondary: Color(0xFF26A69A),
    secondaryLight: Color(0xFF80CBC4),
    secondaryDark: Color(0xFF00695C),

    // 背景色
    background: Color(0xFFF6F7FB), // 浅灰蓝背景
    surface: Color(0xFFFFFFFF), // 白色表面
    surfaceVariant: Color(0xFFE0E0E0),

    // 文字颜色
    textPrimary: Color(0xFF222222), // 主要文字
    textSecondary: Color(0xFF999999), // 次要文字
    textTertiary: Color(0xFF666666), // 辅助文字（地区、分组标题）
    textDisabled: Color(0xFFBDBDBD),

    // 状态颜色
    success: Color(0xFF00B65E), // 绿色（录播课）
    info: Color(0xFF166FFF), // 蓝色（直播课）
    warning: Color(0xFFE39F00), // 橙色（图文课）
    error: Color(0xFFF44336),

    // 主色变体
    primaryLighter: Color(0xFFE3F2FD),
    primaryLightest: Color(0xFFBBDEFB),

    // 分隔和边框
    shadow: Color(0x1A000000),
    divider: Color(0xFFF2F2F2), // 分隔线颜色
    textOnPrimary: Color(0xFFFFFFFF),
    border: Color(0xFFF2F2F2),

    // 课程类型颜色
    courseLive: Color(0xFF166FFF), // 直播课 - 蓝色
    courseRecorded: Color(0xFF00B65E), // 录播课 - 绿色
    courseArticle: Color(0xFFE39F00), // 图文课 - 橙色
    courseDiscussion: Color(0xFFFD5D60), // 讨论课 - 红色
    courseAssignment: Color(0xFF9216FF), // 作业 - 紫色

    // 强调色
    accentRed: Color(0xFFFD5D60), // 女性图标、红点徽章
  );

  // 预定义的暗色主题
  static const AppThemeExtension dark = AppThemeExtension(
    primary: Color(0xFF42A5F5),
    primaryLight: Color(0xFF90CAF9),
    primaryDark: Color(0xFF1976D2),
    secondary: Color(0xFF80CBC4),
    secondaryLight: Color(0xFFB2DFDB),
    secondaryDark: Color(0xFF26A69A),
    background: Color(0xFF121212),
    surface: Color(0xFF1E1E1E),
    surfaceVariant: Color(0xFF2C2C2C),
    textPrimary: Color(0xFFFFFFFF),
    textSecondary: Color(0xFFB3B3B3),
    textTertiary: Color(0xFF999999), // 暗色模式下的辅助文字
    textDisabled: Color(0xFF666666),
    success: Color(0xFF66BB6A),
    info: Color(0xFF42A5F5),
    warning: Color(0xFFFFB74D),
    error: Color(0xFFEF5350),
    primaryLighter: Color(0xFF1A237E),
    primaryLightest: Color(0xFF303F9F),
    shadow: Color(0x1AFFFFFF),
    divider: Color(0xFF2C2C2C),
    textOnPrimary: Color(0xFFFFFFFF),
    border: Color(0xFF2C2C2C),

    // 课程类型颜色（暗色模式）
    courseLive: Color(0xFF42A5F5), // 直播课 - 亮蓝色
    courseRecorded: Color(0xFF66BB6A), // 录播课 - 亮绿色
    courseArticle: Color(0xFFFFB74D), // 图文课 - 亮橙色
    courseDiscussion: Color(0xFFEF5350), // 讨论课 - 亮红色
    courseAssignment: Color(0xFFBA68C8), // 作业 - 亮紫色

    // 强调色（暗色模式）
    accentRed: Color(0xFFEF5350), // 女性图标、红点徽章
  );
}
