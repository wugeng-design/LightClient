/// MAM 同步任务 DAO
///
/// MAM 完整性同步系统 - 任务管理
/// 负责 MAM 同步任务的 CRUD 操作
///
/// Phase R12: 使用 stanzaId 范围定义任务边界

import 'package:drift/drift.dart';
import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import '../app_database.dart';
import '../tables.dart';

part 'mam_sync_tasks_dao.g.dart';

/// MAM 同步任务状态
enum MamSyncTaskStatus {
  pending,
  inProgress,
  completed,
  failed,

  /// 🔧 新增：等待群聊加入后执行
  ///
  /// 场景：群聊 MAM 请求时群尚未加入，需要持久化等待
  /// 群加入成功后，通过 onRoomJoined 激活为 pending 状态
  pendingMucJoin;

  String get value {
    switch (this) {
      case MamSyncTaskStatus.pending:
        return 'pending';
      case MamSyncTaskStatus.inProgress:
        return 'in_progress';
      case MamSyncTaskStatus.completed:
        return 'completed';
      case MamSyncTaskStatus.failed:
        return 'failed';
      case MamSyncTaskStatus.pendingMucJoin:
        return 'pending_muc_join';
    }
  }

  static MamSyncTaskStatus fromString(String value) {
    switch (value) {
      case 'pending':
        return MamSyncTaskStatus.pending;
      case 'in_progress':
        return MamSyncTaskStatus.inProgress;
      case 'completed':
        return MamSyncTaskStatus.completed;
      case 'failed':
        return MamSyncTaskStatus.failed;
      case 'pending_muc_join':
        return MamSyncTaskStatus.pendingMucJoin;
      default:
        return MamSyncTaskStatus.pending;
    }
  }
}

