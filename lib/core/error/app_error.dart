/// 应用错误基类
///
/// 功能职责：
/// - 定义统一的错误接口
/// - 提供错误分类和描述
/// - 支持错误链和上下文信息
/// - 便于错误处理和日志记录

export 'codes/error_messages.dart';
export 'codes/client_error_codes.dart';
export 'codes/server_error_codes.dart';
export 'codes/http_error_codes.dart';

import 'codes/http_error_codes.dart';
import 'codes/error_messages.dart';
import 'codes/client_error_codes.dart';

/// 应用错误基类
class AppError {
  /// 错误代码 (5位数字: 前2位业务域，后3位自定义)
  final int code;

  /// 错误消息
  final String message;

  /// 详细错误信息
  final Map<String, dynamic>? details;

  /// 原始异常
  final Object? originalError;

  /// 错误时间戳
  final DateTime timestamp;

  AppError({required this.code, required this.message, this.details, this.originalError, DateTime? timestamp})
    : timestamp = timestamp ?? DateTime.now();

  /// 快速初始化方法 - 使用错误代码和消息
  factory AppError.fromCode(int code, {String? customMessage}) {
    return AppError(code: code, message: customMessage ?? ErrorMessages.getMessage(code));
  }

  /// 根据HTTP状态码创建AppError
  factory AppError.fromHttpStatusCode(int statusCode, {String? customMessage}) {
    final errorCode = HttpStatusMapping.getErrorCode(statusCode);
    return AppError.fromCode(errorCode, customMessage: customMessage);
  }

  /// 从异常创建错误
  factory AppError.fromException(Exception exception, {int? code}) {
    return AppError(
      code: code ?? FrameworkErrorCodes.systemCallFailed, // 默认系统调用失败
      message: exception.toString(),
      originalError: exception,
    );
  }

  @override
  String toString() {
    return 'AppError: $message (Code: ${code.toString().padLeft(5, '0')})';
  }
}
