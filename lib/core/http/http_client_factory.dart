/// HTTP客户端工厂 (HTTP Client Factory)
///
/// 功能职责：
/// - 负责Dio实例的创建和配置
/// - 管理HTTP拦截器的添加
/// - 提供统一的HTTP客户端配置
/// - 支持不同环境的配置
///
/// 设计模式：
/// - 工厂模式：创建和配置HTTP客户端
/// - 建造者模式：链式配置HTTP客户端
/// - 单例模式：确保HTTP客户端的唯一性

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

// 条件导入：非 Web 平台才导入 dart:io 和 dio/io.dart
import 'http_client_adapter_stub.dart'
    if (dart.library.io) 'http_client_adapter_io.dart' as adapter;
import 'secure_log_interceptor.dart';

/// HTTP客户端工厂
class HttpClientFactory {
  static Dio? _dioInstance;

  /// 创建配置好的Dio实例
  ///
  /// [trustSelfSignedCert] 是否信任自签名证书 (仅用于开发/测试环境)
  /// 正式上线前需要设置为 false 并使用正规证书
  static Dio createDio({
    String? baseUrl,
    Duration? connectTimeout,
    Duration? receiveTimeout,
    Duration? sendTimeout,
    Map<String, String>? defaultHeaders,
    bool enableLogging = true,
    bool enableAuth = true,
    bool enableRetry = true,
    bool trustSelfSignedCert = true, // TODO: 正式上线前改为 false
  }) {
    if (_dioInstance != null) {
      return _dioInstance!;
    }

    final dio = Dio();

    // 基础配置
    dio.options = BaseOptions(
      baseUrl: baseUrl ?? '',
      connectTimeout: connectTimeout ?? const Duration(seconds: 15),
      receiveTimeout: receiveTimeout ?? const Duration(seconds: 20),
      sendTimeout: sendTimeout ?? const Duration(seconds: 10),
      headers: {'Content-Type': 'application/json', 'Accept': 'application/json', ...?defaultHeaders},
    );

    // 添加拦截器
    final interceptors = <Interceptor>[];

    // 认证拦截器将在Provider中单独添加
    // 这里不添加AuthInterceptor，因为它需要Ref参数

    // 重试逻辑由AuthInterceptor和HttpStatusMapping处理
    // 这里不添加额外的重试拦截器

    // 日志拦截器（使用安全拦截器，对敏感 API 进行脱敏）
    if (enableLogging) {
      interceptors.add(
        SecureLogInterceptor(
          requestBody: true,
          responseBody: true,
          requestHeader: true,
          responseHeader: true,
        ),
      );
    }

    dio.interceptors.addAll(interceptors);

    // 配置自签名证书信任 (仅限非 Web 平台)
    if (trustSelfSignedCert && !kIsWeb) {
      final customAdapter = adapter.createTrustAllCertAdapter();
      if (customAdapter != null) {
        dio.httpClientAdapter = customAdapter;
      }
    }

    _dioInstance = dio;
    return dio;
  }

  /// 获取单例Dio实例
  static Dio get instance {
    return _dioInstance ?? createDio();
  }

  /// 重置实例（主要用于测试）
  static void reset() {
    _dioInstance = null;
  }

  /// 更新基础URL
  static void updateBaseUrl(String baseUrl) {
    instance.options.baseUrl = baseUrl;
  }

  /// 更新默认请求头
  static void updateDefaultHeaders(Map<String, String> headers) {
    instance.options.headers.addAll(headers);
  }

  /// 添加自定义拦截器
  static void addInterceptor(Interceptor interceptor) {
    instance.interceptors.add(interceptor);
  }

  /// 移除拦截器
  static void removeInterceptor(Interceptor interceptor) {
    instance.interceptors.remove(interceptor);
  }
}
