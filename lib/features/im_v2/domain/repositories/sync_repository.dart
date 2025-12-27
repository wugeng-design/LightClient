/// 同步管理 Repository 接口
///
/// Phase 6: 同步管理 UseCase
///
/// 职责：
/// - 定义数据同步操作契约
/// - MAM (Message Archive Management) 同步管理
/// - Roster (联系人) 同步管理
/// - 同步任务状态查询
///
/// 架构位置：
/// ```
/// UseCase → SyncRepository (interface) ← DataSyncCoordinator + MamSyncManager
/// ```
library;

/// MAM 同步任务信息
///
/// 封装同步任务的状态和进度信息
class MamSyncTaskInfo {
  /// 任务 ID
  final int id;

  /// 会话 JID
  final String conversationBareJid;

  /// 任务状态
  final SyncTaskStatus status;

  /// 已同步消息数
  final int syncedCount;

  /// 总消息数（如果已知）
  final int? totalCount;

  /// 同步进度 (0.0 - 1.0)
  final double progress;

  /// 开始时间
  final DateTime? startTime;

  /// 结束时间
  final DateTime? endTime;

  /// 错误信息（失败时）
  final String? errorMessage;

  /// 是否为正向分页（从旧到新）
  final bool isForward;

  /// 当前游标位置
  final String? currentCursor;

  const MamSyncTaskInfo({
    required this.id,
    required this.conversationBareJid,
    required this.status,
    required this.syncedCount,
    this.totalCount,
    this.progress = 0.0,
    this.startTime,
    this.endTime,
    this.errorMessage,
    this.isForward = false,
    this.currentCursor,
  });

  /// 是否正在进行
  bool get isInProgress =>
      status == SyncTaskStatus.pending || status == SyncTaskStatus.inProgress;

  /// 是否已完成
  bool get isCompleted => status == SyncTaskStatus.completed;

  /// 是否失败
  bool get isFailed => status == SyncTaskStatus.failed;
}

/// 同步任务状态
enum SyncTaskStatus {
  /// 待处理
  pending,

  /// 进行中
  inProgress,

  /// 已完成
  completed,

  /// 失败
  failed,
}

/// 会话同步元信息
///
/// 记录会话的同步状态和进度
class ConversationSyncMetaInfo {
  /// 会话 JID
  final String conversationBareJid;

  /// 最后同步时间
  final DateTime? lastSyncedUntil;

  /// 最后在线 stanzaId（用于 Gap Detection）
  final String? lastOnlineStanzaId;

  /// 最后在线时间戳
  final DateTime? lastOnlineTimestamp;

  /// 是否正在同步
  final bool isSyncInProgress;

  /// 当前同步进度
  final int currentSyncedCount;

  const ConversationSyncMetaInfo({
    required this.conversationBareJid,
    this.lastSyncedUntil,
    this.lastOnlineStanzaId,
    this.lastOnlineTimestamp,
    this.isSyncInProgress = false,
    this.currentSyncedCount = 0,
  });

  /// 是否需要同步（超过 5 分钟未同步）
  bool get needsSync {
    if (lastSyncedUntil == null) return true;
    final age = DateTime.now().difference(lastSyncedUntil!);
    return age.inMinutes > 5;
  }
}

/// 整体同步状态信息
class SyncStatusInfo {
  /// 是否正在进行任何同步
  final bool isAnySyncInProgress;

  /// 待处理任务数
  final int pendingTaskCount;

  /// 进行中任务数
  final int inProgressTaskCount;

  /// 失败任务数
  final int failedTaskCount;

  /// 已完成任务数
  final int completedTaskCount;

  /// Gap Detection 是否启用
  final bool isGapDetectionEnabled;

  /// 最后一次完整同步时间
  final DateTime? lastFullSyncTime;

  /// Roster 最后同步时间
  final DateTime? rosterLastSyncTime;

  const SyncStatusInfo({
    required this.isAnySyncInProgress,
    required this.pendingTaskCount,
    required this.inProgressTaskCount,
    required this.failedTaskCount,
    required this.completedTaskCount,
    required this.isGapDetectionEnabled,
    this.lastFullSyncTime,
    this.rosterLastSyncTime,
  });

  /// 总任务数
  int get totalTaskCount =>
      pendingTaskCount +
      inProgressTaskCount +
      failedTaskCount +
      completedTaskCount;

  /// 是否健康（无大量失败任务）
  bool get isHealthy => failedTaskCount < 5;
}

/// Gap Detection 结果
class GapDetectionResult {
  /// 检测的会话数
  final int conversationsChecked;

  /// 发现的 Gap 数
  final int gapsFound;

  /// 创建的修复任务数
  final int repairTasksCreated;

  /// 检测耗时
  final Duration duration;

  /// 各会话的 Gap 详情
  final List<ConversationGapInfo> gaps;

