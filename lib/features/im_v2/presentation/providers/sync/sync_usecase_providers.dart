/// 同步管理 UseCase Providers
///
/// Phase 6: 同步管理 UseCase
///
/// 架构位置：
/// ```
/// UI → ref.read(usecaseProvider) → UseCase → SyncRepository → MamManager
/// ```
///
/// 提供的 UseCase:
/// - TriggerManualSyncUseCase: 触发手动同步
/// - CheckSyncStatusUseCase: 检查同步状态
/// - RequestConversationHistoryUseCase: 请求会话历史
/// - TriggerMamGapDetectionUseCase: 触发 Gap 检测
/// - CreateMamSyncTaskUseCase: 创建 MAM 同步任务
/// - ResumeMamSyncTaskUseCase: 恢复失败的同步任务
/// - CancelMamSyncTaskUseCase: 取消同步任务
/// - SyncRosterUseCase: 同步 Roster
/// - StartBackgroundGapDetectionUseCase: 启动后台 Gap 检测
/// - StopBackgroundGapDetectionUseCase: 停止后台 Gap 检测
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/repositories/sync_repository_impl.dart';
import '../../../domain/repositories/sync_repository.dart';
import '../../../domain/usecases/sync/sync_usecases.dart';
import '../infrastructure/coordinator_providers.dart' show dataSyncOrchestratorProvider;
import '../conversation/conversation_provider.dart'
    show
        mamSyncTasksDaoProvider,
        conversationSyncMetaDaoProvider,
        rosterDaoProvider;

// ===========================================================================
// SyncRepository Provider
// ===========================================================================

/// SyncRepository Provider
///
/// 同步管理 Repository，封装 DataSyncOrchestrator 和 DAOs
///
/// v3.0: 已迁移到 DataSyncOrchestrator（新架构）
final syncRepositoryProvider = Provider<SyncRepository>((ref) {
  // v3.0: 使用新的 DataSyncOrchestrator
  final dataSyncOrchestrator = ref.watch(dataSyncOrchestratorProvider);
  final tasksDao = ref.watch(mamSyncTasksDaoProvider);
  final syncMetaDao = ref.watch(conversationSyncMetaDaoProvider);
  final rosterDao = ref.watch(rosterDaoProvider);

  final repository = SyncRepositoryImpl(
    dataSyncOrchestrator: dataSyncOrchestrator,
    tasksDao: tasksDao,
    syncMetaDao: syncMetaDao,
    rosterDao: rosterDao,
  );

  ref.onDispose(() {
    repository.dispose();
  });

  return repository;
});

// ===========================================================================
// TriggerManualSyncUseCase
// ===========================================================================

/// TriggerManualSyncUseCase Provider
///
/// 触发手动全量同步
///
/// 使用示例：
/// ```dart
/// final useCase = ref.read(triggerManualSyncUseCaseProvider);
/// final result = await useCase.execute(
///   TriggerSyncParams(forceFullSync: true),
/// );
/// result.whenSuccess((_) => print('同步已开始'));
/// ```
final triggerManualSyncUseCaseProvider =
    Provider<TriggerManualSyncUseCase>((ref) {
  final repository = ref.watch(syncRepositoryProvider);
  return TriggerManualSyncUseCase(repository);
});

// ===========================================================================
// CheckSyncStatusUseCase
// ===========================================================================

/// CheckSyncStatusUseCase Provider
///
/// 检查当前同步状态
///
/// 使用示例：
/// ```dart
/// final useCase = ref.read(checkSyncStatusUseCaseProvider);
/// final result = await useCase.execute(NoParams());
/// result.whenSuccess((status) {
///   print('待处理任务: ${status.pendingTaskCount}');
///   print('进行中任务: ${status.inProgressTaskCount}');
/// });
/// ```
final checkSyncStatusUseCaseProvider =
    Provider<CheckSyncStatusUseCase>((ref) {
  final repository = ref.watch(syncRepositoryProvider);
  return CheckSyncStatusUseCase(repository);
});

// ===========================================================================
// RequestConversationHistoryUseCase
// ===========================================================================

/// RequestConversationHistoryUseCase Provider
///
/// 请求特定会话的历史消息（按需加载更多）
///
/// 使用示例：
/// ```dart
/// final useCase = ref.read(requestConversationHistoryUseCaseProvider);
/// final result = await useCase.execute(
///   RequestHistoryParams(
///     conversationBareJid: 'room@conference.example.com',
///     beforeTime: oldestMessage.timestamp,
///     limit: 50,
///   ),
/// );
/// result.whenSuccess((taskId) => print('创建任务: $taskId'));
/// ```
final requestConversationHistoryUseCaseProvider =
    Provider<RequestConversationHistoryUseCase>((ref) {
  final repository = ref.watch(syncRepositoryProvider);
  return RequestConversationHistoryUseCase(repository);
});

