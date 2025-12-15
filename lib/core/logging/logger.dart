import 'package:flutter/foundation.dart';

import '../config/app_config.dart';
import 'talker_logger_adapter.dart';

/// 专业日志系统
///
/// 提供统一的日志管理，支持不同级别的日志输出
/// 生产环境自动过滤，开发环境提供详细日志
///
/// ✨ 现已集成 Talker:
/// - 自动同步到 Talker 进行持久化
/// - 支持文件日志和 UI 查看
/// - 保持现有调用接口不变
class Logger {
  static const String _tag = AppConfig.logTag;

  /// 调试日志 - 仅在开发环境输出
  static void debug(String message, {String? tag, Object? error, StackTrace? stackTrace}) {
    if (kDebugMode) {
      _log('DEBUG', message, tag: tag, error: error, stackTrace: stackTrace);
      _logToTalker(
        () => TalkerLoggerAdapter.instance.debug(message),
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// 信息日志 - 重要信息记录
  static void info(String message, {String? tag, Object? error, StackTrace? stackTrace}) {
    _log('INFO', message, tag: tag, error: error, stackTrace: stackTrace);
    _logToTalker(
      () => TalkerLoggerAdapter.instance.info(message),
      error: error,
      stackTrace: stackTrace,
    );
  }

  /// 警告日志 - 潜在问题记录
  static void warning(String message, {String? tag, Object? error, StackTrace? stackTrace}) {
    _log('WARN', message, tag: tag, error: error, stackTrace: stackTrace);
    _logToTalker(
      () => TalkerLoggerAdapter.instance.warning(message),
      error: error,
      stackTrace: stackTrace,
    );
  }

  /// 错误日志 - 错误信息记录
  static void error(String message, {String? tag, Object? error, StackTrace? stackTrace}) {
    _log('ERROR', message, tag: tag, error: error, stackTrace: stackTrace);
    _logToTalker(
      // 将 StackTrace 转为 String，避免 Hive 序列化失败
      () => TalkerLoggerAdapter.instance.error(
        stackTrace != null ? '$message\n$stackTrace' : message,
        error,
      ),
    );
  }

  /// 严重错误日志 - 严重错误记录
  static void fatal(String message, {String? tag, Object? error, StackTrace? stackTrace}) {
    _log('FATAL', message, tag: tag, error: error, stackTrace: stackTrace);
    _logToTalker(
      // 将 StackTrace 转为 String，避免 Hive 序列化失败
      () => TalkerLoggerAdapter.instance.critical(
        stackTrace != null ? '$message\n$stackTrace' : message,
        error,
      ),
    );
  }

  /// 统一日志输出 (保持原有行为)
  ///
  /// 格式: [2025-12-05 14:30:45.123] [TAG] [LEVEL] message
  static void _log(
    String level,
    String message, {
    String? tag,
    Object? error,
    StackTrace? stackTrace,
  }) {
    final now = DateTime.now();
    final timestamp = _formatTimestamp(now);

    final buffer = StringBuffer();
    buffer.write('[$timestamp] ');
    buffer.write('[${tag ?? _tag}] ');
    buffer.write('[$level] ');
    buffer.write(message);

    if (error != null) {
      buffer.write('\n  Error: $error');
    }
    if (stackTrace != null) {
      buffer.write('\n  StackTrace: $stackTrace');
    }

    debugPrint(buffer.toString());
  }

  /// 格式化时间戳: YYYY-MM-DD HH:mm:ss.SSS
  static String _formatTimestamp(DateTime dt) {
    final y = dt.year.toString();
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    final ms = dt.millisecond.toString().padLeft(3, '0');
    return '$y-$m-$d $h:$min:$s.$ms';
  }

  /// 转发日志到 Talker (安全调用)
  ///
  /// 如果 Talker 未初始化，静默失败，不影响原有日志
  static void _logToTalker(
    void Function() logAction, {
    Object? error,
    StackTrace? stackTrace,
  }) {
    try {
      if (TalkerLoggerAdapter.isInitialized) {
        logAction();
      }
    } catch (e) {
      // Talker 未初始化或出错，静默失败
      // 不影响原有 debugPrint 日志
      if (kDebugMode) {
        debugPrint('⚠️ Failed to log to Talker: $e');
      }
    }
  }
}

