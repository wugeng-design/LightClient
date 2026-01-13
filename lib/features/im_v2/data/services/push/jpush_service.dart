import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:jpush_flutter/jpush_flutter.dart';
import 'package:jpush_flutter/jpush_interface.dart';

import '../../../../../core/logging/logger.dart';
import 'push_channel.dart';
import 'push_message.dart';
import 'push_notification_service.dart';

/// 极光推送服务实现
///
/// 基于极光推送 (JPush) 的推送服务实现，
/// 适用于 Android 国内用户，在国内网络环境下更加稳定。
///
/// 线程安全:
/// - initialize() 方法异步执行，不阻塞应用启动
/// - Token 注册在后台完成
/// - 通过 Stream 异步通知 Token 变化
class JPushService implements PushNotificationService {
  /// 实例 ID（用于调试多实例问题）
  final String _instanceId = DateTime.now().microsecondsSinceEpoch.toString();

  /// 使用新版 API 创建 JPush 实例
  final JPushFlutterInterface _jpush = JPush.newJPush();

  final _tokenController = StreamController<String>.broadcast();
  final _messageController = StreamController<PushMessage>.broadcast();
  final _messageOpenedController = StreamController<PushMessage>.broadcast();

  bool _initialized = false;

  /// 极光 AppKey
  /// 从 android/app/build.gradle.kts 的 manifestPlaceholders 读取
  static const String _appKey = 'c1b5a8ca873592d19dded846';

  @override
  PushChannel get channel => PushChannel.jpush;

  @override
  Future<void> initialize() async {
    // 极光仅用于 Android 国内
    if (!Platform.isAndroid) {
      Logger.debug('极光推送服务仅支持 Android 平台');
      return;
    }

    if (_initialized) {
      Logger.debug('极光推送服务已初始化 (实例ID: $_instanceId)');
      return;
    }

    Logger.info('📬 JPushService 初始化开始 (实例ID: $_instanceId)');

    // 先设置事件处理器（需要在 setup 之前调用）
    _setupEventHandlers();

    // 异步初始化，不阻塞应用启动
    _initializeAsync();

    _initialized = true;
  }

  /// 设置事件处理器
  void _setupEventHandlers() {
    _jpush.addEventHandler(
      // 收到通知
      onReceiveNotification: (Map<String, dynamic> message) async {
        Logger.info('📬 极光收到通知: $message');
        _messageController.add(PushMessage.fromJPush(message));
      },
      // 点击通知
      onOpenNotification: (Map<String, dynamic> message) async {
        try {
          Logger.info('📬 极光通知点击 (实例ID: $_instanceId)');
          Logger.debug('📬 原始 message: $message');
          Logger.debug('📬 message.keys: ${message.keys.toList()}');
          Logger.debug('📬 message.runtimeType: ${message.runtimeType}');

          // 检查各个可能的字段
          Logger.debug('📬 message["cn.jpush.android.EXTRA"]: ${message["cn.jpush.android.EXTRA"]}');
          Logger.debug('📬 message["extras"]: ${message["extras"]}');
          Logger.debug('📬 message["title"]: ${message["title"]}');
          Logger.debug('📬 message["alert"]: ${message["alert"]}');

          Logger.debug('📬 步骤1: 开始解析消息...');
          final pushMessage = PushMessage.fromJPush(message);
          Logger.info('📬 步骤2: 解析后的消息: title=${pushMessage.title}, data=${pushMessage.data}');

          // 检查 Stream 状态
          Logger.debug('📬 步骤3: 当前实例ID: $_instanceId');
          Logger.debug('📬 步骤4: _messageOpenedController.hasListener: ${_messageOpenedController.hasListener}');
          Logger.debug('📬 步骤5: _messageOpenedController.isClosed: ${_messageOpenedController.isClosed}');

          Logger.debug('📬 步骤6: 准备添加消息到 Stream...');
          _messageOpenedController.add(pushMessage);
          Logger.debug('📬 步骤7: 消息已添加到 _messageOpenedController Stream (实例ID: $_instanceId)');
        } catch (e, stackTrace) {
          Logger.error('📬 ❌ 处理极光通知点击时出错', error: e, stackTrace: stackTrace);
        }
      },
      // 收到自定义消息
      onReceiveMessage: (Map<String, dynamic> message) async {
        Logger.debug('📬 极光自定义消息: $message');
        // 自定义消息作为数据消息处理
        _messageController.add(PushMessage.fromJPush(message));
      },
      // 通知授权变化 (iOS)
      onReceiveNotificationAuthorization: (Map<String, dynamic> message) async {
        Logger.debug('📬 极光通知权限: $message');
      },
      // 连接状态变化
      onConnected: (Map<String, dynamic> message) async {
        Logger.info('📬 极光连接成功: $message');
        // 连接成功后重新获取 RegistrationID
        _fetchRegistrationId();
      },
    );
  }

