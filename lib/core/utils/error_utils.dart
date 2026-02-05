import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// 错误处理工具类
///
/// 统一提取用户友好的错误消息，Release 模式隐藏技术细节
class ErrorUtils {
  ErrorUtils._();

  /// 提取用户友好的错误消息
  ///
  /// - Release 模式: 返回通用错误消息，隐藏技术细节
  /// - Debug 模式: 返回详细错误信息便于调试
  ///
  /// [error] 可以是任何类型的错误对象
  /// [fallback] 默认错误消息（可选，不提供时使用内置默认值）
  static String extractMessage(Object? error, {String? fallback}) {
    if (error == null) {
      return fallback ?? _defaultMessage;
    }

    // Debug 模式返回详细信息
    if (kDebugMode) {
      return _extractDetailedMessage(error);
    }

    // Release 模式只返回用户友好消息
    return _extractUserFriendlyMessage(error, fallback: fallback);
  }

  /// 提取详细错误信息（仅 Debug 模式使用）
  static String _extractDetailedMessage(Object error) {
    if (error is DioException) {
      return _extractDioMessage(error, detailed: true);
    }

    if (error is FormatException) {
      return 'Format error: ${error.message}';
    }

    if (error is StateError) {
      return 'State error: ${error.message}';
    }

    final message = error.toString();

    // 移除 "Exception: " 前缀
    if (message.startsWith('Exception: ')) {
      return message.substring('Exception: '.length);
    }

    return message;
  }

  /// 提取用户友好错误信息（Release 模式使用）
  static String _extractUserFriendlyMessage(Object error, {String? fallback}) {
    // DioException 可以提取有意义的网络错误信息
    if (error is DioException) {
      return _extractDioMessage(error, detailed: false);
    }

    // Exception 类型：提取业务错误消息（如 "用户不属于此班级"）
    if (error is Exception) {
      final message = error.toString();
      // 移除 "Exception: " 前缀，获取实际错误消息
      if (message.startsWith('Exception: ')) {
        final extracted = message.substring('Exception: '.length);
        if (extracted.isNotEmpty) {
          return extracted;
        }
      }
    }

    // String 类型：可能是错误消息字符串（如从 e.toString() 存储的错误）
    // 这种情况常见于 Provider 将 Exception 转为 String 存储
    if (error is String) {
      // 移除 "Exception: " 前缀
      if (error.startsWith('Exception: ')) {
        final extracted = error.substring('Exception: '.length);
        if (extracted.isNotEmpty) {
          return extracted;
        }
      }
      // 直接返回非空字符串
      if (error.isNotEmpty) {
        return error;
      }
    }

    // 其他错误返回通用消息
    return fallback ?? _defaultMessage;
  }

  /// 提取 Dio 网络错误消息
  static String _extractDioMessage(DioException error, {required bool detailed}) {
    // 尝试从响应中提取业务错误消息
    final responseData = error.response?.data;
    if (responseData is Map) {
      // 常见的业务错误字段
      final message = responseData['message'] ?? responseData['msg'] ?? responseData['error'];
      if (message is String && message.isNotEmpty) {
        return message;
      }
    }

    // 根据错误类型返回消息
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return detailed ? 'Connection timeout: ${error.message}' : 'Connection timeout, please try again';

      case DioExceptionType.connectionError:
        return detailed ? 'Connection error: ${error.message}' : 'Network connection failed';

      case DioExceptionType.badResponse:
        final statusCode = error.response?.statusCode;
        if (detailed) {
          return 'Server error ($statusCode): ${error.message}';
        }
        if (statusCode != null) {
          if (statusCode >= 500) {
            return 'Server error, please try again later';
          }
          if (statusCode == 401) {
            return 'Session expired, please login again';
          }
          if (statusCode == 403) {
            return 'Access denied';
          }
          if (statusCode == 404) {
            return 'Resource not found';
          }
        }
        return 'Request failed';

      case DioExceptionType.cancel:
        return 'Request cancelled';

      case DioExceptionType.badCertificate:
        return detailed ? 'Certificate error: ${error.message}' : 'Security error';

      case DioExceptionType.unknown:
        return detailed ? 'Unknown error: ${error.message}' : 'Unknown error occurred';
    }
  }

  /// 默认错误消息
  static const String _defaultMessage = 'An error occurred';

  /// 检查是否是网络相关错误
  static bool isNetworkError(Object? error) {
    if (error is DioException) {
      return error.type == DioExceptionType.connectionError ||
          error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.sendTimeout ||
          error.type == DioExceptionType.receiveTimeout;
    }
    return false;
  }

  /// 检查是否是认证错误（需要重新登录）
  static bool isAuthError(Object? error) {
    if (error is DioException) {
      return error.response?.statusCode == 401;
    }
    return false;
  }

  /// 检查是否是服务器错误
  static bool isServerError(Object? error) {
    if (error is DioException) {
      final statusCode = error.response?.statusCode;
      return statusCode != null && statusCode >= 500;
    }
    return false;
  }
}
