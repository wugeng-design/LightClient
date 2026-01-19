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

import '../../../../app/router/app_router.dart';
import '../../../../core/logging/logger.dart';
import '../../../../core/storage/app_config_storage.dart';
import '../../data/models/notification_device_model.dart';
import '../../data/services/push/apns_push_service.dart';
import '../../data/services/push/notification_permission_service.dart';
import '../../data/services/push/push_notification_service.dart';
import '../providers/push/push_providers.dart';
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
      Logger.debug('推送服务已初始化，跳过');
      return;
    }

    Logger.debug('开始初始化推送服务...');

    // 初始化推送导航处理器
    if (router != null) {
      PushNavigationHandler.initialize(
        router,
        navigatorKey: AppRouter.navigatorKey,
        // 传递标记已读的回调
        markAsReadCallback: (notificationId) async {
          final api = ref.read(notificationApiProvider);
          return api.markAsRead(notificationId);
        },
      );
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
      Logger.debug('推送服务初始化完成');

      // 2. 监听 Token 变化（缓存 Token，等待用户登录后上报）
      _setupTokenListener(pushService);

      // 3. 监听前台消息，显示本地通知
      _setupMessageListener(pushService);

      // 4. 监听通知点击，处理跳转
      _setupMessageOpenedListener(pushService);

      // 5. 获取当前 Token 并缓存（不立即上报，等待用户登录）
      final currentToken = await pushService.getToken();
      if (currentToken != null && currentToken.isNotEmpty) {
        Logger.debug('当前推送 Token: ${_truncateToken(currentToken)}');
        _pendingToken = currentToken;
        // 注意：不再立即上报，等待用户登录
      }
    } catch (e) {
      Logger.debug('推送服务初始化异常: $e');
    }
  }

  /// 设置 Token 监听器（直接监听 Stream）
  static void _setupTokenListener(PushNotificationService pushService) {
    _tokenSubscription?.cancel();

    _tokenSubscription = pushService.onTokenRefresh.listen((String token) {
      if (token.isEmpty) return;

      Logger.debug('推送 Token 刷新: ${_truncateToken(token)}');

      // 缓存最新 Token
      _pendingToken = token;

      // Token 刷新是强制上报场景（Token 已变化）
      // 只有用户已登录且 Token 未上报过才上报
      if (_isUserLoggedIn && token != _lastReportedToken && _cachedRef != null) {
        Logger.debug('Token 已刷新，强制上报');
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
  ///
  /// 注意：每次登录都必须调用 API，不能依赖 Provider 缓存
  /// 因为同一设备的不同用户需要分别注册（服务端通过 userId + deviceId 区分）
  static Future<void> _doReportToken(Ref ref, String token) async {
    if (!_isUserLoggedIn) {
      Logger.debug('用户未登录，跳过 Token 上报');
      _cancelRetry();
      return;
    }

    Logger.debug('========== 推送设备注册开始 ==========');
    Logger.debug('📱 Token: ${_truncateToken(token)}');
    Logger.debug('📱 尝试次数: ${_currentRetryAttempt + 1}/$_maxRetryAttempts');

    try {
      // 🔥 直接调用 API，不通过 Provider（避免缓存问题和重复调用）
      // 原因：
      // 1. FutureProvider.family 会缓存相同参数的结果
      // 2. 不同用户登录时，即使 Token 相同，也需要重新注册（服务端通过 Authorization 区分用户）
      // 3. 使用 Provider 的 invalidate 会导致多个监听者同时触发请求
      final channel = await ref.read(pushChannelProvider.future);
      final request = await DeviceInfoHelper.createRequest(
        pushToken: token,
        pushProvider: channel.name,
      );

      Logger.debug('📱 请求: deviceId=${request.deviceId}, platform=${request.platform}');

      final api = ref.read(notificationDeviceApiProvider);
      final response = await api.registerDevice(request);

      if (response != null) {
        _lastReportedToken = token;
        // 保存上报记录（Token + 时间）
        await _saveReportRecord(token);
        Logger.debug('✅ 推送设备注册成功');
        Logger.debug('========== 推送设备注册完成 ==========');

        // 清理重试状态
        _cancelRetry();
      } else {
        Logger.debug('❌ 推送设备注册失败（响应为空）');
        _scheduleRetry(ref, token);
      }
    } catch (e) {
      Logger.debug('❌ 推送设备注册异常: $e');
      _scheduleRetry(ref, token);
    }
  }

  /// 安排重试（指数退避）
  static void _scheduleRetry(Ref ref, String token) {
    _currentRetryAttempt++;

    if (_currentRetryAttempt >= _maxRetryAttempts) {
      Logger.debug('❌ 推送设备注册已达最大重试次数 ($_maxRetryAttempts)，放弃重试');
      Logger.debug('========== 推送设备注册失败 ==========');
      _cancelRetry();
      return;
    }

    // 计算退避延迟：initialDelay * (multiplier ^ attempt)
    // 例如：2s, 4s, 8s...
    final delaySeconds = _initialRetryDelay.inSeconds * pow(_retryBackoffMultiplier, _currentRetryAttempt - 1);
    final delay = Duration(seconds: delaySeconds.toInt());

    Logger.debug('📱 将在 ${delay.inSeconds} 秒后重试 (第 ${_currentRetryAttempt + 1} 次)');

    _retryTimer = Timer(delay, () {
      if (_isUserLoggedIn && _pendingRetryToken == token) {
        _doReportToken(ref, token);
      } else {
        Logger.debug('重试取消：用户已登出或 Token 已变化');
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
      Logger.debug('收到前台推送消息: ${message.title}');
      // 显示本地通知
      _showLocalNotification(message);
    });
  }

  /// 设置通知点击监听器（直接监听 Stream）
  static void _setupMessageOpenedListener(PushNotificationService pushService) {
    _messageOpenedSubscription?.cancel();

    Logger.info('📬 设置通知点击监听器');
    Logger.debug('📬 pushService 类型: ${pushService.runtimeType}');
    Logger.debug('📬 pushService.channel: ${pushService.channel}');
    Logger.debug('📬 pushService 实例 hashCode: ${pushService.hashCode}');

    _messageOpenedSubscription = pushService.onMessageOpenedApp.listen(
      (message) {
        Logger.info('📬 ✅ 监听器回调被触发！');
        Logger.info('📬 pushService 实例 hashCode: ${pushService.hashCode}');
        Logger.info('📬 用户点击推送通知: ${message.title}');
        Logger.debug('📬 通知数据: ${message.data}');
        // 使用推送导航处理器处理页面跳转
        PushNavigationHandler.handleNotificationTap(message);
      },
      onError: (error) {
        Logger.error('📬 通知点击监听错误', error: error);
      },
    );

    Logger.debug('📬 监听器设置完成');
    Logger.debug('📬 subscription: $_messageOpenedSubscription');
    Logger.debug('📬 监听的是 pushService (hashCode: ${pushService.hashCode}) 的 Stream');
  }

  /// 显示本地通知
  static void _showLocalNotification(dynamic message) {
    try {
      Logger.debug('准备显示本地通知: $message');
      // 前台收到消息时，系统不会自动显示通知
      // 可以使用 flutter_local_notifications 显示本地通知
    } catch (e) {
      Logger.debug('显示本地通知失败: $e');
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
    Logger.debug('========== 推送服务绑定开始 ==========');
    Logger.debug('📱 用户 ID: $userId');
    Logger.debug('📱 _isUserLoggedIn: $_isUserLoggedIn');
    Logger.debug('📱 _pendingToken: ${_pendingToken != null ? _truncateToken(_pendingToken!) : "null"}');
    Logger.debug('📱 _lastReportedToken: ${_lastReportedToken != null ? _truncateToken(_lastReportedToken!) : "null"}');
    Logger.debug('📱 _pushService: ${_pushService != null ? "已缓存" : "null"}');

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
      Logger.debug('📱 获取推送服务...');
      _pushService ??= await ref.read(pushNotificationServiceProvider.future);
      final pushService = _pushService!;
      Logger.debug('📱 推送服务获取成功');

      // 1. 设置别名（用户 ID 绑定）
      await pushService.setAlias(userId);
      Logger.debug('📱 推送服务绑定用户: $userId');

      // 2. 上报 Token（使用缓存的 Token 或重新获取）
      String? token = _pendingToken;
      Logger.debug('📱 缓存 Token: ${token != null ? _truncateToken(token) : "null"}');

      if (token == null || token.isEmpty) {
        Logger.debug('📱 缓存 Token 为空，重新获取...');
        token = await pushService.getToken();
        Logger.debug('📱 重新获取 Token: ${token != null ? _truncateToken(token) : "null"}');
      }

      if (token != null && token.isNotEmpty) {
        Logger.debug('📱 准备上报 Token...');
        // TODO: 调试完成后恢复时间间隔控制
        // 检查是否需要上报（基于时间间隔和 Token 变化）
        // final shouldReport = await _shouldReportToken(token);
        // if (shouldReport) {
        //   await _reportTokenWithRef(ref, token);
        // } else {
        //   Logger.debug('推送设备上报跳过（间隔内且 Token 未变化）');
        // }
        // 临时：每次登录都上报
        await _reportTokenWithRef(ref, token);
      } else {
        Logger.debug('❌ Token 为空，跳过上报');
      }

      // 🔧 XMPP 推送注册已移至 ImModuleManager (XEP-0357)
      // ImModuleManager 在连接成功后自动调用 XmppPushHandler.start()

      Logger.debug('========== 推送服务绑定完成 ==========');
    } catch (e) {
      Logger.debug('❌ 推送服务绑定用户失败: $e');
      Logger.debug('========== 推送服务绑定失败 ==========');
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
        Logger.debug('Token 已变化，需要上报');
        return true;
      }

      // 获取上次上报时间
      final lastReportTimeStr = await AppConfigStorage.getString(_lastReportTimeKey);
      if (lastReportTimeStr == null) {
        Logger.debug('首次上报');
        return true;
      }

      // 检查时间间隔
      final lastReportTime = DateTime.tryParse(lastReportTimeStr);
      if (lastReportTime == null) {
        Logger.debug('上次上报时间无效，需要上报');
        return true;
      }

      final timeSinceLastReport = DateTime.now().difference(lastReportTime);
      if (timeSinceLastReport >= _reportInterval) {
        Logger.debug('距离上次上报已超过 ${_reportInterval.inHours} 小时，需要上报');
        return true;
      }

      Logger.debug('上次上报时间: $lastReportTime, 距今: ${timeSinceLastReport.inMinutes} 分钟');
      return false;
    } catch (e) {
      Logger.debug('检查上报条件异常: $e, 默认上报');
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
      Logger.debug('保存上报记录失败: $e');
    }
  }

  /// 检查并请求通知权限（统一入口）
  ///
  /// 登录时调用，根据权限状态显示对应弹窗：
  /// - granted: 无弹窗，直接继续
  /// - notDetermined: 显示"开启通知"弹窗 → 请求系统权限
  /// - denied/permanentlyDenied: 显示"通知权限已关闭"弹窗 → 引导去设置
  ///
  /// 权限授权成功后会触发 APNs 注册（iOS/macOS）
  static Future<bool> _checkAndRequestNotificationPermission(
    BuildContext context,
  ) async {
    try {
      // 检查当前权限状态
      final status = await NotificationPermissionService.checkStatus();
      Logger.info('🔔 检查通知权限 - 当前状态: $status');

      switch (status) {
        case NotificationPermissionStatus.granted:
          // 已授权，无需弹窗
          Logger.info('🔔 通知权限已授权');
          return true;

        case NotificationPermissionStatus.notDetermined:
        case NotificationPermissionStatus.denied:
          // 检查是否已经显示过弹窗（只在首次安装时显示）
          // 注意：Android 上首次未请求权限可能返回 denied 而非 notDetermined
          final hasShownDialog = await AppConfigStorage.getBool('notification_permission_dialog_shown') ?? false;
          if (hasShownDialog) {
            Logger.info('🔔 已显示过权限弹窗，静默跳过');
            return false;
          }

          // 首次请求：显示引导弹窗后请求权限
          Logger.info('🔔 首次请求通知权限，显示引导弹窗...');
          // 标记已显示过弹窗
          await AppConfigStorage.saveBool('notification_permission_dialog_shown', true);
          // ignore: use_build_context_synchronously
          final shouldRequest = await NotificationPermissionService.showPermissionRequestDialog(context);
          if (!shouldRequest) {
            Logger.info('🔔 用户选择稍后再说');
            return false;
          }
          // 请求系统权限
          final newStatus = await NotificationPermissionService.requestPermission();
          final granted = newStatus == NotificationPermissionStatus.granted;
          Logger.info('🔔 权限请求结果: $granted');
          // 授权成功后触发 APNs 注册
          if (granted && _pushService != null) {
            await _triggerApnsRegistrationIfNeeded();
          }
          return granted;

        case NotificationPermissionStatus.permanentlyDenied:
        case NotificationPermissionStatus.restricted:
          // 永久拒绝/受限：静默跳过
          Logger.info('🔔 通知权限永久拒绝或受限，静默跳过');
          return false;
      }
    } catch (e) {
      Logger.error('🔔 检查通知权限异常', error: e);
      return false;
    }
  }

  /// 触发 APNs 注册（如果需要）
  ///
  /// 仅在 iOS/macOS 上有效，权限授权后需要显式触发 APNs 注册
  static Future<void> _triggerApnsRegistrationIfNeeded() async {
    if (_pushService == null) return;

    // 检查是否是 APNs 服务
    if (_pushService is ApnsPushService) {
      final apnsService = _pushService as ApnsPushService;
      await apnsService.registerForRemoteNotifications();
      Logger.info('🔔 已触发 APNs 远程通知注册');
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
  /// 重要：同一设备不同用户场景
  /// - deviceId 是设备固定的（macOS: systemGUID, iOS: identifierForVendor）
  /// - 服务端通过 (userId, deviceId) 组合来区分用户的设备
  /// - 登出时必须通知服务端将当前用户的设备状态设为 inactive
  /// - 这样新用户登录时，即使 deviceId 相同，也能正确注册
  ///
  /// [ref] Ref 实例（来自 AuthNotifier）
  static Future<void> onUserLogout(Ref ref) async {
    Logger.debug('========== 推送服务解绑开始 ==========');
    Logger.debug('📱 _isUserLoggedIn: $_isUserLoggedIn');
    Logger.debug('📱 _lastReportedToken: ${_lastReportedToken != null ? _truncateToken(_lastReportedToken!) : "null"}');

    _isUserLoggedIn = false;

    try {
      // 🔧 XMPP 推送注销已移至 ImModuleManager (XEP-0357)
      // ImModuleManager.disconnect() 中自动调用 XmppPushHandler.disablePush()

      // 1. 通知服务端停止向此设备推送（REST API）
      // 服务端会将 (当前userId, deviceId) 的记录设为 inactive
      Logger.debug('📱 步骤2: 通知服务端注销设备...');
      try {
        final result = await ref.read(logoutPushDeviceProvider.future);
        if (result) {
          Logger.debug('✅ 推送设备退出登录成功');
        } else {
          Logger.debug('❌ 推送设备退出登录失败（服务端返回失败）');
        }
      } catch (e) {
        Logger.debug('❌ 推送设备退出登录异常: $e');
        // 继续执行，不阻塞登出流程
      }

      // 3. 获取推送服务（优先使用缓存）
      _pushService ??= await ref.read(pushNotificationServiceProvider.future);
      final pushService = _pushService!;

      // 4. 清除别名
      await pushService.clearAlias();
      Logger.debug('✅ 推送服务解除用户绑定');

      // 5. 清除上报缓存（下次登录时会重新上报）
      Logger.debug('📱 步骤4: 清除本地缓存...');
      _lastReportedToken = null;
      _cachedRef = null;

      // 6. 清除上报记录（确保下次登录时强制上报）
      await _clearReportRecord();
      Logger.debug('✅ 上报记录已清除');

      Logger.debug('========== 推送服务解绑完成 ==========');
    } catch (e) {
      Logger.debug('❌ 推送服务解除用户绑定失败: $e');
      Logger.debug('========== 推送服务解绑失败 ==========');
    }
  }

  /// 清除上报记录
  ///
  /// 登出时调用，确保下次登录时强制上报
  static Future<void> _clearReportRecord() async {
    try {
      await AppConfigStorage.remove(_lastReportedTokenKey);
      await AppConfigStorage.remove(_lastReportTimeKey);
      Logger.debug('上报记录已清除');
    } catch (e) {
      Logger.debug('清除上报记录失败: $e');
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
    Logger.debug('推送服务资源已清理');
  }

  /// 截断 Token 用于日志输出
  static String _truncateToken(String token) {
    if (token.length > 20) {
      return '${token.substring(0, 20)}...';
    }
    return token;
  }
}
