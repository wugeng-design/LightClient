/// 推送设备注册 API 模型
///
/// 用于 POST /api/v2/notification-devices 接口

import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';

/// 推送设备注册请求
class NotificationDeviceRequest {
  /// 推送 Token
  ///
  /// FCM: Registration Token
  /// 极光: Registration ID
  final String token;

  /// 推送通道
  ///
  /// 可选值: fcm, jpush
  final String channel;

  /// 设备平台
  ///
  /// 可选值: ios, android
  final String platform;

  /// 设备唯一标识（可选）
  final String? deviceId;

  /// 设备名称（可选）
  final String? deviceName;

  /// 设备型号（可选）
  final String? deviceModel;

  /// 应用版本（可选）
  final String? appVersion;

  const NotificationDeviceRequest({
    required this.token,
    required this.channel,
    required this.platform,
    this.deviceId,
    this.deviceName,
    this.deviceModel,
    this.appVersion,
  });

  /// 创建请求（自动检测平台）
  factory NotificationDeviceRequest.create({
    required String token,
    required String channel,
    String? deviceId,
    String? deviceName,
    String? deviceModel,
    String? appVersion,
  }) {
    return NotificationDeviceRequest(
      token: token,
      channel: channel,
      platform: Platform.isIOS ? 'ios' : 'android',
      deviceId: deviceId,
      deviceName: deviceName,
      deviceModel: deviceModel,
      appVersion: appVersion,
    );
  }

  /// 转换为 JSON
  Map<String, dynamic> toJson() {
    return {
      'token': token,
      'channel': channel,
      'platform': platform,
      if (deviceId != null) 'device_id': deviceId,
      if (deviceName != null) 'device_name': deviceName,
      if (deviceModel != null) 'device_model': deviceModel,
      if (appVersion != null) 'app_version': appVersion,
    };
  }
}

/// 推送设备注册响应
class NotificationDeviceResponse {
  /// 响应码
  final int code;

  /// 响应消息
  final String message;

  /// 设备 ID（服务端返回）
  final String? deviceId;

  const NotificationDeviceResponse({
    required this.code,
    required this.message,
    this.deviceId,
  });

  /// 是否成功
  bool get isSuccess => code == 0;

  /// 从 JSON 解析
  factory NotificationDeviceResponse.fromJson(Map<String, dynamic> json) {
    return NotificationDeviceResponse(
      code: json['code'] as int? ?? -1,
      message: json['msg'] as String? ?? json['message'] as String? ?? '',
      deviceId: json['data']?['device_id'] as String?,
    );
  }

  /// 创建错误响应
  factory NotificationDeviceResponse.error(String message, [int code = -1]) {
    return NotificationDeviceResponse(
      code: code,
      message: message,
    );
  }
}

/// 设备信息帮助类
class DeviceInfoHelper {
  DeviceInfoHelper._();

  static final DeviceInfoPlugin _deviceInfo = DeviceInfoPlugin();

  /// 获取设备信息
  static Future<Map<String, String>> getDeviceInfo() async {
    if (Platform.isIOS) {
      final iosInfo = await _deviceInfo.iosInfo;
      return {
        'device_id': iosInfo.identifierForVendor ?? '',
        'device_name': iosInfo.name,
        'device_model': iosInfo.model,
      };
    } else if (Platform.isAndroid) {
      final androidInfo = await _deviceInfo.androidInfo;
      return {
        'device_id': androidInfo.id,
        'device_name': androidInfo.device,
        'device_model': androidInfo.model,
      };
    }
    return {};
  }
}
