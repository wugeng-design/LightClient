/// 同步管理 UseCase 集合
///
/// Phase 6: 同步管理 UseCase
///
/// 包含：
/// - TriggerManualSyncUseCase: 触发手动同步
/// - CheckSyncStatusUseCase: 检查同步状态
/// - RequestConversationHistoryUseCase: 请求会话历史消息
/// - TriggerMamGapDetectionUseCase: 触发 Gap Detection ⭐
/// - CreateMamSyncTaskUseCase: 创建 MAM 同步任务
/// - ResumeMamSyncTaskUseCase: 恢复同步任务
/// - CancelMamSyncTaskUseCase: 取消同步任务
/// - SyncRosterUseCase: 同步 Roster
///
/// 架构位置：
/// ```
/// UI → UseCase → SyncRepository → DataSyncCoordinator + MamSyncManager
/// ```
library;

import 'package:arise_edx/features/im_v2/domain/core/result.dart';
import 'package:arise_edx/features/im_v2/domain/core/use_case.dart';
import 'package:arise_edx/features/im_v2/domain/repositories/sync_repository.dart';

// ===========================================================================
// TriggerManualSyncUseCase
// ===========================================================================

/// 触发手动同步 UseCase
///
/// 当用户主动触发同步时调用（如下拉刷新、点击同步按钮）。
///
/// 使用场景：
/// - 用户下拉刷新会话列表
/// - 用户点击"同步数据"按钮
/// - 应用进入前台时触发增量同步
///
/// 同步流程：
/// 1. Roster 同步（联系人列表）
/// 2. Bookmarks 同步（群组列表）
/// 3. MAM 同步（消息历史）
///
/// 示例：
/// ```dart
/// final result = await triggerManualSyncUseCase.execute(
///   TriggerSyncParams(forceFullSync: false),
/// );
/// result.fold(
///   onSuccess: (_) => showToast('同步完成'),
///   onFailure: (error) => showToast('同步失败: $error'),
/// );
/// ```
class TriggerManualSyncUseCase extends UseCase<TriggerSyncParams, void> {
  final SyncRepository _repository;

  TriggerManualSyncUseCase(this._repository);

  @override
  Future<Result<void>> execute(TriggerSyncParams params) async {
    try {
      await _repository.triggerFullSync(forceFullSync: params.forceFullSync);
      return Result.success(null);
    } catch (e, stackTrace) {
      return Result.failureException(e, stackTrace);
    }
  }
}

/// 触发同步参数
class TriggerSyncParams {
  /// 是否强制全量同步（忽略增量标记）
  final bool forceFullSync;

  const TriggerSyncParams({this.forceFullSync = false});

  /// 工厂构造：增量同步
  factory TriggerSyncParams.incremental() {
    return const TriggerSyncParams(forceFullSync: false);
  }

  /// 工厂构造：全量同步
  factory TriggerSyncParams.full() {
    return const TriggerSyncParams(forceFullSync: true);
  }
}

// ===========================================================================
// CheckSyncStatusUseCase
// ===========================================================================

/// 检查同步状态 UseCase
///
/// 获取当前同步系统的整体状态。
///
/// 使用场景：
/// - 显示同步状态指示器
/// - 判断是否需要触发同步
/// - 检查同步健康度
///
/// 返回信息：
/// - 是否正在同步
/// - 待处理/进行中/失败/完成任务数
/// - Gap Detection 状态
/// - 最后同步时间
///
/// 示例：
/// ```dart
/// final result = await checkSyncStatusUseCase.execute(NoParams());
/// result.whenSuccess((status) {
///   if (status.isAnySyncInProgress) {
///     showSyncingIndicator();
///   }
///   if (!status.isHealthy) {
///     showSyncWarning('有 ${status.failedTaskCount} 个任务失败');
///   }
/// });
/// ```
class CheckSyncStatusUseCase extends UseCase<NoParams, SyncStatusInfo> {
  final SyncRepository _repository;

  CheckSyncStatusUseCase(this._repository);

  @override
  Future<Result<SyncStatusInfo>> execute(NoParams params) async {
    try {
      final status = await _repository.getSyncStatus();
      return Result.success(status);
    } catch (e, stackTrace) {
      return Result.failureException(e, stackTrace);
    }
  }
}

// ===========================================================================
// RequestConversationHistoryUseCase
// ===========================================================================

