import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'push_channel.dart';
import 'push_message.dart';
import 'push_notification_service.dart';

/// FCM 后台消息处理器
///
/// 必须是顶层函数，用于处理应用在后台或已终止时收到的推送消息。
/// 此函数在独立的 Isolate 中运行，无法访问 UI 或插件状态。
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // 确保 Firebase 已初始化
  await Firebase.initializeApp();

  debugPrint('FCM 后台消息: ${message.messageId}');
  // 后台消息处理（静默推送、数据同步等）
  // 注意：此处无法访问 Riverpod 或其他状态管理
}

/// FCM 推送服务实现
///
/// 基于 Firebase Cloud Messaging 的推送服务实现，
/// 适用于海外用户或需要 Google 服务的场景。
class FcmPushService implements PushNotificationService {
  final FirebaseMessaging _messaging = FirebaseMessaging.instance;

  final _tokenController = StreamController<String>.broadcast();
  final _messageController = StreamController<PushMessage>.broadcast();
  final _messageOpenedController = StreamController<PushMessage>.broadcast();

  bool _initialized = false;

  @override
  PushChannel get channel => PushChannel.fcm;

  @override
  Future<void> initialize() async {
    if (_initialized) return;

    // 初始化 Firebase
    await Firebase.initializeApp();

    // 注册后台消息处理器
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    // 请求通知权限 (iOS)
    final settings = await _messaging.requestPermission(
      alert: true,
      announcement: false,
      badge: true,
      carPlay: false,
      criticalAlert: false,
      provisional: false,
      sound: true,
    );

    debugPrint('FCM 权限状态: ${settings.authorizationStatus}');

    // 获取初始 Token
    final token = await _messaging.getToken();
    if (token != null) {
      debugPrint('FCM 初始 Token: $token');
      _tokenController.add(token);
    }

    // 监听 Token 刷新
    _messaging.onTokenRefresh.listen((token) {
      debugPrint('FCM Token 刷新: $token');
      _tokenController.add(token);
    });

    // 监听前台消息
    FirebaseMessaging.onMessage.listen((message) {
      debugPrint('FCM 前台消息: ${message.messageId}');
      _messageController.add(_convertMessage(message));
    });

    // 监听点击通知打开应用
    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      debugPrint('FCM 通知点击: ${message.messageId}');
      _messageOpenedController.add(_convertMessage(message));
    });

    // 检查是否通过点击通知启动应用
    final initialMessage = await _messaging.getInitialMessage();
    if (initialMessage != null) {
      debugPrint('FCM 启动消息: ${initialMessage.messageId}');
      // 延迟发送，确保监听器已注册
      Future.delayed(const Duration(milliseconds: 500), () {
        _messageOpenedController.add(_convertMessage(initialMessage));
      });
    }

    // 设置前台通知显示选项 (iOS)
    await _messaging.setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );

    _initialized = true;
    debugPrint('FCM 推送服务初始化完成');
  }

  /// 转换 FCM 消息为统一格式
  PushMessage _convertMessage(RemoteMessage message) {
    return PushMessage.fromFcmData(
      title: message.notification?.title,
      body: message.notification?.body,
      data: message.data,
      collapseKey: message.collapseKey,
      sentTime: message.sentTime,
    );
  }

  @override
  Future<String?> getToken() => _messaging.getToken();

  @override
  Stream<String> get onTokenRefresh => _tokenController.stream;

  @override
  Stream<PushMessage> get onMessage => _messageController.stream;

  @override
  Stream<PushMessage> get onMessageOpenedApp => _messageOpenedController.stream;

  @override
  Future<void> setAlias(String userId) async {
    // FCM 不支持别名，通过服务端 Token 映射实现
    // Token 已通过 onTokenRefresh 上报，服务端维护 userId -> token 映射
    debugPrint('FCM setAlias: $userId (通过服务端 Token 映射实现)');
  }

  @override
  Future<void> clearAlias() async {
    // FCM 清除别名通过删除服务端 Token 映射实现
    debugPrint('FCM clearAlias (通过服务端处理)');
  }

  @override
  Future<void> setTags(List<String> tags) async {
    // FCM 使用 Topic 实现标签功能
    for (final tag in tags) {
      await _messaging.subscribeToTopic(tag);
      debugPrint('FCM 订阅 Topic: $tag');
    }
  }

  @override
  Future<void> clearTags() async {
    // FCM 需要记录已订阅的 Topic 才能取消
    // 这里仅做提示，实际需要维护订阅列表
    debugPrint('FCM clearTags: 需要维护 Topic 订阅列表');
  }

  @override
  Future<void> dispose() async {
    await _tokenController.close();
    await _messageController.close();
    await _messageOpenedController.close();
    _initialized = false;
  }
}
