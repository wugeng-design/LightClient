/// IM 模块日志工具
///
/// 双通道日志：
/// 1. 全局 Logger（控制台 + Talker UI）
/// 2. ImFileLogger（独立文件持久化）
///
/// 日志格式: [YYYY-MM-DD HH:mm:ss.SSS] [IM] [LEVEL] message
/// 文件位置: Documents/logs/im/im_YYYY-MM-DD.log
import 'package:arise_edx/core/logging/logger.dart';
import 'im_file_logger.dart';

const String _defaultTag = 'IM';

/// 带时间戳的 debug 日志
///
/// 用法: imLog('消息内容') 或 imLog('消息内容', tag: 'MAM')
void imLog(String message, {String? tag}) {
  final t = tag ?? _defaultTag;
  Logger.debug(message, tag: t);
  ImFileLogger.debug(message, tag: t);
}

/// 带时间戳的 info 日志
void imLogInfo(String message, {String? tag}) {
  final t = tag ?? _defaultTag;
  Logger.info(message, tag: t);
  ImFileLogger.info(message, tag: t);
}

/// 带时间戳的 warning 日志
void imLogWarn(String message, {String? tag, Object? error}) {
  final t = tag ?? _defaultTag;
  Logger.warning(message, tag: t, error: error);
  ImFileLogger.warning(message, tag: t, error: error);
}

/// 带时间戳的 error 日志
void imLogError(String message, {String? tag, Object? error, StackTrace? stackTrace}) {
  final t = tag ?? _defaultTag;
  Logger.error(message, tag: t, error: error, stackTrace: stackTrace);
  ImFileLogger.error(message, tag: t, error: error, stackTrace: stackTrace);
}

/// 带时间戳的 success 日志（info 级别 + emoji）
void imLogSuccess(String message, {String? tag}) {
  final t = tag ?? _defaultTag;
  Logger.info('✅ $message', tag: t);
  ImFileLogger.info('✅ $message', tag: t);
}
