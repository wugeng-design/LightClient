/// 推送服务初始化器
///
/// 负责应用启动时初始化推送服务，包括：
/// - 推送服务初始化（非阻塞）
/// - 用户登录后上报 Token
/// - 用户登录/登出处理
/// - 消息监听
///
/// 流程说明：
/// 1. App 启动时：初始化推送服务，获取 Token，但不上报
/// 2. 用户登录后：调用 onUserLogin() → 设置 Alias → 上报 Token
/// 3. 用户登出后：调用 onUserLogout() → 清除 Alias
///
/// 性能优化：
/// - 异步非阻塞初始化
/// - Token 上报失败自动重试
/// - 避免重复注册

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/services/push/push_notification_service.dart';
import '../providers/push_providers.dart';
import 'push_navigation_handler.dart';

/// 推送服务初始化器
class PushInitializer {
  PushInitializer._();

  /// 是否已初始化
  static bool _initialized = false;

  /// 用户是否已登录
  static bool _isUserLoggedIn = false;

  /// 缓存的推送 Token（等待用户登录后上报）
  static String? _pendingToken;

  /// 缓存的推送服务实例
  static PushNotificationService? _pushService;

  /// Token 监听取消器
  static StreamSubscription<String>? _tokenSubscription;

  /// 消息监听取消器
  static StreamSubscription? _messageSubscription;

  /// 消息打开监听取消器
  static StreamSubscription? _messageOpenedSubscription;

  /// 上次上报的 Token（避免重复上报）
  static String? _lastReportedToken;

  /// 缓存的 Ref（用于 Token 刷新时上报）
  static Ref? _cachedRef;

  /// 初始化推送服务
  ///
  /// 在应用启动时调用一次，不阻塞主线程
  /// 注意：此时只初始化推送服务，不会上报 Token（等待用户登录）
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
      final pushService = await ref.read(pushNotificationServiceProvider.future);
      _pushService = pushService;
      debugPrint('推送服务初始化完成');

      // 2. 监听 Token 变化（缓存 Token，等待用户登录后上报）
      _setupTokenListener(pushService);

      // 3. 监听前台消息，显示本地通知
      _setupMessageListener(pushService);

      // 4. 监听通知点击，处理跳转
      _setupMessageOpenedListener(pushService);

      // 5. 获取当前 Token 并缓存（不立即上报，等待用户登录）
      final currentToken = await pushService.getToken();
      if (currentToken != null && currentToken.isNotEmpty) {
        debugPrint('当前推送 Token: ${_truncateToken(currentToken)}');
        _pendingToken = currentToken;
        // 注意：不再立即上报，等待用户登录
      }
    } catch (e) {
      debugPrint('推送服务初始化异常: $e');
    }
  }

  /// 设置 Token 监听器（直接监听 Stream）
  static void _setupTokenListener(PushNotificationService pushService) {
    _tokenSubscription?.cancel();

    _tokenSubscription = pushService.onTokenRefresh.listen((String token) {
      if (token.isEmpty) return;

      debugPrint('推送 Token 刷新: ${_truncateToken(token)}');

      // 缓存最新 Token
      _pendingToken = token;

      // 只有用户已登录且 Token 未上报过才上报
      if (_isUserLoggedIn && token != _lastReportedToken && _cachedRef != null) {
        _reportTokenWithRef(_cachedRef!, token);
      }
    });
  }

  /// 上报 Token 到服务器（使用 Ref）
  static Future<void> _reportTokenWithRef(Ref ref, String token) async {
    if (!_isUserLoggedIn) {
      debugPrint('用户未登录，跳过 Token 上报');
      return;
    }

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

  /// 设置前台消息监听器（直接监听 Stream）
  static void _setupMessageListener(PushNotificationService pushService) {
    _messageSubscription?.cancel();

    _messageSubscription = pushService.onMessage.listen((message) {
      debugPrint('收到前台推送消息: ${message.title}');
      // 显示本地通知
      _showLocalNotification(message);
    });
  }

  /// 设置通知点击监听器（直接监听 Stream）
  static void _setupMessageOpenedListener(PushNotificationService pushService) {
    _messageOpenedSubscription?.cancel();

    _messageOpenedSubscription = pushService.onMessageOpenedApp.listen((message) {
      debugPrint('用户点击推送通知: ${message.title}');
      // 使用推送导航处理器处理页面跳转
      PushNavigationHandler.handleNotificationTap(message);
    });
  }

  /// 显示本地通知
  static void _showLocalNotification(dynamic message) {
    try {
      debugPrint('准备显示本地通知: $message');
      // 前台收到消息时，系统不会自动显示通知
      // 可以使用 flutter_local_notifications 显示本地通知
    } catch (e) {
      debugPrint('显示本地通知失败: $e');
    }
  }

  /// 用户登录后的处理
  ///
  /// 在用户登录成功后调用，绑定 userId 并上报设备信息
  ///
  /// [ref] Ref 实例（来自 AuthNotifier）
  /// [userId] 用户 ID
  static Future<void> onUserLogin(Ref ref, String userId) async {
    debugPrint('用户登录，开始绑定推送服务: $userId');
    _isUserLoggedIn = true;
    _cachedRef = ref;

    try {
      // 获取推送服务（优先使用缓存）
      _pushService ??= await ref.read(pushNotificationServiceProvider.future);
      final pushService = _pushService!;

      // 1. 设置别名（用户 ID 绑定）
      await pushService.setAlias(userId);
      debugPrint('推送服务绑定用户: $userId');

      // 2. 上报 Token（使用缓存的 Token 或重新获取）
      String? token = _pendingToken;
      if (token == null || token.isEmpty) {
        token = await pushService.getToken();
      }

      if (token != null && token.isNotEmpty) {
        _lastReportedToken = null; // 清除缓存，强制上报
        await _reportTokenWithRef(ref, token);
      }
    } catch (e) {
      debugPrint('推送服务绑定用户失败: $e');
    }
  }

  /// 用户登出后的处理
  ///
  /// 在用户登出时调用，解除用户绑定
  ///
  /// [ref] Ref 实例（来自 AuthNotifier）
  static Future<void> onUserLogout(Ref ref) async {
    debugPrint('用户登出，解除推送服务绑定');
    _isUserLoggedIn = false;

    try {
      // 获取推送服务（优先使用缓存）
      _pushService ??= await ref.read(pushNotificationServiceProvider.future);
      final pushService = _pushService!;

      // 清除别名
      await pushService.clearAlias();
      debugPrint('推送服务解除用户绑定');

      // 清除上报缓存（下次登录时会重新上报）
      _lastReportedToken = null;
      _cachedRef = null;
    } catch (e) {
      debugPrint('推送服务解除用户绑定失败: $e');
    }
  }

  /// 清理资源
  static void dispose() {
    _tokenSubscription?.cancel();
    _tokenSubscription = null;
    _messageSubscription?.cancel();
    _messageSubscription = null;
    _messageOpenedSubscription?.cancel();
    _messageOpenedSubscription = null;
    _initialized = false;
    _isUserLoggedIn = false;
    _pendingToken = null;
    _lastReportedToken = null;
    _pushService = null;
    _cachedRef = null;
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