/// 请求会话历史消息 UseCase
///
/// 为特定会话请求更多历史消息（MAM 查询）。
///
/// 使用场景：
/// - 用户在聊天界面上滑加载更多历史
/// - 进入聊天页面时预加载历史
/// - 搜索结果跳转后加载上下文消息
///
/// 示例：
/// ```dart
/// final result = await requestHistoryUseCase.execute(
///   RequestHistoryParams(
///     conversationBareJid: 'user@example.com',
///     limit: 50,
///   ),
/// );
/// result.whenSuccess((count) {
///   print('加载了 $count 条历史消息');
/// });
/// ```
class RequestConversationHistoryUseCase
    extends UseCase<RequestHistoryParams, int> {
  final SyncRepository _repository;

  RequestConversationHistoryUseCase(this._repository);

  @override
  Future<Result<int>> execute(RequestHistoryParams params) async {
    try {
      final count = await _repository.requestConversationHistory(
        conversationBareJid: params.conversationBareJid,
        beforeTime: params.beforeTime,
        limit: params.limit,
      );
      return Result.success(count);
    } catch (e, stackTrace) {
      return Result.failureException(e, stackTrace);
    }
  }
}

/// 请求历史消息参数
class RequestHistoryParams {
  /// 会话 JID
  final String conversationBareJid;

  /// 获取此时间之前的消息
  final DateTime? beforeTime;

  /// 限制获取数量（默认 50）
  final int? limit;

  const RequestHistoryParams({
    required this.conversationBareJid,
    this.beforeTime,
    this.limit,
  });

  /// 工厂构造：加载最新历史
  factory RequestHistoryParams.latest({
    required String conversationBareJid,
    int limit = 50,
  }) {
    return RequestHistoryParams(
      conversationBareJid: conversationBareJid,
      limit: limit,
    );
  }

  /// 工厂构造：加载更早历史
  factory RequestHistoryParams.before({
    required String conversationBareJid,
    required DateTime beforeTime,
    int limit = 50,
  }) {
    return RequestHistoryParams(
      conversationBareJid: conversationBareJid,
      beforeTime: beforeTime,
      limit: limit,
    );
  }
}

// ===========================================================================
// TriggerMamGapDetectionUseCase ⭐
// ===========================================================================

/// 触发 MAM Gap Detection UseCase ⭐
///
/// 检测消息历史中的间隙（Gap），自动创建修复任务。
///
/// Gap 产生原因：
/// - 长时间离线后重连
/// - 网络不稳定导致消息丢失
/// - 服务器端消息推送失败
///
/// 检测机制：
/// 1. 比较本地最新消息的 stanzaId 与服务器最新 stanzaId
/// 2. 如果不一致，说明存在 Gap
/// 3. 自动创建 MAM 同步任务填补 Gap
///
/// 使用场景：
/// - 应用启动后的初始化检查
/// - 网络恢复后的完整性验证
/// - 用户手动触发的数据校验
///
/// 示例：
/// ```dart
/// final result = await triggerGapDetectionUseCase.execute(NoParams());
/// result.whenSuccess((detection) {
///   if (detection.hasGaps) {
///     showToast('发现 ${detection.gapsFound} 处消息间隙，正在修复...');
///   }
/// });
/// ```
class TriggerMamGapDetectionUseCase
    extends UseCase<NoParams, GapDetectionResult> {
  final SyncRepository _repository;

  TriggerMamGapDetectionUseCase(this._repository);

  @override
  Future<Result<GapDetectionResult>> execute(NoParams params) async {
    try {
      final result = await _repository.triggerGapDetection();
      return Result.success(result);
    } catch (e, stackTrace) {
      return Result.failureException(e, stackTrace);
    }
  }
}

// ===========================================================================
// CreateMamSyncTaskUseCase
// ===========================================================================

/// 创建 MAM 同步任务 UseCase
///
/// 手动创建特定时间范围的消息同步任务。
///
/// 使用场景：
/// - 用户指定日期范围的消息查询
/// - 修复特定时间段的消息丢失
/// - 导出/备份指定时间段的消息
///
/// 示例：
/// ```dart
/// final result = await createMamSyncTaskUseCase.execute(
///   CreateMamSyncTaskParams(
///     conversationBareJid: 'group@conference.example.com',
///     rangeStartTime: DateTime(2024, 1, 1),
///     rangeEndTime: DateTime(2024, 1, 31),
///   ),
/// );
/// result.whenSuccess((taskId) {
///   print('创建了同步任务: $taskId');
/// });
/// ```
class CreateMamSyncTaskUseCase extends UseCase<CreateMamSyncTaskParams, int> {
  final SyncRepository _repository;

