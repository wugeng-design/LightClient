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
/// - 上报间隔控制（默认 24 小时内不重复上报）

import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/storage/app_config_storage.dart';
import '../../data/services/push/notification_permission_service.dart';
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

  /// 上报间隔（默认 24 小时）
  ///
  /// 在此间隔内，如果 Token 没有变化，不会重复上报。
  /// 这样既能保证服务端知道用户是活跃的，又能减少不必要的网络请求。
  static const Duration _reportInterval = Duration(hours: 24);

  /// 上次上报时间的存储 key
  static const String _lastReportTimeKey = 'push_device_last_report_time';

  /// 上次上报的 Token 存储 key
  static const String _lastReportedTokenKey = 'push_device_last_reported_token';

  /// 重试配置
  static const int _maxRetryAttempts = 3;
  static const Duration _initialRetryDelay = Duration(seconds: 2);
  static const double _retryBackoffMultiplier = 2.0;

  /// 当前重试定时器
  static Timer? _retryTimer;

  /// 待重试的 Token
  static String? _pendingRetryToken;

  /// 当前重试次数
  static int _currentRetryAttempt = 0;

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

      // Token 刷新是强制上报场景（Token 已变化）
      // 只有用户已登录且 Token 未上报过才上报
      if (_isUserLoggedIn && token != _lastReportedToken && _cachedRef != null) {
        debugPrint('Token 已刷新，强制上报');
        _reportTokenWithRef(_cachedRef!, token);
      }
    });
  }

  /// 上报 Token 到服务器（使用 Ref）
  ///
  /// 支持自动重试机制（指数退避）
  static Future<void> _reportTokenWithRef(Ref ref, String token) async {
    // 取消之前的重试
    _cancelRetry();

    // 重置重试状态
    _currentRetryAttempt = 0;
    _pendingRetryToken = token;

    await _doReportToken(ref, token);
  }

  /// 执行 Token 上报（内部方法）
  static Future<void> _doReportToken(Ref ref, String token) async {
    if (!_isUserLoggedIn) {
      debugPrint('用户未登录，跳过 Token 上报');
      _cancelRetry();
      return;
    }

    debugPrint('========== 推送设备注册开始 ==========');
    debugPrint('📱 Token: ${_truncateToken(token)}');
    debugPrint('📱 尝试次数: ${_currentRetryAttempt + 1}/$_maxRetryAttempts');

    try {
      final response = await ref.read(registerPushDeviceProvider(token).future);

      if (response != null) {
        _lastReportedToken = token;
        // 保存上报记录（Token + 时间）
        await _saveReportRecord(token);
        debugPrint('✅ 推送设备注册成功');
        debugPrint('📱 设备 ID: ${response.id}');
        debugPrint('========== 推送设备注册完成 ==========');

        // 清理重试状态
        _cancelRetry();
      } else {
        debugPrint('❌ 推送设备注册失败（响应为空）');
        _scheduleRetry(ref, token);
      }
    } catch (e) {
      debugPrint('❌ 推送设备注册异常: $e');
      _scheduleRetry(ref, token);
    }
  }

  /// 安排重试（指数退避）
  static void _scheduleRetry(Ref ref, String token) {
    _currentRetryAttempt++;

    if (_currentRetryAttempt >= _maxRetryAttempts) {
      debugPrint('❌ 推送设备注册已达最大重试次数 ($_maxRetryAttempts)，放弃重试');
      debugPrint('========== 推送设备注册失败 ==========');
      _cancelRetry();
      return;
    }

    // 计算退避延迟：initialDelay * (multiplier ^ attempt)
    // 例如：2s, 4s, 8s...
    final delaySeconds = _initialRetryDelay.inSeconds *
        pow(_retryBackoffMultiplier, _currentRetryAttempt - 1);
    final delay = Duration(seconds: delaySeconds.toInt());

    debugPrint('📱 将在 ${delay.inSeconds} 秒后重试 (第 ${_currentRetryAttempt + 1} 次)');

    _retryTimer = Timer(delay, () {
      if (_isUserLoggedIn && _pendingRetryToken == token) {
        _doReportToken(ref, token);
      } else {
        debugPrint('重试取消：用户已登出或 Token 已变化');
        _cancelRetry();
      }
    });
  }

  /// 取消重试
  static void _cancelRetry() {
    _retryTimer?.cancel();
    _retryTimer = null;
    _pendingRetryToken = null;
    _currentRetryAttempt = 0;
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
  /// [context] BuildContext 用于显示权限弹窗（可选）
  static Future<void> onUserLogin(
    Ref ref,
    String userId, {
    BuildContext? context,
  }) async {
    debugPrint('用户登录，开始绑定推送服务: $userId');
    _isUserLoggedIn = true;
    _cachedRef = ref;

    try {
      // 0. 检查并请求通知权限（首次登录时显示引导弹窗）
      if (context != null) {
        await _checkAndRequestNotificationPermission(context);
      } else {
        // 没有 context 时静默请求权限
        await NotificationPermissionService.silentRequestPermission();
      }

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
        // TODO: 调试完成后恢复时间间隔控制
        // 检查是否需要上报（基于时间间隔和 Token 变化）
        // final shouldReport = await _shouldReportToken(token);
        // if (shouldReport) {
        //   await _reportTokenWithRef(ref, token);
        // } else {
        //   debugPrint('推送设备上报跳过（间隔内且 Token 未变化）');
        // }
        // 临时：每次登录都上报
        await _reportTokenWithRef(ref, token);
      }
    } catch (e) {
      debugPrint('推送服务绑定用户失败: $e');
    }
  }

  /// 检查是否需要上报 Token
  ///
  /// 上报条件（满足任一即上报）：
  /// 1. Token 发生变化
  /// 2. 距离上次上报超过 24 小时
  /// 3. 首次上报（无历史记录）
  static Future<bool> _shouldReportToken(String currentToken) async {
    try {
      // 获取上次上报的 Token
      final lastToken = await AppConfigStorage.getString(_lastReportedTokenKey);

      // Token 变化，需要上报
      if (lastToken != currentToken) {
        debugPrint('Token 已变化，需要上报');
        return true;
      }

      // 获取上次上报时间
      final lastReportTimeStr = await AppConfigStorage.getString(_lastReportTimeKey);
      if (lastReportTimeStr == null) {
        debugPrint('首次上报');
        return true;
      }

      // 检查时间间隔
      final lastReportTime = DateTime.tryParse(lastReportTimeStr);
      if (lastReportTime == null) {
        debugPrint('上次上报时间无效，需要上报');
        return true;
      }

      final timeSinceLastReport = DateTime.now().difference(lastReportTime);
      if (timeSinceLastReport >= _reportInterval) {
        debugPrint('距离上次上报已超过 ${_reportInterval.inHours} 小时，需要上报');
        return true;
      }

      debugPrint('上次上报时间: $lastReportTime, 距今: ${timeSinceLastReport.inMinutes} 分钟');
      return false;
    } catch (e) {
      debugPrint('检查上报条件异常: $e, 默认上报');
      return true;
    }
  }

  /// 保存上报记录
  static Future<void> _saveReportRecord(String token) async {
    try {
      await AppConfigStorage.saveString(_lastReportedTokenKey, token);
      await AppConfigStorage.saveString(
        _lastReportTimeKey,
        DateTime.now().toIso8601String(),
      );
    } catch (e) {
      debugPrint('保存上报记录失败: $e');
    }
  }

  /// 检查并请求通知权限
  ///
  /// 首次登录时显示引导弹窗，让用户了解为什么需要通知权限
  static Future<bool> _checkAndRequestNotificationPermission(
    BuildContext context,
  ) async {
    try {
      // 检查当前权限状态
      final isGranted = await NotificationPermissionService.isGranted();
      if (isGranted) {
        debugPrint('通知权限已授权');
        return true;
      }

      // 显示权限引导弹窗并请求权限
      // ignore: use_build_context_synchronously
      final granted = await NotificationPermissionService.requestPermissionWithGuide(
        context,
        showGuideIfDenied: true,
      );

      debugPrint('通知权限请求结果: $granted');
      return granted;
    } catch (e) {
      debugPrint('检查通知权限异常: $e');
      return false;
    }
  }

  /// 手动触发权限检查（供外部调用）
  ///
  /// 用于在设置页面等位置让用户重新开启通知权限
  static Future<bool> requestNotificationPermission(BuildContext context) async {
    return await _checkAndRequestNotificationPermission(context);
  }

  /// 用户登出后的处理
  ///
  /// 在用户登出时调用，解除用户绑定并通知服务端停止推送
  ///
  /// [ref] Ref 实例（来自 AuthNotifier）
  static Future<void> onUserLogout(Ref ref) async {
    debugPrint('用户登出，解除推送服务绑定');
    _isUserLoggedIn = false;

    try {
      // 1. 通知服务端停止向此设备推送
      try {
        final result = await ref.read(logoutPushDeviceProvider.future);
        if (result) {
          debugPrint('推送设备退出登录成功');
        } else {
          debugPrint('推送设备退出登录失败');
        }
      } catch (e) {
        debugPrint('推送设备退出登录异常: $e');
      }

      // 2. 获取推送服务（优先使用缓存）
      _pushService ??= await ref.read(pushNotificationServiceProvider.future);
      final pushService = _pushService!;

      // 3. 清除别名
      await pushService.clearAlias();
      debugPrint('推送服务解除用户绑定');

      // 4. 清除上报缓存（下次登录时会重新上报）
      _lastReportedToken = null;
      _cachedRef = null;

      // 5. 清除上报记录（确保下次登录时强制上报）
      await _clearReportRecord();
    } catch (e) {
      debugPrint('推送服务解除用户绑定失败: $e');
    }
  }

  /// 清除上报记录
  ///
  /// 登出时调用，确保下次登录时强制上报
  static Future<void> _clearReportRecord() async {
    try {
      await AppConfigStorage.remove(_lastReportedTokenKey);
      await AppConfigStorage.remove(_lastReportTimeKey);
      debugPrint('上报记录已清除');
    } catch (e) {
      debugPrint('清除上报记录失败: $e');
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
    _cancelRetry();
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
