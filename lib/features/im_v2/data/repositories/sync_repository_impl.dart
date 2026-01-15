/// Sync Repository Implementation
///
/// SyncRepository 接口的具体实现
///
/// 职责：
/// - 实现 Domain 层定义的同步管理契约
/// - 协调 MamManager 和 DataSyncOrchestrator
/// - 提供统一的同步任务管理接口
///
/// 架构位置：
/// ```
/// Domain 层                          Data 层
/// ┌──────────────────┐              ┌────────────────────────────────┐
/// │SyncRepository    │◄──implements──│ SyncRepositoryImpl             │
/// │   (interface)    │              │   ├─ MamSyncTasksDao (任务)     │
/// │                  │              │   ├─ DataSyncOrchestrator (启动)│
/// │                  │              │   └─ ConversationSyncMetaDao   │
/// └──────────────────┘              └────────────────────────────────┘
/// ```
///
/// v3.0: 已迁移到 DataSyncOrchestrator（新架构）
library;

import 'dart:async';

import '../../core/logging/im_logger.dart';
import '../../domain/repositories/sync_repository.dart';
import '../features/sync/data_sync_orchestrator.dart';
import '../infrastructure/database/daos/mam_sync_tasks_dao.dart';
import '../infrastructure/database/daos/conversation_sync_meta_dao.dart';
import '../infrastructure/database/daos/roster_dao.dart';

/// 同步管理仓库实现
class SyncRepositoryImpl implements SyncRepository {
  final DataSyncOrchestrator _dataSyncOrchestrator;
  final MamSyncTasksDao _tasksDao;
  final ConversationSyncMetaDao _syncMetaDao;
  final RosterDao _rosterDao;

  /// 同步状态流控制器
  final StreamController<SyncStatusInfo> _statusController =
      StreamController<SyncStatusInfo>.broadcast();

  /// Gap Detection 定时器
  Timer? _gapDetectionTimer;
  bool _isGapDetectionRunning = false;

  /// 上次 Roster 同步时间（内存缓存）
  DateTime? _lastRosterSyncTime;

  SyncRepositoryImpl({
    required DataSyncOrchestrator dataSyncOrchestrator,
    required MamSyncTasksDao tasksDao,
    required ConversationSyncMetaDao syncMetaDao,
    required RosterDao rosterDao,
  })  : _dataSyncOrchestrator = dataSyncOrchestrator,
        _tasksDao = tasksDao,
        _syncMetaDao = syncMetaDao,
        _rosterDao = rosterDao;

  // ===========================================================================
  // 手动同步触发
  // ===========================================================================

  @override
  Future<void> triggerFullSync({bool forceFullSync = false}) async {
    imLog('触发全量同步 (force=$forceFullSync)', tag: 'SyncRepo');
    await _dataSyncOrchestrator.startSync();
    _emitStatusUpdate();
  }

  @override
  Future<int> requestConversationHistory({
    required String conversationBareJid,
    DateTime? beforeTime,
    int? limit,
  }) async {
    imLog(
      '请求会话历史 - $conversationBareJid (before=$beforeTime, limit=$limit)',
      tag: 'SyncRepo',
    );

    // 创建 MAM 同步任务
    final now = DateTime.now();
    final rangeEnd = beforeTime ?? now;
    final rangeStart = rangeEnd.subtract(const Duration(days: 30)); // 默认30天

    final taskId = await createMamSyncTask(
      conversationBareJid: conversationBareJid,
      rangeStartTime: rangeStart,
      rangeEndTime: rangeEnd,
      isForward: false, // 反向分页（从新到旧）
    );

    return taskId;
  }

  // ===========================================================================
  // 同步状态查询
  // ===========================================================================

  @override
  Future<SyncStatusInfo> getSyncStatus() async {
    // 使用 getTaskStats() 获取统计信息
    final stats = await _tasksDao.getTaskStats();

    final pendingCount = stats['pending'] ?? 0;
    final inProgressCount = stats['in_progress'] ?? 0;
    final failedCount = stats['failed'] ?? 0;
    final completedCount = stats['completed'] ?? 0;

    return SyncStatusInfo(
      isAnySyncInProgress: inProgressCount > 0 || pendingCount > 0,
      pendingTaskCount: pendingCount,
      inProgressTaskCount: inProgressCount,
      failedTaskCount: failedCount,
      completedTaskCount: completedCount,
      isGapDetectionEnabled: _isGapDetectionRunning,
      lastFullSyncTime: null, // TODO: 持久化全量同步时间
      rosterLastSyncTime: _lastRosterSyncTime,
    );
  }