  const GapDetectionResult({
    required this.conversationsChecked,
    required this.gapsFound,
    required this.repairTasksCreated,
    required this.duration,
    this.gaps = const [],
  });

  /// 是否发现 Gap
  bool get hasGaps => gapsFound > 0;
}

/// 会话 Gap 信息
class ConversationGapInfo {
  /// 会话 JID
  final String conversationBareJid;

  /// Gap 起始 stanzaId
  final String? gapStartStanzaId;

  /// Gap 结束 stanzaId
  final String? gapEndStanzaId;

  /// 预估缺失消息数
  final int? estimatedMissingCount;

  const ConversationGapInfo({
    required this.conversationBareJid,
    this.gapStartStanzaId,
    this.gapEndStanzaId,
    this.estimatedMissingCount,
  });
}

/// Roster 同步结果
class RosterSyncResult {
  /// 同步的联系人数量
  final int syncedCount;

  /// 新增联系人数量
  final int addedCount;

  /// 更新联系人数量
  final int updatedCount;

  /// 删除联系人数量
  final int removedCount;

  /// 同步耗时
  final Duration duration;

  const RosterSyncResult({
    required this.syncedCount,
    required this.addedCount,
    required this.updatedCount,
    required this.removedCount,
    required this.duration,
  });
}

/// 同步管理 Repository 接口
///
/// 提供数据同步的管理和控制功能。
abstract class SyncRepository {
  // ===========================================================================
  // 手动同步触发
  // ===========================================================================

  /// 触发手动全量同步
  ///
  /// 启动完整的数据同步流程：
  /// 1. Roster 同步
  /// 2. Bookmarks 同步
  /// 3. MAM 同步（所有会话）
  ///
  /// [forceFullSync] 是否强制全量同步（忽略增量标记）
  Future<void> triggerFullSync({bool forceFullSync = false});

  /// 请求特定会话的历史消息
  ///
  /// [conversationBareJid] 会话 JID
  /// [beforeTime] 可选，获取此时间之前的消息
  /// [limit] 可选，限制获取数量
  Future<int> requestConversationHistory({
    required String conversationBareJid,
    DateTime? beforeTime,
    int? limit,
  });

  // ===========================================================================
  // 同步状态查询
  // ===========================================================================

  /// 获取整体同步状态
  Future<SyncStatusInfo> getSyncStatus();

  /// 获取会话的同步元信息
  Future<ConversationSyncMetaInfo?> getConversationSyncMeta(
    String conversationBareJid,
  );

  /// 获取所有待处理的同步任务
  Future<List<MamSyncTaskInfo>> getPendingTasks();

  /// 获取指定会话的同步任务
  Future<MamSyncTaskInfo?> getTaskForConversation(String conversationBareJid);

  // ===========================================================================
  // MAM Gap Detection
  // ===========================================================================

  /// 触发 Gap Detection
  ///
  /// 检测所有会话的消息间隙，创建修复任务
  Future<GapDetectionResult> triggerGapDetection();

  /// 启动后台 Gap Detection（周期性）
  void startBackgroundGapDetection();

  /// 停止后台 Gap Detection
  void stopBackgroundGapDetection();

  /// Gap Detection 是否正在运行
  bool get isGapDetectionRunning;

  // ===========================================================================
  // MAM 同步任务管理
  // ===========================================================================

  /// 创建 MAM 同步任务
  ///
  /// [conversationBareJid] 会话 JID
  /// [rangeStartTime] 时间范围开始
  /// [rangeEndTime] 时间范围结束
  /// [isForward] 是否正向分页
  Future<int> createMamSyncTask({
    required String conversationBareJid,
    required DateTime rangeStartTime,
    required DateTime rangeEndTime,
    bool isForward = false,
  });

  /// 恢复失败的同步任务
  ///
  /// [taskId] 任务 ID
  Future<void> resumeMamSyncTask(int taskId);

  /// 取消同步任务
  ///
  /// [taskId] 任务 ID（如果为 null，取消所有）
  /// [conversationBareJid] 会话 JID（取消特定会话的所有任务）
  Future<int> cancelMamSyncTasks({
    int? taskId,
    String? conversationBareJid,
  });

  // ===========================================================================
  // Roster 同步
  // ===========================================================================

  /// 同步 Roster（联系人列表）
  ///
  /// [forceFullSync] 是否强制全量同步
  Future<RosterSyncResult> syncRoster({bool forceFullSync = false});

  /// 获取 Roster 最后同步时间
  Future<DateTime?> getRosterLastSyncTime();

  // ===========================================================================
  // 监听
  // ===========================================================================

  /// 监听同步状态变化
  Stream<SyncStatusInfo> watchSyncStatus();

  /// 监听特定会话的同步进度
  Stream<MamSyncTaskInfo?> watchTaskProgress(String conversationBareJid);
}
