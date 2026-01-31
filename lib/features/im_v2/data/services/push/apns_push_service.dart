import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import '../../../../../core/logging/logger.dart';
import 'push_channel.dart';
import 'push_message.dart';
import 'push_notification_service.dart';

/// APNs 推送服务实现
///
/// iOS/macOS 平台直接使用 Apple Push Notification service，
/// 不经过 Firebase，直接与 APNs 服务器通信。
///
/// 工作原理:
/// 1. 通过 MethodChannel 与原生 iOS/macOS 代码通信
/// 2. 原生层注册 APNs 获取 Device Token
/// 3. Device Token 通过 MethodChannel 传递给 Flutter
/// 4. 服务端使用 APNs Auth Key (.p8) 发送推送
///
/// 线程安全:
/// - initialize() 方法异步执行，不阻塞应用启动
/// - Token 注册在后台线程完成
/// - 通过 Stream 异步通知 Token 变化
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

  /// 是否已初始化
  bool _initialized = false;

  @override
  PushChannel get channel => PushChannel.apns;

  @override
  Future<void> initialize() async {
    if (!Platform.isIOS && !Platform.isMacOS) {
      Logger.debug('APNs 推送服务仅支持 iOS/macOS 平台');
      return;
    }

    if (_initialized) {
      Logger.debug('APNs 推送服务已初始化');
      return;
    }

    // 先设置回调处理器，确保能接收原生端的回调
    _channel.setMethodCallHandler(_handleMethodCall);

    // 异步初始化，不阻塞应用启动
    // 使用 unawaited 模式，让初始化在后台进行
    _initializeAsync();

    _initialized = true;
  }

  /// 异步初始化 APNs
  /// 在后台线程执行，不阻塞主线程
  void _initializeAsync() {
    // 使用 Future.microtask 确保不阻塞当前帧
    Future.microtask(() async {
      try {
        // 调用原生层初始化 APNs
        final result = await _channel.invokeMethod<Map<dynamic, dynamic>>(
          'initialize',
        );

        if (result != null) {
          final token = result['token'] as String?;
          if (token != null && token.isNotEmpty) {
            _currentToken = token;
            // 通过 Stream 通知 Token 变化，调用方可以异步处理
            _tokenController.add(token);
            Logger.info('📬 APNs 初始化成功，Token: ${_truncateToken(token)}');
          }

          final permissionGranted = result['permissionGranted'] as bool? ?? false;
          Logger.info('🔔 APNs 通知权限: ${permissionGranted ? "已授权" : "未授权"}');
        }

        // 通知原生层 Flutter 已准备好接收通知
        // 这对于处理冷启动时的待处理通知至关重要
        await _notifyFlutterReady();
      } on PlatformException catch (e) {
        Logger.debug('APNs 初始化失败: ${e.message}');
        // 即使初始化失败，也要通知 Flutter 准备就绪
        // 确保待处理的通知能被处理
        await _notifyFlutterReady();
      } catch (e) {
        Logger.debug('APNs 初始化异常: $e');
        await _notifyFlutterReady();
      }
    });
  }

  /// 通知原生层 Flutter 已准备好接收通知
  ///
  /// 这用于处理冷启动场景：当用户点击通知启动应用时，
  /// iOS 原生层可能在 Flutter Engine 准备好之前就收到了通知点击事件。
  /// 原生层会存储这个待处理的通知，等待 Flutter 发送 ready 信号后再转发。
  Future<void> _notifyFlutterReady() async {
    try {
      await _channel.invokeMethod<bool>('flutterReady');
      Logger.info('📬 APNs Flutter 已通知原生层准备就绪');
    } on PlatformException catch (e) {
      Logger.debug('📬 通知 Flutter 准备就绪失败: ${e.message}');
    }
  }

  /// 处理来自原生的方法调用
  Future<dynamic> _handleMethodCall(MethodCall call) async {
    switch (call.method) {
      case 'onTokenRefresh':
        _handleTokenRefresh(call.arguments);
        break;

      case 'onMessage':
        _handleMessage(call.arguments);
        break;

      case 'onMessageOpenedApp':
        _handleMessageOpenedApp(call.arguments);
        break;
    }
  }

  /// 处理 Token 刷新
  void _handleTokenRefresh(dynamic arguments) {
    final token = arguments as String?;
    if (token != null && token.isNotEmpty) {
      _currentToken = token;
      _tokenController.add(token);
      Logger.info('📬 APNs Token 刷新: ${_truncateToken(token)}');
    }
  }

  /// 处理前台消息
  void _handleMessage(dynamic arguments) {
    Logger.info('📬 [APNs Flutter] ========== 收到前台消息 ==========');
    Logger.debug('📬 [APNs Flutter] arguments: $arguments');

    final data = arguments as Map<dynamic, dynamic>?;
    if (data != null) {
      final message = _parseMessage(data);
      Logger.info('📬 [APNs Flutter] 通知类型: ${message.messageType}');
      Logger.info('📬 [APNs Flutter] 标题: ${message.title}');
      Logger.info('📬 [APNs Flutter] 内容: ${message.body}');
      Logger.debug('📬 [APNs Flutter] data: ${message.data}');
      _messageController.add(message);
      Logger.info('📬 [APNs Flutter] ✅ 消息已发送到 onMessage Stream');
    } else {
      Logger.debug('📬 [APNs Flutter] ❌ arguments 为空');
    }
  }

  /// 处理消息点击
  void _handleMessageOpenedApp(dynamic arguments) {
    Logger.info('📬 [APNs Flutter] ========== 用户点击通知 ==========');
    Logger.debug('📬 [APNs Flutter] arguments: $arguments');

    final data = arguments as Map<dynamic, dynamic>?;
    if (data != null) {
      final message = _parseMessage(data);
      Logger.info('📬 [APNs Flutter] 通知类型: ${message.messageType}');
      Logger.info('📬 [APNs Flutter] 标题: ${message.title}');
      Logger.info('📬 [APNs Flutter] 内容: ${message.body}');
      Logger.debug('📬 [APNs Flutter] data: ${message.data}');
      _messageOpenedController.add(message);
      Logger.info('📬 [APNs Flutter] ✅ 消息已发送到 onMessageOpenedApp Stream');
    } else {
      Logger.debug('📬 [APNs Flutter] ❌ arguments 为空');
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

  /// 截断 Token 用于日志输出
  String _truncateToken(String token) {
    if (token.length > 20) {
      return '${token.substring(0, 20)}...';
    }
    return token;
  }

  @override
  Future<String?> getToken() async {
    // 如果已有缓存的 Token，直接返回
    if (_currentToken != null) {
      return _currentToken;
    }

    if (!Platform.isIOS && !Platform.isMacOS) {
      return null;
    }

    try {
      final token = await _channel.invokeMethod<String>('getToken');
      _currentToken = token;
      return token;
    } on PlatformException catch (e) {
      Logger.debug('获取 APNs Token 失败: ${e.message}');
      return null;
    }
  }

  /// 注册远程通知
  ///
  /// 在权限授权成功后调用，触发 APNs 注册获取 Token
  /// 仅 iOS/macOS 平台有效
  Future<void> registerForRemoteNotifications() async {
    if (!Platform.isIOS && !Platform.isMacOS) {
      return;
    }

    try {
      await _channel.invokeMethod<bool>('registerForRemoteNotifications');
      Logger.debug('📬 已触发 APNs 远程通知注册');
    } on PlatformException catch (e) {
      Logger.debug('📬 触发 APNs 注册失败: ${e.message}');
    }
  }

  /// 检查通知权限状态（通过原生层）
  ///
  /// 返回值:
  /// - "granted": 已授权
  /// - "denied": 已拒绝
  /// - "notDetermined": 未确定
  /// - null: 调用失败
  static Future<String?> checkPermissionStatus() async {
    if (!Platform.isIOS && !Platform.isMacOS) {
      return null;
    }

    try {
      final status = await _channel.invokeMethod<String>('checkPermissionStatus');
      return status;
    } on PlatformException catch (e) {
      Logger.debug('📬 检查权限状态失败: ${e.message}');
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
    Logger.debug('APNs 别名设置 (服务端维护): $userId');
  }

  @override
  Future<void> clearAlias() async {
    Logger.debug('APNs 别名已清除');
  }

  @override
  Future<void> setTags(List<String> tags) async {
    // APNs 不支持客户端设置标签
    // 标签由服务端维护
    Logger.debug('APNs 标签设置 (服务端维护): $tags');
  }

  @override
  Future<void> clearTags() async {
    Logger.debug('APNs 标签已清除');
  }

  @override
  Future<void> dispose() async {
    await _tokenController.close();
    await _messageController.close();
    await _messageOpenedController.close();
    _initialized = false;
  }
}
