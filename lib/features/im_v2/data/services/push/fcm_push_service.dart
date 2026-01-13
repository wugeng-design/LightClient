import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../../core/logging/logger.dart';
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

  Logger.info('📬 FCM 后台消息: ${message.messageId}');
  // 后台消息处理（静默推送、数据同步等）
  // 注意：此处无法访问 Riverpod 或其他状态管理
}

/// FCM 推送服务实现
///
/// 基于 Firebase Cloud Messaging 的推送服务实现，
/// 适用于 Android 海外用户。
///
/// 线程安全:
/// - initialize() 方法异步执行，不阻塞应用启动
/// - Token 注册在后台完成
/// - 通过 Stream 异步通知 Token 变化
class FcmPushService implements PushNotificationService {
  final FirebaseMessaging _messaging = FirebaseMessaging.instance;

  final _tokenController = StreamController<String>.broadcast();
  final _messageController = StreamController<PushMessage>.broadcast();
  final _messageOpenedController = StreamController<PushMessage>.broadcast();

  /// 实例 ID（用于调试多实例问题）
  final String _instanceId = DateTime.now().microsecondsSinceEpoch.toString();

  /// 已订阅的 Topic 列表（用于 clearTags）
  final Set<String> _subscribedTopics = {};

  /// Topic 持久化存储 key
  static const String _topicsStorageKey = 'fcm_subscribed_topics';

  bool _initialized = false;

  @override
  PushChannel get channel => PushChannel.fcm;

  @override
  Future<void> initialize() async {
    // FCM 仅用于 Android
    if (!Platform.isAndroid) {
      Logger.debug('FCM 推送服务仅支持 Android 平台');
      return;
    }

    if (_initialized) {
      Logger.debug('FCM 推送服务已初始化');
      return;
    }

    // 异步初始化，不阻塞应用启动
    _initializeAsync();

    _initialized = true;
  }

  /// 异步初始化 FCM
  /// 在后台执行，不阻塞主线程
  void _initializeAsync() {
    Future.microtask(() async {
      try {
        // 初始化 Firebase
        await Firebase.initializeApp();

        // 注册后台消息处理器
        FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

        // 请求通知权限 (Android 13+)
        final settings = await _messaging.requestPermission(
          alert: true,
          announcement: false,
          badge: true,
          carPlay: false,
          criticalAlert: false,
          provisional: false,
          sound: true,
        );

        Logger.info('🔔 FCM 权限状态: ${settings.authorizationStatus}');

        // 获取初始 Token
        final token = await _messaging.getToken();
        if (token != null) {
          Logger.info('📬 FCM 初始 Token: ${_truncateToken(token)}');
          _tokenController.add(token);
        }

        // 监听 Token 刷新
        _messaging.onTokenRefresh.listen((token) {
          Logger.info('📬 FCM Token 刷新: ${_truncateToken(token)}');
          _tokenController.add(token);
        });

        // 监听前台消息
        FirebaseMessaging.onMessage.listen((message) {
          try {
            Logger.info('📬 FCM 前台消息 (实例ID: $_instanceId)');
            Logger.debug('📬 原始 message.messageId: ${message.messageId}');
            Logger.debug('📬 message.notification?.title: ${message.notification?.title}');
            Logger.debug('📬 message.notification?.body: ${message.notification?.body}');
            Logger.debug('📬 message.data: ${message.data}');
            Logger.debug('📬 message.data.keys: ${message.data.keys.toList()}');

            Logger.debug('📬 步骤1: 开始转换消息...');
            final pushMessage = _convertMessage(message);
            Logger.info('📬 步骤2: 转换后的消息: title=${pushMessage.title}, data=${pushMessage.data}');

            Logger.debug('📬 步骤3: 准备添加消息到 Stream...');
            _messageController.add(pushMessage);
            Logger.debug('📬 步骤4: 消息已添加到 _messageController Stream');
          } catch (e, stackTrace) {
            Logger.error('📬 ❌ 处理 FCM 前台消息时出错', error: e, stackTrace: stackTrace);
          }
        });

        // 监听点击通知打开应用
        FirebaseMessaging.onMessageOpenedApp.listen((message) {
          try {
            Logger.info('📬 FCM 通知点击 (实例ID: $_instanceId)');
            Logger.debug('📬 原始 message.messageId: ${message.messageId}');
            Logger.debug('📬 message.notification?.title: ${message.notification?.title}');
            Logger.debug('📬 message.notification?.body: ${message.notification?.body}');
            Logger.debug('📬 message.data: ${message.data}');
            Logger.debug('📬 message.data.keys: ${message.data.keys.toList()}');
            Logger.debug('📬 message.data.runtimeType: ${message.data.runtimeType}');

            // 检查关键字段
            Logger.debug('📬 message.data["type"]: ${message.data["type"]}');
            Logger.debug('📬 message.data["notificationId"]: ${message.data["notificationId"]}');

            Logger.debug('📬 步骤1: 开始转换消息...');
            final pushMessage = _convertMessage(message);
            Logger.info('📬 步骤2: 转换后的消息: title=${pushMessage.title}, data=${pushMessage.data}');

            // 检查 Stream 状态
            Logger.debug('📬 步骤3: 当前实例ID: $_instanceId');
            Logger.debug('📬 步骤4: _messageOpenedController.hasListener: ${_messageOpenedController.hasListener}');
            Logger.debug('📬 步骤5: _messageOpenedController.isClosed: ${_messageOpenedController.isClosed}');

            Logger.debug('📬 步骤6: 准备添加消息到 Stream...');
            _messageOpenedController.add(pushMessage);
            Logger.debug('📬 步骤7: 消息已添加到 _messageOpenedController Stream (实例ID: $_instanceId)');
          } catch (e, stackTrace) {
            Logger.error('📬 ❌ 处理 FCM 通知点击时出错', error: e, stackTrace: stackTrace);
          }
        });

        // 检查是否通过点击通知启动应用
        final initialMessage = await _messaging.getInitialMessage();
        if (initialMessage != null) {
          try {
            Logger.info('📬 FCM 启动消息 (实例ID: $_instanceId)');
            Logger.debug('📬 原始 message.messageId: ${initialMessage.messageId}');
            Logger.debug('📬 message.notification?.title: ${initialMessage.notification?.title}');
            Logger.debug('📬 message.notification?.body: ${initialMessage.notification?.body}');
            Logger.debug('📬 message.data: ${initialMessage.data}');
            Logger.debug('📬 message.data.keys: ${initialMessage.data.keys.toList()}');

            // 延迟发送，确保监听器已注册
            Future.delayed(const Duration(milliseconds: 500), () {
              try {
                Logger.debug('📬 步骤1: 开始转换启动消息...');
                final pushMessage = _convertMessage(initialMessage);
                Logger.info('📬 步骤2: 转换后的消息: title=${pushMessage.title}, data=${pushMessage.data}');

                Logger.debug('📬 步骤3: 准备添加消息到 Stream...');
                _messageOpenedController.add(pushMessage);
                Logger.debug('📬 步骤4: 启动消息已添加到 _messageOpenedController Stream');
              } catch (e, stackTrace) {
                Logger.error('📬 ❌ 处理 FCM 启动消息时出错', error: e, stackTrace: stackTrace);
              }
            });
          } catch (e, stackTrace) {
            Logger.error('📬 ❌ 获取 FCM 启动消息时出错', error: e, stackTrace: stackTrace);
          }
        }

        Logger.info('📬 FCM 推送服务初始化完成');
      } catch (e) {
        Logger.debug('FCM 初始化异常: $e');
      }
    });
  }

