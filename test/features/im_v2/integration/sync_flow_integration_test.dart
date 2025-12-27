/// 同步流程集成测试
///
/// Phase 7: 测试覆盖 - 集成测试
///
/// 测试场景：
/// - 完整同步流程：触发同步 → 创建任务 → 执行任务 → 更新状态
/// - Gap Detection 流程：检测Gap → 创建修复任务 → 处理完成
/// - 多UseCase协作：SyncUseCase + ConversationUseCase + NotificationUseCase
import 'dart:async';

import 'package:arise_edx/features/im_v2/domain/core/use_case.dart';
import 'package:arise_edx/features/im_v2/domain/repositories/sync_repository.dart';
import 'package:arise_edx/features/im_v2/domain/usecases/sync/sync_usecases.dart';
import 'package:flutter_test/flutter_test.dart';

/// 集成测试用 SyncRepository 实现
///
/// 与单元测试的 Mock 不同，集成测试的 Mock 会模拟真实的业务逻辑流程，
/// 包括状态变化、事件发送等完整行为。
class IntegrationSyncRepository implements SyncRepository {
  // 状态追踪
  bool _isSyncing = false;
  bool _isGapDetectionRunning = false;
  final List<MamSyncTaskInfo> _tasks = [];
  final Map<String, ConversationSyncMetaInfo> _syncMetas = {};
  int _nextTaskId = 1;

  // 同步状态流
  final _statusController = StreamController<SyncStatusInfo>.broadcast();

  // 调用记录（用于验证）
  final List<String> actionLog = [];

  void reset() {
    _isSyncing = false;
    _isGapDetectionRunning = false;
    _tasks.clear();
    _syncMetas.clear();
    _nextTaskId = 1;
    actionLog.clear();
  }

  void dispose() {
    _statusController.close();
  }

  @override
  Future<void> triggerFullSync({bool forceFullSync = false}) async {
    actionLog.add('triggerFullSync(force=$forceFullSync)');
    _isSyncing = true;
    _emitStatus();

    // 模拟同步过程
    await Future.delayed(const Duration(milliseconds: 10));

    _isSyncing = false;
    _emitStatus();
  }

  @override
  Future<int> requestConversationHistory({
    required String conversationBareJid,
    DateTime? beforeTime,
    int? limit,
  }) async {
    actionLog.add('requestConversationHistory($conversationBareJid)');

    // 自动创建任务
    final taskId = await createMamSyncTask(
      conversationBareJid: conversationBareJid,
      rangeStartTime: beforeTime?.subtract(const Duration(days: 7)) ??
          DateTime.now().subtract(const Duration(days: 7)),
      rangeEndTime: beforeTime ?? DateTime.now(),
      isForward: false,
    );

    return taskId;
  }

  @override
  Future<SyncStatusInfo> getSyncStatus() async {
    final pendingCount = _tasks.where((t) => t.status == SyncTaskStatus.pending).length;
    final inProgressCount =
        _tasks.where((t) => t.status == SyncTaskStatus.inProgress).length;
    final completedCount =
        _tasks.where((t) => t.status == SyncTaskStatus.completed).length;
    final failedCount = _tasks.where((t) => t.status == SyncTaskStatus.failed).length;

    return SyncStatusInfo(
      isAnySyncInProgress: _isSyncing || inProgressCount > 0 || pendingCount > 0,
      pendingTaskCount: pendingCount,
      inProgressTaskCount: inProgressCount,
      completedTaskCount: completedCount,
      failedTaskCount: failedCount,
      isGapDetectionEnabled: _isGapDetectionRunning,
      lastFullSyncTime: null,
      rosterLastSyncTime: null,
    );
  }

  @override
  Future<ConversationSyncMetaInfo?> getConversationSyncMeta(
    String conversationBareJid,
  ) async {
    return _syncMetas[conversationBareJid];
  }

  @override
  Future<List<MamSyncTaskInfo>> getPendingTasks() async {
    return _tasks.where((t) => t.status == SyncTaskStatus.pending).toList();
  }

