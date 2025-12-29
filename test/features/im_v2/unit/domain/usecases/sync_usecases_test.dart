/// 同步管理 UseCase 测试
///
/// Phase 7: 测试覆盖 - Phase 6 同步管理 UseCase
///
/// 测试范围：
/// - TriggerManualSyncUseCase: 触发手动同步
/// - CheckSyncStatusUseCase: 检查同步状态
/// - RequestConversationHistoryUseCase: 请求会话历史
/// - TriggerMamGapDetectionUseCase: 触发 Gap Detection
/// - CreateMamSyncTaskUseCase: 创建 MAM 同步任务
/// - ResumeMamSyncTaskUseCase: 恢复同步任务
/// - CancelMamSyncTaskUseCase: 取消同步任务
/// - SyncRosterUseCase: 同步 Roster
/// - StartBackgroundGapDetectionUseCase: 启动后台检测
/// - StopBackgroundGapDetectionUseCase: 停止后台检测
import 'dart:async';

import 'package:arise_edx/features/im_v2/domain/core/use_case.dart';
import 'package:arise_edx/features/im_v2/domain/repositories/sync_repository.dart';
import 'package:arise_edx/features/im_v2/domain/usecases/sync/sync_usecases.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mock SyncRepository for testing
class MockSyncRepository implements SyncRepository {
  bool shouldThrow = false;
  String? errorMessage;

  int triggerFullSyncCallCount = 0;
  bool lastForceFullSync = false;

  int requestHistoryCallCount = 0;
  String? lastHistoryJid;
  DateTime? lastBeforeTime;
  int? lastLimit;

  int createTaskCallCount = 0;
  int resumeTaskCallCount = 0;
  int cancelTaskCallCount = 0;

  bool _isGapDetectionRunning = false;
  int startGapDetectionCallCount = 0;
  int stopGapDetectionCallCount = 0;

  int syncRosterCallCount = 0;

  SyncStatusInfo _mockStatus = const SyncStatusInfo(
    isAnySyncInProgress: false,
    pendingTaskCount: 0,
    inProgressTaskCount: 0,
    failedTaskCount: 0,
    completedTaskCount: 0,
    isGapDetectionEnabled: false,
  );

  GapDetectionResult _mockGapResult = const GapDetectionResult(
    conversationsChecked: 10,
    gapsFound: 2,
    repairTasksCreated: 2,
    duration: Duration(seconds: 1),
  );

  RosterSyncResult _mockRosterResult = const RosterSyncResult(
    syncedCount: 50,
    addedCount: 5,
    updatedCount: 10,
    removedCount: 2,
    duration: Duration(seconds: 2),
  );

  void setMockStatus(SyncStatusInfo status) {
    _mockStatus = status;
  }

  void setMockGapResult(GapDetectionResult result) {
    _mockGapResult = result;
  }

  void setMockRosterResult(RosterSyncResult result) {
    _mockRosterResult = result;
  }

  void reset() {
    shouldThrow = false;
    errorMessage = null;
    triggerFullSyncCallCount = 0;
    lastForceFullSync = false;
    requestHistoryCallCount = 0;
    lastHistoryJid = null;
    lastBeforeTime = null;
    lastLimit = null;
    createTaskCallCount = 0;
    resumeTaskCallCount = 0;
    cancelTaskCallCount = 0;
    _isGapDetectionRunning = false;
    startGapDetectionCallCount = 0;
    stopGapDetectionCallCount = 0;
    syncRosterCallCount = 0;
  }

  @override
  Future<void> triggerFullSync({bool forceFullSync = false}) async {
    if (shouldThrow) {
      throw Exception(errorMessage ?? 'Mock error');
    }
    triggerFullSyncCallCount++;
    lastForceFullSync = forceFullSync;
  }

  @override
  Future<int> requestConversationHistory({
    required String conversationBareJid,
    DateTime? beforeTime,
    int? limit,
  }) async {
    if (shouldThrow) {
      throw Exception(errorMessage ?? 'Mock error');
    }
    requestHistoryCallCount++;
    lastHistoryJid = conversationBareJid;
    lastBeforeTime = beforeTime;
    lastLimit = limit;
    return 42; // Return mock task ID
  }

