/// IM API 测试服务
///
/// 封装所有 IM API 调用，统一返回格式和错误处理。
/// 记录请求历史以便回放和调试。
library;

import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:arise_edx/shared/providers/shared_providers.dart';

import 'api_test_models.dart';

/// API 测试服务 Provider
final apiTestServiceProvider = Provider<ApiTestService>((ref) {
  final dio = ref.watch(dioProvider);
  return ApiTestService(dio: dio);
});

/// 请求历史 Provider（状态管理）
final apiTestHistoryProvider =
    StateNotifierProvider<ApiTestHistoryNotifier, List<ApiRequestHistory>>(
  (ref) => ApiTestHistoryNotifier(),
);

/// 请求历史状态管理
class ApiTestHistoryNotifier extends StateNotifier<List<ApiRequestHistory>> {
  ApiTestHistoryNotifier() : super([]);

  static const int maxHistoryCount = 50;

  void add(ApiRequestHistory history) {
    state = [history, ...state].take(maxHistoryCount).toList();
  }

  void clear() {
    state = [];
  }

  void remove(String id) {
    state = state.where((h) => h.id != id).toList();
  }
}

/// API 测试服务
class ApiTestService {
  ApiTestService({required Dio dio}) : _dio = dio;

  final Dio _dio;

  /// API 基础路径
  static const String _basePath = '/api/v2/im';

  /// 业务 API 基础路径
  static const String _businessBasePath = '/api/v1';

  /// 执行 API 请求
  Future<ApiTestResult> execute({
    required ApiOperation operation,
    Map<String, dynamic>? params,
    int? conversationId,
    int? userId,
  }) async {
    final stopwatch = Stopwatch()..start();
    final endpoint = _buildEndpoint(operation, conversationId, userId, params);

    // 根据操作类型选择 API 基础路径
    final basePath = operation.isBusinessApi ? _businessBasePath : _basePath;
    final body = _buildRequestBody(operation, params);
    final query = _buildQueryParams(operation, params);

    // 构建完整 URL（用于显示）
    final fullUrl = '$basePath$endpoint';

    // 创建请求信息
    final requestInfo = ApiRequestInfo(
      method: operation.method,
      url: fullUrl,
      queryParams: query.isNotEmpty ? query : null,
      body: body.isNotEmpty ? body : null,
    );

    try {
      Response response;

      switch (operation.method) {
        case 'GET':
          response = await _dio.get(
            fullUrl,
            queryParameters: query.isNotEmpty ? query : null,
          );
        case 'POST':
          response = await _dio.post(
            fullUrl,
            data: body.isNotEmpty ? body : null,
          );
        case 'PUT':
          response = await _dio.put(
            fullUrl,
            data: body.isNotEmpty ? body : null,
          );
        case 'DELETE':
          response = await _dio.delete(fullUrl);
        default:
          throw UnsupportedError('Unsupported method: ${operation.method}');
      }

      stopwatch.stop();

      return ApiTestResult.success(
        statusCode: response.statusCode ?? 200,
        response: _formatResponse(response.data),
        duration: stopwatch.elapsed,
        requestInfo: requestInfo,
      );
    } on DioException catch (e) {
      stopwatch.stop();

      return ApiTestResult.failure(
        statusCode: e.response?.statusCode,
        response: e.response?.data != null
            ? _formatResponse(e.response!.data)
            : null,
        errorMessage: e.message ?? 'Network error',
        duration: stopwatch.elapsed,
        requestInfo: requestInfo,
      );
    } catch (e) {
      stopwatch.stop();

      return ApiTestResult.failure(
        errorMessage: e.toString(),
        duration: stopwatch.elapsed,
        requestInfo: requestInfo,
      );
    }
  }

  /// 构建端点 URL
  String _buildEndpoint(
    ApiOperation operation,
    int? conversationId,
    int? userId,
    Map<String, dynamic>? params,
  ) {
    var endpoint = operation.endpoint;

    // 替换 :id 为 conversationId
    if (endpoint.contains(':id')) {
      if (conversationId == null) {
        throw ArgumentError('conversationId is required for ${operation.name}');
      }
      endpoint = endpoint.replaceAll(':id', conversationId.toString());
    }

    // 替换 :userId
    if (endpoint.contains(':userId')) {
      if (userId == null) {
        throw ArgumentError('userId is required for ${operation.name}');
      }
      endpoint = endpoint.replaceAll(':userId', userId.toString());
    }

    // 替换 :jid
    if (endpoint.contains(':jid')) {
      final jid = params?['jid'] as String?;
      if (jid == null || jid.isEmpty) {
        throw ArgumentError('jid is required for ${operation.name}');
      }
      endpoint = endpoint.replaceAll(':jid', Uri.encodeComponent(jid));
    }

    return endpoint;
  }