  @override
  Future<ConversationSyncMetaInfo?> getConversationSyncMeta(
    String conversationBareJid,
  ) async {
    final meta = await _syncMetaDao.get(conversationBareJid);
    if (meta == null) return null;

    // 检查是否有进行中的任务
    final task = await _tasksDao.getPendingTask(conversationBareJid);
    final isInProgress = task != null;

    return ConversationSyncMetaInfo(
      conversationBareJid: conversationBareJid,
      lastSyncedUntil: meta.lastSyncedUntil,
      lastOnlineStanzaId: meta.lastOnlineStanzaId,
      lastOnlineTimestamp: meta.lastOnlineTimestamp,
      isSyncInProgress: isInProgress || meta.isSyncInProgress,
      currentSyncedCount: meta.currentSyncedCount ?? 0,
    );
  }

  @override
  Future<List<MamSyncTaskInfo>> getPendingTasks() async {
    final tasks = await _tasksDao.getAllPendingTasks();
    return tasks.map(_mapTaskToInfo).toList();
  }

  @override
  Future<MamSyncTaskInfo?> getTaskForConversation(
    String conversationBareJid,
  ) async {
    final task = await _tasksDao.getPendingTask(conversationBareJid);
    if (task == null) return null;
    return _mapTaskToInfo(task);
  }

  // ===========================================================================
  // MAM Gap Detection
  // ===========================================================================

  @override
  Future<GapDetectionResult> triggerGapDetection() async {
    imLog('触发 Gap Detection', tag: 'SyncRepo');
    final stopwatch = Stopwatch()..start();

    // 获取所有启用同步的会话元信息
    final allMetas = await _syncMetaDao.getAllEnabled();
    final gaps = <ConversationGapInfo>[];
    int repairTasksCreated = 0;

    for (final meta in allMetas) {
      // 检查是否有 Gap（lastOnlineStanzaId 存在且与当前位置不匹配）
      if (meta.lastOnlineStanzaId != null && meta.lastSyncedUntil != null) {
        // Gap Detection 简化逻辑：
        // 如果 lastOnlineTimestamp 比 lastSyncedUntil 新，说明可能有 Gap
        final hasGap = meta.lastOnlineTimestamp != null &&
            meta.lastOnlineTimestamp!.isAfter(meta.lastSyncedUntil!);

        if (hasGap) {
          gaps.add(ConversationGapInfo(
            conversationBareJid: meta.conversationBareJid,
            gapStartStanzaId: meta.lastOnlineStanzaId,
            gapEndStanzaId: null, // 待确定
          ));

          // 创建修复任务
          await createMamSyncTask(
            conversationBareJid: meta.conversationBareJid,
            rangeStartTime:
                meta.lastSyncedUntil ?? DateTime.now().subtract(
                  const Duration(days: 7),
                ),
            rangeEndTime: meta.lastOnlineTimestamp ?? DateTime.now(),
            isForward: true, // Gap 修复使用正向分页
          );
          repairTasksCreated++;
        }
      }
    }

    stopwatch.stop();

    imLog(
      'Gap Detection 完成: 检查 ${allMetas.length} 个会话, 发现 ${gaps.length} 个 Gap',
      tag: 'SyncRepo',
    );

    return GapDetectionResult(
      conversationsChecked: allMetas.length,
      gapsFound: gaps.length,
      repairTasksCreated: repairTasksCreated,
      duration: stopwatch.elapsed,
      gaps: gaps,
    );
  }