  @override
  Future<SyncStatusInfo> getSyncStatus() async {
    if (shouldThrow) {
      throw Exception(errorMessage ?? 'Mock error');
    }
    return _mockStatus;
  }

  @override
  Future<ConversationSyncMetaInfo?> getConversationSyncMeta(
    String conversationBareJid,
  ) async {
    return null;
  }

  @override
  Future<List<MamSyncTaskInfo>> getPendingTasks() async {
    return [];
  }

  @override
  Future<MamSyncTaskInfo?> getTaskForConversation(
    String conversationBareJid,
  ) async {
    return null;
  }

  @override
  Future<GapDetectionResult> triggerGapDetection() async {
    if (shouldThrow) {
      throw Exception(errorMessage ?? 'Mock error');
    }
    return _mockGapResult;
  }

  @override
  void startBackgroundGapDetection() {
    if (shouldThrow) {
      throw Exception(errorMessage ?? 'Mock error');
    }
    startGapDetectionCallCount++;
    _isGapDetectionRunning = true;
  }

  @override
  void stopBackgroundGapDetection() {
    if (shouldThrow) {
      throw Exception(errorMessage ?? 'Mock error');
    }
    stopGapDetectionCallCount++;
    _isGapDetectionRunning = false;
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
    if (shouldThrow) {
      throw Exception(errorMessage ?? 'Mock error');
    }
    createTaskCallCount++;
    return 123; // Return mock task ID
  }

  @override
  Future<void> resumeMamSyncTask(int taskId) async {
    if (shouldThrow) {
      throw Exception(errorMessage ?? 'Mock error');
    }
    resumeTaskCallCount++;
  }

  @override
  Future<int> cancelMamSyncTasks({
    int? taskId,
    String? conversationBareJid,
  }) async {
    if (shouldThrow) {
      throw Exception(errorMessage ?? 'Mock error');
    }
    cancelTaskCallCount++;
    return 1; // Return cancelled count
  }

  @override
  Future<RosterSyncResult> syncRoster({bool forceFullSync = false}) async {
    if (shouldThrow) {
      throw Exception(errorMessage ?? 'Mock error');
    }
    syncRosterCallCount++;
    return _mockRosterResult;
  }

  @override
  Future<DateTime?> getRosterLastSyncTime() async {
    return DateTime.now().subtract(const Duration(hours: 1));
  }

  @override
  Stream<SyncStatusInfo> watchSyncStatus() {
    return Stream.value(_mockStatus);
  }

  @override
  Stream<MamSyncTaskInfo?> watchTaskProgress(String conversationBareJid) {
    return const Stream.empty();
  }
}