  /// 截断 Token 用于日志输出
  String _truncateToken(String token) {
    if (token.length > 20) {
      return '${token.substring(0, 20)}...';
    }
    return token;
  }

  /// 转换 FCM 消息为统一格式
  PushMessage _convertMessage(RemoteMessage message) {
    Logger.debug('🔄 _convertMessage 开始转换');
    Logger.debug('🔄 notification.title: ${message.notification?.title}');
    Logger.debug('🔄 notification.body: ${message.notification?.body}');
    Logger.debug('🔄 data: ${message.data}');
    Logger.debug('🔄 collapseKey: ${message.collapseKey}');
    Logger.debug('🔄 sentTime: ${message.sentTime}');

    final pushMessage = PushMessage.fromFcmData(
      title: message.notification?.title,
      body: message.notification?.body,
      data: message.data,
      collapseKey: message.collapseKey,
      sentTime: message.sentTime,
    );

    Logger.debug('🔄 _convertMessage 转换完成');
    return pushMessage;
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
    Logger.debug('FCM setAlias: $userId (通过服务端 Token 映射实现)');
  }

  @override
  Future<void> clearAlias() async {
    // FCM 清除别名通过删除服务端 Token 映射实现
    Logger.debug('FCM clearAlias (通过服务端处理)');
  }

  @override
  Future<void> setTags(List<String> tags) async {
    // FCM 使用 Topic 实现标签功能
    for (final tag in tags) {
      await _messaging.subscribeToTopic(tag);
      _subscribedTopics.add(tag);
      Logger.debug('FCM 订阅 Topic: $tag');
    }
    // 持久化已订阅的 Topic 列表
    await _saveSubscribedTopics();
  }

  @override
  Future<void> clearTags() async {
    // 先从持久化存储恢复（确保列表完整）
    await _loadSubscribedTopics();

    if (_subscribedTopics.isEmpty) {
      Logger.debug('FCM clearTags: 无已订阅的 Topic');
      return;
    }

    // 逐个取消订阅
    for (final topic in _subscribedTopics.toList()) {
      try {
        await _messaging.unsubscribeFromTopic(topic);
        Logger.debug('FCM 取消订阅 Topic: $topic');
      } catch (e) {
        Logger.debug('FCM 取消订阅 Topic 失败: $topic, $e');
      }
    }

    // 清空列表并持久化
    _subscribedTopics.clear();
    await _saveSubscribedTopics();
    Logger.debug('FCM clearTags: 已清除所有 Topic 订阅');
  }

  /// 保存已订阅的 Topic 列表到本地存储
  Future<void> _saveSubscribedTopics() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_topicsStorageKey, _subscribedTopics.toList());
    } catch (e) {
      Logger.debug('保存 FCM Topic 列表失败: $e');
    }
  }

  /// 从本地存储加载已订阅的 Topic 列表
  Future<void> _loadSubscribedTopics() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final topics = prefs.getStringList(_topicsStorageKey);
      if (topics != null) {
        _subscribedTopics.addAll(topics);
      }
    } catch (e) {
      Logger.debug('加载 FCM Topic 列表失败: $e');
    }
  }

  @override
  Future<void> dispose() async {
    await _tokenController.close();
    await _messageController.close();
    await _messageOpenedController.close();
    _initialized = false;
  }
}