  /// 异步初始化极光推送
  /// 在后台执行，不阻塞主线程
  void _initializeAsync() {
    Future.microtask(() async {
      try {
        // 初始化极光推送
        _jpush.setup(
          appKey: _appKey,
          channel: 'developer-default',
          production: !kDebugMode,
          debug: kDebugMode,
        );

        // 获取 RegistrationID
        await _fetchRegistrationId();

        Logger.info('📬 极光推送服务初始化完成');
      } catch (e) {
        Logger.debug('极光初始化异常: $e');
      }
    });
  }

  /// 获取 RegistrationID 并通知监听者
  Future<void> _fetchRegistrationId() async {
    try {
      final rid = await _jpush.getRegistrationID();
      if (rid.isNotEmpty) {
        Logger.info('📬 极光 RegistrationID: ${_truncateToken(rid)}');
        _tokenController.add(rid);
      }
    } catch (e) {
      Logger.debug('获取极光 RegistrationID 失败: $e');
    }
  }

  /// 截断 Token 用于日志输出
  String _truncateToken(String token) {
    if (token.length > 20) {
      return '${token.substring(0, 20)}...';
    }
    return token;
  }

  @override
  Future<String?> getToken() => _jpush.getRegistrationID();

  @override
  Stream<String> get onTokenRefresh => _tokenController.stream;

  @override
  Stream<PushMessage> get onMessage => _messageController.stream;

  @override
  Stream<PushMessage> get onMessageOpenedApp => _messageOpenedController.stream;

  @override
  Future<void> setAlias(String userId) async {
    try {
      final result = await _jpush.setAlias(userId);
      Logger.debug('极光 setAlias 结果: $result');
    } catch (e) {
      Logger.debug('极光 setAlias 失败: $e');
    }
  }

  @override
  Future<void> clearAlias() async {
    try {
      await _jpush.deleteAlias();
      Logger.debug('极光 clearAlias 成功');
    } catch (e) {
      Logger.debug('极光 clearAlias 失败: $e');
    }
  }

  @override
  Future<void> setTags(List<String> tags) async {
    try {
      final result = await _jpush.setTags(tags);
      Logger.debug('极光 setTags 结果: $result');
    } catch (e) {
      Logger.debug('极光 setTags 失败: $e');
    }
  }

  @override
  Future<void> clearTags() async {
    try {
      await _jpush.cleanTags();
      Logger.debug('极光 clearTags 成功');
    } catch (e) {
      Logger.debug('极光 clearTags 失败: $e');
    }
  }

  @override
  Future<void> dispose() async {
    await _tokenController.close();
    await _messageController.close();
    await _messageOpenedController.close();
    _initialized = false;
  }

  /// 设置角标数量 (iOS)
  Future<void> setBadge(int count) async {
    if (Platform.isIOS) {
      try {
        await _jpush.setBadge(count);
        Logger.debug('极光 setBadge: $count');
      } catch (e) {
        Logger.debug('极光 setBadge 失败: $e');
      }
    }
  }

  /// 清除所有通知
  Future<void> clearAllNotifications() async {
    try {
      await _jpush.clearAllNotifications();
      Logger.debug('极光 clearAllNotifications 成功');
    } catch (e) {
      Logger.debug('极光 clearAllNotifications 失败: $e');
    }
  }
}