  @override
  void startBackgroundGapDetection() {
    if (_isGapDetectionRunning) {
      imLog('后台 Gap Detection 已在运行', tag: 'SyncRepo');
      return;
    }

    _isGapDetectionRunning = true;
    imLog('启动后台 Gap Detection', tag: 'SyncRepo');

    // 每 5 分钟执行一次
    _gapDetectionTimer = Timer.periodic(
      const Duration(minutes: 5),
      (_) async {
        try {
          await triggerGapDetection();
        } catch (e) {
          imLogError('后台 Gap Detection 失败', tag: 'SyncRepo', error: e);
        }
      },
    );

    _emitStatusUpdate();
  }

  @override
  void stopBackgroundGapDetection() {
    if (!_isGapDetectionRunning) return;

    _isGapDetectionRunning = false;
    _gapDetectionTimer?.cancel();
    _gapDetectionTimer = null;
    imLog('停止后台 Gap Detection', tag: 'SyncRepo');

    _emitStatusUpdate();
  }

  @override
  bool get isGapDetectionRunning => _isGapDetectionRunning;

  // ===========================================================================
  // MAM 同步任务管理
  // ===========================================================================

  @override
  Future<int> createMamSyncTask({
    required String conversationBareJid,
    required DateTime rangeStartTime,
    required DateTime rangeEndTime,
    bool isForward = false,
  }) async {
    // 🔧 智能去重：避免创建重复或冲突的任务
    final existingTask = await _tasksDao.getPendingTask(conversationBareJid);
    if (existingTask != null) {
      final existingIsForward = existingTask.isForward ?? false;
      final existingStatus = existingTask.status;

      // Case 1: 有 in_progress 任务 - 正在执行，不创建新任务
      if (existingStatus == 'in_progress') {
        imLog(
          '⏭️ 跳过: 已有执行中的任务 - $conversationBareJid (taskId=${existingTask.id})',
          tag: 'SyncRepo',
        );
        return existingTask.id;
      }

      // Case 2: pending 任务，方向相同，时间范围接近（5秒内）- 视为重复请求
      if (existingStatus == 'pending' && existingIsForward == isForward) {
        final existingEnd = existingTask.rangeEndTime;
        if (existingEnd != null) {
          final timeDiff = (rangeEndTime.difference(existingEnd)).abs();
          if (timeDiff.inSeconds < 5) {
            imLog(
              '⏭️ 跳过: 已有相似的 pending 任务 - $conversationBareJid (taskId=${existingTask.id})',
              tag: 'SyncRepo',
            );
            // 触发执行（可能任务创建了但未执行）
            _dataSyncOrchestrator.triggerMamTaskExecution();
            return existingTask.id;
          }
        }
      }

      // Case 3: 其他情况（不同方向、不同时间范围）- 创建新任务
      imLog(
        '📝 创建新任务: 与现有任务不同 (existing: id=${existingTask.id}, forward=$existingIsForward, status=$existingStatus)',
        tag: 'SyncRepo',
      );
    }

    imLog(
      '创建 MAM 同步任务 - $conversationBareJid [$rangeStartTime - $rangeEndTime] forward=$isForward',
      tag: 'SyncRepo',
    );

    final taskId = await _tasksDao.createTask(
      conversationBareJid: conversationBareJid,
      rangeStartTime: rangeStartTime,
      rangeEndTime: rangeEndTime,
      isForward: isForward,
    );

    _emitStatusUpdate();

    // 🔧 修复：创建任务后立即触发执行
    _dataSyncOrchestrator.triggerMamTaskExecution();

    return taskId;
  }

  @override
  Future<void> resumeMamSyncTask(int taskId) async {
    imLog('恢复 MAM 同步任务 - $taskId', tag: 'SyncRepo');
    // 重置任务状态为 pending，让 MamManager 重新拾取
    await _tasksDao.resetTaskForRetry(taskId);
    _emitStatusUpdate();
  }

