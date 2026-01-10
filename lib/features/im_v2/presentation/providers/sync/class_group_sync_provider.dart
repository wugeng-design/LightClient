/// 班级群同步 Provider
///
/// 管理班级群同步的状态和触发时机
/// 进入 IM 页面时检查是否有新的班级群需要加入
///
/// 使用方式：
/// ```dart
/// // 在 ConversationListPage 中触发
/// ref.read(classGroupSyncTriggerProvider);
/// ```
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../shared/di/shared_dependency_injection.dart';
import '../../services/class_group_sync_service.dart';
import '../connection/connection_provider.dart' show connectedImJidProvider;
import '../conversation/conversation_provider.dart' show conversationsDaoProvider;
import '../infrastructure/coordinator_providers.dart' show dataSyncOrchestratorProvider, mamManagerProvider;
import '../group/group_usecase_providers.dart' show joinGroupUseCaseProvider;
import '../infrastructure/repository_providers.dart' show groupRepositoryProvider;

/// 班级群同步触发 Provider
///
/// 每次 watch 时检查并触发同步
/// 特性：
/// - 5 分钟内不重复触发
/// - 静默执行，不影响 UI
/// - 自动使用 bareJid 的 localpart 作为 nickname
///
/// 返回最近一次同步结果（可能是上次缓存的结果）
final classGroupSyncTriggerProvider = FutureProvider<ClassGroupSyncResult>((ref) async {
  // 获取当前 IM 连接的 JID
  final currentUserBareJid = ref.watch(connectedImJidProvider);

  // 未连接 IM 时跳过
  if (currentUserBareJid == null || currentUserBareJid.isEmpty) {
    return const ClassGroupSyncResult.skipped('未连接 IM');
  }

  // 获取依赖（v2.7.1: 现在是同步Provider）
  final classRepository = ref.watch(classRepositoryProvider);
  final groupRepository = ref.watch(groupRepositoryProvider);
  final joinGroupUseCase = ref.watch(joinGroupUseCaseProvider);

  // 获取后处理依赖（确保会话显示、成员同步、历史消息加载）
  final conversationsDao = ref.watch(conversationsDaoProvider);
  final dataSyncOrchestrator = ref.watch(dataSyncOrchestratorProvider);
  final mamManager = ref.watch(mamManagerProvider);

  // 执行同步检查
  return ClassGroupSyncService.checkAndSync(
    classRepository: classRepository,
    groupRepository: groupRepository,
    joinGroupUseCase: joinGroupUseCase,
    currentUserBareJid: currentUserBareJid,
    conversationsDao: conversationsDao,
    dataSyncOrchestrator: dataSyncOrchestrator,
    mamManager: mamManager,
  );
});

/// 强制班级群同步 Provider
///
/// 忽略时间间隔限制，立即执行同步
/// 用于用户手动刷新场景
///
/// 使用方式：
/// ```dart
/// final result = await ref.read(forceClassGroupSyncProvider.future);
/// ```
final forceClassGroupSyncProvider = FutureProvider<ClassGroupSyncResult>((ref) async {
  final currentUserBareJid = ref.watch(connectedImJidProvider);

  if (currentUserBareJid == null || currentUserBareJid.isEmpty) {
    return const ClassGroupSyncResult.skipped('未连接 IM');
  }

  // v2.7.1: 现在是同步Provider
  final classRepository = ref.watch(classRepositoryProvider);
  final groupRepository = ref.watch(groupRepositoryProvider);
  final joinGroupUseCase = ref.watch(joinGroupUseCaseProvider);

  // 获取后处理依赖（确保会话显示、成员同步、历史消息加载）
  final conversationsDao = ref.watch(conversationsDaoProvider);
  final dataSyncOrchestrator = ref.watch(dataSyncOrchestratorProvider);
  final mamManager = ref.watch(mamManagerProvider);

  return ClassGroupSyncService.checkAndSync(
    classRepository: classRepository,
    groupRepository: groupRepository,
    joinGroupUseCase: joinGroupUseCase,
    currentUserBareJid: currentUserBareJid,
    force: true,
    conversationsDao: conversationsDao,
    dataSyncOrchestrator: dataSyncOrchestrator,
    mamManager: mamManager,
  );
});

/// 上次同步时间 Provider（用于调试）
final lastClassGroupSyncTimeProvider = FutureProvider<DateTime?>((ref) async {
  return ClassGroupSyncService.getLastSyncTime();
});
