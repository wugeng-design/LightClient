import 'dart:async';
import 'dart:io';

import 'package:pushy_flutter/pushy_flutter.dart';

import '../../../../../core/logging/logger.dart';
import 'push_channel.dart';
import 'push_message.dart';
import 'push_notification_service.dart';

/// Pushy 后台通知处理器
///
/// 必须是顶层函数，用于处理应用在后台或已终止时收到的推送消息。
/// 使用 @pragma('vm:entry-point') 确保在 release 模式下不被 tree-shaking 移除。
@pragma('vm:entry-point')
void pushyBackgroundNotificationHandler(Map<String, dynamic> data) {
  // 后台处理器是顶层函数，使用 print 输出日志（Logger 可能未初始化）
  // ignore: avoid_print
  print('📬 [Pushy] 后台收到通知: $data');

  // 提取通知标题和内容
  final title = data['title'] as String? ?? 'Light';
  final body = data['message'] as String? ?? data['body'] as String? ?? '';

  // ignore: avoid_print
  print('📬 [Pushy] 显示通知: title=$title, body=$body');

  // 显示系统通知
  Pushy.notify(title, body, data);

  // 清除角标
  Pushy.clearBadge();
}

/// Pushy 推送服务实现
///
/// 基于 Pushy.me 的推送服务实现，适用于 Android 平台。
/// Pushy 提供独立于 Google 服务的可靠推送通道，在国内外均可使用。
///
/// 特点:
/// - 不依赖 Google Play Services
/// - 使用 MQTT 协议，连接稳定
/// - 支持后台持久连接
/// - 国内外网络环境均可用
class PushyPushService implements PushNotificationService {
  final _tokenController = StreamController<String>.broadcast();
  final _messageController = StreamController<PushMessage>.broadcast();
  final _messageOpenedController = StreamController<PushMessage>.broadcast();

  /// 实例 ID（用于调试）
  final String _instanceId = DateTime.now().microsecondsSinceEpoch.toString();

  /// Pushy App ID
  static const String _appId = '69671a85e5ab0cc758910959';

  bool _initialized = false;

  @override
  PushChannel get channel => PushChannel.pushy;

  @override
  Future<void> initialize() async {
    // Pushy 仅用于 Android
    if (!Platform.isAndroid) {
      Logger.debug('Pushy 推送服务仅支持 Android 平台');
      return;
    }

    if (_initialized) {
      Logger.debug('Pushy 推送服务已初始化');
      return;
    }

    // 异步初始化，不阻塞应用启动
    _initializeAsync();

    _initialized = true;
  }

  /// 异步初始化 Pushy
  void _initializeAsync() {
    Future.microtask(() async {
      try {
        Logger.info('📬 [Pushy] 开始初始化 (App ID: $_appId)');

        // 启动 Pushy 服务
        Logger.debug('📬 [Pushy] 调用 Pushy.listen()');
        Pushy.listen();

        // 设置 App ID
        Logger.debug('📬 [Pushy] 设置 App ID: $_appId');
        Pushy.setAppId(_appId);

        // 启用应用内横幅通知
        Logger.debug('📬 [Pushy] 启用应用内横幅通知');
        Pushy.toggleInAppBanner(true);

        // 设置后台通知处理器（应用在后台或被杀死时触发）
        Logger.debug('📬 [Pushy] 设置后台通知监听器');
        Pushy.setNotificationListener(pushyBackgroundNotificationHandler);

        // 设置通知点击监听器
        Logger.debug('📬 [Pushy] 设置通知点击监听器');
        Pushy.setNotificationClickListener((Map<String, dynamic> data) {
          try {
            Logger.info('📬 [Pushy] ========== 通知点击 ==========');
            Logger.info('📬 [Pushy] 实例ID: $_instanceId');
            Logger.info('📬 [Pushy] 原始数据: $data');
            Logger.debug('📬 [Pushy] 数据字段: ${data.keys.toList()}');

            final pushMessage = _convertMessage(data);
            Logger.info('📬 [Pushy] 转换后: title=${pushMessage.title}, body=${pushMessage.body}');
            Logger.debug('📬 [Pushy] 转换后 data: ${pushMessage.data}');

            _messageOpenedController.add(pushMessage);
            Logger.info('📬 [Pushy] ✅ 消息已发送到 onMessageOpenedApp Stream');

            // 清除角标
            Pushy.clearBadge();
          } catch (e, stackTrace) {
            Logger.error('📬 [Pushy] ❌ 处理通知点击出错', error: e, stackTrace: stackTrace);
          }
        });

        // 注册设备获取 Token
        Logger.debug('📬 [Pushy] 开始注册设备...');
        try {
          final token = await Pushy.register();
          Logger.info('📬 [Pushy] ✅ 注册成功');
          Logger.info('📬 [Pushy] Device Token: ${_truncateToken(token)}');
          Logger.debug('📬 [Pushy] 完整 Token: $token');
          _tokenController.add(token);
        } catch (e) {
          Logger.error('📬 [Pushy] ❌ 注册失败', error: e);
        }

        Logger.info('📬 [Pushy] ========== 初始化完成 ==========');
      } catch (e, stackTrace) {
        Logger.error('📬 [Pushy] ❌ 初始化异常', error: e, stackTrace: stackTrace);
      }
    });
  }

  /// 转换 Pushy 消息为统一格式
  PushMessage _convertMessage(Map<String, dynamic> data) {
    Logger.debug('🔄 _convertMessage 开始转换');
    Logger.debug('🔄 data: $data');

    final pushMessage = PushMessage.fromPushy(data);

    Logger.debug('🔄 _convertMessage 转换完成');
    return pushMessage;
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
    try {
      return await Pushy.register();
    } catch (e) {
      Logger.error('📬 获取 Pushy Token 失败', error: e);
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
    // Pushy 不支持别名，通过服务端 Token 映射实现
    // Token 已通过 onTokenRefresh 上报，服务端维护 userId -> token 映射
    Logger.debug('Pushy setAlias: $userId (通过服务端 Token 映射实现)');
  }

  @override
  Future<void> clearAlias() async {
    // Pushy 清除别名通过删除服务端 Token 映射实现
    Logger.debug('Pushy clearAlias (通过服务端处理)');
  }

  @override
  Future<void> setTags(List<String> tags) async {
    // Pushy 使用 Topic 订阅实现标签功能
    for (final tag in tags) {
      try {
        await Pushy.subscribe(tag);
        Logger.debug('Pushy 订阅 Topic: $tag');
      } catch (e) {
        Logger.error('Pushy 订阅 Topic 失败: $tag', error: e);
      }
    }
  }

  @override
  Future<void> clearTags() async {
    // Pushy 不提供获取已订阅 Topic 的 API
    // 需要在服务端管理 Topic 订阅
    Logger.debug('Pushy clearTags: 需要通过服务端清理');
  }

  @override
  Future<void> dispose() async {
    await _tokenController.close();
    await _messageController.close();
    await _messageOpenedController.close();
    _initialized = false;
  }
}
