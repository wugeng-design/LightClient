/// 日志配置 - 根据环境自动调整
///
/// 功能职责:
/// - 定义不同环境下的日志行为
/// - 配置 UI 入口显示规则
/// - 管理日志持久化策略
/// - 控制敏感信息过滤
///
/// 设计模式:
/// - 配置模式: 集中管理所有日志相关配置
/// - 环境分离: Debug/Profile/Release 不同行为
/// - 审核模式: APPLE_REVIEW_MODE 下表现等同 Release

import 'package:flutter/foundation.dart';

import '../config/app_review_config.dart';

/// 日志配置类
class LogConfig {
  // ========================================
  // 环境检测
  // ========================================

  /// Debug 模式 (开发时)
  static const bool isDebugMode = kDebugMode;

  /// Profile 模式 (性能分析)
  static const bool isProfileMode = kProfileMode;

  /// Release 模式 (生产环境)
  static const bool isReleaseMode = kReleaseMode;

  /// 苹果审核模式
  ///
  /// 审核模式下 UI 表现等同 Release
  static const bool isAppleReviewMode = AppReviewConfig.isAppleReviewMode;

  // ========================================
  // UI 入口配置
  // ========================================

  /// 启用浮动按钮 (仅非审核 Debug 模式)
  /// 桌面开发时使用，方便快速打开日志界面
  static const bool enableFloatingButton = AppReviewConfig.enableFloatingButton;

  /// 启用摇一摇手势 (非审核 Debug + Profile 模式)
  /// 移动设备上摇动打开日志界面
  /// ⚠️ Release 或审核模式禁用，避免用户误触
  static const bool enableShakeGesture = AppReviewConfig.enableShakeGesture;

  /// 启用隐藏触发区 (所有环境)
  /// 关于我们页面 - 点击版本号 5 次打开
  static const bool enableHiddenTrigger = true;

  /// 隐藏触发区所需点击次数
  static const int hiddenTriggerTapCount = 5;

  /// 隐藏触发区重置时间 (秒)
  static const int hiddenTriggerResetSeconds = 3;

  /// TalkerMonitor 实时监控窗口 (Debug 模式可选)
  /// 屏幕上显示一个可拖动的小窗口，实时滚动显示最新日志
  /// 注意：会占用屏幕空间，建议仅在需要实时监控时开启
  static const bool enableTalkerMonitor = false; // 默认关闭

  // ========================================
  // 日志持久化配置
  // ========================================

  /// 启用文件持久化 (所有环境)
  static const bool enableFilePersistence = true;

  /// 日志保留天数
  static const int retentionDays = 7;

  /// 单个日志文件最大大小 (MB)
  static const int maxFileSizeMB = 5;

  /// 内存中最多保留日志条数
  static const int maxHistoryItems = 1000;

  /// 文件写入缓冲大小 (条数)
  /// 减少 IO 频率，提升性能
  static const int bufferSize = 10;

  /// 错误日志立即写入
  /// 确保关键错误不丢失
  static const bool flushOnError = true;

  // ========================================
  // 网络日志配置
  // ========================================

  /// 记录请求头 (非 Release 且非审核模式)
  static const bool logRequestHeaders = AppReviewConfig.enableDetailedNetworkLogs;

  /// 记录响应头 (非 Release 且非审核模式)
  static const bool logResponseHeaders = AppReviewConfig.enableDetailedNetworkLogs;

  /// 记录响应体 (非 Release 且非审核模式)
  /// Release/审核模式只记录状态码，节省空间
  static const bool logResponseBody = AppReviewConfig.enableDetailedNetworkLogs;

  /// 记录请求体
  static const bool logRequestBody = AppReviewConfig.enableDetailedNetworkLogs;

  // ========================================
  // 控制台输出配置
  // ========================================

  /// 控制台日志输出 (仅非审核 Debug 模式)
  /// Release/审核模式不输出到控制台，避免性能影响
  static const bool useConsoleLogs = AppReviewConfig.enableConsoleLogs;

  // ========================================
  // Hive 数据库配置
  // ========================================

  /// 启用 Hive 数据库存储 (非 Release 且非审核模式)
  /// 用于快速查询和过滤，Release/审核模式只用文件
  static const bool enableHiveStorage = AppReviewConfig.enableHiveStorage;

  /// Hive 数据库最大容量
  static const int hiveMaxCapacity = 5000;

  // ========================================
  // 敏感字段过滤 (可选功能)
  // ========================================

  /// 敏感字段列表
  /// 日志中包含这些字段时会被标记
  static const List<String> sensitiveFields = [
    'password',
    'pwd',
    'token',
    'accessToken',
    'refreshToken',
    'authorization',
    'secret',
    'apiKey',
    'api_key',
  ];

  /// 是否启用敏感字段过滤
  /// 当前设为 false，由开发者在调用 Logger 时自行控制
  static const bool enableSensitiveFieldFiltering = false;

  // ========================================
  // 导出配置
  // ========================================

  /// ZIP 压缩等级 (0-9)
  /// 9 为最高压缩率，0 为仅打包不压缩
  static const int zipCompressionLevel = 6;

  /// 导出文件名前缀
  static const String exportFilePrefix = 'light_logs';

  // ========================================
  // 工具方法
  // ========================================

  /// 获取环境名称
  static String get environmentName {
    if (isDebugMode) return 'Debug';
    if (isProfileMode) return 'Profile';
    if (isReleaseMode) return 'Release';
    return 'Unknown';
  }

  /// 是否应该显示 Debug UI
  static bool get shouldShowDebugUI {
    return enableFloatingButton || enableShakeGesture || enableHiddenTrigger;
  }

  /// 打印当前配置 (调试用，审核模式下不打印)
  static void printConfig() {
    if (AppReviewConfig.shouldShowDebugFeatures) {
      // ignore: avoid_print
      print('''
========================================
Log Config
========================================
Environment: $environmentName

UI Entry:
- Floating Button: $enableFloatingButton
- Shake Gesture: $enableShakeGesture
- Hidden Trigger: $enableHiddenTrigger

Persistence:
- File Storage: $enableFilePersistence
- Hive Storage: $enableHiveStorage
- Retention Days: $retentionDays
- Max File Size: $maxFileSizeMB MB

Network Logging:
- Request Headers: $logRequestHeaders
- Response Headers: $logResponseHeaders
- Response Body: $logResponseBody

Console:
- Console Logs: $useConsoleLogs
========================================
      ''');
    }
  }
}
