/// 推送设备注册 API 数据源
///
/// API 端点: POST /api/v2/notification-devices

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../../../core/utils/safe_json_parser.dart';
import '../../models/notification_device_model.dart';

/// 推送设备 API 数据源
class NotificationDeviceApi {
  NotificationDeviceApi(this._dio);

  final Dio _dio;

  static const String _basePath = '/api/v2/notification-devices';

  /// 注册推送设备
  ///
  /// 请求头需要包含 Authorization: Bearer token
  Future<NotificationDeviceResponse?> registerDevice(
    NotificationDeviceRequest request,
  ) async {
    try {
      debugPrint('注册推送设备: $request');

      final response = await _dio.post(_basePath, data: request.toJson());

      debugPrint('推送设备注册响应: ${response.data}');

      final data = SafeJsonParser.asMap(response.data);
      if (data == null) {
        debugPrint('推送设备注册失败: Invalid response format');
        return null;
      }

      final result = NotificationDeviceResponse.fromJson(data);
      debugPrint('推送设备注册成功: $result');
      return result;
    } on DioException catch (e) {
      debugPrint('推送设备注册失败: ${e.message}');
      debugPrint('  statusCode: ${e.response?.statusCode}');
      debugPrint('  response: ${e.response?.data}');
      return null;
    } catch (e) {
      debugPrint('推送设备注册异常: $e');
      return null;
    }
  }

  /// 注销推送设备（删除设备记录）
  ///
  /// [deviceId] 设备唯一标识
  Future<bool> unregisterDevice(String deviceId) async {
    try {
      debugPrint('注销推送设备: $deviceId');

      await _dio.delete('$_basePath/$deviceId');

      debugPrint('推送设备注销成功');
      return true;
    } on DioException catch (e) {
      debugPrint('推送设备注销失败: ${e.message}');
      return false;
    } catch (e) {
      debugPrint('推送设备注销异常: $e');
      return false;
    }
  }

  /// 退出登录时注销设备
  ///
  /// 将设备状态设置为不活跃，停止向该设备推送通知
  /// [deviceId] 设备唯一标识
  Future<bool> logoutDevice(String deviceId) async {
    try {
      debugPrint('退出登录，注销推送设备: $deviceId');

      await _dio.post('$_basePath/logout', data: {'deviceId': deviceId});

      debugPrint('推送设备退出登录成功');
      return true;
    } on DioException catch (e) {
      debugPrint('推送设备退出登录失败: ${e.message}');
      debugPrint('  statusCode: ${e.response?.statusCode}');
      debugPrint('  response: ${e.response?.data}');
      return false;
    } catch (e) {
      debugPrint('推送设备退出登录异常: $e');
      return false;
    }
  }
}
