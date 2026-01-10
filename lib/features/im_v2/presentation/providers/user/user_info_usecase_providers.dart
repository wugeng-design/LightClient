/// 用户信息 UseCase Providers
///
/// Phase 6: 用户信息管理 UseCase
///
/// 架构位置：
/// ```
/// UI → ref.read(usecaseProvider) → UseCase → ContactRepository / PresenceRepository
///                                                    ↓
///                                          VCardsDao + PresenceCache
/// ```
///
/// 提供的 UseCase:
/// - GetUserProfileUseCase: 获取用户资料
/// - UpdateUserProfileUseCase: 更新用户资料（预留）
/// - GetUserPresenceUseCase: 获取用户在线状态
/// - SearchUsersUseCase: 搜索用户
/// - GetOnlineUsersUseCase: 获取在线用户列表
/// - WatchUserPresenceUseCase: 监听用户在线状态
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/repositories/presence_repository_impl.dart';
import '../../../domain/entities/im_presence.dart';
import '../../../domain/repositories/presence_repository.dart';
import '../../../domain/usecases/user/user_info_usecases.dart';
import '../conversation/conversation_provider.dart' show contactRepositoryProvider;
import '../connection/im_module_provider.dart' show imEventBusRequiredProvider;
import '../infrastructure/coordinator_providers.dart' show sendCoordinatorProvider;

// ===========================================================================
// PresenceRepository Provider
// ===========================================================================

/// PresenceRepository Provider
///
/// 在线状态管理 Repository
final presenceRepositoryProvider = Provider<PresenceRepository>((ref) {
  final sendCoordinator = ref.watch(sendCoordinatorProvider);
  final eventBus = ref.watch(imEventBusRequiredProvider);

  final repository = PresenceRepositoryImpl(
    sendCoordinator: sendCoordinator,
    eventBus: eventBus,
  );

  ref.onDispose(() {
    repository.dispose();
  });

  return repository;
});

// ===========================================================================
// GetUserProfileUseCase
// ===========================================================================

/// GetUserProfileUseCase Provider
///
/// 获取用户资料（单个或批量）
///
/// 使用示例：
/// ```dart
/// final useCase = ref.read(getUserProfileUseCaseProvider);
///
/// // 获取单个用户资料
/// final result = await useCase.execute(
///   GetUserProfileParams.single(userBareJid: 'user@example.com'),
/// );
///
/// // 批量获取用户资料
/// final result = await useCase.execute(
///   GetUserProfileParams.batch(
///     userBareJids: ['user1@example.com', 'user2@example.com'],
///   ),
/// );
///
/// result.whenSuccess((contacts) {
///   for (final contact in contacts) {
///     print('${contact.nickname}: ${contact.bareJid}');
///   }
/// });
/// ```
final getUserProfileUseCaseProvider = Provider<GetUserProfileUseCase>((ref) {
  final contactRepository = ref.watch(contactRepositoryProvider);
  return GetUserProfileUseCase(contactRepository);
});

// ===========================================================================
// UpdateUserProfileUseCase
// ===========================================================================

/// UpdateUserProfileUseCase Provider
///
/// 更新用户资料（预留接口，待后端 API 支持）
///
/// 使用示例：
/// ```dart
/// final useCase = ref.read(updateUserProfileUseCaseProvider);
/// final result = await useCase.execute(
///   UpdateUserProfileParams(
///     nickname: '新昵称',
///     avatar: 'https://example.com/avatar.jpg',
///   ),
/// );
/// // 当前返回失败：用户资料更新功能暂未实现
/// ```
final updateUserProfileUseCaseProvider =
    Provider<UpdateUserProfileUseCase>((ref) {
  return UpdateUserProfileUseCase();
});

// ===========================================================================
// GetUserPresenceUseCase
// ===========================================================================

/// GetUserPresenceUseCase Provider
///
/// 获取用户在线状态（单个或批量）
///
/// 使用示例：
/// ```dart
/// final useCase = ref.read(getUserPresenceUseCaseProvider);
///
/// // 获取单个用户状态
/// final result = await useCase.execute(
///   GetUserPresenceParams.single(userBareJid: 'user@example.com'),
/// );
///
/// // 批量获取用户状态
/// final result = await useCase.execute(
///   GetUserPresenceParams.batch(
///     userBareJids: ['user1@example.com', 'user2@example.com'],
///   ),
/// );
///
/// result.whenSuccess((presences) {
///   for (final entry in presences.entries) {
///     print('${entry.key}: ${entry.value.displayStatus}');
///   }
/// });
/// ```
final getUserPresenceUseCaseProvider =
    Provider<GetUserPresenceUseCase>((ref) {
  final presenceRepository = ref.watch(presenceRepositoryProvider);
  return GetUserPresenceUseCase(presenceRepository);
});