  CreateMamSyncTaskUseCase(this._repository);

  @override
  Future<Result<int>> execute(CreateMamSyncTaskParams params) async {
    try {
      // 参数校验
      if (params.rangeEndTime.isBefore(params.rangeStartTime)) {
        return Result.failureMessage('结束时间不能早于开始时间');
      }

      final taskId = await _repository.createMamSyncTask(
        conversationBareJid: params.conversationBareJid,
        rangeStartTime: params.rangeStartTime,
        rangeEndTime: params.rangeEndTime,
        isForward: params.isForward,
      );
      return Result.success(taskId);
    } catch (e, stackTrace) {
      return Result.failureException(e, stackTrace);
    }
  }
}

/// 创建 MAM 同步任务参数
class CreateMamSyncTaskParams {
  /// 会话 JID
  final String conversationBareJid;

  /// 时间范围开始
  final DateTime rangeStartTime;

  /// 时间范围结束
  final DateTime rangeEndTime;

  /// 是否正向分页（从旧到新）
  final bool isForward;

  const CreateMamSyncTaskParams({
    required this.conversationBareJid,
    required this.rangeStartTime,
    required this.rangeEndTime,
    this.isForward = false,
  });

  /// 工厂构造：过去 N 天
  factory CreateMamSyncTaskParams.pastDays({
    required String conversationBareJid,
    required int days,
  }) {
    final now = DateTime.now();
    return CreateMamSyncTaskParams(
      conversationBareJid: conversationBareJid,
      rangeStartTime: now.subtract(Duration(days: days)),
      rangeEndTime: now,
    );
  }

  /// 工厂构造：指定月份
  factory CreateMamSyncTaskParams.month({
    required String conversationBareJid,
    required int year,
    required int month,
  }) {
    final start = DateTime(year, month, 1);
    final end = DateTime(year, month + 1, 0, 23, 59, 59);
    return CreateMamSyncTaskParams(
      conversationBareJid: conversationBareJid,
      rangeStartTime: start,
      rangeEndTime: end,
    );
  }
}

// ===========================================================================
// ResumeMamSyncTaskUseCase
// ===========================================================================

/// 恢复 MAM 同步任务 UseCase
///
/// 恢复之前失败或暂停的同步任务。
///
/// 使用场景：
/// - 网络恢复后重试失败的任务
/// - 用户手动重试同步
/// - 定时任务自动重试
///
/// 示例：
/// ```dart
/// final result = await resumeMamSyncTaskUseCase.execute(
///   ResumeMamSyncTaskParams(taskId: 123),
/// );
/// result.fold(
///   onSuccess: (_) => showToast('任务已恢复'),
///   onFailure: (error) => showToast('恢复失败: $error'),
/// );
/// ```
class ResumeMamSyncTaskUseCase extends UseCase<ResumeMamSyncTaskParams, void> {
  final SyncRepository _repository;

  ResumeMamSyncTaskUseCase(this._repository);

  @override
  Future<Result<void>> execute(ResumeMamSyncTaskParams params) async {
    try {
      await _repository.resumeMamSyncTask(params.taskId);
      return Result.success(null);
    } catch (e, stackTrace) {
      return Result.failureException(e, stackTrace);
    }
  }
}

/// 恢复同步任务参数
class ResumeMamSyncTaskParams {
  /// 任务 ID
  final int taskId;

  const ResumeMamSyncTaskParams({required this.taskId});
}

// ===========================================================================
// CancelMamSyncTaskUseCase
// ===========================================================================

/// 取消 MAM 同步任务 UseCase
///
/// 取消正在进行或待处理的同步任务。
///
/// 使用场景：
/// - 用户主动取消长时间同步
/// - 切换账户前取消所有任务
/// - 删除会话时清理相关任务
///
/// 示例：
/// ```dart
/// // 取消特定任务
/// await cancelMamSyncTaskUseCase.execute(
///   CancelMamSyncTaskParams.byTaskId(taskId: 123),
/// );
///
/// // 取消会话的所有任务
/// await cancelMamSyncTaskUseCase.execute(
///   CancelMamSyncTaskParams.byConversation(
///     conversationBareJid: 'user@example.com',
///   ),
/// );
/// ```
class CancelMamSyncTaskUseCase extends UseCase<CancelMamSyncTaskParams, int> {
  final SyncRepository _repository;

