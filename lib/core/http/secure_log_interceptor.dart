/// 安全日志拦截器 (Secure Log Interceptor)
///
/// 功能职责：
/// - 对敏感 API 的请求体和响应体进行脱敏处理
/// - 隐藏密码、Token 等敏感字段
/// - 敏感 API 的响应只显示 code 和 message，隐藏 data
///
/// 敏感 API 列表：
/// - /api/v1/auth/login
/// - /api/v1/auth/refresh-token
/// - /api/v1/auth/reset-password
/// - /api/v1/auth/im-token
/// - /api/v1/users/change-password
import 'dart:convert';

import 'package:dio/dio.dart';

/// 安全日志拦截器
///
/// 替代默认的 LogInterceptor，对敏感信息进行脱敏
class SecureLogInterceptor extends Interceptor {
  SecureLogInterceptor({
    this.requestHeader = true,
    this.requestBody = true,
    this.responseHeader = true,
    this.responseBody = true,
    this.logPrint = print,
  });

  /// 是否打印请求头
  final bool requestHeader;

  /// 是否打印请求体
  final bool requestBody;

  /// 是否打印响应头
  final bool responseHeader;

  /// 是否打印响应体
  final bool responseBody;

  /// 日志输出函数
  final void Function(Object object) logPrint;

  /// 敏感 API 路径列表
  static const _sensitiveApiPaths = [
    '/api/v1/auth/login',
    '/api/v1/auth/refresh-token',
    '/api/v1/auth/reset-password',
    '/api/v1/auth/im-token',
    '/api/v1/users/change-password',
    '/api/v1/auth/send-verification-code',
  ];

  /// 请求体中需要脱敏的字段
  static const _sensitiveRequestFields = [
    'password',
    'oldPassword',
    'newPassword',
    'refreshToken',
    'token',
    'verificationCode',
  ];

  /// 判断是否为敏感 API
  bool _isSensitiveApi(String path) {
    return _sensitiveApiPaths.any((sensitive) => path.contains(sensitive));
  }

  /// 脱敏请求体
  dynamic _sanitizeRequestBody(dynamic data) {
    if (data == null) return null;

    if (data is Map<String, dynamic>) {
      final sanitized = <String, dynamic>{};
      for (final entry in data.entries) {
        if (_sensitiveRequestFields.contains(entry.key)) {
          sanitized[entry.key] = '******';
        } else {
          sanitized[entry.key] = entry.value;
        }
      }
      return sanitized;
    }

    return data;
  }

  /// 脱敏响应体 - 敏感 API 只显示 code 和 message
  dynamic _sanitizeResponseBody(dynamic data) {
    if (data == null) return null;

    if (data is Map<String, dynamic>) {
      return {
        'code': data['code'],
        'msg': data['msg'] ?? data['message'],
        'data': '******(已脱敏)',
      };
    }

    return '******(已脱敏)';
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final isSensitive = _isSensitiveApi(options.path);
    final buffer = StringBuffer();

    buffer.writeln('*** Request ***');
    buffer.writeln('uri: ${options.uri}');
    buffer.writeln('method: ${options.method}');
    buffer.writeln('responseType: ${options.responseType}');
    buffer.writeln('followRedirects: ${options.followRedirects}');
    buffer.writeln('persistentConnection: ${options.persistentConnection}');
    buffer.writeln('connectTimeout: ${options.connectTimeout}');
    buffer.writeln('sendTimeout: ${options.sendTimeout}');
    buffer.writeln('receiveTimeout: ${options.receiveTimeout}');
    buffer.writeln('receiveDataWhenStatusError: ${options.receiveDataWhenStatusError}');
    buffer.writeln('extra: ${options.extra}');

    if (requestHeader) {
      buffer.writeln('headers:');
      options.headers.forEach((key, value) {
        // Authorization header 也需要脱敏
        if (key.toLowerCase() == 'authorization') {
          buffer.writeln(' $key: Bearer ******');
        } else {
          buffer.writeln(' $key: $value');
        }
      });
    }

    if (requestBody && options.data != null) {
      buffer.writeln('data:');
      if (isSensitive) {
        final sanitized = _sanitizeRequestBody(options.data);
        buffer.writeln(_prettyJson(sanitized));
      } else {
        buffer.writeln(_prettyJson(options.data));
      }
    } else {
      buffer.writeln('data:');
      buffer.writeln('null');
    }

    logPrint(buffer.toString());
    handler.next(options);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    final isSensitive = _isSensitiveApi(response.requestOptions.path);
    final buffer = StringBuffer();

    buffer.writeln('*** Response ***');
    buffer.writeln('uri: ${response.requestOptions.uri}');
    buffer.writeln('statusCode: ${response.statusCode}');

    if (responseHeader) {
      buffer.writeln('headers:');
      response.headers.forEach((key, values) {
        buffer.writeln(' $key: ${values.join(', ')}');
      });
    }

    if (responseBody && response.data != null) {
      buffer.writeln('Response Text:');
      if (isSensitive) {
        final sanitized = _sanitizeResponseBody(response.data);
        buffer.writeln(_prettyJson(sanitized));
      } else {
        buffer.writeln(_prettyJson(response.data));
      }
    }

    logPrint(buffer.toString());
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final buffer = StringBuffer();

    buffer.writeln('*** DioException ***');
    buffer.writeln('uri: ${err.requestOptions.uri}');
    buffer.writeln('type: ${err.type}');
    buffer.writeln('message: ${err.message}');

    if (err.response != null) {
      buffer.writeln('statusCode: ${err.response?.statusCode}');
      // 错误响应也可能包含敏感信息，对敏感 API 进行脱敏
      final isSensitive = _isSensitiveApi(err.requestOptions.path);
      if (responseBody && err.response?.data != null) {
        buffer.writeln('Response Text:');
        if (isSensitive) {
          final sanitized = _sanitizeResponseBody(err.response?.data);
          buffer.writeln(_prettyJson(sanitized));
        } else {
          buffer.writeln(_prettyJson(err.response?.data));
        }
      }
    }

    logPrint(buffer.toString());
    handler.next(err);
  }

  /// 格式化 JSON 输出
  String _prettyJson(dynamic data) {
    if (data == null) return 'null';

    try {
      if (data is String) {
        // 尝试解析为 JSON
        final decoded = jsonDecode(data);
        return const JsonEncoder.withIndent('  ').convert(decoded);
      } else if (data is Map || data is List) {
        return const JsonEncoder.withIndent('  ').convert(data);
      }
    } catch (_) {
      // 解析失败，直接返回字符串
    }

    return data.toString();
  }
}
