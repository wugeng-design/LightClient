import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'push_channel.dart';
import 'push_message.dart';
import 'push_notification_service.dart';

/// APNs 推送服务实现
///
/// iOS 平台直接使用 Apple Push Notification service，
/// 不经过 Firebase，直接与 APNs 服务器通信。
///
/// 工作原理:
/// 1. 通过 MethodChannel 与原生 iOS 代码通信
/// 2. iOS 原生层注册 APNs 获取 Device Token
/// 3. Device Token 通过 MethodChannel 传递给 Flutter
/// 4. 服务端使用 APNs Auth Key (.p8) 发送推送
class ApnsPushService implements PushNotificationService {
  ApnsPushService();

  /// 与原生 iOS 代码通信的 MethodChannel
  static const MethodChannel _channel = MethodChannel('com.light.app/apns');

  /// Token 变更控制器
  final StreamController<String> _tokenController =
      StreamController<String>.broadcast();

  /// 消息监听控制器
  final StreamController<PushMessage> _messageController =
      StreamController<PushMessage>.broadcast();

  /// 消息点击控制器
  final StreamController<PushMessage> _messageOpenedController =
      StreamController<PushMessage>.broadcast();

  /// 当前 APNs Token
  String? _currentToken;

  @override
  PushChannel get channel => PushChannel.apns;

  @override
  Future<void> initialize() async {
    if (!Platform.isIOS) {
      debugPrint('APNs 推送服务仅支持 iOS 平台');
      return;
    }

    try {
      // 设置 MethodChannel 回调处理
      _channel.setMethodCallHandler(_handleMethodCall);

      // 请求通知权限并注册 APNs
      final result = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'initialize',
      );

      if (result != null) {
        final token = result['token'] as String?;
        if (token != null && token.isNotEmpty) {
          _currentToken = token;
          _tokenController.add(token);
          debugPrint('APNs 初始化成功，Token: ${token.substring(0, 20)}...');
        }

        final permissionGranted = result['permissionGranted'] as bool? ?? false;
        debugPrint('APNs 通知权限: ${permissionGranted ? "已授权" : "未授权"}');
      }
    } on PlatformException catch (e) {
      debugPrint('APNs 初始化失败: ${e.message}');
    }
  }

  /// 处理来自原生的方法调用
  Future<dynamic> _handleMethodCall(MethodCall call) async {
    switch (call.method) {
      case 'onTokenRefresh':
        final token = call.arguments as String?;
        if (token != null && token.isNotEmpty) {
          _currentToken = token;
          _tokenController.add(token);
          debugPrint('APNs Token 刷新: ${token.substring(0, 20)}...');
        }
        break;

      case 'onMessage':
        final data = call.arguments as Map<dynamic, dynamic>?;
        if (data != null) {
          final message = _parseMessage(data);
          _messageController.add(message);
        }
        break;

      case 'onMessageOpenedApp':
        final data = call.arguments as Map<dynamic, dynamic>?;
        if (data != null) {
          final message = _parseMessage(data);
          _messageOpenedController.add(message);
        }
        break;
    }
  }

  /// 解析推送消息
  PushMessage _parseMessage(Map<dynamic, dynamic> data) {
    final aps = data['aps'] as Map<dynamic, dynamic>?;
    final alert = aps?['alert'];

    String? title;
    String? body;

    if (alert is Map) {
      title = alert['title'] as String?;
      body = alert['body'] as String?;
    } else if (alert is String) {
      body = alert;
    }

    // 提取自定义数据
    final customData = <String, dynamic>{};
    for (final entry in data.entries) {
      if (entry.key != 'aps') {
        customData[entry.key.toString()] = entry.value;
      }
    }

    return PushMessage(
      title: title,
      body: body,
      data: customData,
    );
  }

  @override
  Future<String?> getToken() async {
    if (_currentToken != null) {
      return _currentToken;
    }

    if (!Platform.isIOS) {
      return null;
    }

    try {
      final token = await _channel.invokeMethod<String>('getToken');
      _currentToken = token;
      return token;
    } on PlatformException catch (e) {
      debugPrint('获取 APNs Token 失败: ${e.message}');
      return null;
    }
  }

  @override
  Stream<String> get onTokenRefresh => _tokenController.stream;

  @override
  Stream<PushMessage> get onMessage => _messageController.stream;

  @override
  Stream<PushMessage> get onMessageOpenedApp => _messageOpenedController.stream;

  @override
  Future<void> setAlias(String userId) async {
    // APNs 不支持客户端设置别名
    // 别名映射由服务端维护 (Token -> UserId)
    debugPrint('APNs 别名设置 (服务端维护): $userId');
  }

  @override
  Future<void> clearAlias() async {
    debugPrint('APNs 别名已清除');
  }

  @override
  Future<void> setTags(List<String> tags) async {
    // APNs 不支持客户端设置标签
    // 标签由服务端维护
    debugPrint('APNs 标签设置 (服务端维护): $tags');
  }

  @override
  Future<void> clearTags() async {
    debugPrint('APNs 标签已清除');
  }

  @override
  Future<void> dispose() async {
    await _tokenController.close();
    await _messageController.close();
    await _messageOpenedController.close();
  }
}
