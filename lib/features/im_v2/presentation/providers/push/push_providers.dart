/// 推送服务 Providers
///
/// 提供推送相关的 Riverpod Provider，包括：
/// - 推送通道检测
/// - 推送服务实例
/// - Token 监听
/// - 消息监听
/// - 本地通知服务
/// - 设备注册 API
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../shared/providers/shared_providers.dart';
import '../../../data/infrastructure/xmpp/notification_api.dart';
import '../../../data/infrastructure/xmpp/notification_device_api.dart';
import '../../../data/models/notification_device_model.dart';
import '../../../data/services/push/push.dart';
import '../../../domain/usecases/notification/notification_usecases.dart';

// ===========================================================================
// 推送通道检测
// ===========================================================================

/// 推送通道 Provider
///
/// 根据平台和用户地区自动检测推送通道：
/// - iOS -> APNs
/// - Android 国内 -> 极光推送
/// - Android 海外 -> FCM
///
/// 使用示例:
/// ```dart
/// final channel = await ref.watch(pushChannelProvider.future);
/// print('当前推送通道: ${channel.displayName}');
/// ```
final pushChannelProvider = FutureProvider<PushChannel>((ref) async {
  return RegionDetector.detectPushChannel();
});

// ===========================================================================
// 推送服务
// ===========================================================================

/// 推送服务 Provider
///
/// 根据检测到的通道创建并初始化推送服务。
/// 初始化是异步非阻塞的，不会影响应用启动。
///
/// 使用示例:
/// ```dart
/// final pushService = await ref.watch(pushNotificationServiceProvider.future);
/// await pushService.setAlias(userId);
/// ```
final pushNotificationServiceProvider = FutureProvider<PushNotificationService>((ref) async {
  final channel = await ref.watch(pushChannelProvider.future);
  final service = PushServiceFactory.create(channel);
  await service.initialize();

  // 清理时 dispose
  ref.onDispose(() => service.dispose());

  return service;
});

// ===========================================================================
// Token 监听
// ===========================================================================

/// 推送 Token Provider
///
/// 监听推送 Token 变化，用于上报服务端。
/// Token 刷新时会自动发出新值。
///
/// 使用示例:
/// ```dart
/// ref.listen(pushTokenProvider, (previous, next) {
///   next.whenData((token) {
///     uploadTokenToServer(token);
///   });
/// });
/// ```
final pushTokenProvider = StreamProvider<String>((ref) async* {
  final service = await ref.watch(pushNotificationServiceProvider.future);

  // 先发送当前 Token
  final currentToken = await service.getToken();
  if (currentToken != null && currentToken.isNotEmpty) {
    yield currentToken;
  }

  // 然后监听刷新
  yield* service.onTokenRefresh;
});

// ===========================================================================
// 消息监听
// ===========================================================================

/// 前台推送消息 Provider
///
/// 监听应用在前台时收到的推送消息。
/// 前台消息通常需要手动显示本地通知。
///
/// 使用示例:
/// ```dart
/// ref.listen(onPushMessageProvider, (previous, next) {
///   next.whenData((message) {
///     showLocalNotification(message);
///   });
/// });
/// ```
final onPushMessageProvider = StreamProvider<PushMessage>((ref) async* {
  final service = await ref.watch(pushNotificationServiceProvider.future);
  yield* service.onMessage;
});

/// 通知点击消息 Provider
///
/// 监听用户点击通知栏消息的事件。
/// 用于处理页面跳转。
///
/// 使用示例:
/// ```dart
/// ref.listen(onPushMessageOpenedProvider, (previous, next) {
///   next.whenData((message) {
///     navigateToChat(message.conversationJid);
///   });
/// });
/// ```
final onPushMessageOpenedProvider = StreamProvider<PushMessage>((ref) async* {
  final service = await ref.watch(pushNotificationServiceProvider.future);
  yield* service.onMessageOpenedApp;
});

// ===========================================================================
// 本地通知服务
// ===========================================================================

/// 本地通知服务 Provider
///
/// 提供本地通知服务实例，用于显示通知。
///
/// 使用示例:
/// ```dart
/// final localNotification = await ref.watch(localNotificationServiceProvider.future);
/// await localNotification.show(
///   id: 1,
///   title: '新消息',
///   body: '你好！',
///   payload: 'user@example.com',
/// );
/// ```
final localNotificationServiceProvider = FutureProvider<LocalNotificationService>((ref) async {
  final service = LocalNotificationServiceImpl();
  await service.initialize();
  return service;
});