  CancelMamSyncTaskUseCase(this._repository);

  @override
  Future<Result<int>> execute(CancelMamSyncTaskParams params) async {
    try {
      final cancelledCount = await _repository.cancelMamSyncTasks(
        taskId: params.taskId,
        conversationBareJid: params.conversationBareJid,
      );
      return Result.success(cancelledCount);
    } catch (e, stackTrace) {
      return Result.failureException(e, stackTrace);
    }
  }
}

/// 取消同步任务参数
class CancelMamSyncTaskParams {
  /// 任务 ID（取消特定任务）
  final int? taskId;

  /// 会话 JID（取消会话的所有任务）
  final String? conversationBareJid;

  const CancelMamSyncTaskParams({
    this.taskId,
    this.conversationBareJid,
  });

  /// 工厂构造：取消特定任务
  factory CancelMamSyncTaskParams.byTaskId({required int taskId}) {
    return CancelMamSyncTaskParams(taskId: taskId);
  }

  /// 工厂构造：取消会话的所有任务
  factory CancelMamSyncTaskParams.byConversation({
    required String conversationBareJid,
  }) {
    return CancelMamSyncTaskParams(conversationBareJid: conversationBareJid);
  }

  /// 工厂构造：取消所有任务
  factory CancelMamSyncTaskParams.all() {
    return const CancelMamSyncTaskParams();
  }
}

// ===========================================================================
// SyncRosterUseCase
// ===========================================================================

/// 同步 Roster UseCase
///
/// 同步 XMPP Roster（联系人列表）。
///
/// Roster 包含：
/// - 好友关系（subscription）
/// - 联系人分组
/// - 基本联系人信息
///
/// 使用场景：
/// - 应用启动时的联系人同步
/// - 用户手动刷新联系人列表
/// - 好友关系变更后的刷新
///
/// 示例：
/// ```dart
/// final result = await syncRosterUseCase.execute(
///   SyncRosterParams(forceFullSync: false),
/// );
/// result.whenSuccess((syncResult) {
///   showToast('同步了 ${syncResult.syncedCount} 个联系人');
///   if (syncResult.addedCount > 0) {
///     showToast('新增 ${syncResult.addedCount} 个好友');
///   }
/// });
/// ```
class SyncRosterUseCase extends UseCase<SyncRosterParams, RosterSyncResult> {
  final SyncRepository _repository;

  SyncRosterUseCase(this._repository);

  @override
  Future<Result<RosterSyncResult>> execute(SyncRosterParams params) async {
    try {
      final result = await _repository.syncRoster(
        forceFullSync: params.forceFullSync,
      );
      return Result.success(result);
    } catch (e, stackTrace) {
      return Result.failureException(e, stackTrace);
    }
  }
}

/// 同步 Roster 参数
class SyncRosterParams {
  /// 是否强制全量同步
  final bool forceFullSync;

  const SyncRosterParams({this.forceFullSync = false});

  /// 工厂构造：增量同步
  factory SyncRosterParams.incremental() {
    return const SyncRosterParams(forceFullSync: false);
  }

  /// 工厂构造：全量同步
  factory SyncRosterParams.full() {
    return const SyncRosterParams(forceFullSync: true);
  }
}

// ===========================================================================
// 便捷版 UseCase
// ===========================================================================

/// 启动后台 Gap Detection UseCase（便捷版）
///
/// 启动周期性的 Gap Detection（每 5 分钟一次）
class StartBackgroundGapDetectionUseCase extends UseCase<NoParams, void> {
  final SyncRepository _repository;

  StartBackgroundGapDetectionUseCase(this._repository);

  @override
  Future<Result<void>> execute(NoParams params) async {
    try {
      _repository.startBackgroundGapDetection();
      return Result.success(null);
    } catch (e, stackTrace) {
      return Result.failureException(e, stackTrace);
    }
  }
}

/// 停止后台 Gap Detection UseCase（便捷版）
class StopBackgroundGapDetectionUseCase extends UseCase<NoParams, void> {
  final SyncRepository _repository;

  StopBackgroundGapDetectionUseCase(this._repository);

  @override
  Future<Result<void>> execute(NoParams params) async {
    try {
      _repository.stopBackgroundGapDetection();
      return Result.success(null);
    } catch (e, stackTrace) {
      return Result.failureException(e, stackTrace);
    }
  }
}
