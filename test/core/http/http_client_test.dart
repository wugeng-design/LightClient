/// HTTP客户端测试
///
/// 功能职责：
/// - 测试HTTP客户端的基本功能
/// - 验证HTTP请求和响应处理
/// - 测试错误处理机制
/// - 验证类型安全的响应处理

import 'package:flutter_test/flutter_test.dart';
import 'package:dio/dio.dart';
import 'package:arise_edx/core/http/http_client.dart';
import 'package:arise_edx/core/http/http_client_factory.dart';
import 'package:arise_edx/core/error/app_error.dart';

void main() {
  group('HttpClient Tests', () {
    late HttpClient httpClient;
    late Dio dio;

    setUp(() {
      // 创建测试用的Dio实例
      dio = Dio();
      httpClient = HttpClient(dio: dio);
    });

    tearDown(() {
      // 清理资源
    });

    test('应该正确创建HttpClient实例', () {
      expect(httpClient, isNotNull);
      expect(httpClient, isA<HttpClient>());
    });

    test('应该正确处理GET请求', () async {
      // 模拟成功的GET请求
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            // 模拟成功响应
            final response = Response(requestOptions: options, statusCode: 200, data: {'message': 'success'});
            handler.resolve(response);
          },
        ),
      );

      final response = await httpClient.get<Map<String, dynamic>>(
        '/test',
        fromJson: (data) => data as Map<String, dynamic>,
      );

      expect(response.isSuccess, isTrue);
      expect(response.statusCode, equals(200));
      expect(response.data['message'], equals('success'));
    });

    test('应该正确处理POST请求', () async {
      // 模拟成功的POST请求
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            // 模拟成功响应
            final response = Response(requestOptions: options, statusCode: 201, data: {'id': 1, 'message': 'created'});
            handler.resolve(response);
          },
        ),
      );

      final response = await httpClient.post<Map<String, dynamic>>(
        '/test',
        data: {'name': 'test'},
        fromJson: (data) => data as Map<String, dynamic>,
      );

      expect(response.isSuccess, isTrue);
      expect(response.statusCode, equals(201));
      expect(response.data['id'], equals(1));
    });

    test('应该正确处理PUT请求', () async {
      // 模拟成功的PUT请求
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            // 模拟成功响应
            final response = Response(requestOptions: options, statusCode: 200, data: {'id': 1, 'message': 'updated'});
            handler.resolve(response);
          },
        ),
      );

      final response = await httpClient.put<Map<String, dynamic>>(
        '/test/1',
        data: {'name': 'updated'},
        fromJson: (data) => data as Map<String, dynamic>,
      );

      expect(response.isSuccess, isTrue);
      expect(response.statusCode, equals(200));
      expect(response.data['message'], equals('updated'));
    });

    test('应该正确处理DELETE请求', () async {
      // 模拟成功的DELETE请求
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            // 模拟成功响应
            final response = Response(requestOptions: options, statusCode: 204, data: null);
            handler.resolve(response);
          },
        ),
      );

      final response = await httpClient.delete('/test/1');

      expect(response.isSuccess, isTrue);
      expect(response.statusCode, equals(204));
    });

    test('应该正确处理PATCH请求', () async {
      // 模拟成功的PATCH请求
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            // 模拟成功响应
            final response = Response(requestOptions: options, statusCode: 200, data: {'id': 1, 'message': 'patched'});
            handler.resolve(response);
          },
        ),
      );

      final response = await httpClient.patch<Map<String, dynamic>>(
        '/test/1',
        data: {'name': 'patched'},
        fromJson: (data) => data as Map<String, dynamic>,
      );

      expect(response.isSuccess, isTrue);
      expect(response.statusCode, equals(200));
      expect(response.data['message'], equals('patched'));
    });

    test('应该正确处理HTTP错误', () async {
      // 模拟HTTP错误
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            // 模拟404错误
            final error = DioException(
              requestOptions: options,
              response: Response(requestOptions: options, statusCode: 404, data: {'error': 'Not Found'}),
              type: DioExceptionType.badResponse,
            );
            handler.reject(error);
          },
        ),
      );

      expect(() async => await httpClient.get('/test'), throwsA(isA<AppError>()));
    });
  });

  group('HttpClientFactory Tests', () {
    tearDown(() {
      // 重置工厂实例
      HttpClientFactory.reset();
    });

    test('应该正确创建Dio实例', () {
      final dio = HttpClientFactory.createDio(
        baseUrl: 'https://test-api.com',
        connectTimeout: Duration(seconds: 10),
        enableAuth: true,
        enableLogging: false,
      );

      expect(dio, isNotNull);
      expect(dio.options.baseUrl, equals('https://test-api.com'));
      expect(dio.options.connectTimeout, equals(Duration(seconds: 10)));
    });

    test('应该正确配置拦截器', () {
      final dio = HttpClientFactory.createDio(enableAuth: true, enableLogging: true);

      expect(dio.interceptors.length, greaterThan(0));
    });

    test('应该正确获取单例实例', () {
      final dio1 = HttpClientFactory.instance;
      final dio2 = HttpClientFactory.instance;

      expect(dio1, same(dio2));
    });

    test('应该正确更新基础URL', () {
      final dio = HttpClientFactory.createDio();
      HttpClientFactory.updateBaseUrl('https://new-api.com');

      expect(dio.options.baseUrl, equals('https://new-api.com'));
    });

    test('应该正确更新默认请求头', () {
      final dio = HttpClientFactory.createDio();
      HttpClientFactory.updateDefaultHeaders({'X-Custom-Header': 'test'});

      expect(dio.options.headers['X-Custom-Header'], equals('test'));
    });
  });
}
