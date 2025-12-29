/// 自定义 Talker HTTP 日志拦截器
///
/// 替代 TalkerDioLogger，确保请求和响应数据被完整记录
///
/// 功能：
/// - 记录完整的请求数据（headers, body, params）
/// - 记录完整的响应数据（headers, body）
/// - 记录请求耗时
/// - 敏感 API 自动脱敏

import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:talker/talker.dart';

/// 自定义 HTTP 日志拦截器
class TalkerHttpInterceptor extends Interceptor {
  TalkerHttpInterceptor({
    required this.talker,
    this.printRequestData = true,
    this.printResponseData = true,
    this.printRequestHeaders = true,
    this.printResponseHeaders = true,
  });

  final Talker talker;
  final bool printRequestData;
  final bool printResponseData;
  final bool printRequestHeaders;
  final bool printResponseHeaders;

  static const _timestampKey = '_http_log_timestamp_';
  static const _encoder = JsonEncoder.withIndent('  ');

  /// 是否需要脱敏（仅 Release 模式）
  bool get _shouldSanitize => kReleaseMode;

  /// 敏感 API 路径
  static const _sensitiveApis = [
    '/auth/login',
    '/auth/refresh-token',
    '/auth/reset-password',
    '/auth/im-token',
    '/change-password',
  ];

  /// 敏感字段
  static const _sensitiveFields = [
    'password',
    'oldPassword',
    'newPassword',
    'token',
    'accessToken',
    'refreshToken',
    'authorization',
  ];

  bool _isSensitiveApi(String path) {
    // Debug/Profile 模式不脱敏
    if (!_shouldSanitize) return false;
    return _sensitiveApis.any((api) => path.contains(api));
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.extra[_timestampKey] = DateTime.now().millisecondsSinceEpoch;

    try {
      final buffer = StringBuffer();
      buffer.writeln('[${options.method}] ${options.uri}');

      // Query Parameters
      if (options.queryParameters.isNotEmpty) {
        buffer.writeln('\n📎 Query Params:');
        buffer.writeln(_formatData(options.queryParameters));
      }

      // Headers
      if (printRequestHeaders && options.headers.isNotEmpty) {
        buffer.writeln('\n📋 Headers:');
        final sanitizedHeaders = _sanitizeHeaders(options.headers);
        buffer.writeln(_formatData(sanitizedHeaders));
      }

      // Body
      if (printRequestData && options.data != null) {
        buffer.writeln('\n📦 Body:');
        final data = _isSensitiveApi(options.path)
            ? _sanitizeBody(options.data)
            : options.data;
        buffer.writeln(_formatData(data));
      }

      talker.logCustom(
        _HttpRequestLog(buffer.toString(), method: options.method),
      );
    } catch (e) {
      if (kDebugMode) {
        // ignore: avoid_print
        print('TalkerHttpInterceptor.onRequest error: $e');
      }
    }

    handler.next(options);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    try {
      final buffer = StringBuffer();
      final options = response.requestOptions;
      final duration = _getDuration(options);

      buffer.writeln('[${response.statusCode}] ${options.uri}');
      if (duration != null) {
        buffer.writeln('⏱️ ${duration}ms');
      }

      // Headers
      if (printResponseHeaders && response.headers.map.isNotEmpty) {
        buffer.writeln('\n📋 Headers:');
        buffer.writeln(_formatData(response.headers.map));
      }

      // Body
      if (printResponseData && response.data != null) {
        buffer.writeln('\n📦 Body:');
        final data = _isSensitiveApi(options.path)
            ? _sanitizeResponseBody(response.data)
            : response.data;
        buffer.writeln(_formatData(data));
      }

      talker.logCustom(
        _HttpResponseLog(
          buffer.toString(),
          statusCode: response.statusCode ?? 0,
        ),
      );
    } catch (e) {
      if (kDebugMode) {
        // ignore: avoid_print
        print('TalkerHttpInterceptor.onResponse error: $e');
      }
    }

    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    try {
      final buffer = StringBuffer();
      final options = err.requestOptions;
      final duration = _getDuration(options);

      buffer.writeln('[ERROR] ${options.uri}');
      buffer.writeln('Type: ${err.type}');
      if (duration != null) {
        buffer.writeln('⏱️ ${duration}ms');
      }
      if (err.message != null) {
        buffer.writeln('Message: ${err.message}');
      }

      if (err.response != null) {
        buffer.writeln('\n📡 Status: ${err.response?.statusCode}');

        if (printResponseData && err.response?.data != null) {
          buffer.writeln('\n📦 Body:');
          buffer.writeln(_formatData(err.response?.data));
        }
      }

      talker.logCustom(_HttpErrorLog(buffer.toString()));
    } catch (e) {
      if (kDebugMode) {
        // ignore: avoid_print
        print('TalkerHttpInterceptor.onError error: $e');
      }
    }

    handler.next(err);
  }