// ===========================================================================
// TriggerMamGapDetectionUseCase
// ===========================================================================

/// TriggerMamGapDetectionUseCase Provider ⭐
///
/// 触发 MAM Gap Detection（检测并修复消息间隙）
///
/// 使用示例：
/// ```dart
/// final useCase = ref.read(triggerMamGapDetectionUseCaseProvider);
/// final result = await useCase.execute(NoParams());
/// result.whenSuccess((gapResult) {
///   print('检测了 ${gapResult.conversationsChecked} 个会话');
///   print('发现 ${gapResult.gapsFound} 个 Gap');
///   print('创建了 ${gapResult.repairTasksCreated} 个修复任务');
/// });
/// ```
final triggerMamGapDetectionUseCaseProvider =
    Provider<TriggerMamGapDetectionUseCase>((ref) {
  final repository = ref.watch(syncRepositoryProvider);
  return TriggerMamGapDetectionUseCase(repository);
});

// ===========================================================================
// CreateMamSyncTaskUseCase
// ===========================================================================

/// CreateMamSyncTaskUseCase Provider
///
/// 创建 MAM 同步任务（手动指定时间范围）
///
/// 使用示例：
/// ```dart
/// final useCase = ref.read(createMamSyncTaskUseCaseProvider);
/// final result = await useCase.execute(
///   CreateMamSyncTaskParams(
///     conversationBareJid: 'room@conference.example.com',
///     rangeStartTime: DateTime.now().subtract(Duration(days: 7)),
///     rangeEndTime: DateTime.now(),
///   ),
/// );
/// result.whenSuccess((taskId) => print('任务ID: $taskId'));
/// ```
final createMamSyncTaskUseCaseProvider =
    Provider<CreateMamSyncTaskUseCase>((ref) {
  final repository = ref.watch(syncRepositoryProvider);
  return CreateMamSyncTaskUseCase(repository);
});

// ===========================================================================
// ResumeMamSyncTaskUseCase
// ===========================================================================

/// ResumeMamSyncTaskUseCase Provider
///
/// 恢复失败的 MAM 同步任务
///
/// 使用示例：
/// ```dart
/// final useCase = ref.read(resumeMamSyncTaskUseCaseProvider);
/// await useCase.execute(ResumeMamSyncTaskParams(taskId: 123));
/// ```
final resumeMamSyncTaskUseCaseProvider =
    Provider<ResumeMamSyncTaskUseCase>((ref) {
  final repository = ref.watch(syncRepositoryProvider);
  return ResumeMamSyncTaskUseCase(repository);
});

// ===========================================================================
// CancelMamSyncTaskUseCase
// ===========================================================================

/// CancelMamSyncTaskUseCase Provider
///
/// 取消 MAM 同步任务
///
/// 使用示例：
/// ```dart
/// final useCase = ref.read(cancelMamSyncTaskUseCaseProvider);
///
/// // 取消单个任务
/// await useCase.execute(CancelMamSyncTaskParams.single(taskId: 123));
///
/// // 取消会话的所有任务
/// await useCase.execute(CancelMamSyncTaskParams.forConversation(
///   conversationBareJid: 'room@conference.example.com',
/// ));
///
/// // 取消所有任务
/// await useCase.execute(CancelMamSyncTaskParams.all());
/// ```
final cancelMamSyncTaskUseCaseProvider =
    Provider<CancelMamSyncTaskUseCase>((ref) {
  final repository = ref.watch(syncRepositoryProvider);
  return CancelMamSyncTaskUseCase(repository);
});

// ===========================================================================
// SyncRosterUseCase
// ===========================================================================

/// SyncRosterUseCase Provider
///
/// 同步 Roster（联系人列表）
///
/// 使用示例：
/// ```dart
/// final useCase = ref.read(syncRosterUseCaseProvider);
/// final result = await useCase.execute(
///   SyncRosterParams(forceFullSync: true),
/// );
/// result.whenSuccess((rosterResult) {
///   print('同步了 ${rosterResult.syncedCount} 个联系人');
///   print('新增: ${rosterResult.addedCount}');
///   print('删除: ${rosterResult.removedCount}');
/// });
/// ```
final syncRosterUseCaseProvider = Provider<SyncRosterUseCase>((ref) {
  final repository = ref.watch(syncRepositoryProvider);
  return SyncRosterUseCase(repository);
});

// ===========================================================================
// StartBackgroundGapDetectionUseCase
// ===========================================================================