void main() {
  group('TriggerManualSyncUseCase', () {
    late MockSyncRepository repository;
    late TriggerManualSyncUseCase useCase;

    setUp(() {
      repository = MockSyncRepository();
      useCase = TriggerManualSyncUseCase(repository);
    });

    test('triggers incremental sync by default', () async {
      final result = await useCase.execute(const TriggerSyncParams());

      expect(result.isSuccess, isTrue);
      expect(repository.triggerFullSyncCallCount, 1);
      expect(repository.lastForceFullSync, isFalse);
    });

    test('triggers full sync when forceFullSync is true', () async {
      final result = await useCase.execute(
        const TriggerSyncParams(forceFullSync: true),
      );

      expect(result.isSuccess, isTrue);
      expect(repository.lastForceFullSync, isTrue);
    });

    test('handles exception', () async {
      repository.shouldThrow = true;

      final result = await useCase.execute(const TriggerSyncParams());

      expect(result.isFailure, isTrue);
    });
  });

  group('TriggerSyncParams', () {
    test('incremental factory creates params with forceFullSync = false', () {
      final params = TriggerSyncParams.incremental();
      expect(params.forceFullSync, isFalse);
    });

    test('full factory creates params with forceFullSync = true', () {
      final params = TriggerSyncParams.full();
      expect(params.forceFullSync, isTrue);
    });
  });

  group('CheckSyncStatusUseCase', () {
    late MockSyncRepository repository;
    late CheckSyncStatusUseCase useCase;

    setUp(() {
      repository = MockSyncRepository();
      useCase = CheckSyncStatusUseCase(repository);
    });

    test('returns sync status successfully', () async {
      repository.setMockStatus(const SyncStatusInfo(
        isAnySyncInProgress: true,
        pendingTaskCount: 5,
        inProgressTaskCount: 2,
        failedTaskCount: 1,
        completedTaskCount: 10,
        isGapDetectionEnabled: true,
      ));

      final result = await useCase.execute(NoParams());

      expect(result.isSuccess, isTrue);
      result.onSuccess((status) {
        expect(status.isAnySyncInProgress, isTrue);
        expect(status.pendingTaskCount, 5);
        expect(status.inProgressTaskCount, 2);
        expect(status.failedTaskCount, 1);
        expect(status.completedTaskCount, 10);
        expect(status.isGapDetectionEnabled, isTrue);
        expect(status.totalTaskCount, 18);
        expect(status.isHealthy, isTrue);
      });
    });

    test('handles exception', () async {
      repository.shouldThrow = true;

      final result = await useCase.execute(NoParams());

      expect(result.isFailure, isTrue);
    });
  });

  group('RequestConversationHistoryUseCase', () {
    late MockSyncRepository repository;
    late RequestConversationHistoryUseCase useCase;

    setUp(() {
      repository = MockSyncRepository();
      useCase = RequestConversationHistoryUseCase(repository);
    });

    test('requests history and returns task ID', () async {
      final result = await useCase.execute(
        const RequestHistoryParams(
          conversationBareJid: 'room@conference.example.com',
        ),
      );

      expect(result.isSuccess, isTrue);
      result.onSuccess((taskId) {
        expect(taskId, 42);
      });
      expect(repository.requestHistoryCallCount, 1);
      expect(repository.lastHistoryJid, 'room@conference.example.com');
    });

    test('passes beforeTime and limit parameters', () async {
      final beforeTime = DateTime(2024, 6, 1);

      await useCase.execute(
        RequestHistoryParams(
          conversationBareJid: 'user@example.com',
          beforeTime: beforeTime,
          limit: 100,
        ),
      );

      expect(repository.lastBeforeTime, beforeTime);
      expect(repository.lastLimit, 100);
    });

    test('handles exception', () async {
      repository.shouldThrow = true;

      final result = await useCase.execute(
        const RequestHistoryParams(
          conversationBareJid: 'user@example.com',
        ),
      );

      expect(result.isFailure, isTrue);
    });
  });

  group('RequestHistoryParams', () {
    test('latest factory creates params without beforeTime', () {
      final params = RequestHistoryParams.latest(
        conversationBareJid: 'user@example.com',
        limit: 50,
      );

      expect(params.conversationBareJid, 'user@example.com');
      expect(params.beforeTime, isNull);
      expect(params.limit, 50);
    });

    test('before factory creates params with beforeTime', () {
      final beforeTime = DateTime(2024, 1, 1);
      final params = RequestHistoryParams.before(
        conversationBareJid: 'user@example.com',
        beforeTime: beforeTime,
        limit: 30,
      );

      expect(params.conversationBareJid, 'user@example.com');
      expect(params.beforeTime, beforeTime);
      expect(params.limit, 30);
    });
  });

  group('TriggerMamGapDetectionUseCase', () {
    late MockSyncRepository repository;
    late TriggerMamGapDetectionUseCase useCase;

    setUp(() {
      repository = MockSyncRepository();
      useCase = TriggerMamGapDetectionUseCase(repository);
    });

    test('triggers gap detection and returns result', () async {
      repository.setMockGapResult(const GapDetectionResult(
        conversationsChecked: 15,
        gapsFound: 3,
        repairTasksCreated: 3,
        duration: Duration(milliseconds: 500),
      ));

      final result = await useCase.execute(NoParams());

      expect(result.isSuccess, isTrue);
      result.onSuccess((detection) {
        expect(detection.conversationsChecked, 15);
        expect(detection.gapsFound, 3);
        expect(detection.repairTasksCreated, 3);
        expect(detection.hasGaps, isTrue);
      });
    });

    test('handles exception', () async {
      repository.shouldThrow = true;

      final result = await useCase.execute(NoParams());

      expect(result.isFailure, isTrue);
    });
  });

  group('CreateMamSyncTaskUseCase', () {
    late MockSyncRepository repository;
    late CreateMamSyncTaskUseCase useCase;

    setUp(() {
      repository = MockSyncRepository();
      useCase = CreateMamSyncTaskUseCase(repository);
    });

    test('creates task and returns task ID', () async {
      final result = await useCase.execute(
        CreateMamSyncTaskParams(
          conversationBareJid: 'room@conference.example.com',
          rangeStartTime: DateTime(2024, 1, 1),
          rangeEndTime: DateTime(2024, 1, 31),
        ),
      );

      expect(result.isSuccess, isTrue);
      result.onSuccess((taskId) {
        expect(taskId, 123);
      });
      expect(repository.createTaskCallCount, 1);
    });

    test('returns failure when endTime is before startTime', () async {
      final result = await useCase.execute(
        CreateMamSyncTaskParams(
          conversationBareJid: 'room@conference.example.com',
          rangeStartTime: DateTime(2024, 1, 31),
          rangeEndTime: DateTime(2024, 1, 1), // Before start
        ),
      );

      expect(result.isFailure, isTrue);
      expect(repository.createTaskCallCount, 0);
    });

    test('handles exception', () async {
      repository.shouldThrow = true;

      final result = await useCase.execute(
        CreateMamSyncTaskParams(
          conversationBareJid: 'room@conference.example.com',
          rangeStartTime: DateTime(2024, 1, 1),
          rangeEndTime: DateTime(2024, 1, 31),
        ),
      );

      expect(result.isFailure, isTrue);
    });
  });

  group('CreateMamSyncTaskParams', () {
    test('pastDays factory creates correct time range', () {
      final params = CreateMamSyncTaskParams.pastDays(
        conversationBareJid: 'user@example.com',
        days: 7,
      );

      expect(params.conversationBareJid, 'user@example.com');
      expect(params.rangeEndTime.difference(params.rangeStartTime).inDays, 7);
    });

    test('month factory creates correct time range', () {
      final params = CreateMamSyncTaskParams.month(
        conversationBareJid: 'user@example.com',
        year: 2024,
        month: 6,
      );

      expect(params.conversationBareJid, 'user@example.com');
      expect(params.rangeStartTime, DateTime(2024, 6, 1));
      // End of June
      expect(params.rangeEndTime.month, 6);
      expect(params.rangeEndTime.day, 30);
    });
  });

  group('ResumeMamSyncTaskUseCase', () {
    late MockSyncRepository repository;
    late ResumeMamSyncTaskUseCase useCase;

    setUp(() {
      repository = MockSyncRepository();
      useCase = ResumeMamSyncTaskUseCase(repository);
    });

    test('resumes task successfully', () async {
      final result = await useCase.execute(
        const ResumeMamSyncTaskParams(taskId: 123),
      );

      expect(result.isSuccess, isTrue);
      expect(repository.resumeTaskCallCount, 1);
    });

    test('handles exception', () async {
      repository.shouldThrow = true;

      final result = await useCase.execute(
        const ResumeMamSyncTaskParams(taskId: 123),
      );

      expect(result.isFailure, isTrue);
    });
  });

  group('CancelMamSyncTaskUseCase', () {
    late MockSyncRepository repository;
    late CancelMamSyncTaskUseCase useCase;

    setUp(() {
      repository = MockSyncRepository();
      useCase = CancelMamSyncTaskUseCase(repository);
    });

    test('cancels task by ID', () async {
      final result = await useCase.execute(
        CancelMamSyncTaskParams.byTaskId(taskId: 123),
      );

      expect(result.isSuccess, isTrue);
      expect(repository.cancelTaskCallCount, 1);
    });

    test('cancels tasks by conversation', () async {
      final result = await useCase.execute(
        CancelMamSyncTaskParams.byConversation(
          conversationBareJid: 'user@example.com',
        ),
      );

      expect(result.isSuccess, isTrue);
      expect(repository.cancelTaskCallCount, 1);
    });

    test('cancels all tasks', () async {
      final result = await useCase.execute(
        CancelMamSyncTaskParams.all(),
      );

      expect(result.isSuccess, isTrue);
      expect(repository.cancelTaskCallCount, 1);
    });

    test('handles exception', () async {
      repository.shouldThrow = true;

      final result = await useCase.execute(
        CancelMamSyncTaskParams.byTaskId(taskId: 123),
      );

      expect(result.isFailure, isTrue);
    });
  });

  group('CancelMamSyncTaskParams', () {
    test('byTaskId factory creates params with taskId', () {
      final params = CancelMamSyncTaskParams.byTaskId(taskId: 42);
      expect(params.taskId, 42);
      expect(params.conversationBareJid, isNull);
    });

    test('byConversation factory creates params with conversationBareJid', () {
      final params = CancelMamSyncTaskParams.byConversation(
        conversationBareJid: 'user@example.com',
      );
      expect(params.taskId, isNull);
      expect(params.conversationBareJid, 'user@example.com');
    });

    test('all factory creates empty params', () {
      final params = CancelMamSyncTaskParams.all();
      expect(params.taskId, isNull);
      expect(params.conversationBareJid, isNull);
    });
  });

  group('SyncRosterUseCase', () {
    late MockSyncRepository repository;
    late SyncRosterUseCase useCase;

    setUp(() {
      repository = MockSyncRepository();
      useCase = SyncRosterUseCase(repository);
    });

    test('syncs roster and returns result', () async {
      repository.setMockRosterResult(const RosterSyncResult(
        syncedCount: 100,
        addedCount: 10,
        updatedCount: 20,
        removedCount: 5,
        duration: Duration(seconds: 3),
      ));

      final result = await useCase.execute(const SyncRosterParams());

      expect(result.isSuccess, isTrue);
      result.onSuccess((rosterResult) {
        expect(rosterResult.syncedCount, 100);
        expect(rosterResult.addedCount, 10);
        expect(rosterResult.updatedCount, 20);
        expect(rosterResult.removedCount, 5);
      });
      expect(repository.syncRosterCallCount, 1);
    });

    test('handles exception', () async {
      repository.shouldThrow = true;

      final result = await useCase.execute(const SyncRosterParams());

      expect(result.isFailure, isTrue);
    });
  });

  group('SyncRosterParams', () {
    test('incremental factory creates params with forceFullSync = false', () {
      final params = SyncRosterParams.incremental();
      expect(params.forceFullSync, isFalse);
    });

    test('full factory creates params with forceFullSync = true', () {
      final params = SyncRosterParams.full();
      expect(params.forceFullSync, isTrue);
    });
  });

  group('StartBackgroundGapDetectionUseCase', () {
    late MockSyncRepository repository;
    late StartBackgroundGapDetectionUseCase useCase;

    setUp(() {
      repository = MockSyncRepository();
      useCase = StartBackgroundGapDetectionUseCase(repository);
    });

    test('starts background gap detection', () async {
      final result = await useCase.execute(NoParams());

      expect(result.isSuccess, isTrue);
      expect(repository.startGapDetectionCallCount, 1);
      expect(repository.isGapDetectionRunning, isTrue);
    });

    test('handles exception', () async {
      repository.shouldThrow = true;

      final result = await useCase.execute(NoParams());

      expect(result.isFailure, isTrue);
    });
  });

  group('StopBackgroundGapDetectionUseCase', () {
    late MockSyncRepository repository;
    late StopBackgroundGapDetectionUseCase useCase;

    setUp(() {
      repository = MockSyncRepository();
      useCase = StopBackgroundGapDetectionUseCase(repository);
    });

    test('stops background gap detection', () async {
      // First start it
      repository.startBackgroundGapDetection();
      expect(repository.isGapDetectionRunning, isTrue);

      // Then stop
      final result = await useCase.execute(NoParams());

      expect(result.isSuccess, isTrue);
      expect(repository.stopGapDetectionCallCount, 1);
      expect(repository.isGapDetectionRunning, isFalse);
    });

    test('handles exception', () async {
      repository.shouldThrow = true;

      final result = await useCase.execute(NoParams());

      expect(result.isFailure, isTrue);
    });
  });

  group('SyncStatusInfo', () {
    test('totalTaskCount calculates correctly', () {
      const status = SyncStatusInfo(
        isAnySyncInProgress: false,
        pendingTaskCount: 2,
        inProgressTaskCount: 3,
        failedTaskCount: 1,
        completedTaskCount: 10,
        isGapDetectionEnabled: false,
      );

      expect(status.totalTaskCount, 16);
    });

    test('isHealthy returns true when failedTaskCount < 5', () {
      const status = SyncStatusInfo(
        isAnySyncInProgress: false,
        pendingTaskCount: 0,
        inProgressTaskCount: 0,
        failedTaskCount: 4,
        completedTaskCount: 0,
        isGapDetectionEnabled: false,
      );

      expect(status.isHealthy, isTrue);
    });

    test('isHealthy returns false when failedTaskCount >= 5', () {
      const status = SyncStatusInfo(
        isAnySyncInProgress: false,
        pendingTaskCount: 0,
        inProgressTaskCount: 0,
        failedTaskCount: 5,
        completedTaskCount: 0,
        isGapDetectionEnabled: false,
      );

      expect(status.isHealthy, isFalse);
    });
  });

  group('GapDetectionResult', () {
    test('hasGaps returns true when gapsFound > 0', () {
      const result = GapDetectionResult(
        conversationsChecked: 10,
        gapsFound: 3,
        repairTasksCreated: 3,
        duration: Duration(seconds: 1),
      );

      expect(result.hasGaps, isTrue);
    });

    test('hasGaps returns false when gapsFound == 0', () {
      const result = GapDetectionResult(
        conversationsChecked: 10,
        gapsFound: 0,
        repairTasksCreated: 0,
        duration: Duration(seconds: 1),
      );

      expect(result.hasGaps, isFalse);
    });
  });

  group('MamSyncTaskInfo', () {
    test('isInProgress returns true for pending status', () {
      const task = MamSyncTaskInfo(
        id: 1,
        conversationBareJid: 'user@example.com',
        status: SyncTaskStatus.pending,
        syncedCount: 0,
      );

      expect(task.isInProgress, isTrue);
      expect(task.isCompleted, isFalse);
      expect(task.isFailed, isFalse);
    });

    test('isInProgress returns true for inProgress status', () {
      const task = MamSyncTaskInfo(
        id: 1,
        conversationBareJid: 'user@example.com',
        status: SyncTaskStatus.inProgress,
        syncedCount: 50,
      );

      expect(task.isInProgress, isTrue);
    });

    test('isCompleted returns true for completed status', () {
      const task = MamSyncTaskInfo(
        id: 1,
        conversationBareJid: 'user@example.com',
        status: SyncTaskStatus.completed,
        syncedCount: 100,
      );

      expect(task.isCompleted, isTrue);
      expect(task.isInProgress, isFalse);
    });

    test('isFailed returns true for failed status', () {
      const task = MamSyncTaskInfo(
        id: 1,
        conversationBareJid: 'user@example.com',
        status: SyncTaskStatus.failed,
        syncedCount: 50,
        errorMessage: 'Connection lost',
      );

      expect(task.isFailed, isTrue);
      expect(task.isInProgress, isFalse);
    });
  });

  group('ConversationSyncMetaInfo', () {
    test('needsSync returns true when lastSyncedUntil is null', () {
      const meta = ConversationSyncMetaInfo(
        conversationBareJid: 'user@example.com',
      );

      expect(meta.needsSync, isTrue);
    });

    test('needsSync returns true when last sync was > 5 minutes ago', () {
      final meta = ConversationSyncMetaInfo(
        conversationBareJid: 'user@example.com',
        lastSyncedUntil: DateTime.now().subtract(const Duration(minutes: 10)),
      );

      expect(meta.needsSync, isTrue);
    });

    test('needsSync returns false when last sync was < 5 minutes ago', () {
      final meta = ConversationSyncMetaInfo(
        conversationBareJid: 'user@example.com',
        lastSyncedUntil: DateTime.now().subtract(const Duration(minutes: 2)),
      );

      expect(meta.needsSync, isFalse);
    });
  });
}
