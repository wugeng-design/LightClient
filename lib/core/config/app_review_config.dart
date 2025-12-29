/// App Store 审核模式配置
///
/// 优先级（从高到低）:
/// 1. APPLE_REVIEW_MODE - 苹果审核模式，效果等同 Release
/// 2. Build Configuration - Debug/Profile/Release
/// 3. ENV - 服务器环境（dev/staging/production）
///
/// 重要: 所有开关必须是编译期常量 (const)
/// - 确保 Dart 编译器做死代码消除
/// - 苹果审核不允许动态功能开关
///
/// 使用方式:
/// ```bash
/// # 普通开发调试
/// flutter run
///
/// # 苹果审核包（Profile + 审核模式）
/// flutter build ios --profile --dart-define=APPLE_REVIEW_MODE=true
/// ```
library;

import 'package:flutter/foundation.dart';

/// App 审核模式配置
///
/// 所有字段都是 compile-time const，确保死代码消除
class AppReviewConfig {
  AppReviewConfig._();

  // ===========================================================================
  // 审核模式检测（编译期常量）
  // ===========================================================================

  /// 是否为苹果审核模式
  ///
  /// 编译期常量，通过 --dart-define=APPLE_REVIEW_MODE=true 启用
  ///
  /// 注意: 使用 String.fromEnvironment 而非 bool.fromEnvironment
  /// 因为 bool.fromEnvironment 在某些 Flutter 版本有已知问题
  static const String _appleReviewModeValue = String.fromEnvironment(
    'APPLE_REVIEW_MODE',
    defaultValue: 'false',
  );
  static const bool isAppleReviewMode = _appleReviewModeValue == 'true';

  /// 是否应该隐藏调试功能
  ///
  /// 编译期常量: Release || 审核模式
  static const bool shouldHideDebugFeatures =
      kReleaseMode || isAppleReviewMode;

  /// 是否应该显示调试功能
  ///
  /// 编译期常量: !Release && !审核模式
  static const bool shouldShowDebugFeatures =
      !kReleaseMode && !isAppleReviewMode;

  // ===========================================================================
  // UI 显示控制（全部编译期常量）
  // ===========================================================================

  /// 是否显示环境标签（DEV/STAGING/PROD）
  static const bool showEnvTag = shouldShowDebugFeatures;

  /// 是否启用调试浮动按钮
  /// Debug 和 Profile 模式都显示，Release 隐藏
  static const bool enableFloatingButton =
      !kReleaseMode && !isAppleReviewMode;

  /// 是否启用摇一摇手势打开日志
  static const bool enableShakeGesture =
      !kReleaseMode && !isAppleReviewMode;

  /// 是否启用控制台日志输出
  static const bool enableConsoleLogs =
      kDebugMode && !isAppleReviewMode;

  /// 是否记录详细的网络请求/响应
  static const bool enableDetailedNetworkLogs =
      !kReleaseMode && !isAppleReviewMode;

  /// 是否启用 Hive 数据库存储日志
  static const bool enableHiveStorage =
      !kReleaseMode && !isAppleReviewMode;
}