/// StartBackgroundGapDetectionUseCase Provider
///
/// 启动后台 Gap Detection（周期性执行）
///
/// 使用示例：
/// ```dart
/// final useCase = ref.read(startBackgroundGapDetectionUseCaseProvider);
/// await useCase.execute(NoParams());
/// ```
final startBackgroundGapDetectionUseCaseProvider =
    Provider<StartBackgroundGapDetectionUseCase>((ref) {
  final repository = ref.watch(syncRepositoryProvider);
  return StartBackgroundGapDetectionUseCase(repository);
});

// ===========================================================================
// StopBackgroundGapDetectionUseCase
// ===========================================================================

/// StopBackgroundGapDetectionUseCase Provider
///
/// 停止后台 Gap Detection
///
/// 使用示例：
/// ```dart
/// final useCase = ref.read(stopBackgroundGapDetectionUseCaseProvider);
/// await useCase.execute(NoParams());
/// ```
final stopBackgroundGapDetectionUseCaseProvider =
    Provider<StopBackgroundGapDetectionUseCase>((ref) {
  final repository = ref.watch(syncRepositoryProvider);
  return StopBackgroundGapDetectionUseCase(repository);
});

// ===========================================================================
// 便捷 Providers
// ===========================================================================

/// 同步状态 Stream Provider
///
/// 监听同步状态变化
final syncStatusStreamProvider = StreamProvider<SyncStatusInfo>((ref) {
  final repository = ref.watch(syncRepositoryProvider);
  return repository.watchSyncStatus();
});

/// 同步状态 Future Provider
///
/// 获取当前同步状态
final syncStatusProvider = FutureProvider<SyncStatusInfo>((ref) async {
  final repository = ref.watch(syncRepositoryProvider);
  return repository.getSyncStatus();
});

/// 会话同步进度 Provider（Family）
///
/// 监听特定会话的同步进度
final conversationSyncProgressProvider =
    StreamProvider.family<MamSyncTaskInfo?, String>((ref, conversationJid) {
  final repository = ref.watch(syncRepositoryProvider);
  return repository.watchTaskProgress(conversationJid);
});

// ===========================================================================
// Phase 3: 服务器历史消息状态 Provider
// ===========================================================================

/// 服务器是否还有更多历史消息 Provider（Family）
///
/// Phase 3 MAM Catchup 增强：
/// 读取 ConversationSyncMeta.hasMessagesLeftOnServer 状态
///
/// 使用场景：
/// - 用户滚动到本地消息顶部时，显示"加载更多历史"按钮
/// - 按钮点击后触发 MAM 同步加载更多服务器消息
///
/// 返回值：
/// - true: 服务器还有更多历史消息可加载
/// - false: 本地已有所有历史消息（或未知状态默认 false）
///
/// 使用示例：
/// ```dart
/// final hasMore = ref.watch(hasMessagesLeftOnServerProvider(conversationId));
/// hasMore.when(
///   data: (value) => value ? showLoadMoreButton() : null,
///   loading: () => null,
///   error: (_, __) => null,
/// );
/// ```
final hasMessagesLeftOnServerProvider =
    FutureProvider.family<bool, String>((ref, conversationBareJid) async {
  final syncMetaDao = ref.watch(conversationSyncMetaDaoProvider);
  final meta = await syncMetaDao.get(conversationBareJid);
  return meta?.hasMessagesLeftOnServer ?? false;
});

/// 触发加载更多服务器历史消息
///
/// Phase 3 MAM Catchup 增强：
/// 当用户点击"加载更多历史"按钮时调用
///
/// 工作流程：
/// 1. 查询 ConversationSyncMeta 获取最后同步时间
/// 2. 调用 RequestConversationHistoryUseCase 创建 MAM 同步任务
/// 3. 同步完成后，hasMessagesLeftOnServer 会被更新
///
/// 使用示例：
/// ```dart
/// final loadMore = ref.read(loadMoreServerHistoryProvider(conversationId));
/// await loadMore();
/// // 刷新消息列表...
/// ```
final loadMoreServerHistoryProvider =
    Provider.family<Future<int> Function(), String>((ref, conversationBareJid) {
  return () async {
    final useCase = ref.read(requestConversationHistoryUseCaseProvider);
    final syncMetaDao = ref.read(conversationSyncMetaDaoProvider);

    // 获取当前同步元数据
    final meta = await syncMetaDao.get(conversationBareJid);
    final beforeTime = meta?.lastSyncedUntil;

    // 请求更多历史消息
    final result = await useCase.execute(
      RequestHistoryParams(
        conversationBareJid: conversationBareJid,
        beforeTime: beforeTime,
      ),
    );

    // 返回创建的任务 ID（失败返回 -1）
    return result.fold(
      onSuccess: (taskId) => taskId,
      onFailure: (_) => -1,
    );
  };
});
