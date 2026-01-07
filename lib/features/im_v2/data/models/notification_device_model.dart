/// 推送设备注册 API 模型
///
/// 用于 POST /api/v2/notification-devices 接口

import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// 推送设备注册请求
///
/// 请求路径: POST /api/v2/notification-devices
/// 请求头: Authorization: Bearer <access_token>
class NotificationDeviceRequest {
  /// 设备唯一标识（可选）
  final String? deviceId;

  /// 平台（必填）
  ///
  /// 可选值: ios, android, web
  final String platform;

  /// 推送服务商（必填）
  ///
  /// 可选值: apns, fcm, jpush
  final String pushProvider;

  /// 推送 Token（必填）
  ///
  /// APNs: Device Token
  /// FCM: Registration Token
  /// JPush: Registration ID
  final String pushToken;

  /// 设备名称（可选）
  final String? deviceName;

  /// 设备型号（可选）
  final String? deviceModel;

  /// 系统版本（可选）
  final String? osVersion;

  /// App 版本（可选）
  final String? appVersion;

  const NotificationDeviceRequest({
    this.deviceId,
    required this.platform,
    required this.pushProvider,
    required this.pushToken,
    this.deviceName,
    this.deviceModel,
    this.osVersion,
    this.appVersion,
  });

  /// 转换为 JSON
  Map<String, dynamic> toJson() {
    return {
      'deviceId': deviceId,
      'platform': platform,
      'pushProvider': pushProvider,
      'pushToken': pushToken,
      if (deviceName != null) 'deviceName': deviceName,
      if (deviceModel != null) 'deviceModel': deviceModel,
      if (osVersion != null) 'osVersion': osVersion,
      if (appVersion != null) 'appVersion': appVersion,
    };
  }

  @override
  String toString() {
    return 'NotificationDeviceRequest(deviceId: $deviceId, platform: $platform, '
        'pushProvider: $pushProvider, pushToken: ${pushToken.length > 20 ? '${pushToken.substring(0, 20)}...' : pushToken})';
  }
}

/// 推送设备响应（Device 对象）
class NotificationDeviceResponse {
  /// 设备 ID
  final String? id;

  /// 设备唯一标识
  final String? deviceId;

  /// 平台
  final String? platform;

  /// 设备名称
  final String? deviceName;

  /// 设备型号
  final String? deviceModel;

  /// 系统版本
  final String? osVersion;

  /// App 版本
  final String? appVersion;

  /// 推送服务商
  final String? pushProvider;

  /// 推送 Token
  final String? pushToken;

  /// 创建时间
  final DateTime? createdAt;

  /// 更新时间
  final DateTime? updatedAt;

  const NotificationDeviceResponse({
    this.id,
    this.deviceId,
    this.platform,
    this.deviceName,
    this.deviceModel,
    this.osVersion,
    this.appVersion,
    this.pushProvider,
    this.pushToken,
    this.createdAt,
    this.updatedAt,
  });

  /// 从 JSON 解析
  factory NotificationDeviceResponse.fromJson(Map<String, dynamic> json) {
    return NotificationDeviceResponse(
      id: json['id'] as String?,
      deviceId: json['deviceId'] as String?,
      platform: json['platform'] as String?,
      deviceName: json['deviceName'] as String?,
      deviceModel: json['deviceModel'] as String?,
      osVersion: json['osVersion'] as String?,
      appVersion: json['appVersion'] as String?,
      pushProvider: json['pushProvider'] as String?,
      pushToken: json['pushToken'] as String?,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'] as String)
          : null,
      updatedAt: json['updatedAt'] != null
          ? DateTime.tryParse(json['updatedAt'] as String)
          : null,
    );
  }

  @override
  String toString() {
    return 'NotificationDeviceResponse(id: $id, deviceId: $deviceId, platform: $platform, pushProvider: $pushProvider)';
  }
}

/// 设备信息帮助类
///
/// 用于收集设备信息，构建注册请求
class DeviceInfoHelper {
  DeviceInfoHelper._();

  static final DeviceInfoPlugin _deviceInfo = DeviceInfoPlugin();
  static PackageInfo? _packageInfo;

  /// 获取完整设备信息
  ///
  /// 返回用于注册推送设备的所有设备信息
  static Future<DeviceInfo> getDeviceInfo() async {
    _packageInfo ??= await PackageInfo.fromPlatform();

    if (Platform.isIOS) {
      final iosInfo = await _deviceInfo.iosInfo;
      return DeviceInfo(
        deviceId: iosInfo.identifierForVendor ?? '',
        platform: 'ios',
        deviceName: iosInfo.name,
        deviceModel: iosInfo.model,
        osVersion: iosInfo.systemVersion,
        appVersion: '${_packageInfo!.version}+${_packageInfo!.buildNumber}',
      );
    } else if (Platform.isAndroid) {
      final androidInfo = await _deviceInfo.androidInfo;
      String deviceId = androidInfo.id;
      if (deviceId.isEmpty) {
        deviceId = 'test_id';
      }
      return DeviceInfo(
        deviceId: deviceId,
        platform: 'android',
        deviceName: androidInfo.device,
        deviceModel: androidInfo.model,
        osVersion: androidInfo.version.release,
        appVersion: '${_packageInfo!.version}+${_packageInfo!.buildNumber}',
      );
    }

    return DeviceInfo(
      deviceId: '',
      platform: 'unknown',
      appVersion: '${_packageInfo!.version}+${_packageInfo!.buildNumber}',
    );
  }

  /// 创建注册请求
  ///
  /// [pushToken] 推送 Token
  /// [pushProvider] 推送服务商 (apns/fcm/jpush)
  static Future<NotificationDeviceRequest> createRequest({
    required String pushToken,
    required String pushProvider,
  }) async {
    final deviceInfo = await getDeviceInfo();

    return NotificationDeviceRequest(
      deviceId: deviceInfo.deviceId,
      platform: deviceInfo.platform,
      pushProvider: pushProvider,
      pushToken: pushToken,
      deviceName: deviceInfo.deviceName,
      deviceModel: deviceInfo.deviceModel,
      osVersion: deviceInfo.osVersion,
      appVersion: deviceInfo.appVersion,
    );
  }
}

/// 设备信息
class DeviceInfo {
  final String platform;
  final String? deviceId;
  final String? deviceName;
  final String? deviceModel;
  final String? osVersion;
  final String? appVersion;

  const DeviceInfo({
    required this.platform,
    this.deviceId,
    this.deviceName,
    this.deviceModel,
    this.osVersion,
    this.appVersion,
  });
}