/// 本地通知服务实现 Provider（带完整功能）
///
/// 返回 LocalNotificationServiceImpl 类型，提供额外功能如：
/// - 设置通知点击回调
/// - 更新角标
/// - 获取启动 payload
final localNotificationServiceImplProvider = FutureProvider<LocalNotificationServiceImpl>((ref) async {
  final service = LocalNotificationServiceImpl();
  await service.initialize();
  return service;
});

// ===========================================================================
// 辅助 Provider
// ===========================================================================

/// 当前推送通道显示名称 Provider
///
/// 用于在设置页面显示当前使用的推送通道
final pushChannelDisplayNameProvider = FutureProvider<String>((ref) async {
  final channel = await ref.watch(pushChannelProvider.future);
  return channel.displayName;
});

/// 推送服务初始化状态 Provider
///
/// 用于检查推送服务是否已初始化
final isPushServiceInitializedProvider = Provider<bool>((ref) {
  final asyncValue = ref.watch(pushNotificationServiceProvider);
  return asyncValue.hasValue;
});

// ===========================================================================
// 推送设备注册 API
// ===========================================================================

/// 推送设备 API Provider
final notificationDeviceApiProvider = Provider<NotificationDeviceApi>((ref) {
  final dio = ref.watch(dioProvider);
  return NotificationDeviceApi(dio);
});

/// 注册推送设备
///
/// 监听 Token 变化，自动上报设备信息到服务端。
/// 不阻塞应用启动，在后台异步执行。
///
/// 使用示例:
/// ```dart
/// // 在应用启动时调用一次
/// ref.listen(pushTokenProvider, (previous, next) {
///   next.whenData((token) {
///     ref.read(registerPushDeviceProvider(token).future);
///   });
/// });
/// ```
final registerPushDeviceProvider =
    FutureProvider.family<NotificationDeviceResponse?, String>((ref, pushToken) async {
  // 获取推送通道
  final channel = await ref.watch(pushChannelProvider.future);

  // 使用 DeviceInfoHelper 创建请求
  final request = await DeviceInfoHelper.createRequest(
    pushToken: pushToken,
    pushProvider: channel.name,
  );

  debugPrint('注册推送设备: $request');

  // 调用 API
  final api = ref.read(notificationDeviceApiProvider);
  return api.registerDevice(request);
});

/// 注销推送设备（删除设备记录）
///
/// 在需要完全删除设备记录时调用
///
/// 使用示例:
/// ```dart
/// await ref.read(unregisterPushDeviceProvider(deviceId).future);
/// ```
final unregisterPushDeviceProvider =
    FutureProvider.family<bool, String>((ref, deviceId) async {
  final api = ref.read(notificationDeviceApiProvider);
  return api.unregisterDevice(deviceId);
});

/// 退出登录时注销推送设备
///
/// 将设备状态设置为不活跃，停止向该设备推送通知
/// 在用户登出时调用
///
/// 使用示例:
/// ```dart
/// await ref.read(logoutPushDeviceProvider.future);
/// ```
final logoutPushDeviceProvider = FutureProvider<bool>((ref) async {
  final deviceInfo = await DeviceInfoHelper.getDeviceInfo();
  final api = ref.read(notificationDeviceApiProvider);
  return api.logoutDevice(deviceInfo.deviceId);
});

// ===========================================================================
// 通知已读 API
// ===========================================================================

/// 通知 API Provider
///
/// 提供通知相关的 API 操作，如标记已读
final notificationApiProvider = Provider<NotificationApi>((ref) {
  final dio = ref.watch(dioProvider);
  return NotificationApi(dio);
});

/// 标记单个通知为已读
///
/// 使用示例:
/// ```dart
/// final success = await ref.read(markNotificationAsReadProvider(notificationId).future);
/// if (success) {
///   print('通知已标记为已读');
/// }
/// ```
final markNotificationAsReadProvider =
    FutureProvider.family<bool, int>((ref, notificationId) async {
  final api = ref.read(notificationApiProvider);
  return api.markAsRead(notificationId);
});

/// 批量标记通知为已读
///
/// 使用示例:
/// ```dart
/// await ref.read(markMultipleNotificationsAsReadProvider([1, 2, 3]).future);
/// ```
final markMultipleNotificationsAsReadProvider =
    FutureProvider.family<bool, List<int>>((ref, notificationIds) async {
  final api = ref.read(notificationApiProvider);
  return api.markMultipleAsRead(notificationIds);
});

/// 标记所有通知为已读
///
/// 使用示例:
/// ```dart
/// await ref.read(markAllNotificationsAsReadProvider.future);
/// ```
final markAllNotificationsAsReadProvider = FutureProvider<bool>((ref) async {
  final api = ref.read(notificationApiProvider);
  return api.markAllAsRead();
});
