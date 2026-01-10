/// 通知管理 UseCase Providers
///
/// Phase 5: 连接 & 通知 UseCase
///
/// 架构位置：
/// ```
/// UI → ref.read(usecaseProvider) → UseCase → Repository → Database
/// ```
///
/// 提供的 UseCase:
/// - UpdateBadgeCount: 更新未读角标
/// - IncrementBadge/ResetBadge: 便捷版角标操作
/// - ToggleNotificationSetting: 切换通知设置（免打扰）
/// - MuteNotification/UnmuteNotification: 便捷版免打扰操作
/// - ShowLocalNotification: 显示本地通知（待实现）
/// - HandlePushNotification: 处理推送通知（待实现）
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/usecases/notification/notification_usecases.dart';
import '../conversation/conversation_provider.dart' show conversationRepositoryProvider;

// ===========================================================================
// UpdateBadgeCountUseCase
// ===========================================================================

/// UpdateBadgeCountUseCase Provider
///
/// 更新会话未读角标（支持增加、重置、设置）
///
/// 使用示例：
/// ```dart
/// final useCase = ref.read(updateBadgeCountUseCaseProvider);
/// await useCase.execute(UpdateBadgeParams.increment(
///   conversationJid: 'user@example.com',
/// ));
/// ```
final updateBadgeCountUseCaseProvider = Provider<UpdateBadgeCountUseCase>((ref) {
  final repository = ref.watch(conversationRepositoryProvider);
  return UpdateBadgeCountUseCase(repository);
});

// ===========================================================================
// 便捷版角标操作 UseCase
// ===========================================================================

/// IncrementBadgeUseCase Provider
///
/// 增加未读数（便捷版，直接传入 JID）
final incrementBadgeUseCaseProvider = Provider<IncrementBadgeUseCase>((ref) {
  final repository = ref.watch(conversationRepositoryProvider);
  return IncrementBadgeUseCase(repository);
});

/// ResetBadgeUseCase Provider
///
/// 重置未读数（便捷版，直接传入 JID）
final resetBadgeUseCaseProvider = Provider<ResetBadgeUseCase>((ref) {
  final repository = ref.watch(conversationRepositoryProvider);
  return ResetBadgeUseCase(repository);
});

// ===========================================================================
// ToggleNotificationSettingUseCase
// ===========================================================================

/// ToggleNotificationSettingUseCase Provider
///
/// 切换会话的免打扰状态
///
/// 使用示例：
/// ```dart
/// final useCase = ref.read(toggleNotificationSettingUseCaseProvider);
/// await useCase.execute(NotificationSettingParams.mute(
///   conversationJid: 'group@conference.example.com',
/// ));
/// ```
final toggleNotificationSettingUseCaseProvider =
    Provider<ToggleNotificationSettingUseCase>((ref) {
  final repository = ref.watch(conversationRepositoryProvider);
  return ToggleNotificationSettingUseCase(repository);
});

// ===========================================================================
// 便捷版免打扰操作 UseCase
// ===========================================================================

/// MuteNotificationUseCase Provider
///
/// 开启免打扰（便捷版，直接传入 JID）
final muteNotificationUseCaseProvider = Provider<MuteNotificationUseCase>((ref) {
  final repository = ref.watch(conversationRepositoryProvider);
  return MuteNotificationUseCase(repository);
});

/// UnmuteNotificationUseCase Provider
///
/// 关闭免打扰（便捷版，直接传入 JID）
final unmuteNotificationUseCaseProvider =
    Provider<UnmuteNotificationUseCase>((ref) {
  final repository = ref.watch(conversationRepositoryProvider);
  return UnmuteNotificationUseCase(repository);
});

// ===========================================================================
// ShowLocalNotificationUseCase（待实现）
// ===========================================================================

/// ShowLocalNotificationUseCase Provider
///
/// 显示本地通知（待 LocalNotificationService 实现后启用）
///
/// 当前返回的 UseCase 将报告"服务未初始化"错误
/// 需要先实现 LocalNotificationService 并集成 flutter_local_notifications
final showLocalNotificationUseCaseProvider =
    Provider<ShowLocalNotificationUseCase>((ref) {
  // TODO: 实现 LocalNotificationService 并在此注入
  // final service = ref.watch(localNotificationServiceProvider);
  // return ShowLocalNotificationUseCase(service);
  return ShowLocalNotificationUseCase(null);
});

// ===========================================================================
// HandlePushNotificationUseCase（待实现）
// ===========================================================================

/// HandlePushNotificationUseCase Provider
///
/// 处理推送通知（待 FCM/APNs 集成后启用）
///
/// 当前返回的 UseCase 将报告"服务未实现"错误
/// 需要先集成 FCM 和 APNs
final handlePushNotificationUseCaseProvider =
    Provider<HandlePushNotificationUseCase>((ref) {
  // TODO: 集成 FCM/APNs 后实现
  return HandlePushNotificationUseCase();
});
