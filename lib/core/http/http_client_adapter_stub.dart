/// HTTP 客户端适配器 - Web 平台 Stub
///
/// Web 平台不支持自签名证书配置，返回 null
/// 条件导入时作为默认实现

import 'package:dio/dio.dart';

/// 创建信任所有证书的 HTTP 客户端适配器
///
/// Web 平台返回 null（不支持自定义证书验证）
HttpClientAdapter? createTrustAllCertAdapter() {
  // Web 平台不支持自签名证书配置
  return null;
}
