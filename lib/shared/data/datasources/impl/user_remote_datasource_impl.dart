import 'package:dio/dio.dart';

import '../../../../core/utils/safe_json_parser.dart';
import '../../models/api_response.dart';
import '../../models/user_dto.dart';
import '../user_remote_datasource.dart';

/// User remote datasource implementation
///
/// 调用 Mock Server API 获取用户信息
class UserRemoteDatasourceImpl implements UserRemoteDatasource {
  UserRemoteDatasourceImpl(this._dio);

  final Dio _dio;

  @override
  Future<UserDto> getCurrentUser() async {
    final response = await _dio.post<Map<String, dynamic>>('/api/v1/users/me');

    if (response.data == null) {
      throw Exception('获取当前用户失败：服务器无响应');
    }

    final apiResponse = ApiResponse.fromJson(
      response.data!,
      (json) => SafeJsonParser.parseObject(json, UserDto.fromJson),
    );

    if (!apiResponse.isSuccess || apiResponse.data == null) {
      throw Exception(apiResponse.msg.isNotEmpty ? apiResponse.msg : '获取当前用户失败');
    }

    return apiResponse.data!;
  }

  @override
  Future<List<UserDto>> batchGetUsers(List<int> userIds) async {
    if (userIds.isEmpty) {
      return [];
    }

    if (userIds.length > 50) {
      throw ArgumentError('最多查询 50 个用户');
    }

    final response = await _dio.post<Map<String, dynamic>>(
      '/api/v1/users/batch',
      data: {
        'userIds': userIds,
      },
    );

    if (response.data == null) {
      throw Exception('批量获取用户失败：服务器无响应');
    }

    final apiResponse = ApiResponse.fromJson(
      response.data!,
      (json) => SafeJsonParser.parseList(json, UserDto.fromJson),
    );

    if (!apiResponse.isSuccess) {
      throw Exception(apiResponse.msg.isNotEmpty ? apiResponse.msg : '批量获取用户失败');
    }

    return apiResponse.data ?? [];
  }

  @override
  Future<List<UserDto>> batchGetUsersByJids(List<String> bareJids) async {
    if (bareJids.isEmpty) {
      return [];
    }

    if (bareJids.length > 50) {
      throw ArgumentError('最多查询 50 个用户');
    }

    final response = await _dio.post<Map<String, dynamic>>(
      '/api/v1/users/batch-jid',
      data: {
        'jids': bareJids,
      },
    );

    if (response.data == null) {
      throw Exception('批量获取用户失败：服务器无响应');
    }

    final apiResponse = ApiResponse.fromJson(
      response.data!,
      (json) => SafeJsonParser.parseList(json, UserDto.fromJson),
    );

    if (!apiResponse.isSuccess) {
      throw Exception(apiResponse.msg.isNotEmpty ? apiResponse.msg : '批量获取用户失败');
    }

    return apiResponse.data ?? [];
  }

  @override
  Future<UserDto> getUserById(int userId) async {
    // 复用批量接口获取单个用户
    final users = await batchGetUsers([userId]);
    if (users.isEmpty) {
      throw Exception('用户不存在: $userId');
    }
    return users.first;
  }

  @override
  Future<UserDto> updateCurrentUser({
    String? nickname,
    String? avatar,
  }) async {
    final data = <String, dynamic>{};
    if (nickname != null) data['nickname'] = nickname;
    if (avatar != null) data['avatar'] = avatar;

    final response = await _dio.post<Map<String, dynamic>>(
      '/api/v1/users/me',
      data: data,
    );

    if (response.data == null) {
      throw Exception('更新用户信息失败：服务器无响应');
    }

    final apiResponse = ApiResponse.fromJson(
      response.data!,
      (json) => SafeJsonParser.parseObject(json, UserDto.fromJson),
    );

    if (!apiResponse.isSuccess || apiResponse.data == null) {
      throw Exception(apiResponse.msg.isNotEmpty ? apiResponse.msg : '更新用户信息失败');
    }

    return apiResponse.data!;
  }
}
