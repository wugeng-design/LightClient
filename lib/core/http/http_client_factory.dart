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
///
/// 🔧 v2.8: 移除静态单例，改由 Riverpod Provider 管理生命周期
/// 这样支持环境切换后通过 ref.invalidate() 重建 Dio 实例
class HttpClientFactory {
  HttpClientFactory._();

  /// 创建配置好的Dio实例
  ///
  /// 每次调用都创建新实例，由调用方（Provider）负责缓存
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

    return dio;
  }
}
