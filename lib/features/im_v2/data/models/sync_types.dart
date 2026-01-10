/// 同步操作结果类型
///
/// 用于各种同步/批量操作的结果统计
///
/// 设计原则：
/// - BatchOperationResult: 通用批量操作结果基类
/// - 特定 Result: 继承基类，添加特定字段
library;

// =============================================================================
// 通用批量操作结果
// =============================================================================

/// 批量操作结果
///
/// 通用的成功/失败计数结果，可用于：
/// - 消息重试
/// - MUC 加入
/// - 其他批量操作
class BatchOperationResult {
  /// 成功数量
  final int successCount;

  /// 失败数量
  final int failCount;

  /// 耗时（可选）
  final Duration duration;

  const BatchOperationResult({
    required this.successCount,
    required this.failCount,
    this.duration = Duration.zero,
  });

  /// 总处理数量
  int get total => successCount + failCount;

  /// 是否全部成功（且至少有一条）
  bool get allSucceeded => failCount == 0 && successCount > 0;

  /// 是否有任何成功
  bool get hasSuccess => successCount > 0;

  /// 是否为空（无需处理）
  bool get isEmpty => total == 0;

  @override
  String toString() =>
      'BatchOperationResult(success: $successCount, fail: $failCount, ${duration.inMilliseconds}ms)';
}

// =============================================================================
// 类型别名（语义化）
// =============================================================================

/// 消息重试结果
///
/// 用于 RetryManager / FailedMessageRetryService
typedef RetryResult = BatchOperationResult;

/// MUC 加入结果
///
/// 用于 MucManager / MucJoinService
typedef MucJoinResult = BatchOperationResult;

// =============================================================================
// 班级同步结果
// =============================================================================

/// 班级同步结果
///
/// 用于批量班级成员同步的结果统计（多层级：群 + 成员）
///
/// 注：与 datasources/models/member_sync_result.dart 中的 MemberSyncResult 不同
/// 那个是单群成员增量同步结果，这个是批量班级同步结果
class ClassSyncResult {
  /// 是否成功
  final bool success;

  /// 同步的群数量
  final int groupCount;

  /// 成功的群数量
  final int successCount;

  /// 失败的群数量
  final int failCount;

  /// 同步的成员总数
  final int totalMemberCount;

  /// 耗时
  final Duration duration;

  /// 错误信息（失败时）
  final String? error;

  const ClassSyncResult._({
    required this.success,
    required this.groupCount,
    required this.successCount,
    required this.failCount,
    required this.totalMemberCount,
    required this.duration,
    this.error,
  });

  factory ClassSyncResult.success({
    required int groupCount,
    required int successCount,
    required int failCount,
    required int totalMemberCount,
    required Duration duration,
  }) {
    return ClassSyncResult._(
      success: true,
      groupCount: groupCount,
      successCount: successCount,
      failCount: failCount,
      totalMemberCount: totalMemberCount,
      duration: duration,
    );
  }

  factory ClassSyncResult.failure({
    required String error,
    Duration duration = Duration.zero,
  }) {
    return ClassSyncResult._(
      success: false,
      groupCount: 0,
      successCount: 0,
      failCount: 0,
      totalMemberCount: 0,
      duration: duration,
      error: error,
    );
  }

  /// 跳过同步（无需同步时）
  factory ClassSyncResult.skipped() {
    return const ClassSyncResult._(
      success: true,
      groupCount: 0,
      successCount: 0,
      failCount: 0,
      totalMemberCount: 0,
      duration: Duration.zero,
    );
  }

  @override
  String toString() {
    if (success) {
      return 'ClassSyncResult(groups: $groupCount, success: $successCount, '
          'fail: $failCount, members: $totalMemberCount, ${duration.inMilliseconds}ms)';
    }
    return 'ClassSyncResult.failure($error)';
  }
}

// =============================================================================
// MAM 元数据结果
// =============================================================================

/// MAM 元数据查询结果
///
/// 用于 Gap Detection 和 MAM 任务执行时获取服务器最新消息信息
class MamMetadataResult {
  /// 服务器最新消息的 stanzaId
  final String? latestStanzaId;

  /// 服务器最新消息的时间戳
  final DateTime? latestTimestamp;

  /// archive 是否为空
  final bool isEmpty;

  /// 是否成功
  final bool success;

  /// 错误信息
  final String? error;

  const MamMetadataResult({
    this.latestStanzaId,
    this.latestTimestamp,
    this.isEmpty = false,
    this.success = true,
    this.error,
  });

  factory MamMetadataResult.failure(String error) {
    return MamMetadataResult(success: false, error: error);
  }

  factory MamMetadataResult.empty() {
    return const MamMetadataResult(isEmpty: true);
  }

  @override
  String toString() =>
      'MamMetadataResult(latest: $latestStanzaId, time: $latestTimestamp, '
      'isEmpty: $isEmpty, success: $success)';
}