  /// 构建请求体
  Map<String, dynamic> _buildRequestBody(
    ApiOperation operation,
    Map<String, dynamic>? params,
  ) {
    if (params == null) return {};

    switch (operation) {
      case ApiOperation.createConversation:
        final body = <String, dynamic>{
          'name': params['name'],
        };
        if (params['type'] != null) body['type'] = params['type'];
        if (params['communityId'] != null) {
          body['communityId'] = params['communityId'];
        }
        if (params['memberUserIds'] != null) {
          final idsStr = params['memberUserIds'] as String;
          if (idsStr.isNotEmpty) {
            body['memberUserIds'] =
                idsStr.split(',').map((s) => int.tryParse(s.trim())).toList();
          }
        }
        return body;

      case ApiOperation.updateConversation:
        final body = <String, dynamic>{};
        if (params['name'] != null && params['name'].toString().isNotEmpty) {
          body['name'] = params['name'];
        }
        if (params['avatar'] != null &&
            params['avatar'].toString().isNotEmpty) {
          body['avatar'] = params['avatar'];
        }
        if (params['announcement'] != null &&
            params['announcement'].toString().isNotEmpty) {
          body['announcement'] = params['announcement'];
        }
        return body;

      case ApiOperation.muteAll:
        return {'muteAll': params['muteAll'] ?? true};

      case ApiOperation.addMembers:
        final idsStr = params['userIds'] as String? ?? '';
        return {
          'userIds':
              idsStr.split(',').map((s) => int.tryParse(s.trim())).toList(),
        };

      case ApiOperation.updateMyNickname:
        return {'nickname': params['nickname'] ?? ''};

      case ApiOperation.transferOwner:
        return {'newOwnerUserId': params['newOwnerUserId']};

      case ApiOperation.setMemberRole:
        return {'role': params['role'] ?? 0};

      case ApiOperation.muteMember:
        return {
          'muted': params['muted'] ?? true,
          'duration': params['duration'] ?? 0,
        };

      default:
        return {};
    }
  }

  /// 构建查询参数
  Map<String, dynamic> _buildQueryParams(
    ApiOperation operation,
    Map<String, dynamic>? params,
  ) {
    if (params == null) return {};

    switch (operation) {
      case ApiOperation.getConversations:
        final query = <String, dynamic>{};
        if (params['type'] != null) query['type'] = params['type'];
        if (params['communityId'] != null) {
          query['communityId'] = params['communityId'];
        }
        return query;

      case ApiOperation.getMembers:
        final query = <String, dynamic>{};
        if (params['version'] != null) query['version'] = params['version'];
        if (params['page'] != null) query['page'] = params['page'];
        if (params['pageSize'] != null) query['pageSize'] = params['pageSize'];
        return query;

      case ApiOperation.getClasses:
        final query = <String, dynamic>{};
        if (params['status'] != null) query['status'] = params['status'];
        return query;

      default:
        return {};
    }
  }

  /// 格式化响应
  String _formatResponse(dynamic data) {
    try {
      if (data is String) return data;
      const encoder = JsonEncoder.withIndent('  ');
      return encoder.convert(data);
    } catch (_) {
      return data.toString();
    }
  }

  /// 解析会话列表响应
  static List<ApiConversationDto> parseConversationsResponse(String json) {
    try {
      final data = jsonDecode(json) as Map<String, dynamic>;
      final responseData = data['data'] as Map<String, dynamic>?;
      if (responseData == null) return [];

      final conversationList =
          responseData['conversationList'] as List<dynamic>?;
      if (conversationList == null) return [];

      return conversationList
          .map((e) => ApiConversationDto.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// 解析成员列表响应
  static List<ApiMemberDto> parseMembersResponse(String json) {
    try {
      final data = jsonDecode(json) as Map<String, dynamic>;
      final responseData = data['data'] as Map<String, dynamic>?;
      if (responseData == null) return [];

      final memberList = responseData['list'] as List<dynamic>?;
      if (memberList == null) return [];

      return memberList
          .map((e) => ApiMemberDto.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }
}
