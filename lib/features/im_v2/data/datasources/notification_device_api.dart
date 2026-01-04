/// 推送设备注册 API 数据源
///
/// API 端点: POST /api/v2/notification-devices

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/utils/safe_json_parser.dart';
import '../models/notification_device_model.dart';

/// 推送设备 API 数据源
class NotificationDeviceApi {
  NotificationDeviceApi(this._dio);

  final Dio _dio;

  static const String _basePath = '/api/v2/notification-devices';

  /// 注册推送设备
  Future<NotificationDeviceResponse> registerDevice(
    NotificationDeviceRequest request,
  ) async {
    try {
      debugPrint('注册推送设备: ${request.toJson()}');

      final response = await _dio.post(_basePath, data: request.toJson());

      final data = SafeJsonParser.asMap(response.data);
      if (data == null) {
        return NotificationDeviceResponse.error('Invalid response format');
      }

      final result = NotificationDeviceResponse.fromJson(data);
      debugPrint('推送设备注册结果: code=${result.code}, msg=${result.message}');
      return result;
    } on DioException catch (e) {
      debugPrint('推送设备注册失败: ${e.message}');
      return NotificationDeviceResponse.error(
        e.message ?? 'Network error',
        e.response?.statusCode ?? -1,
      );
    }
  }

  /// 注销推送设备
  Future<NotificationDeviceResponse> unregisterDevice(String token) async {
    try {
      final response = await _dio.delete(_basePath, data: {'token': token});

      final data = SafeJsonParser.asMap(response.data);
      if (data == null) {
        return NotificationDeviceResponse.error('Invalid response format');
      }
      return NotificationDeviceResponse.fromJson(data);
    } on DioException catch (e) {
      return NotificationDeviceResponse.error(
        e.message ?? 'Network error',
        e.response?.statusCode ?? -1,
      );
    }
  }
}
