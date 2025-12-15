/// 网络状态检测服务
///
/// 功能职责：
/// - 检测网络连接状态
/// - 监听网络状态变化
/// - 提供网络可用性查询
/// - 支持网络状态流监听
///
/// 使用第三方库：
/// - connectivity_plus: 网络连接状态检测

import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';

/// 网络状态枚举
enum NetworkStatus {
  /// 网络连接正常
  connected,
  /// 网络连接断开
  disconnected,
  /// 网络状态未知
  unknown,
}

/// 网络信息服务
class NetworkInfo {
  final Connectivity _connectivity;
  
  NetworkInfo({
    required Connectivity connectivity,
  }) : _connectivity = connectivity;

  /// 检查网络连接状态
  Future<bool> get isConnected async {
    try {
      // 检查网络连接状态
      final connectivityResults = await _connectivity.checkConnectivity();
      
      // 如果没有网络连接，直接返回false
      if (connectivityResults.isEmpty || connectivityResults.contains(ConnectivityResult.none)) {
        return false;
      }
      
      // 有网络连接时，返回true
      return true;
    } catch (e) {
      // 网络检测失败时，返回false
      return false;
    }
  }

  /// 获取当前网络状态
  Future<NetworkStatus> get networkStatus async {
    try {
      final connectivityResults = await _connectivity.checkConnectivity();
      
      // connectivity_plus 返回的是 List<ConnectivityResult>
      if (connectivityResults.isEmpty || connectivityResults.contains(ConnectivityResult.none)) {
        return NetworkStatus.disconnected;
      }
      
      return NetworkStatus.connected;
    } catch (e) {
      return NetworkStatus.unknown;
    }
  }

  /// 监听网络状态变化流
  Stream<NetworkStatus> get networkStatusStream {
    return _connectivity.onConnectivityChanged.map((connectivityResults) {
      // connectivity_plus 返回的是 List<ConnectivityResult>
      if (connectivityResults.isEmpty || connectivityResults.contains(ConnectivityResult.none)) {
        return NetworkStatus.disconnected;
      }
      
      return NetworkStatus.connected;
    });
  }

  /// 获取网络类型
  Future<String> get networkType async {
    try {
      final connectivityResults = await _connectivity.checkConnectivity();
      
      if (connectivityResults.isEmpty) {
        return 'None';
      }
      
      // 返回第一个连接类型
      final firstResult = connectivityResults.first;
      switch (firstResult) {
        case ConnectivityResult.wifi:
          return 'WiFi';
        case ConnectivityResult.mobile:
          return 'Mobile';
        case ConnectivityResult.ethernet:
          return 'Ethernet';
        case ConnectivityResult.bluetooth:
          return 'Bluetooth';
        case ConnectivityResult.vpn:
          return 'VPN';
        case ConnectivityResult.other:
          return 'Other';
        case ConnectivityResult.none:
          return 'None';
      }
    } catch (e) {
      return 'Unknown';
    }
  }
}