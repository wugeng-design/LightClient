/// 设备管理 Provider - Phase 21
///
/// ⚠️ 注意：此功能需要服务器端支持
///
/// XMPP 标准协议不提供"列出所有已登录设备"的功能。
/// 可选的实现方案：
/// 1. ejabberd Admin API - 如果后端是 ejabberd
/// 2. 自建后端 API - 服务器维护设备列表
/// 3. XEP-0198 Stream Management - 仅能管理当前连接
///
/// 当前状态：功能暂不可用，等待后端 API 支持
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/entities/device_info.dart';

/// 设备列表 Provider
///
/// ⚠️ 功能暂不可用：whixp 不支持列出已登录设备
/// 需要服务器端 API 支持
final devicesProvider = FutureProvider<List<DeviceInfo>>((ref) async {
  // whixp 不支持此功能
  // 返回空列表，UI 层应该显示"功能暂不可用"提示
  return [];
});

/// 设备管理操作 Provider
///
/// ⚠️ 功能暂不可用
final deviceManagementActionsProvider =
    Provider<DeviceManagementActions>((ref) {
  return DeviceManagementActions(ref);
});

/// 设备管理操作类
///
/// ⚠️ 注意：此类的方法目前无法实现，需要服务器端支持
class DeviceManagementActions {
  DeviceManagementActions(this._ref);

  // ignore: unused_field
  final Ref _ref;

  /// 登出指定设备
  ///
  /// ⚠️ 功能暂不可用：需要服务器端 API
  ///
  /// [resource] 设备的 XMPP resource 标识
  Future<void> logoutDevice(String resource) async {
    throw UnsupportedError(
      '设备管理功能暂不可用\n'
      'XMPP 标准协议不支持远程登出设备\n'
      '需要服务器端 API 支持（如 ejabberd Admin API）',
    );
  }

  /// 刷新设备列表
  ///
  /// ⚠️ 功能暂不可用
  Future<void> refreshDevices() async {
    _ref.invalidate(devicesProvider);
  }
}
