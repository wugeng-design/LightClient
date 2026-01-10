/// IM 前台服务平台通道
///
/// 提供 Flutter 与 Android 原生前台服务的通信接口。
///
/// Android 后台保活机制：
/// - Android 8.0+ (API 26) 限制后台执行
/// - 需要前台服务 + 通知 才能在后台保持 XMPP 连接
/// - 使用 FOREGROUND_SERVICE_DATA_SYNC 类型
///
/// 使用场景：
/// - XMPP 连接成功后启动前台服务
/// - XMPP 连接断开后停止前台服务
/// - 应用进入后台时保持 XMPP 连接
///
/// 平台支持：
/// - Android: 完整支持
/// - iOS: 使用后台模式，此通道无操作
/// - Web: 无需后台保活，此通道无操作
///
/// 架构位置：
/// ```
/// XmppConnection → ImForegroundServiceChannel → MethodChannel → Android Native
///       ↑                    ↑
///   startSession 时       连接成功时启动
///   disconnect 时         断开时停止
/// ```
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';

/// IM 前台服务平台通道
///
/// 封装 Android 前台服务的启动和停止操作。
/// 非 Android 平台调用时安全返回，不抛出异常。
class ImForegroundServiceChannel {
  /// 单例实例
  static final ImForegroundServiceChannel instance =
      ImForegroundServiceChannel._();

  /// 方法通道名称（与 Android MainActivity 中一致）
  static const String _channelName = 'ai.walkinlight.light/im_service';

  /// 方法通道
  final MethodChannel _channel;

  /// 服务是否正在运行
  bool _isRunning = false;

  /// 私有构造函数
  ImForegroundServiceChannel._() : _channel = const MethodChannel(_channelName);

  /// 服务是否正在运行
  ///
  /// 注意：这是客户端状态，不反映原生侧的真实状态。
  /// 如果应用被系统杀死后重启，此状态会重置为 false。
  bool get isRunning => _isRunning;

  /// 启动前台服务
  ///
  /// 在 XMPP 连接成功后调用，启动 Android 前台服务：
  /// - 显示持久通知（消息服务运行中）
  /// - 获取 WakeLock 防止 CPU 休眠
  /// - 使服务进入前台状态，避免被系统杀死
  ///
  /// 返回 true 表示启动成功，false 表示失败或不支持。
  ///
  /// 示例：
  /// ```dart
  /// // 在 XmppConnection 的 startSession 回调中
  /// if (Platform.isAndroid) {
  ///   await ImForegroundServiceChannel.instance.startService();
  /// }
  /// ```
  Future<bool> startService() async {
    // 非 Android 平台直接返回
    if (!_isAndroidPlatform) {
      imLog('非 Android 平台，跳过前台服务启动', tag: 'ForegroundService');
      return true;
    }

    // 已在运行中，无需重复启动
    if (_isRunning) {
      imLog('前台服务已在运行中，跳过', tag: 'ForegroundService');
      return true;
    }

    try {
      imLog('正在启动前台服务...', tag: 'ForegroundService');
      final result = await _channel.invokeMethod<bool>('startForegroundService');

      if (result == true) {
        _isRunning = true;
        imLogSuccess('前台服务启动成功', tag: 'ForegroundService');
        return true;
      } else {
        imLogWarn('前台服务启动返回 false', tag: 'ForegroundService');
        return false;
      }
    } on PlatformException catch (e) {
      imLogError('启动前台服务失败', tag: 'ForegroundService', error: e);
      return false;
    } on MissingPluginException catch (e) {
      // 平台通道未注册（可能是 debug 模式或测试环境）
      imLogWarn('前台服务通道未注册: $e', tag: 'ForegroundService');
      return false;
    }
  }

  /// 停止前台服务
  ///
  /// 在 XMPP 连接断开后调用：
  /// - 释放 WakeLock
  /// - 移除前台通知
  /// - 停止服务
  ///
  /// 返回 true 表示停止成功，false 表示失败。
  ///
  /// 示例：
  /// ```dart
  /// // 在 XmppConnection 的 disconnect 方法中
  /// await ImForegroundServiceChannel.instance.stopService();
  /// ```
  Future<bool> stopService() async {
    // 非 Android 平台直接返回
    if (!_isAndroidPlatform) {
      imLog('非 Android 平台，跳过前台服务停止', tag: 'ForegroundService');
      return true;
    }

    // 未运行，无需停止
    if (!_isRunning) {
      imLog('前台服务未运行，跳过停止', tag: 'ForegroundService');
      return true;
    }

    try {
      imLog('正在停止前台服务...', tag: 'ForegroundService');
      final result = await _channel.invokeMethod<bool>('stopForegroundService');

      if (result == true) {
        _isRunning = false;
        imLogSuccess('前台服务已停止', tag: 'ForegroundService');
        return true;
      } else {
        imLogWarn('前台服务停止返回 false', tag: 'ForegroundService');
        return false;
      }
    } on PlatformException catch (e) {
      imLogError('停止前台服务失败', tag: 'ForegroundService', error: e);
      return false;
    } on MissingPluginException catch (e) {
      imLogWarn('前台服务通道未注册: $e', tag: 'ForegroundService');
      _isRunning = false; // 假设已停止
      return false;
    }
  }

  /// 是否为 Android 平台
  ///
  /// 在 Web 环境下 Platform 不可用，使用 kIsWeb 判断
  bool get _isAndroidPlatform {
    if (kIsWeb) return false;
    return Platform.isAndroid;
  }
}
