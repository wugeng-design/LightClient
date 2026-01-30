import 'package:dio/dio.dart';

import '../../../../core/utils/safe_json_parser.dart';
import '../../../../shared/data/models/api_response.dart';
import '../../../../shared/data/models/login_result_dto.dart';
import 'auth_remote_datasource.dart';

class AuthRemoteDatasourceImpl implements AuthRemoteDatasource {
  AuthRemoteDatasourceImpl(this._dio);

  final Dio _dio;

  @override
  Future<LoginResultDto> login({
    required String email,
    required String password,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/v1/auth/login',
      data: {'email': email, 'password': password},
    );

    if (response.data == null) {
      throw Exception('登录失败：服务器无响应');
    }

    final apiResponse = ApiResponse.fromJson(
      response.data!,
      (json) => SafeJsonParser.parseObject(json, LoginResultDto.fromJson),
    );

    // 检查响应是否成功
    if (!apiResponse.isSuccess || apiResponse.data == null) {
      throw Exception(apiResponse.msg.isNotEmpty ? apiResponse.msg : '登录失败');
    }

    return apiResponse.data!;
  }

  @override
  Future<TokenRefreshResultDto> refreshToken({
    required String refreshToken,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/v1/auth/refresh-token',
      data: {'refreshToken': refreshToken},
    );

    if (response.data == null) {
      throw Exception('Token刷新失败：服务器无响应');
    }

    final apiResponse = ApiResponse.fromJson(
      response.data!,
      (json) => SafeJsonParser.parseObject(json, TokenRefreshResultDto.fromJson),
    );

    if (!apiResponse.isSuccess || apiResponse.data == null) {
      throw Exception(apiResponse.msg.isNotEmpty ? apiResponse.msg : 'Token刷新失败');
    }

    return apiResponse.data!;
  }

  @override
  Future<void> changePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/v1/users/change-password',
      data: {'oldPassword': oldPassword, 'newPassword': newPassword},
    );

    if (response.data == null) {
      throw Exception('服务器无响应');
    }

    final apiResponse = ApiResponse<void>.fromJson(
      response.data!,
      (_) {},
    );

    if (!apiResponse.isSuccess) {
      throw Exception(apiResponse.msg.isNotEmpty ? apiResponse.msg : '密码修改失败');
    }
  }

  @override
  Future<VerificationCodeResultDto> sendVerificationCode({
    required String email,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/v1/auth/send-verification-code',
      data: {'email': email},
    );

    if (response.data == null) {
      throw Exception('发送验证码失败：服务器无响应');
    }

    final apiResponse = ApiResponse.fromJson(
      response.data!,
      (json) => SafeJsonParser.parseObject(json, VerificationCodeResultDto.fromJson),
    );

    if (!apiResponse.isSuccess || apiResponse.data == null) {
      // 映射特定错误码到用户友好消息
      final errorMessage = _mapErrorCodeToMessage(apiResponse.code, apiResponse.msg, '发送验证码失败');
      throw Exception(errorMessage);
    }

    return apiResponse.data!;
  }

  @override
  Future<void> resetPassword({
    required String email,
    required String verificationCode,
    required String newPassword,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/v1/auth/reset-password',
      data: {
        'email': email,
        'verificationCode': verificationCode,
        'newPassword': newPassword,
      },
    );

    if (response.data == null) {
      throw Exception('服务器无响应');
    }

    final apiResponse = ApiResponse<void>.fromJson(
      response.data!,
      (_) {},
    );

    if (!apiResponse.isSuccess) {
      throw Exception(apiResponse.msg.isNotEmpty ? apiResponse.msg : '密码重置失败');
    }
  }

  @override
  Future<void> logout() async {
    await _dio.post<Map<String, dynamic>>('/api/v1/auth/logout');
  }

  @override
  Future<ImTokenResultDto> getImToken() async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/v1/auth/im-token',
    );

    if (response.data == null) {
      throw Exception('获取IM Token失败：服务器无响应');
    }

    final apiResponse = ApiResponse.fromJson(
      response.data!,
      (json) => SafeJsonParser.parseObject(json, ImTokenResultDto.fromJson),
    );

    if (!apiResponse.isSuccess || apiResponse.data == null) {
      throw Exception(apiResponse.msg.isNotEmpty ? apiResponse.msg : '获取IM Token失败');
    }

    return apiResponse.data!;
  }

  @override
  Future<void> deleteAccount() async {
    await _dio.post<Map<String, dynamic>>('/api/v1/users/deactivate');
  }

  /// 映射服务器错误码到用户友好消息
  ///
  /// 某些服务器错误码的 msg 不够友好，需要客户端映射
  String _mapErrorCodeToMessage(int code, String serverMsg, String defaultMsg) {
    // 特定错误码映射
    const errorCodeMessages = {
      601001: '用户不存在',  // userInvalid
    };

    // 优先使用映射的消息
    if (errorCodeMessages.containsKey(code)) {
      return errorCodeMessages[code]!;
    }

    // 其次使用服务器返回的消息
    if (serverMsg.isNotEmpty) {
      return serverMsg;
    }

    // 最后使用默认消息
    return defaultMsg;
  }
}
