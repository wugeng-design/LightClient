/// 通知管理 UseCase Providers
///
/// Phase 5: 连接 & 通知 UseCase
/// P6 优化: 移除未使用的便捷 UseCase
///
/// 架构位置：
/// ```
/// UI → ref.read(usecaseProvider) → UseCase → Repository → Database
///                                      ↓
///                          LocalNotificationService
/// ```
///
/// 提供的 UseCase:
/// - ShowLocalNotification: 显示本地通知
/// - HandlePushNotification: 处理推送通知
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/usecases/notification/notification_usecases.dart';
import '../push/push_providers.dart';

// ===========================================================================
// ShowLocalNotificationUseCase
// ===========================================================================

/// ShowLocalNotificationUseCase Provider
///
/// 显示本地通知
///
/// 使用示例：
/// ```dart
/// final useCase = ref.read(showLocalNotificationUseCaseProvider);
/// await useCase.execute(ShowNotificationParams(
///   id: 1,
///   title: '新消息',
///   body: '你好！',
///   payload: 'user@example.com',
/// ));
/// ```
final showLocalNotificationUseCaseProvider =
    Provider<ShowLocalNotificationUseCase>((ref) {
  // 获取本地通知服务（异步初始化，可能为 null）
  final serviceAsync = ref.watch(localNotificationServiceProvider);
  final service = serviceAsync.valueOrNull;
  return ShowLocalNotificationUseCase(service);
});

// ===========================================================================
// HandlePushNotificationUseCase
// ===========================================================================

/// HandlePushNotificationUseCase Provider
///
/// 处理推送通知
///
/// 使用示例：
/// ```dart
/// final useCase = ref.read(handlePushNotificationUseCaseProvider);
/// final result = await useCase.execute(PushNotificationData.fromMap(data));
/// if (result.isSuccess) {
///   router.push('/chat/${result.data.navigationTarget}');
/// }
/// ```
final handlePushNotificationUseCaseProvider =
    Provider<HandlePushNotificationUseCase>((ref) {
  return HandlePushNotificationUseCase();
});
