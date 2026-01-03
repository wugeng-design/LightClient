/// MAM 同步锚点
///
/// 用于精确定位 MAM 同步位置，支持双锚点策略：
/// - stanzaId: 精确锚点（服务器分配的唯一 ID）
/// - timestamp: 时间锚点（备选，精度较低）
///
/// 设计参考：Conversations 项目 MamReference.java
///
/// ## 使用场景
///
/// 1. **Catchup 同步**: 使用 `MamReference.max()` 确定最新位置
/// 2. **增量同步**: 优先使用 stanzaId，降级到 timestamp
/// 3. **Gap Detection**: 对比本地和服务器的 MamReference
///
/// ## 示例
///
/// ```dart
/// // 创建锚点
/// final ref1 = MamReference(timestamp: lastReceived);
/// final ref2 = MamReference(timestamp: lastCleared, stanzaId: 'abc123');
///
/// // 取更新的锚点
/// final latest = MamReference.max(ref1, ref2);
///
/// // 用于 MAM 查询
/// if (latest.stanzaId != null) {
///   // 使用 afterId 查询（精确）
///   mamQuery.afterId = latest.stanzaId;
/// } else {
///   // 使用时间戳查询（粗略）
///   mamQuery.start = latest.timestamp;
/// }
/// ```
library;

import 'package:meta/meta.dart';

/// MAM 同步锚点
///
/// 双锚点设计：同时携带 timestamp 和 stanzaId
/// - timestamp: 必须，用于时间比较和备选查询
/// - stanzaId: 可选，用于精确查询（优先使用）
@immutable
class MamReference implements Comparable<MamReference> {
  /// 时间戳（UTC 毫秒）
  ///
  /// 必须字段，用于：
  /// - 锚点比较（greaterThan、max）
  /// - 降级查询（无 stanzaId 时）
  final int timestamp;

  /// Stanza ID（服务器分配）
  ///
  /// 可选字段，用于：
  /// - 精确定位（MAM afterId/beforeId）
  /// - 去重检查
  ///
  /// 对应 XEP-0359 stanza-id
  final String? stanzaId;

  /// 创建 MAM 锚点
  ///
  /// [timestamp] 时间戳（UTC 毫秒），必须
  /// [stanzaId] Stanza ID，可选
  const MamReference({
    required this.timestamp,
    this.stanzaId,
  });

  /// 从 DateTime 创建锚点
  factory MamReference.fromDateTime(DateTime dateTime, {String? stanzaId}) {
    return MamReference(
      timestamp: dateTime.toUtc().millisecondsSinceEpoch,
      stanzaId: stanzaId,
    );
  }

  /// 零值锚点（表示未初始化）
  static const MamReference zero = MamReference(timestamp: 0);

  /// 当前时间锚点
  static MamReference now({String? stanzaId}) {
    return MamReference(
      timestamp: DateTime.now().toUtc().millisecondsSinceEpoch,
      stanzaId: stanzaId,
    );
  }

  /// 转换为 DateTime
  DateTime get dateTime => DateTime.fromMillisecondsSinceEpoch(
        timestamp,
        isUtc: true,
      );

  /// 是否有有效的 stanzaId
  bool get hasStanzaId => stanzaId != null && stanzaId!.isNotEmpty;

  /// 是否为零值（未初始化）
  bool get isZero => timestamp == 0;

  /// 是否晚于另一个锚点
  ///
  /// 使用时间戳比较，适用于 Catchup 判断
  bool greaterThan(MamReference other) => timestamp > other.timestamp;

  /// 是否晚于指定时间戳
  bool greaterThanTimestamp(int otherTimestamp) => timestamp > otherTimestamp;

  /// 只保留时间戳（移除 stanzaId）
  ///
  /// 用于某些场景需要时间戳查询而非 stanzaId 查询
  MamReference timeOnly() {
    if (stanzaId == null) return this;
    return MamReference(timestamp: timestamp);
  }

  /// 取两个锚点中更新的那个
  ///
  /// 比较逻辑：使用时间戳比较
  /// - 两个都有值：返回时间戳更大的
  /// - 只有一个有值：返回有值的
  /// - 都是 null：返回 null
  static MamReference? max(MamReference? a, MamReference? b) {
    if (a != null && b != null) {
      return a.timestamp > b.timestamp ? a : b;
    }
    return a ?? b;
  }

  /// 取锚点和时间戳中更新的
  ///
  /// 便捷方法，自动将时间戳包装为 MamReference
  static MamReference maxWithTimestamp(MamReference? a, int timestampMs) {
    final b = MamReference(timestamp: timestampMs);
    return max(a, b) ?? b;
  }

  /// 从属性字符串解析
  ///
  /// 格式："{timestamp}" 或 "{timestamp}:{stanzaId}"
  ///
  /// 用于持久化恢复，对应 Conversations 的 fromAttribute
  static MamReference fromAttribute(String? attr) {
    if (attr == null || attr.isEmpty) {
      return zero;
    }

    final parts = attr.split(':');
    try {
      final ts = int.parse(parts[0]);
      if (parts.length >= 2 && parts[1].isNotEmpty) {
        return MamReference(timestamp: ts, stanzaId: parts[1]);
      }
      return MamReference(timestamp: ts);
    } catch (_) {
      return zero;
    }
  }

  /// 转换为属性字符串
  ///
  /// 格式："{timestamp}" 或 "{timestamp}:{stanzaId}"
  ///
  /// 用于持久化存储
  String toAttribute() {
    if (stanzaId != null && stanzaId!.isNotEmpty) {
      return '$timestamp:$stanzaId';
    }
    return '$timestamp';
  }

  @override
  int compareTo(MamReference other) => timestamp.compareTo(other.timestamp);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is MamReference &&
        other.timestamp == timestamp &&
        other.stanzaId == stanzaId;
  }

  @override
  int get hashCode => Object.hash(timestamp, stanzaId);

  @override
  String toString() {
    if (stanzaId != null) {
      return 'MamReference(${dateTime.toIso8601String()}, stanzaId: $stanzaId)';
    }
    return 'MamReference(${dateTime.toIso8601String()})';
  }
}