/// MAM 同步任务 DAO
///
/// 职责：
/// - 创建同步任务（支持 stanzaId 范围）
/// - 更新任务状态和进度
/// - 查询待处理/进行中的任务
/// - 取消会话的所有任务
///
/// Phase R12: 任务范围用 stanzaId 定义，支持双向分页
@DriftAccessor(tables: [MamSyncTasks])
class MamSyncTasksDao extends DatabaseAccessor<AppDatabase>
    with _$MamSyncTasksDaoMixin {
  MamSyncTasksDao(super.db);

  /// 创建新的同步任务
  ///
  /// Phase R12: 支持 stanzaId 范围定义
  ///
  /// 参数：
  /// - [startStanzaId]: 起点 stanzaId（null=从最早开始）
  /// - [endStanzaId]: 终点 stanzaId（null=到最新）
  /// - [rangeStartTime]/[rangeEndTime]: 时间范围（备选）
  /// - [isForward]: 分页方向（true=正向，false=反向）
  /// - [maxCount]: 最大条数限制（null=无限制）
  Future<int> createTask({
    required String conversationBareJid,
    required DateTime rangeStartTime,
    required DateTime rangeEndTime,
    String? startStanzaId,
    String? endStanzaId,
    bool isForward = false,
    int? maxCount,
  }) async {
    // 防护：空 JID 不创建任务
    if (conversationBareJid.isEmpty) {
      return -1;
    }

    final now = DateTime.now().toUtc();
    return await into(mamSyncTasks).insert(
      MamSyncTasksCompanion(
        conversationBareJid:
            Value(JidHelper.normalizeBareJid(conversationBareJid)),
        // stanzaId 范围
        startStanzaId: Value(startStanzaId),
        endStanzaId: Value(endStanzaId),
        // 时间范围（备选）
        rangeStartTime: Value(rangeStartTime),
        rangeEndTime: Value(rangeEndTime),
        // 同步进度
        isForward: Value(isForward),
        maxCount: Value(maxCount),
        syncedCount: const Value(0),
        // 状态
        status: Value(MamSyncTaskStatus.pending.value),
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );
  }

  /// 获取会话的待处理任务（pending 或 in_progress）
  Future<MamSyncTask?> getPendingTask(String conversationBareJid) async {
    final query = select(mamSyncTasks)
      ..where((t) => t.conversationBareJid
          .equals(JidHelper.normalizeBareJid(conversationBareJid)))
      ..where((t) => t.status.isIn([
            MamSyncTaskStatus.pending.value,
            MamSyncTaskStatus.inProgress.value,
          ]))
      ..orderBy([(t) => OrderingTerm.desc(t.createdAt)])
      ..limit(1);
    return await query.getSingleOrNull();
  }

  /// 获取所有待处理任务
  Future<List<MamSyncTask>> getAllPendingTasks() async {
    final query = select(mamSyncTasks)
      ..where((t) => t.status.isIn([
            MamSyncTaskStatus.pending.value,
            MamSyncTaskStatus.inProgress.value,
          ]))
      ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]);
    return await query.get();
  }

  /// 更新任务状态
  Future<void> updateStatus(
    int taskId,
    MamSyncTaskStatus status, {
    String? errorMessage,
  }) async {
    await (update(mamSyncTasks)..where((t) => t.id.equals(taskId))).write(
      MamSyncTasksCompanion(
        status: Value(status.value),
        errorMessage: Value(errorMessage),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  /// 更新任务进度
  ///
  /// Phase R12: 使用 currentCursor 代替旧的 pagingBeforeId
  Future<void> updateProgress(
    int taskId, {
    required String? currentCursor,
    required int syncedCount,
  }) async {
    await (update(mamSyncTasks)..where((t) => t.id.equals(taskId))).write(
      MamSyncTasksCompanion(
        currentCursor: Value(currentCursor),
        // 兼容旧字段（后续可删除）
        pagingBeforeId: Value(currentCursor),
        syncedCount: Value(syncedCount),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  /// 更新任务的 stanzaId 范围
  ///
  /// 场景：首次同步时，从服务器响应中获取实际的 stanzaId 边界
  Future<void> updateStanzaIdRange(
    int taskId, {
    String? startStanzaId,
    String? endStanzaId,
  }) async {
    await (update(mamSyncTasks)..where((t) => t.id.equals(taskId))).write(
      MamSyncTasksCompanion(
        startStanzaId: Value(startStanzaId),
        endStanzaId: Value(endStanzaId),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  /// 取消会话的所有未完成任务
  Future<int> cancelAllForConversation(String conversationBareJid) async {
    return await (update(mamSyncTasks)
          ..where((t) => t.conversationBareJid
              .equals(JidHelper.normalizeBareJid(conversationBareJid)))
          ..where((t) => t.status.isIn([
                MamSyncTaskStatus.pending.value,
                MamSyncTaskStatus.inProgress.value,
              ])))
        .write(
      MamSyncTasksCompanion(
        status: Value(MamSyncTaskStatus.failed.value),
        errorMessage: const Value('Cancelled'),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  /// 清理旧的已完成任务（保留最近 7 天）
  Future<int> cleanupOldTasks({
    Duration retentionPeriod = const Duration(days: 7),
  }) async {
    final cutoffTime = DateTime.now().toUtc().subtract(retentionPeriod);
    return await (delete(mamSyncTasks)
          ..where((t) => t.status.equals(MamSyncTaskStatus.completed.value))
          ..where((t) => t.updatedAt.isSmallerThanValue(cutoffTime)))
        .go();
  }

  /// 获取失败任务（用于重试）
  ///
  /// 返回最近 1 小时内失败的任务
  Future<List<MamSyncTask>> getFailedTasksForRetry({
    Duration withinPeriod = const Duration(hours: 1),
  }) async {
    final cutoffTime = DateTime.now().toUtc().subtract(withinPeriod);
    final query = select(mamSyncTasks)
      ..where((t) => t.status.equals(MamSyncTaskStatus.failed.value))
      ..where((t) => t.updatedAt.isBiggerOrEqualValue(cutoffTime))
      ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]);
    return await query.get();
  }

  /// 重置任务状态为待处理（用于重试）
  Future<void> resetTaskForRetry(int taskId) async {
    await (update(mamSyncTasks)..where((t) => t.id.equals(taskId))).write(
      MamSyncTasksCompanion(
        status: Value(MamSyncTaskStatus.pending.value),
        errorMessage: const Value(null),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  /// 删除会话的所有同步任务
  Future<int> deleteAllForConversation(String conversationBareJid) async {
    return await (delete(mamSyncTasks)
          ..where((t) => t.conversationBareJid
              .equals(JidHelper.normalizeBareJid(conversationBareJid))))
        .go();
  }

  /// 获取任务统计（调试用）
  Future<Map<String, int>> getTaskStats() async {
    final allTasks = await select(mamSyncTasks).get();
    final stats = <String, int>{
      'pending': 0,
      'in_progress': 0,
      'completed': 0,
      'failed': 0,
      'pending_muc_join': 0,
    };
    for (final task in allTasks) {
      stats[task.status] = (stats[task.status] ?? 0) + 1;
    }
    return stats;
  }

  // ===========================================================================
  // 🔧 待群加入 MAM 任务持久化支持
  // ===========================================================================

  /// 创建等待群加入的 MAM 任务
  ///
  /// 场景：群聊 MAM 请求时群尚未加入（等待 presence 确认）
  /// 将请求持久化到数据库，应用重启后可恢复
  ///
  /// [roomBareJid] 群聊 JID
  /// [max] 最大消息数
  /// [afterId] 增量同步：获取此 stanzaId 之后的消息
  /// [beforeId] 首次同步：获取此 stanzaId 之前的消息
  Future<int> createPendingMucJoinTask({
    required String roomBareJid,
    int? max,
    String? afterId,
    String? beforeId,
  }) async {
    final normalizedJid = JidHelper.normalizeBareJid(roomBareJid);
    if (normalizedJid.isEmpty) {
      return -1;
    }

    final now = DateTime.now().toUtc();
    return await into(mamSyncTasks).insert(
      MamSyncTasksCompanion(
        conversationBareJid: Value(normalizedJid),
        // 使用 stanzaId 范围
        startStanzaId: Value(afterId),
        endStanzaId: Value(beforeId),
        // 时间范围（备用）
        rangeStartTime: Value(now.subtract(const Duration(days: 1))),
        rangeEndTime: Value(now),
        // 最大条数
        maxCount: Value(max),
        // 标记为等待群加入
        status: Value(MamSyncTaskStatus.pendingMucJoin.value),
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );
  }

  /// 获取所有等待群加入的任务
  Future<List<MamSyncTask>> getPendingMucJoinTasks() async {
    final query = select(mamSyncTasks)
      ..where((t) => t.status.equals(MamSyncTaskStatus.pendingMucJoin.value))
      ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]);
    return await query.get();
  }

  /// 获取指定群的等待加入任务
  Future<MamSyncTask?> getPendingMucJoinTask(String roomBareJid) async {
    final query = select(mamSyncTasks)
      ..where((t) => t.conversationBareJid
          .equals(JidHelper.normalizeBareJid(roomBareJid)))
      ..where((t) => t.status.equals(MamSyncTaskStatus.pendingMucJoin.value))
      ..limit(1);
    return await query.getSingleOrNull();
  }

  /// 将等待群加入的任务激活为 pending 状态
  ///
  /// 群加入成功后调用，让任务执行器开始执行
  Future<void> activatePendingMucJoinTask(int taskId) async {
    await (update(mamSyncTasks)..where((t) => t.id.equals(taskId))).write(
      MamSyncTasksCompanion(
        status: Value(MamSyncTaskStatus.pending.value),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  /// 清理过期的等待群加入任务
  ///
  /// 默认 10 分钟超时，避免僵尸任务
  Future<int> cleanupExpiredPendingMucJoinTasks({
    Duration timeout = const Duration(minutes: 10),
  }) async {
    final cutoffTime = DateTime.now().toUtc().subtract(timeout);
    return await (delete(mamSyncTasks)
          ..where((t) => t.status.equals(MamSyncTaskStatus.pendingMucJoin.value))
          ..where((t) => t.createdAt.isSmallerThanValue(cutoffTime)))
        .go();
  }

  /// 删除指定群的等待加入任务
  ///
  /// 群加入失败时调用，清理无效任务
  Future<int> deletePendingMucJoinTask(String roomBareJid) async {
    return await (delete(mamSyncTasks)
          ..where((t) => t.conversationBareJid
              .equals(JidHelper.normalizeBareJid(roomBareJid)))
          ..where((t) => t.status.equals(MamSyncTaskStatus.pendingMucJoin.value)))
        .go();
  }
}
