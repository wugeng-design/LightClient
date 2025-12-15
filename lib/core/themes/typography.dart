import 'package:flutter/material.dart';

/// 字体主题
///
/// 功能职责：
/// - 定义应用统一的字体样式
/// - 管理不同层级的文本样式
/// - 提供字体大小、粗细、颜色配置
/// - 支持多语言字体适配
/// - 提供字体相关的工具方法
///
/// 依赖关系：
/// - 使用 AppTheme.of(ref) 定义文本颜色
/// - 被 AppTheme 使用
/// - 被各个UI组件使用
///
/// 第三方库依赖：
/// - flutter/material: Material Design字体系统
class AppTypography {
  /// 标题大字体
  static TextStyle get headlineLarge =>
      TextStyle(fontSize: 24, fontWeight: FontWeight.bold, height: 1.2);

  /// 标题中字体
  static TextStyle get headlineMedium =>
      TextStyle(fontSize: 20, fontWeight: FontWeight.bold, height: 1.3);

  /// 标题小字体
  static TextStyle get headlineSmall =>
      TextStyle(fontSize: 18, fontWeight: FontWeight.w600, height: 1.3);

  /// 标题大字体
  static TextStyle get titleLarge =>
      TextStyle(fontSize: 18, fontWeight: FontWeight.w600, height: 1.4);

  /// 标题中字体
  static TextStyle get titleMedium =>
      TextStyle(fontSize: 16, fontWeight: FontWeight.w500, height: 1.4);

  /// 标题小字体
  static TextStyle get titleSmall =>
      TextStyle(fontSize: 14, fontWeight: FontWeight.w500, height: 1.4);

  /// 正文大字体
  static TextStyle get bodyLarge =>
      TextStyle(fontSize: 16, fontWeight: FontWeight.normal, height: 1.5);

  /// 正文中字体
  static TextStyle get bodyMedium =>
      TextStyle(fontSize: 14, fontWeight: FontWeight.normal, height: 1.5);

  /// 正文小字体
  static TextStyle get bodySmall =>
      TextStyle(fontSize: 12, fontWeight: FontWeight.normal, height: 1.5);

  /// 标签大字体
  static TextStyle get labelLarge =>
      TextStyle(fontSize: 14, fontWeight: FontWeight.w500, height: 1.4);

  /// 标签中字体
  static TextStyle get labelMedium =>
      TextStyle(fontSize: 12, fontWeight: FontWeight.w500, height: 1.4);

  /// 标签小字体
  static TextStyle get labelSmall =>
      TextStyle(fontSize: 10, fontWeight: FontWeight.w500, height: 1.4);

  /// 按钮字体
  static TextStyle get button =>
      TextStyle(fontSize: 14, fontWeight: FontWeight.w600, height: 1.2);

  /// 文本按钮字体
  static TextStyle get textButton =>
      TextStyle(fontSize: 14, fontWeight: FontWeight.w500, height: 1.2);

  /// 完整的文本主题
  static TextTheme get textTheme => TextTheme(
    headlineLarge: headlineLarge,
    headlineMedium: headlineMedium,
    headlineSmall: headlineSmall,
    titleLarge: titleLarge,
    titleMedium: titleMedium,
    titleSmall: titleSmall,
    bodyLarge: bodyLarge,
    bodyMedium: bodyMedium,
    bodySmall: bodySmall,
    labelLarge: labelLarge,
    labelMedium: labelMedium,
    labelSmall: labelSmall,
  );
}
