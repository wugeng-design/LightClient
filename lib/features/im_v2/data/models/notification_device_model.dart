/// 推送设备注册 API 模型
///
/// 用于 POST /api/v2/notification-devices 接口

import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/storage/app_config_storage.dart';

/// 推送设备注册请求
///
/// 请求路径: POST /api/v2/notification-devices
/// 请求头: Authorization: Bearer <access_token>
class NotificationDeviceRequest {
  /// 设备唯一标识（必填）
  ///
  /// 用于区分同一用户的多个设备，确保多设备登录场景下的正确推送
  final String deviceId;

  /// 平台（必填）
  ///
  /// 可选值: ios, macos, android, web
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
    required this.deviceId,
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
///
/// deviceId 获取策略（简化版）：
/// - iOS: 使用 identifierForVendor（卸载重装会变化，符合隐私预期）
/// - Android: 使用 androidId，如果为空则生成 UUID
/// - 仅使用 SharedPreferences 缓存（App 生命周期内保持一致）
///
/// 设计原则：
/// - 卸载重装后生成新的 deviceId（符合用户隐私预期）
/// - 不使用 Keychain/Keystore（避免冷启动访问问题）
/// - 服务端会自动清理失效的旧设备记录
class DeviceInfoHelper {
  DeviceInfoHelper._();

  static final DeviceInfoPlugin _deviceInfo = DeviceInfoPlugin();
  static PackageInfo? _packageInfo;

  /// 普通存储的 deviceId 键名
  static const String _deviceIdKey = 'push_device_unique_id';

  /// 获取或生成设备唯一标识
  ///
  /// 策略：
  /// 1. 从 SharedPreferences 读取缓存
  /// 2. 获取系统设备 ID（iOS: identifierForVendor, Android: androidId）
  /// 3. 生成 UUID 作为回退
  static Future<String> _getOrCreateDeviceId() async {
    // 1. 从普通存储读取缓存
    final cachedDeviceId = await AppConfigStorage.getString(_deviceIdKey);
    if (cachedDeviceId != null && cachedDeviceId.isNotEmpty) {
      debugPrint('DeviceId 从缓存读取: ${_truncateId(cachedDeviceId)}');
      return cachedDeviceId;
    }

    // 2. 获取系统设备 ID
    String? systemDeviceId;

    if (Platform.isIOS) {
      final iosInfo = await _deviceInfo.iosInfo;
      systemDeviceId = iosInfo.identifierForVendor;
    } else if (Platform.isMacOS) {
      final macInfo = await _deviceInfo.macOsInfo;
      // macOS 使用 systemGUID（硬件 UUID）
      systemDeviceId = macInfo.systemGUID;
    } else if (Platform.isAndroid) {
      final androidInfo = await _deviceInfo.androidInfo;
      // Android 使用 androidId
      final androidId = androidInfo.data['androidId'] as String?;
      if (androidId != null && androidId.isNotEmpty && androidId != 'unknown') {
        systemDeviceId = androidId;
      }
    }

    // 3. 如果系统 ID 有效，保存并返回
    if (systemDeviceId != null && systemDeviceId.isNotEmpty) {
      await AppConfigStorage.saveString(_deviceIdKey, systemDeviceId);
      debugPrint('DeviceId 从系统获取: ${_truncateId(systemDeviceId)}');
      return systemDeviceId;
    }

    // 4. 生成 UUID 作为回退方案
    final uuid = const Uuid().v4();
    final fallbackDeviceId = 'uuid_$uuid';
    await AppConfigStorage.saveString(_deviceIdKey, fallbackDeviceId);
    debugPrint('DeviceId 生成 UUID: ${_truncateId(fallbackDeviceId)}');

    return fallbackDeviceId;
  }

  /// 截断 ID 用于日志输出
  static String _truncateId(String id) {
    if (id.length > 16) {
      return '${id.substring(0, 16)}...';
    }
    return id;
  }

  /// 获取完整设备信息
  ///
  /// 返回用于注册推送设备的所有设备信息
  /// deviceId 保证非空且在 App 生命周期内保持一致
  static Future<DeviceInfo> getDeviceInfo() async {
    _packageInfo ??= await PackageInfo.fromPlatform();

    // 获取或生成唯一的设备 ID
    final deviceId = await _getOrCreateDeviceId();

    if (Platform.isIOS) {
      final iosInfo = await _deviceInfo.iosInfo;
      return DeviceInfo(
        deviceId: deviceId,
        platform: 'ios',
        deviceName: iosInfo.name,
        deviceModel: iosInfo.model,
        osVersion: iosInfo.systemVersion,
        appVersion: '${_packageInfo!.version}+${_packageInfo!.buildNumber}',
      );
    } else if (Platform.isMacOS) {
      final macInfo = await _deviceInfo.macOsInfo;
      return DeviceInfo(
        deviceId: deviceId,
        platform: 'macos',
        deviceName: macInfo.computerName,
        deviceModel: macInfo.model,
        osVersion: '${macInfo.majorVersion}.${macInfo.minorVersion}.${macInfo.patchVersion}',
        appVersion: '${_packageInfo!.version}+${_packageInfo!.buildNumber}',
      );
    } else if (Platform.isAndroid) {
      final androidInfo = await _deviceInfo.androidInfo;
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
      deviceId: deviceId,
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

  /// 设备唯一标识（必填）
  final String deviceId;

  final String? deviceName;
  final String? deviceModel;
  final String? osVersion;
  final String? appVersion;

  const DeviceInfo({
    required this.platform,
    required this.deviceId,
    this.deviceName,
    this.deviceModel,
    this.osVersion,
    this.appVersion,
  });
}
