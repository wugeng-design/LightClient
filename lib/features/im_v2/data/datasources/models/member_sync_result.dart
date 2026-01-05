/// 成员同步结果模型
///
/// 用于记录成员同步操作的统计信息
library;

/// 成员同步结果
///
/// 包含本次同步的统计数据
class MemberSyncResult {
  /// 新增成员数量
  final int addedCount;

  /// 更新成员数量
  final int updatedCount;

  /// 移除成员数量（标记为非活跃，信息保留）
  final int removedCount;

  /// 同步后的版本号
  final int newVersion;

  /// 同步时间
  final DateTime syncedAt;

  const MemberSyncResult({
    required this.addedCount,
    required this.updatedCount,
    required this.removedCount,
    required this.newVersion,
    DateTime? syncedAt,
  }) : syncedAt = syncedAt ?? const _DefaultDateTime();

  /// 空结果
  static const empty = MemberSyncResult(
    addedCount: 0,
    updatedCount: 0,
    removedCount: 0,
    newVersion: 0,
  );

  /// 总变更数量
  int get totalChanges => addedCount + updatedCount + removedCount;

  /// 是否有变更
  bool get hasChanges => totalChanges > 0;

  /// 是否只有新增
  bool get isAddOnly => addedCount > 0 && updatedCount == 0 && removedCount == 0;

  /// 是否只有移除
  bool get isRemoveOnly => addedCount == 0 && updatedCount == 0 && removedCount > 0;

  @override
  String toString() {
    return 'MemberSyncResult(added: $addedCount, updated: $updatedCount, '
        'removed: $removedCount, version: $newVersion)';
  }

  /// 合并多个同步结果
  MemberSyncResult merge(MemberSyncResult other) {
    return MemberSyncResult(
      addedCount: addedCount + other.addedCount,
      updatedCount: updatedCount + other.updatedCount,
      removedCount: removedCount + other.removedCount,
      newVersion: other.newVersion, // 使用最新版本
      syncedAt: other.syncedAt,
    );
  }
}

/// 群列表同步结果
///
/// 包含群列表同步的统计数据
class GroupListSyncResult {
  /// 新增群数量
  final int addedCount;

  /// 更新群数量
  final int updatedCount;

  /// 冻结群数量（不在列表但有历史）
  final int frozenCount;

  /// 需要同步成员的群列表
  final List<String> needsMemberSync;

  /// 同步时间
  final DateTime syncedAt;

  const GroupListSyncResult({
    required this.addedCount,
    required this.updatedCount,
    required this.frozenCount,
    required this.needsMemberSync,
    DateTime? syncedAt,
  }) : syncedAt = syncedAt ?? const _DefaultDateTime();

  /// 空结果
  static const empty = GroupListSyncResult(
    addedCount: 0,
    updatedCount: 0,
    frozenCount: 0,
    needsMemberSync: [],
  );

  /// 总处理群数
  int get totalProcessed => addedCount + updatedCount + frozenCount;

  /// 是否有变更
  bool get hasChanges => totalProcessed > 0;

  /// 是否需要同步成员
  bool get hasMemberSyncPending => needsMemberSync.isNotEmpty;

  @override
  String toString() {
    return 'GroupListSyncResult(added: $addedCount, updated: $updatedCount, '
        'frozen: $frozenCount, memberSync: ${needsMemberSync.length} groups)';
  }
}

/// 默认 DateTime 实现（用于 const 构造函数）
class _DefaultDateTime implements DateTime {
  const _DefaultDateTime();

  DateTime get _now => DateTime.now();

  @override
  DateTime add(Duration duration) => _now.add(duration);
  @override
  int compareTo(DateTime other) => _now.compareTo(other);
  @override
  Duration difference(DateTime other) => _now.difference(other);
  @override
  bool isAfter(DateTime other) => _now.isAfter(other);
  @override
  bool isAtSameMomentAs(DateTime other) => _now.isAtSameMomentAs(other);
  @override
  bool isBefore(DateTime other) => _now.isBefore(other);
  @override
  DateTime subtract(Duration duration) => _now.subtract(duration);
  @override
  String toIso8601String() => _now.toIso8601String();
  @override
  DateTime toLocal() => _now.toLocal();
  @override
  DateTime toUtc() => _now.toUtc();
  @override
  int get day => _now.day;
  @override
  int get hour => _now.hour;
  @override
  bool get isUtc => _now.isUtc;
  @override
  int get microsecond => _now.microsecond;
  @override
  int get microsecondsSinceEpoch => _now.microsecondsSinceEpoch;
  @override
  int get millisecond => _now.millisecond;
  @override
  int get millisecondsSinceEpoch => _now.millisecondsSinceEpoch;
  @override
  int get minute => _now.minute;
  @override
  int get month => _now.month;
  @override
  int get second => _now.second;
  @override
  String get timeZoneName => _now.timeZoneName;
  @override
  Duration get timeZoneOffset => _now.timeZoneOffset;
  @override
  int get weekday => _now.weekday;
  @override
  int get year => _now.year;
  @override
  String toString() => _now.toString();
  @override
  bool operator ==(Object other) => _now == other;
  @override
  int get hashCode => _now.hashCode;
}
