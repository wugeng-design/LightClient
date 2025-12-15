/// 设备信息实体 - Phase 21
///
/// 表示一个登录设备的信息
import 'package:equatable/equatable.dart';

/// 设备信息
class DeviceInfo extends Equatable {
  const DeviceInfo({
    required this.resource,
    required this.deviceName,
    required this.loginTime,
    this.lastActiveTime,
    this.isCurrentDevice = false,
  });

  /// XMPP resource（设备标识）
  final String resource;

  /// 设备名称
  final String deviceName;

  /// 登录时间
  final DateTime loginTime;

  /// 最后活跃时间
  final DateTime? lastActiveTime;

  /// 是否为当前设备
  final bool isCurrentDevice;

  @override
  List<Object?> get props =>
      [resource, deviceName, loginTime, lastActiveTime, isCurrentDevice];

  /// 获取设备图标
  DeviceType get deviceType {
    final name = deviceName.toLowerCase();
    if (name.contains('iphone') || name.contains('ios')) {
      return DeviceType.iPhone;
    } else if (name.contains('android')) {
      return DeviceType.android;
    } else if (name.contains('ipad') || name.contains('tablet')) {
      return DeviceType.tablet;
    } else if (name.contains('mac') ||
        name.contains('desktop') ||
        name.contains('macos')) {
      return DeviceType.mac;
    } else if (name.contains('windows')) {
      return DeviceType.windows;
    } else if (name.contains('web') ||
        name.contains('browser') ||
        name.contains('chrome')) {
      return DeviceType.web;
    } else if (name.contains('linux')) {
      return DeviceType.linux;
    } else {
      return DeviceType.unknown;
    }
  }
}

/// 设备类型枚举
enum DeviceType {
  iPhone,
  android,
  tablet,
  mac,
  windows,
  web,
  linux,
  unknown,
}
