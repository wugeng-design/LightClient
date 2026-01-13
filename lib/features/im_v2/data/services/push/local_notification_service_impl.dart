import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../../../../core/logging/logger.dart';
import '../../../domain/usecases/notification/notification_usecases.dart';

/// 通知点击回调类型
typedef NotificationTapCallback = void Function(String? payload);

/// 本地通知服务实现
///
/// 基于 flutter_local_notifications 的本地通知服务实现。
/// 实现 [LocalNotificationService] 接口，用于显示本地通知。
///
/// 使用示例:
/// ```dart
/// final service = LocalNotificationServiceImpl();
/// await service.initialize();
///
/// // 设置点击回调
/// service.onNotificationTap = (payload) {
///   // 跳转到对应会话
///   router.push('/chat/$payload');
/// };
///
/// // 显示通知
/// await service.show(
///   id: 1,
///   title: '张三',
///   body: '你好！',
///   payload: 'user@example.com',
/// );
/// ```
class LocalNotificationServiceImpl implements LocalNotificationService {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  /// 通知点击回调
  NotificationTapCallback? onNotificationTap;

  /// 是否已初始化
  bool _initialized = false;

  /// Android 通知渠道 ID
  static const String _channelId = 'im_messages';

  /// Android 通知渠道名称
  static const String _channelName = 'IM 消息';

  /// Android 通知渠道描述
  static const String _channelDescription = '即时消息通知';

  @override
  Future<void> initialize() async {
    if (_initialized) return;

    // Android 初始化设置
    const androidSettings = AndroidInitializationSettings('@drawable/ic_notification');

    // iOS 初始化设置
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    // 初始化
    await _plugin.initialize(
      InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      ),
      onDidReceiveNotificationResponse: _onNotificationResponse,
      onDidReceiveBackgroundNotificationResponse: _onBackgroundNotificationResponse,
    );

    // 创建 Android 通知渠道
    if (Platform.isAndroid) {
      final androidPlugin = _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

      // 创建通知渠道
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          _channelId,
          _channelName,
          description: _channelDescription,
          importance: Importance.high,
          playSound: true,
          enableVibration: true,
        ),
      );

      // 请求通知权限 (Android 13+)
      await androidPlugin?.requestNotificationsPermission();
    }

    // 请求 iOS 权限
    if (Platform.isIOS) {
      await _plugin
          .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(
            alert: true,
            badge: true,
            sound: true,
          );
    }

    _initialized = true;
    Logger.debug('本地通知服务初始化完成');
  }

  /// 通知点击响应处理
  void _onNotificationResponse(NotificationResponse response) {
    Logger.debug('通知点击: ${response.payload}');
    onNotificationTap?.call(response.payload);
  }

  /// 后台通知响应处理
  ///
  /// 必须是静态方法或顶层函数
  @pragma('vm:entry-point')
  static void _onBackgroundNotificationResponse(NotificationResponse response) {
    Logger.debug('后台通知点击: ${response.payload}');
    // 后台点击处理需要额外的状态管理
    // 可以使用 SharedPreferences 存储待处理的 payload
  }

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    if (!_initialized) {
      Logger.debug('警告: 本地通知服务未初始化');
      return;
    }

    const androidDetails = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDescription,
      importance: Importance.high,
      priority: Priority.high,
      ticker: 'ticker',
      icon: '@drawable/ic_notification',
      // 分组通知
      groupKey: 'im_group',
      setAsGroupSummary: false,
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    await _plugin.show(
      id,
      title,
      body,
      const NotificationDetails(
        android: androidDetails,
        iOS: iosDetails,
      ),
      payload: payload,
    );
  }

  @override
  Future<void> cancel(int id) async {
    await _plugin.cancel(id);
  }

  @override
  Future<void> cancelAll() async {
    await _plugin.cancelAll();
  }

  /// 更新应用角标 (iOS)
  ///
  /// [count] 角标数量，0 表示清除角标
  Future<void> updateBadge(int count) async {
    if (Platform.isIOS) {
      // iOS 通过发送空通知更新角标
      await _plugin.show(
        0,
        null,
        null,
        NotificationDetails(
          iOS: DarwinNotificationDetails(
            presentAlert: false,
            presentBadge: true,
            presentSound: false,
            badgeNumber: count,
          ),
        ),
      );
    }
    // Android 角标需要使用 flutter_app_badger 等库
  }

  /// 获取待处理的通知 payload
  ///
  /// 用于处理应用从通知启动时的跳转
  Future<String?> getInitialPayload() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details?.didNotificationLaunchApp ?? false) {
      return details?.notificationResponse?.payload;
    }
    return null;
  }
}