// ===========================================================================
// SearchUsersUseCase
// ===========================================================================

/// SearchUsersUseCase Provider
///
/// 搜索用户（本地/远程）
///
/// 使用示例：
/// ```dart
/// final useCase = ref.read(searchUsersUseCaseProvider);
///
/// // 本地搜索
/// final result = await useCase.execute(
///   SearchUsersParams.local(keyword: '张三', limit: 20),
/// );
///
/// // 全局搜索（本地 + 远程）
/// final result = await useCase.execute(
///   SearchUsersParams.global(keyword: '张三'),
/// );
///
/// result.whenSuccess((users) {
///   print('找到 ${users.length} 个用户');
/// });
/// ```
final searchUsersUseCaseProvider = Provider<SearchUsersUseCase>((ref) {
  final contactRepository = ref.watch(contactRepositoryProvider);
  return SearchUsersUseCase(contactRepository);
});

// ===========================================================================
// GetOnlineUsersUseCase
// ===========================================================================

/// GetOnlineUsersUseCase Provider
///
/// 获取当前所有在线用户 JID 列表
///
/// 使用示例：
/// ```dart
/// final useCase = ref.read(getOnlineUsersUseCaseProvider);
/// final result = await useCase.execute(NoParams());
/// result.whenSuccess((onlineJids) {
///   print('在线用户: ${onlineJids.length} 个');
/// });
/// ```
final getOnlineUsersUseCaseProvider = Provider<GetOnlineUsersUseCase>((ref) {
  final presenceRepository = ref.watch(presenceRepositoryProvider);
  return GetOnlineUsersUseCase(presenceRepository);
});

// ===========================================================================
// WatchUserPresenceUseCase
// ===========================================================================

/// WatchUserPresenceUseCase Provider
///
/// 监听用户在线状态变化
///
/// 使用示例：
/// ```dart
/// final useCase = ref.read(watchUserPresenceUseCaseProvider);
///
/// // 监听单个用户
/// useCase.watch('user@example.com').listen((presence) {
///   print('${presence.from} 状态变化: ${presence.show}');
/// });
///
/// // 监听所有用户
/// useCase.watchAll().listen((presence) {
///   print('${presence.from}: ${presence.isOnline ? "在线" : "离线"}');
/// });
/// ```
final watchUserPresenceUseCaseProvider =
    Provider<WatchUserPresenceUseCase>((ref) {
  final presenceRepository = ref.watch(presenceRepositoryProvider);
  return WatchUserPresenceUseCase(presenceRepository);
});

// ===========================================================================
// 便捷 Providers
// ===========================================================================

/// 所有在线用户 Provider
///
/// 获取当前在线的所有用户 JID 列表
final onlineUsersProvider = FutureProvider<List<String>>((ref) async {
  final presenceRepository = ref.watch(presenceRepositoryProvider);
  return presenceRepository.getOnlineUsers();
});

/// 用户在线状态 Provider（Family）
///
/// 获取特定用户的在线状态
final userPresenceProvider =
    FutureProvider.family<ImPresence?, String>((ref, userBareJid) async {
  final presenceRepository = ref.watch(presenceRepositoryProvider);
  return presenceRepository.getPresence(userBareJid);
});

/// 用户在线状态 Stream Provider（Family）
///
/// 监听特定用户的在线状态变化
final userPresenceStreamProvider =
    StreamProvider.family<ImPresence, String>((ref, userBareJid) {
  final presenceRepository = ref.watch(presenceRepositoryProvider);
  return presenceRepository.watchPresence(userBareJid);
});

/// 所有用户在线状态 Stream Provider
///
/// 监听所有用户的在线状态变化
final allPresencesStreamProvider = StreamProvider<ImPresence>((ref) {
  final presenceRepository = ref.watch(presenceRepositoryProvider);
  return presenceRepository.watchAllPresences();
});
