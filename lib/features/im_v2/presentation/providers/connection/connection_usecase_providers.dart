/// 连接管理 UseCase Providers
///
/// Phase 5: 连接 & 通知 UseCase
///
/// 架构位置：
/// ```
/// UI → ref.read(usecaseProvider) → UseCase → Repository → XmppConnection
/// ```
///
/// 提供的 UseCase:
/// - CheckConnectionStatus: 检查连接状态
/// - Reconnect: 手动重连
/// - HandleNetworkChange: 处理网络变化
/// - HandleAppLifecycle: 处理应用生命周期
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/usecases/connection/connection_usecases.dart';
import '../infrastructure/repository_providers.dart' show connectionRepositoryProvider;
import 'im_module_provider.dart' show imEventBusRequiredProvider;

// ===========================================================================
// CheckConnectionStatusUseCase
// ===========================================================================

/// CheckConnectionStatusUseCase Provider
///
/// 检查连接状态，可选包含健康检查（ping）
///
/// 使用示例：
/// ```dart
/// final useCase = ref.read(checkConnectionStatusUseCaseProvider);
/// final result = await useCase.execute(
///   CheckConnectionStatusParams(includeHealthCheck: true),
/// );
/// ```
final checkConnectionStatusUseCaseProvider =
    Provider<CheckConnectionStatusUseCase>((ref) {
  final repository = ref.watch(connectionRepositoryProvider);
  return CheckConnectionStatusUseCase(repository);
});

// ===========================================================================
// ReconnectUseCase
// ===========================================================================

/// ReconnectUseCase Provider
///
/// 手动触发重连（如用户点击"重新连接"按钮）
///
/// 使用示例：
/// ```dart
/// final useCase = ref.read(reconnectUseCaseProvider);
/// await useCase.execute(NoParams());
/// ```
final reconnectUseCaseProvider = Provider<ReconnectUseCase>((ref) {
  final repository = ref.watch(connectionRepositoryProvider);
  return ReconnectUseCase(repository);
});

// ===========================================================================
// HandleNetworkChangeUseCase
// ===========================================================================

/// HandleNetworkChangeUseCase Provider
///
/// 处理网络状态变化（如网络恢复时触发连接验证）
///
/// 使用示例：
/// ```dart
/// final useCase = ref.read(handleNetworkChangeUseCaseProvider);
/// await useCase.execute(NetworkChangeParams(
///   isConnected: true,
///   previouslyDisconnected: true,
/// ));
/// ```
final handleNetworkChangeUseCaseProvider =
    Provider<HandleNetworkChangeUseCase>((ref) {
  final eventBus = ref.watch(imEventBusRequiredProvider);
  final repository = ref.watch(connectionRepositoryProvider);
  return HandleNetworkChangeUseCase(eventBus, repository);
});

// ===========================================================================
// HandleAppLifecycleUseCase
// ===========================================================================

/// HandleAppLifecycleUseCase Provider
///
/// 处理应用生命周期变化（如从后台回到前台时验证连接）
///
/// 使用示例：
/// ```dart
/// final useCase = ref.read(handleAppLifecycleUseCaseProvider);
/// await useCase.execute(AppLifecycleParams.resumed(
///   backgroundDuration: Duration(minutes: 5),
/// ));
/// ```
final handleAppLifecycleUseCaseProvider =
    Provider<HandleAppLifecycleUseCase>((ref) {
  final eventBus = ref.watch(imEventBusRequiredProvider);
  final repository = ref.watch(connectionRepositoryProvider);
  return HandleAppLifecycleUseCase(eventBus, repository);
});
