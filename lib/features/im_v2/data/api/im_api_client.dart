import 'package:dio/dio.dart';

import '../../../../core/utils/safe_json_parser.dart';
import '../../core/logging/im_logger.dart';
import 'api_endpoint.dart';
import 'api_exception.dart';

/// 统一的 IM API 客户端
///
/// 执行端点请求，处理通用逻辑：
/// - 路径参数替换
/// - 查询参数/请求体构造
/// - 响应解析
/// - 错误处理和日志
///
/// 设计原则：
/// - 端点定义包含完整的请求/响应逻辑
/// - 客户端只负责执行和通用处理
/// - 自动传入 xmppDomain 用于 bareJid 构建
class ImApiClient {
  ImApiClient(this._dio, this._xmppDomain);

  final Dio _dio;
  final String _xmppDomain;

  /// 执行端点请求
  ///
  /// [endpoint] 端点定义（包含路径、方法、解析逻辑）
  /// [params] 请求参数
  /// [pathParams] 路径参数（用于替换 `{key}` 占位符）
  ///
  /// 返回端点定义的 TResult 类型（通常是 Domain Entity）
  Future<TResult> execute<TParams, TResult>(
    ApiEndpoint<TParams, TResult> endpoint,
    TParams params, {
    Map<String, dynamic>? pathParams,
  }) async {
    // 1. 构建路径（替换路径参数）
    var path = endpoint.path;
    pathParams?.forEach((key, value) {
      path = path.replaceAll('{$key}', value.toString());
    });

    // 2. 构建查询参数和请求体
    final queryParams = endpoint.buildQueryParams?.call(params);
    final body = endpoint.buildBody?.call(params);

    // 3. 执行请求
    imLog(
      '📡 API: ${endpoint.method.name.toUpperCase()} $path',
      tag: 'ImApiClient',
    );

    try {
      final response = await _executeRequest(
        endpoint.method,
        path,
        queryParams: queryParams,
        body: body,
      );

      final data = SafeJsonParser.asMap(response.data);
      if (data == null) {
        throw const ApiException(
          code: -1,
          message: 'Invalid response format: expected JSON object',
        );
      }

      // 4. 调用端点的解析函数（传入 xmppDomain）
      return endpoint.parseResponse(data, _xmppDomain);
    } on DioException catch (e) {
      imLogError('📡 API Error: ${e.message}', tag: 'ImApiClient');
      throw ApiException(
        code: e.response?.statusCode ?? -1,
        message: e.message ?? 'Network error',
        details: e.response?.data,
      );
    } on ApiException {
      rethrow;
    } catch (e) {
      imLogError('📡 API Parse Error: $e', tag: 'ImApiClient');
      throw ApiException(
        code: -2,
        message: 'Response parse error: $e',
      );
    }
  }

  /// 执行 HTTP 请求
  Future<Response> _executeRequest(
    HttpMethod method,
    String path, {
    Map<String, dynamic>? queryParams,
    Map<String, dynamic>? body,
  }) async {
    switch (method) {
      case HttpMethod.get:
        return _dio.get(path, queryParameters: queryParams);
      case HttpMethod.post:
        return _dio.post(path, data: body, queryParameters: queryParams);
      case HttpMethod.put:
        return _dio.put(path, data: body, queryParameters: queryParams);
      case HttpMethod.delete:
        return _dio.delete(path, data: body, queryParameters: queryParams);
      case HttpMethod.patch:
        return _dio.patch(path, data: body, queryParameters: queryParams);
    }
  }
}
