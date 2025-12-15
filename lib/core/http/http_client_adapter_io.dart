/// HTTP 客户端适配器 - Native 平台实现
///
/// 支持 iOS, Android, macOS, Windows, Linux
/// 提供自签名证书信任配置

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

/// 创建信任所有证书的 HTTP 客户端适配器
///
/// 仅用于开发/测试环境，正式环境应使用正规证书
HttpClientAdapter createTrustAllCertAdapter() {
  return IOHttpClientAdapter(
    createHttpClient: () {
      final client = HttpClient();
      client.badCertificateCallback = (cert, host, port) => true;
      return client;
    },
  );
}
