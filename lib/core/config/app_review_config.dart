/// 分发配置
///
/// 控制调试功能的显示，基于分发目的而非编译模式
///
/// 重要: 所有开关必须是编译期常量 (const)
/// - 确保 Dart 编译器做死代码消除
/// - 苹果审核不允许动态功能开关
///
/// 使用方式:
/// ```bash
/// # 内部测试（显示调试功能）
/// flutter build ipa --release --dart-define=DIST=internal
///
/// # App Store 发布（隐藏调试功能，默认）
/// flutter build ipa --release
/// # 或显式指定
/// flutter build ipa --release --dart-define=DIST=appstore
/// ```
library;

import 'package:flutter/foundation.dart';

/// 分发配置
///
/// 所有字段都是 compile-time const，确保死代码消除
class AppReviewConfig {
  AppReviewConfig._();

  // ===========================================================================
  // 分发模式检测（编译期常量）
  // ===========================================================================

  /// 分发模式
  ///
  /// - internal: 内部测试，显示全部调试功能
  /// - appstore: App Store 发布，隐藏调试功能（默认）
  static const String _distValue = String.fromEnvironment(
    'DIST',
    defaultValue: 'appstore', // 默认最严格，防止遗漏
  );

  /// 是否为内部测试模式
  static const bool isInternalDist = _distValue == 'internal';

  /// 是否为 App Store 发布模式
  static const bool isAppStoreDist = _distValue != 'internal';

  // ===========================================================================
  // 兼容性别名（逐步废弃）
  // ===========================================================================

  /// @deprecated 使用 isAppStoreDist 代替
  static const bool isAppleReviewMode = isAppStoreDist;

  /// @deprecated 使用 isAppStoreDist 代替
  static const bool shouldHideDebugFeatures = isAppStoreDist && !kDebugMode;

  /// Debug 模式或内部测试模式显示调试功能
  static const bool shouldShowDebugFeatures = kDebugMode || isInternalDist;

  // ===========================================================================
  // UI 显示控制（全部编译期常量）
  // ===========================================================================

  /// 是否显示环境标签（DEV/STAGING/PROD）
  static const bool showEnvTag = isInternalDist;

  /// 是否启用调试浮动按钮
  /// Debug 模式或内部测试模式都启用
  static const bool enableFloatingButton = kDebugMode || isInternalDist;

  /// 是否启用摇一摇手势打开日志
  static const bool enableShakeGesture = isInternalDist;

  /// 是否启用控制台日志输出
  /// Debug 模式始终开启，内部测试也开启
  static const bool enableConsoleLogs = kDebugMode || isInternalDist;

  /// 是否记录详细的网络请求/响应
  static const bool enableDetailedNetworkLogs = isInternalDist;

  /// 是否启用 Hive 数据库存储日志
  /// Debug 模式或内部测试模式启用，用于 TalkerScreen 日志查看
  static const bool enableHiveStorage = kDebugMode || isInternalDist;
}