  int? _getDuration(RequestOptions options) {
    final timestamp = options.extra[_timestampKey];
    if (timestamp is int) {
      return DateTime.now().millisecondsSinceEpoch - timestamp;
    }
    return null;
  }

  String _formatData(dynamic data) {
    if (data == null) return 'null';
    try {
      if (data is String) return data;
      if (data is Map || data is List) {
        return _encoder.convert(data);
      }
      if (data is FormData) {
        final map = <String, dynamic>{};
        for (var field in data.fields) {
          map[field.key] = field.value;
        }
        for (var file in data.files) {
          map[file.key] = '[File: ${file.value.filename}]';
        }
        return _encoder.convert(map);
      }
      return data.toString();
    } catch (e) {
      return 'Error formatting: $e\nRaw: ${data.runtimeType}';
    }
  }

  Map<String, dynamic> _sanitizeHeaders(Map<String, dynamic> headers) {
    // Debug/Profile 模式不脱敏
    if (!_shouldSanitize) return headers;

    final result = <String, dynamic>{};
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == 'authorization') {
        result[entry.key] = '******';
      } else {
        result[entry.key] = entry.value;
      }
    }
    return result;
  }

  dynamic _sanitizeBody(dynamic data) {
    if (data is Map<String, dynamic>) {
      final result = <String, dynamic>{};
      for (final entry in data.entries) {
        if (_sensitiveFields.contains(entry.key)) {
          result[entry.key] = '******';
        } else {
          result[entry.key] = entry.value;
        }
      }
      return result;
    }
    return data;
  }

  dynamic _sanitizeResponseBody(dynamic data) {
    if (data is Map<String, dynamic>) {
      return {
        'code': data['code'],
        'msg': data['msg'] ?? data['message'],
        'data': '******(已脱敏)',
      };
    }
    return '******(已脱敏)';
  }
}

/// HTTP 请求日志
class _HttpRequestLog extends TalkerLog {
  _HttpRequestLog(super.message, {required this.method});

  final String method;

  @override
  String get key => TalkerKey.httpRequest;

  @override
  String get title => 'http-request';

  @override
  AnsiPen get pen => AnsiPen()..cyan();
}

/// HTTP 响应日志
class _HttpResponseLog extends TalkerLog {
  _HttpResponseLog(super.message, {required this.statusCode});

  final int statusCode;

  @override
  String get key => TalkerKey.httpResponse;

  @override
  String get title => 'http-response';

  @override
  AnsiPen get pen => statusCode >= 400 ? (AnsiPen()..yellow()) : (AnsiPen()..green());
}

/// HTTP 错误日志
class _HttpErrorLog extends TalkerLog {
  _HttpErrorLog(super.message);

  @override
  String get key => TalkerKey.httpError;

  @override
  String get title => 'http-error';

  @override
  AnsiPen get pen => AnsiPen()..red();
}
