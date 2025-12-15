/// Dio异常映射工具类
///
/// 功能职责：
/// - 将DioException映射为AppError
/// - 提供统一的Dio异常处理逻辑
/// - 支持所有Dio异常类型的映射
/// - 可被任何使用Dio的HTTP服务复用

import 'package:dio/dio.dart';
import '../../error/app_error.dart';

/// Dio异常映射工具类
class DioExceptionMapper {
  /// 将DioException映射为AppError
  static AppError mapToAppError(DioException e) {
    int code;

    switch (e.type) {
      case DioExceptionType.connectionTimeout:
        code = NetworkErrorCodes.connectionTimeout;
        break;
      case DioExceptionType.sendTimeout:
        code = NetworkErrorCodes.requestTimeout;
        break;
      case DioExceptionType.receiveTimeout:
        code = NetworkErrorCodes.responseTimeout;
        break;
      case DioExceptionType.connectionError:
        code = NetworkErrorCodes.connection;
        break;
      case DioExceptionType.badResponse:
        final statusCode = e.response?.statusCode;
        code = _getResponseErrorCode(statusCode);
        break;
      case DioExceptionType.cancel:
        code = NetworkErrorCodes.requestCancelled;
        break;
      case DioExceptionType.badCertificate:
        code = NetworkErrorCodes.ssl;
        break;
      case DioExceptionType.unknown:
        code = NetworkErrorCodes.networkUnavailable;
        break;
    }

    // 使用全局错误消息系统获取消息
    final message = ErrorMessages.getMessage(code);
    return AppError(code: code, message: message, originalError: e);
  }

  /// 根据HTTP状态码获取错误代码
  static int _getResponseErrorCode(int? statusCode) {
    if (statusCode == null) {
      return NetworkErrorCodes.server;
    }
    return HttpStatusMapping.getErrorCode(statusCode);
  }

  /// 判断DioException是否可以重试
  static bool canRetry(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.connectionError:
      case DioExceptionType.unknown:
        return true;
      case DioExceptionType.badResponse:
        final statusCode = e.response?.statusCode;
        if (statusCode != null) {
          return HttpStatusMapping.canRetry(statusCode);
        }
        return false;
      case DioExceptionType.cancel:
      case DioExceptionType.badCertificate:
        return false;
    }
  }

  /// 获取DioException的严重程度
  static DioExceptionSeverity getSeverity(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return DioExceptionSeverity.medium;
      case DioExceptionType.connectionError:
      case DioExceptionType.unknown:
        return DioExceptionSeverity.high;
      case DioExceptionType.badResponse:
        final statusCode = e.response?.statusCode;
        if (statusCode != null) {
          if (statusCode >= 500) {
            return DioExceptionSeverity.high;
          } else if (statusCode >= 400) {
            return DioExceptionSeverity.medium;
          }
        }
        return DioExceptionSeverity.low;
      case DioExceptionType.cancel:
        return DioExceptionSeverity.low;
      case DioExceptionType.badCertificate:
        return DioExceptionSeverity.high;
    }
  }
}

/// Dio异常严重程度枚举
enum DioExceptionSeverity {
  /// 低严重程度 - 通常可以忽略或简单处理
  low,

  /// 中等严重程度 - 需要用户注意但可以继续操作
  medium,

  /// 高严重程度 - 需要立即处理，可能影响应用功能
  high,
}
