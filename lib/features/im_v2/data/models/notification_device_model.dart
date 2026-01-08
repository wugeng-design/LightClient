/// 推送设备注册 API 模型
///
/// 用于 POST /api/v2/notification-devices 接口

import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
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
/// deviceId 获取策略：
/// - iOS: 使用 identifierForVendor，如果为空则生成 UUID 并持久化
/// - Android: 优先使用 androidId，如果为空则生成 UUID 并持久化
///
/// 持久化策略（双重保障）：
/// 1. **安全存储（Keychain/Keystore）**：App 卸载重装后仍可恢复
///    - iOS: Keychain（默认在卸载后保留）
///    - Android: EncryptedSharedPreferences（Android 6.0+）
/// 2. **普通存储（SharedPreferences）**：作为备份，快速读取
///
/// 这确保：
/// - 同一设备每次获取的 deviceId 一致
/// - 卸载重装后仍保持一致
/// - 多设备场景下每个设备有唯一标识
class DeviceInfoHelper {
  DeviceInfoHelper._();

  static final DeviceInfoPlugin _deviceInfo = DeviceInfoPlugin();
  static PackageInfo? _packageInfo;

  /// 安全存储实例（Keychain/Keystore）
  ///
  /// iOS 访问级别说明：
  /// - first_unlock: 设备首次解锁后可访问（重启后需解锁一次）
  /// - first_unlock_this_device: 同上，但不会备份到 iCloud
  /// - unlocked: 仅当设备解锁时可访问（最安全但可能导致后台访问失败）
  /// - always: 始终可访问（最不安全，但兼容性最好）
  /// - always_this_device: 同上，但不会备份到 iCloud
  ///
  /// 选择 first_unlock_this_device：
  /// - 设备首次解锁后即可访问，解决冷启动闪退问题
  /// - 不备份到 iCloud，保护用户隐私
  /// - 比 always 更安全
  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage(
    aOptions: AndroidOptions(
      encryptedSharedPreferences: true,
      // 设置为 true 可以在卸载后保留数据（Android 11+）
      // 但需要注意隐私合规，用户期望卸载后数据被清除
    ),
    iOptions: IOSOptions(
      // 使用 first_unlock_this_device 而非 first_unlock
      // 确保设备解锁后即可访问，避免冷启动时 Keychain 不可访问导致崩溃
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  /// 安全存储的 deviceId 键名
  static const String _secureDeviceIdKey = 'push_device_unique_id_secure';

  /// 普通存储的 deviceId 键名（备份）
  static const String _deviceIdKey = 'push_device_unique_id';

  /// 获取或生成设备唯一标识
  ///
  /// 优先级策略：
  /// 1. 优先从安全存储（Keychain/Keystore）读取
  /// 2. 其次从普通存储（SharedPreferences）读取
  /// 3. 尝试获取系统提供的设备 ID
  /// 4. 生成 UUID 作为最终回退
  ///
  /// 所有情况都会同时写入安全存储和普通存储，确保双重备份
  static Future<String> _getOrCreateDeviceId() async {
    // 1. 优先从安全存储读取（卸载重装后仍可恢复）
    try {
      final secureDeviceId = await _secureStorage.read(key: _secureDeviceIdKey);
      if (secureDeviceId != null && secureDeviceId.isNotEmpty) {
        // 同步到普通存储（如果不存在）
        await _syncToNormalStorage(secureDeviceId);
        debugPrint('DeviceId 从安全存储恢复: ${_truncateId(secureDeviceId)}');
        return secureDeviceId;
      }
    } catch (e) {
      debugPrint('读取安全存储失败: $e');
    }

    // 2. 从普通存储读取（快速读取）
    final savedDeviceId = await AppConfigStorage.getString(_deviceIdKey);
    if (savedDeviceId != null && savedDeviceId.isNotEmpty) {
      // 同步到安全存储（如果之前没有）
      await _syncToSecureStorage(savedDeviceId);
      debugPrint('DeviceId 从普通存储读取: ${_truncateId(savedDeviceId)}');
      return savedDeviceId;
    }

    // 3. 尝试获取系统提供的设备 ID
    String? systemDeviceId;

    if (Platform.isIOS) {
      final iosInfo = await _deviceInfo.iosInfo;
      systemDeviceId = iosInfo.identifierForVendor;
    } else if (Platform.isAndroid) {
      final androidInfo = await _deviceInfo.androidInfo;
      // Android 优先使用 androidId（更稳定）
      // androidInfo.id 是 Build.ID，可能在系统更新后变化
      final androidId = androidInfo.data['androidId'] as String?;
      if (androidId != null && androidId.isNotEmpty && androidId != 'unknown') {
        systemDeviceId = androidId;
      } else {
        // 回退到 Build.ID + 设备特征组合
        final buildId = androidInfo.id;
        final model = androidInfo.model;
        final brand = androidInfo.brand;
        if (buildId.isNotEmpty) {
          // 使用设备特征组合生成相对稳定的 ID
          systemDeviceId = '${brand}_${model}_$buildId'.replaceAll(' ', '_');
        }
      }
    }

    // 4. 如果系统 ID 有效，保存并返回
    if (systemDeviceId != null && systemDeviceId.isNotEmpty) {
      await _saveDeviceId(systemDeviceId);
      debugPrint('DeviceId 从系统获取: ${_truncateId(systemDeviceId)}');
      return systemDeviceId;
    }

    // 5. 生成 UUID 作为最终回退方案
    final uuid = const Uuid().v4();
    final fallbackDeviceId = 'uuid_$uuid';
    await _saveDeviceId(fallbackDeviceId);
    debugPrint('DeviceId 生成 UUID: ${_truncateId(fallbackDeviceId)}');

    return fallbackDeviceId;
  }

  /// 保存 deviceId 到双重存储
  static Future<void> _saveDeviceId(String deviceId) async {
    // 同时保存到安全存储和普通存储
    await Future.wait([
      _syncToSecureStorage(deviceId),
      AppConfigStorage.saveString(_deviceIdKey, deviceId),
    ]);
  }

  /// 同步到安全存储
  static Future<void> _syncToSecureStorage(String deviceId) async {
    try {
      await _secureStorage.write(key: _secureDeviceIdKey, value: deviceId);
    } catch (e) {
      debugPrint('写入安全存储失败: $e');
    }
  }

  /// 同步到普通存储
  static Future<void> _syncToNormalStorage(String deviceId) async {
    final existing = await AppConfigStorage.getString(_deviceIdKey);
    if (existing == null || existing.isEmpty) {
      await AppConfigStorage.saveString(_deviceIdKey, deviceId);
    }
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
  /// deviceId 保证非空且在同一设备上保持一致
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