  @override
  Future<MamSyncTaskInfo?> getTaskForConversation(
    String conversationBareJid,
  ) async {
    try {
      return _tasks.firstWhere(
        (t) =>
            t.conversationBareJid == conversationBareJid &&
            (t.status == SyncTaskStatus.pending ||
                t.status == SyncTaskStatus.inProgress),
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<GapDetectionResult> triggerGapDetection() async {
    actionLog.add('triggerGapDetection()');

    // 模拟发现2个Gap
    final gaps = [
      const ConversationGapInfo(
        conversationBareJid: 'user1@example.com',
        gapStartStanzaId: 'stanza-100',
        gapEndStanzaId: 'stanza-150',
      ),
      const ConversationGapInfo(
        conversationBareJid: 'user2@example.com',
        gapStartStanzaId: 'stanza-200',
        gapEndStanzaId: 'stanza-250',
      ),
    ];

    // 为每个Gap创建修复任务
    for (final gap in gaps) {
      await createMamSyncTask(
        conversationBareJid: gap.conversationBareJid,
        rangeStartTime: DateTime.now().subtract(const Duration(days: 1)),
        rangeEndTime: DateTime.now(),
        isForward: true,
      );
    }

    return GapDetectionResult(
      conversationsChecked: 10,
      gapsFound: gaps.length,
      repairTasksCreated: gaps.length,
      duration: const Duration(milliseconds: 50),
      gaps: gaps,
    );
  }

  @override
  void startBackgroundGapDetection() {
    actionLog.add('startBackgroundGapDetection()');
    _isGapDetectionRunning = true;
    _emitStatus();
  }

  @override
  void stopBackgroundGapDetection() {
    actionLog.add('stopBackgroundGapDetection()');
    _isGapDetectionRunning = false;
    _emitStatus();
  }

  @override
  bool get isGapDetectionRunning => _isGapDetectionRunning;

  @override
  Future<int> createMamSyncTask({
    required String conversationBareJid,
    required DateTime rangeStartTime,
    required DateTime rangeEndTime,
    bool isForward = false,
  }) async {
    actionLog.add('createMamSyncTask($conversationBareJid)');

    final taskId = _nextTaskId++;
    _tasks.add(MamSyncTaskInfo(
      id: taskId,
      conversationBareJid: conversationBareJid,
      status: SyncTaskStatus.pending,
      syncedCount: 0,
      totalCount: null,
      progress: 0.0,
      startTime: rangeStartTime,
      endTime: rangeEndTime,
      isForward: isForward,
    ));

    _emitStatus();
    return taskId;
  }

  @override
  Future<void> resumeMamSyncTask(int taskId) async {
    actionLog.add('resumeMamSyncTask($taskId)');

    final taskIndex = _tasks.indexWhere((t) => t.id == taskId);
    if (taskIndex != -1) {
      final oldTask = _tasks[taskIndex];
      _tasks[taskIndex] = MamSyncTaskInfo(
        id: oldTask.id,
        conversationBareJid: oldTask.conversationBareJid,
        status: SyncTaskStatus.pending,
        syncedCount: oldTask.syncedCount,
        totalCount: oldTask.totalCount,
        progress: oldTask.progress,
        startTime: oldTask.startTime,
        endTime: oldTask.endTime,
        isForward: oldTask.isForward,
      );
      _emitStatus();
    }
  }

  @override
  Future<int> cancelMamSyncTasks({
    int? taskId,
    String? conversationBareJid,
  }) async {
    actionLog.add('cancelMamSyncTasks(taskId=$taskId, jid=$conversationBareJid)');

    int cancelledCount = 0;
    for (int i = 0; i < _tasks.length; i++) {
      final task = _tasks[i];
      bool shouldCancel = false;

      if (taskId != null && task.id == taskId) {
        shouldCancel = true;
      } else if (conversationBareJid != null &&
          task.conversationBareJid == conversationBareJid) {
        shouldCancel = true;
      } else if (taskId == null && conversationBareJid == null) {
        shouldCancel = true;
      }

      if (shouldCancel &&
          (task.status == SyncTaskStatus.pending ||
              task.status == SyncTaskStatus.inProgress)) {
        _tasks[i] = MamSyncTaskInfo(
          id: task.id,
          conversationBareJid: task.conversationBareJid,
          status: SyncTaskStatus.failed,
          syncedCount: task.syncedCount,
          totalCount: task.totalCount,
          progress: task.progress,
          startTime: task.startTime,
          endTime: task.endTime,
          errorMessage: 'Cancelled',
          isForward: task.isForward,
        );
        cancelledCount++;
      }
    }

    _emitStatus();
    return cancelledCount;
  }

  @override
  Future<RosterSyncResult> syncRoster({bool forceFullSync = false}) async {
    actionLog.add('syncRoster(force=$forceFullSync)');

    return RosterSyncResult(
      syncedCount: 25,
      addedCount: 5,
      updatedCount: 3,
      removedCount: 1,
      duration: const Duration(milliseconds: 100),
    );
  }

  @override
  Future<DateTime?> getRosterLastSyncTime() async {
    return DateTime.now().subtract(const Duration(hours: 1));
  }

  @override
  Stream<SyncStatusInfo> watchSyncStatus() {
    return _statusController.stream;
  }

  @override
  Stream<MamSyncTaskInfo?> watchTaskProgress(String conversationBareJid) {
    return Stream.periodic(const Duration(milliseconds: 100)).asyncMap((_) async {
      return await getTaskForConversation(conversationBareJid);
    });
  }

  void _emitStatus() async {
    final status = await getSyncStatus();
    if (!_statusController.isClosed) {
      _statusController.add(status);
    }
  }

  /// 模拟任务完成（用于测试）
  void completeTask(int taskId, {int syncedCount = 50}) {
    final taskIndex = _tasks.indexWhere((t) => t.id == taskId);
    if (taskIndex != -1) {
      final oldTask = _tasks[taskIndex];
      _tasks[taskIndex] = MamSyncTaskInfo(
        id: oldTask.id,
        conversationBareJid: oldTask.conversationBareJid,
        status: SyncTaskStatus.completed,
        syncedCount: syncedCount,
        totalCount: syncedCount,
        progress: 1.0,
        startTime: oldTask.startTime,
        endTime: oldTask.endTime,
        isForward: oldTask.isForward,
      );
      _emitStatus();
    }
  }
}

void main() {
  group('Sync Flow Integration Tests', () {
    late IntegrationSyncRepository repository;
    late TriggerManualSyncUseCase triggerSyncUseCase;
    late CheckSyncStatusUseCase checkStatusUseCase;
    late RequestConversationHistoryUseCase requestHistoryUseCase;
    late TriggerMamGapDetectionUseCase gapDetectionUseCase;
    late CreateMamSyncTaskUseCase createTaskUseCase;
    late CancelMamSyncTaskUseCase cancelTaskUseCase;
    late SyncRosterUseCase syncRosterUseCase;
    late StartBackgroundGapDetectionUseCase startGapDetectionUseCase;
    late StopBackgroundGapDetectionUseCase stopGapDetectionUseCase;

    setUp(() {
      repository = IntegrationSyncRepository();

      // 创建所有 UseCase
      triggerSyncUseCase = TriggerManualSyncUseCase(repository);
      checkStatusUseCase = CheckSyncStatusUseCase(repository);
      requestHistoryUseCase = RequestConversationHistoryUseCase(repository);
      gapDetectionUseCase = TriggerMamGapDetectionUseCase(repository);
      createTaskUseCase = CreateMamSyncTaskUseCase(repository);
      cancelTaskUseCase = CancelMamSyncTaskUseCase(repository);
      syncRosterUseCase = SyncRosterUseCase(repository);
      startGapDetectionUseCase = StartBackgroundGapDetectionUseCase(repository);
      stopGapDetectionUseCase = StopBackgroundGapDetectionUseCase(repository);
    });

    tearDown(() {
      repository.dispose();
    });

    group('Complete Sync Flow', () {
      test('full sync triggers and completes', () async {
        // 1. 检查初始状态
        var statusResult = await checkStatusUseCase.execute(NoParams());
        expect(statusResult.isSuccess, isTrue);
        statusResult.onSuccess((status) {
          expect(status.isAnySyncInProgress, isFalse);
        });

        // 2. 触发全量同步
        final syncResult = await triggerSyncUseCase.execute(
          TriggerSyncParams.full(),
        );
        expect(syncResult.isSuccess, isTrue);

        // 3. 验证同步完成
        statusResult = await checkStatusUseCase.execute(NoParams());
        expect(statusResult.isSuccess, isTrue);

        // 4. 验证操作日志
        expect(repository.actionLog, contains('triggerFullSync(force=true)'));
      });

      test('request conversation history creates sync task', () async {
        // 1. 请求会话历史
        final result = await requestHistoryUseCase.execute(
          RequestHistoryParams(
            conversationBareJid: 'user@example.com',
            limit: 50,
          ),
        );

        expect(result.isSuccess, isTrue);
        int? taskId;
        result.onSuccess((id) => taskId = id);
        expect(taskId, isNotNull);

        // 2. 验证任务已创建
        final pendingTasks = await repository.getPendingTasks();
        expect(pendingTasks.length, 1);
        expect(pendingTasks[0].conversationBareJid, 'user@example.com');

        // 3. 验证操作日志
        expect(repository.actionLog, contains('requestConversationHistory(user@example.com)'));
        expect(repository.actionLog, contains('createMamSyncTask(user@example.com)'));
      });

      test('sync task lifecycle: create -> complete', () async {
        // 1. 创建任务
        final createResult = await createTaskUseCase.execute(
          CreateMamSyncTaskParams(
            conversationBareJid: 'user@example.com',
            rangeStartTime: DateTime.now().subtract(const Duration(days: 7)),
            rangeEndTime: DateTime.now(),
          ),
        );

        expect(createResult.isSuccess, isTrue);
        int? taskId;
        createResult.onSuccess((id) => taskId = id);

        // 2. 验证任务状态为 pending
        var status = await repository.getSyncStatus();
        expect(status.pendingTaskCount, 1);

        // 3. 模拟任务完成
        repository.completeTask(taskId!, syncedCount: 100);

        // 4. 验证任务状态为 completed
        status = await repository.getSyncStatus();
        expect(status.pendingTaskCount, 0);
        expect(status.completedTaskCount, 1);
      });

      test('cancel sync task', () async {
        // 1. 创建多个任务
        await createTaskUseCase.execute(
          CreateMamSyncTaskParams(
            conversationBareJid: 'user1@example.com',
            rangeStartTime: DateTime.now().subtract(const Duration(days: 7)),
            rangeEndTime: DateTime.now(),
          ),
        );
        await createTaskUseCase.execute(
          CreateMamSyncTaskParams(
            conversationBareJid: 'user2@example.com',
            rangeStartTime: DateTime.now().subtract(const Duration(days: 7)),
            rangeEndTime: DateTime.now(),
          ),
        );

        // 2. 取消第一个会话的任务
        final cancelResult = await cancelTaskUseCase.execute(
          CancelMamSyncTaskParams.byConversation(
            conversationBareJid: 'user1@example.com',
          ),
        );

        expect(cancelResult.isSuccess, isTrue);
        int? cancelledCount;
        cancelResult.onSuccess((count) => cancelledCount = count);
        expect(cancelledCount, 1);

        // 3. 验证状态
        final status = await repository.getSyncStatus();
        expect(status.pendingTaskCount, 1);
        expect(status.failedTaskCount, 1);
      });
    });

    group('Gap Detection Flow', () {
      test('gap detection finds and repairs gaps', () async {
        // 1. 触发 Gap Detection
        final result = await gapDetectionUseCase.execute(NoParams());

        expect(result.isSuccess, isTrue);
        result.onSuccess((gapResult) {
          expect(gapResult.gapsFound, 2);
          expect(gapResult.repairTasksCreated, 2);
          expect(gapResult.conversationsChecked, 10);
        });

        // 2. 验证修复任务已创建
        final pendingTasks = await repository.getPendingTasks();
        expect(pendingTasks.length, 2);

        // 3. 验证操作日志
        expect(repository.actionLog, contains('triggerGapDetection()'));
      });

      test('background gap detection lifecycle', () async {
        // 1. 启动后台检测
        final startResult = await startGapDetectionUseCase.execute(NoParams());
        expect(startResult.isSuccess, isTrue);
        expect(repository.isGapDetectionRunning, isTrue);

        // 2. 验证状态
        var status = await repository.getSyncStatus();
        expect(status.isGapDetectionEnabled, isTrue);

        // 3. 停止后台检测
        final stopResult = await stopGapDetectionUseCase.execute(NoParams());
        expect(stopResult.isSuccess, isTrue);
        expect(repository.isGapDetectionRunning, isFalse);

        // 4. 验证状态
        status = await repository.getSyncStatus();
        expect(status.isGapDetectionEnabled, isFalse);

        // 5. 验证操作日志
        expect(repository.actionLog, contains('startBackgroundGapDetection()'));
        expect(repository.actionLog, contains('stopBackgroundGapDetection()'));
      });
    });

    group('Roster Sync Flow', () {
      test('roster sync returns results', () async {
        final result = await syncRosterUseCase.execute(
          const SyncRosterParams(forceFullSync: true),
        );

        expect(result.isSuccess, isTrue);
        result.onSuccess((rosterResult) {
          expect(rosterResult.syncedCount, 25);
          expect(rosterResult.addedCount, 5);
          expect(rosterResult.updatedCount, 3);
          expect(rosterResult.removedCount, 1);
        });

        // 验证操作日志
        expect(repository.actionLog, contains('syncRoster(force=true)'));
      });
    });

    group('Multi-UseCase Coordination', () {
      test('full workflow: sync -> gap detection -> task management', () async {
        // 1. 触发全量同步
        await triggerSyncUseCase.execute(TriggerSyncParams.full());

        // 2. 触发 Gap Detection
        await gapDetectionUseCase.execute(NoParams());

        // 3. 查看创建的任务
        var status = await repository.getSyncStatus();
        expect(status.pendingTaskCount, 2);

        // 4. 完成一个任务
        final tasks = await repository.getPendingTasks();
        repository.completeTask(tasks[0].id);

        // 5. 取消另一个任务
        await cancelTaskUseCase.execute(
          CancelMamSyncTaskParams.byTaskId(taskId: tasks[1].id),
        );

        // 6. 验证最终状态
        status = await repository.getSyncStatus();
        expect(status.pendingTaskCount, 0);
        expect(status.completedTaskCount, 1);
        expect(status.failedTaskCount, 1);

        // 7. 验证完整操作日志
        expect(repository.actionLog.length, greaterThanOrEqualTo(4));
      });

      test('status stream updates on state changes', () async {
        final statusUpdates = <SyncStatusInfo>[];
        final subscription = repository.watchSyncStatus().listen((status) {
          statusUpdates.add(status);
        });

        // 执行操作并等待状态更新
        await createTaskUseCase.execute(
          CreateMamSyncTaskParams(
            conversationBareJid: 'user@example.com',
            rangeStartTime: DateTime.now().subtract(const Duration(days: 1)),
            rangeEndTime: DateTime.now(),
          ),
        );

        await Future.delayed(const Duration(milliseconds: 50));

        // 验证收到了状态更新
        expect(statusUpdates.isNotEmpty, isTrue);

        await subscription.cancel();
      });
    });
  });
}
