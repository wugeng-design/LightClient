/// 推送服务初始化器
///
/// 负责应用启动时初始化推送服务，包括：
/// - 推送服务初始化（非阻塞）
/// - Token 自动上报
/// - 用户登录/登出处理
/// - 消息监听
///
/// 性能优化：
/// - 异步非阻塞初始化
/// - Token 上报失败自动重试
/// - 避免重复注册

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../providers/push_providers.dart';
import 'push_navigation_handler.dart';

/// 推送服务初始化器
class PushInitializer {
  PushInitializer._();

  /// 是否已初始化
  static bool _initialized = false;

  /// Token 监听取消器
  static StreamSubscription? _tokenSubscription;

  /// 上次上报的 Token（避免重复上报）
  static String? _lastReportedToken;

  /// 初始化推送服务
  ///
  /// 在应用启动时调用一次，不阻塞主线程
  ///
  /// [ref] WidgetRef 实例
  /// [router] GoRouter 实例，用于处理推送通知跳转
  static void initialize(WidgetRef ref, {GoRouter? router}) {
    if (_initialized) {
      debugPrint('推送服务已初始化，跳过');
      return;
    }

    debugPrint('开始初始化推送服务...');

    // 初始化推送导航处理器
    if (router != null) {
      PushNavigationHandler.initialize(router);
    }

    // 异步初始化，不阻塞启动
    Future.microtask(() => _initializeAsync(ref));

    _initialized = true;
  }

  /// 异步初始化推送服务
  static Future<void> _initializeAsync(WidgetRef ref) async {
    try {
      // 1. 初始化推送服务（已优化为非阻塞）
      await ref.read(pushNotificationServiceProvider.future);
      debugPrint('推送服务初始化完成');

      // 2. 监听 Token 变化，自动上报
      _setupTokenListener(ref);

      // 3. 监听前台消息，显示本地通知
      _setupMessageListener(ref);

      // 4. 监听通知点击，处理跳转
      _setupMessageOpenedListener(ref);
    } catch (e) {
      debugPrint('推送服务初始化异常: $e');
    }
  }

  /// 设置 Token 监听器
  static void _setupTokenListener(WidgetRef ref) {
    _tokenSubscription?.cancel();

    ref.listen<AsyncValue<String>>(
      pushTokenProvider,
      (previous, next) {
        next.whenData((token) {
          // 避免重复上报
          if (token.isEmpty || token == _lastReportedToken) {
            return;
          }

          debugPrint('推送 Token 变化: ${_truncateToken(token)}');

          // 异步上报，不阻塞当前操作
          _reportToken(ref, token);
        });
      },
    );
  }

  /// 上报 Token 到服务器
  static Future<void> _reportToken(WidgetRef ref, String token) async {
    try {
      final response = await ref.read(registerPushDeviceProvider(token).future);

      if (response != null) {
        _lastReportedToken = token;
        debugPrint('推送设备注册成功: ${response.id}');
      } else {
        debugPrint('推送设备注册失败，将在下次 Token 刷新时重试');
      }
    } catch (e) {
      debugPrint('推送设备注册异常: $e');
    }
  }

  /// 设置前台消息监听器
  static void _setupMessageListener(WidgetRef ref) {
    ref.listen(
      onPushMessageProvider,
      (previous, next) {
        next.whenData((message) {
          debugPrint('收到前台推送消息: ${message.title}');

          // 显示本地通知
          _showLocalNotification(ref, message);
        });
      },
    );
  }

  /// 设置通知点击监听器
  static void _setupMessageOpenedListener(WidgetRef ref) {
    ref.listen(
      onPushMessageOpenedProvider,
      (previous, next) {
        next.whenData((message) {
          debugPrint('用户点击推送通知: ${message.title}');

          // 使用推送导航处理器处理页面跳转
          PushNavigationHandler.handleNotificationTap(message);
        });
      },
    );
  }

  /// 显示本地通知
  static Future<void> _showLocalNotification(
    WidgetRef ref,
    dynamic message,
  ) async {
    try {
      // TODO: 实现本地通知显示逻辑
      // 需要根据实际的 PushMessage 格式调整
      debugPrint('准备显示本地通知: $message');

      // 示例实现：
      // final localNotification =
      //     await ref.read(localNotificationServiceProvider.future);
      // await localNotification.show(
      //   id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      //   title: message.title ?? '新消息',
      //   body: message.body ?? '',
      //   payload: message.data?['conversation_jid'],
      // );
    } catch (e) {
      debugPrint('显示本地通知失败: $e');
    }
  }

  /// 用户登录后的处理
  ///
  /// 在用户登录成功后调用，绑定 userId
  ///
  /// [ref] WidgetRef 实例
  /// [userId] 用户 ID
  static Future<void> onUserLogin(WidgetRef ref, String userId) async {
    try {
      final pushService = await ref.read(pushNotificationServiceProvider.future);

      // 设置别名（用户 ID 绑定）
      await pushService.setAlias(userId);
      debugPrint('推送服务绑定用户: $userId');

      // 强制上报一次 Token（确保服务端有最新的用户绑定）
      final token = await pushService.getToken();
      if (token != null && token.isNotEmpty) {
        _lastReportedToken = null; // 清除缓存，强制上报
        await _reportToken(ref, token);
      }
    } catch (e) {
      debugPrint('推送服务绑定用户失败: $e');
    }
  }

  /// 用户登出后的处理
  ///
  /// 在用户登出时调用，解除用户绑定
  ///
  /// [ref] WidgetRef 实例
  static Future<void> onUserLogout(WidgetRef ref) async {
    try {
      final pushService = await ref.read(pushNotificationServiceProvider.future);

      // 清除别名
      await pushService.clearAlias();
      debugPrint('推送服务解除用户绑定');

      // 注销设备（可选）
      // final deviceInfo = await DeviceInfoHelper.getDeviceInfo();
      // await ref.read(unregisterPushDeviceProvider(deviceInfo.deviceId).future);

      // 清除上报缓存
      _lastReportedToken = null;
    } catch (e) {
      debugPrint('推送服务解除用户绑定失败: $e');
    }
  }

  /// 清理资源
  static void dispose() {
    _tokenSubscription?.cancel();
    _tokenSubscription = null;
    _initialized = false;
    _lastReportedToken = null;
    debugPrint('推送服务资源已清理');
  }

  /// 截断 Token 用于日志输出
  static String _truncateToken(String token) {
    if (token.length > 20) {
      return '${token.substring(0, 20)}...';
    }
    return token;
  }
}