  @override
  Future<int> cancelMamSyncTasks({
    int? taskId,
    String? conversationBareJid,
  }) async {
    int cancelledCount = 0;

    if (taskId != null) {
      // 取消单个任务
      await _tasksDao.updateStatus(taskId, MamSyncTaskStatus.failed,
          errorMessage: 'Cancelled by user');
      cancelledCount = 1;
    } else if (conversationBareJid != null) {
      // 取消会话的所有任务
      cancelledCount =
          await _tasksDao.cancelAllForConversation(conversationBareJid);
    } else {
      // 取消所有待处理任务
      final pendingTasks = await _tasksDao.getAllPendingTasks();
      for (final task in pendingTasks) {
        await _tasksDao.updateStatus(task.id, MamSyncTaskStatus.failed,
            errorMessage: 'Cancelled by user');
        cancelledCount++;
      }
    }

    imLog('取消 MAM 同步任务: $cancelledCount 个', tag: 'SyncRepo');
    _emitStatusUpdate();
    return cancelledCount;
  }

  // ===========================================================================
  // Roster 同步
  // ===========================================================================

  @override
  Future<RosterSyncResult> syncRoster({bool forceFullSync = false}) async {
    imLog('同步 Roster (force=$forceFullSync)', tag: 'SyncRepo');
    final stopwatch = Stopwatch()..start();

    // 获取同步前的联系人数量
    final beforeCount = await _rosterDao.getCount();

    // v3.0: 触发全量同步（通过 DataSyncOrchestrator）
    await _dataSyncOrchestrator.startSync();

    // 获取同步后的联系人数量
    final afterCount = await _rosterDao.getCount();

    stopwatch.stop();
    _lastRosterSyncTime = DateTime.now();

    final result = RosterSyncResult(
      syncedCount: afterCount,
      addedCount: afterCount > beforeCount ? afterCount - beforeCount : 0,
      updatedCount: 0, // 无法精确统计
      removedCount: beforeCount > afterCount ? beforeCount - afterCount : 0,
      duration: stopwatch.elapsed,
    );

    imLogSuccess(
      'Roster 同步完成: ${result.syncedCount} 个联系人',
      tag: 'SyncRepo',
    );

    _emitStatusUpdate();
    return result;
  }

  @override
  Future<DateTime?> getRosterLastSyncTime() async {
    return _lastRosterSyncTime;
  }

  // ===========================================================================
  // 监听
  // ===========================================================================

  @override
  Stream<SyncStatusInfo> watchSyncStatus() {
    return _statusController.stream;
  }

  @override
  Stream<MamSyncTaskInfo?> watchTaskProgress(String conversationBareJid) {
    // 返回周期性轮询的 Stream
    return Stream.periodic(const Duration(seconds: 1)).asyncMap((_) async {
      return await getTaskForConversation(conversationBareJid);
    });
  }

  // ===========================================================================
  // 私有方法
  // ===========================================================================

  /// 发送状态更新
  void _emitStatusUpdate() async {
    final status = await getSyncStatus();
    _statusController.add(status);
  }

  /// 将 DAO 任务转换为 Domain 任务信息
  MamSyncTaskInfo _mapTaskToInfo(dynamic task) {
    return MamSyncTaskInfo(
      id: task.id as int,
      conversationBareJid: task.conversationBareJid as String,
      status: _mapTaskStatus(task.status as String),
      syncedCount: (task.syncedCount as int?) ?? 0,
      totalCount: task.maxCount as int?,
      progress: _calculateProgress(task),
      startTime: task.rangeStartTime as DateTime?,
      endTime: task.rangeEndTime as DateTime?,
      errorMessage: task.errorMessage as String?,
      isForward: (task.isForward as bool?) ?? false,
      currentCursor: task.currentCursor as String?,
    );
  }

  /// 映射任务状态
  SyncTaskStatus _mapTaskStatus(String status) {
    switch (status) {
      case 'pending':
        return SyncTaskStatus.pending;
      case 'in_progress':
        return SyncTaskStatus.inProgress;
      case 'completed':
        return SyncTaskStatus.completed;
      case 'failed':
      default:
        return SyncTaskStatus.failed;
    }
  }

  /// 计算同步进度
  double _calculateProgress(dynamic task) {
    final maxCount = task.maxCount as int?;
    final syncedCount = (task.syncedCount as int?) ?? 0;

    if (maxCount == null || maxCount == 0) {
      return 0.0;
    }
    return syncedCount / maxCount;
  }

  /// 释放资源
  void dispose() {
    stopBackgroundGapDetection();
    _statusController.close();
  }
}
