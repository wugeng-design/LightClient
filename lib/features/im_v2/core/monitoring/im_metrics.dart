/// IM 统计系统
///
/// 收集流量、时延、异常、队列等指标
///
/// 使用方式:
/// ```dart
/// final metrics = ref.watch(imMetricsProvider);
/// final watch = metrics.startOperation('message_inbound');
/// // ... 操作
/// metrics.endOperation('message_inbound', watch);
/// ```
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/im_config.dart';
import '../logging/im_logger.dart';

// ============================================================================
// Phase 5: 初始化性能指标
// ============================================================================

/// 初始化阶段枚举
enum InitPhase {
  /// 数据库预创建
  dbPreCreate,
  /// XMPP 连接建立
  xmppConnect,
  /// Roster 同步
  rosterSync,
  /// Bookmarks 同步
  bookmarksSync,
  /// 群聊加入（置顶群）
  groupJoinPinned,
  /// 群聊加入（普通群，后台）
  groupJoinBackground,
  /// MAM 同步
  mamSync,
  /// 总耗时（从 connect() 调用到会话列表可见）
  total,
}

/// 单次初始化性能记录
class InitPerformanceRecord {
  /// 记录时间戳
  final DateTime timestamp;

  /// 各阶段耗时 (毫秒)
  final Map<InitPhase, int> phaseDurations;

  /// 总耗时 (毫秒)
  final int totalDurationMs;

  /// 是否成功完成
  final bool success;

  /// 错误信息（如果失败）
  final String? errorMessage;

  const InitPerformanceRecord({
    required this.timestamp,
    required this.phaseDurations,
    required this.totalDurationMs,
    required this.success,
    this.errorMessage,
  });

  Map<String, dynamic> toJson() => {
    'timestamp': timestamp.toIso8601String(),
    'totalMs': totalDurationMs,
    'success': success,
    if (errorMessage != null) 'error': errorMessage,
    'phases': phaseDurations.map(
      (k, v) => MapEntry(k.name, v),
    ),
  };
}

/// 初始化性能收集器
///
/// 用于测量 IM 初始化各阶段的耗时
///
/// 使用方式:
/// ```dart
/// final collector = ref.read(initPerformanceProvider);
/// collector.startInit();
/// // ... 各阶段
/// collector.startPhase(InitPhase.xmppConnect);
/// await xmppConnect();
/// collector.endPhase(InitPhase.xmppConnect);
/// // ...
/// collector.endInit(success: true);
/// ```
class InitPerformanceCollector {
  /// 最近 N 次初始化记录
  final List<InitPerformanceRecord> _records = [];
  static const int _maxRecords = 10;

  /// 当前初始化的计时器
  Stopwatch? _totalTimer;

  /// 各阶段计时器
  final Map<InitPhase, Stopwatch> _phaseTimers = {};

  /// 已完成阶段的耗时
  final Map<InitPhase, int> _phaseDurations = {};

  /// 获取历史记录
  List<InitPerformanceRecord> get records => List.unmodifiable(_records);

  /// 获取最近一次记录
  InitPerformanceRecord? get lastRecord => _records.isNotEmpty ? _records.last : null;

  /// 开始新的初始化计时
  void startInit() {
    // 清理上次未完成的计时
    _totalTimer = Stopwatch()..start();
    _phaseTimers.clear();
    _phaseDurations.clear();
    imLog('📊 [性能] 初始化计时开始', tag: 'InitPerf');
  }

  /// 开始某个阶段的计时
  void startPhase(InitPhase phase) {
    if (_totalTimer == null) {
      imLogWarn('📊 [性能] startPhase 调用前需先调用 startInit', tag: 'InitPerf');
      return;
    }
    _phaseTimers[phase] = Stopwatch()..start();
    imLog('📊 [性能] ${phase.name} 开始', tag: 'InitPerf');
  }

  /// 结束某个阶段的计时
  void endPhase(InitPhase phase) {
    final timer = _phaseTimers[phase];
    if (timer == null) {
      imLogWarn('📊 [性能] ${phase.name} 未开始', tag: 'InitPerf');
      return;
    }
    timer.stop();
    _phaseDurations[phase] = timer.elapsedMilliseconds;
    imLog('📊 [性能] ${phase.name} 完成: ${timer.elapsedMilliseconds}ms', tag: 'InitPerf');
  }

  /// 结束初始化计时并记录
  void endInit({required bool success, String? errorMessage}) {
    final totalTimer = _totalTimer;
    if (totalTimer == null) {
      imLogWarn('📊 [性能] endInit 调用前需先调用 startInit', tag: 'InitPerf');
      return;
    }
    totalTimer.stop();

    // 结束所有未完成的阶段计时
    for (final entry in _phaseTimers.entries) {
      if (entry.value.isRunning) {
        entry.value.stop();
        _phaseDurations[entry.key] = entry.value.elapsedMilliseconds;
      }
    }

    final record = InitPerformanceRecord(
      timestamp: DateTime.now(),
      phaseDurations: Map.from(_phaseDurations),
      totalDurationMs: totalTimer.elapsedMilliseconds,
      success: success,
      errorMessage: errorMessage,
    );

    _records.add(record);
    if (_records.length > _maxRecords) {
      _records.removeAt(0);
    }

    // 打印性能报告
    _printReport(record);

    // 清理
    _totalTimer = null;
    _phaseTimers.clear();
    _phaseDurations.clear();
  }

  /// 打印性能报告
  void _printReport(InitPerformanceRecord record) {
    final buffer = StringBuffer();
    buffer.writeln('');
    buffer.writeln('╔══════════════════════════════════════════╗');
    buffer.writeln('║       IM 初始化性能报告                   ║');
    buffer.writeln('╠══════════════════════════════════════════╣');
    buffer.writeln('║ 总耗时: ${record.totalDurationMs}ms ${record.success ? '✅' : '❌'}');
    buffer.writeln('╠──────────────────────────────────────────╣');

    for (final phase in InitPhase.values) {
      if (phase == InitPhase.total) continue;
      final duration = record.phaseDurations[phase];
      if (duration != null) {
        final percentage = (duration / record.totalDurationMs * 100).toStringAsFixed(1);
        buffer.writeln('║ ${phase.name.padRight(20)} ${duration.toString().padLeft(5)}ms ($percentage%)');
      }
    }

    buffer.writeln('╚══════════════════════════════════════════╝');

    imLog(buffer.toString(), tag: 'InitPerf');
  }

  /// 获取平均耗时统计
  Map<String, dynamic> getAverageStats() {
    if (_records.isEmpty) {
      return {'count': 0, 'message': '暂无记录'};
    }

    final successRecords = _records.where((r) => r.success).toList();
    if (successRecords.isEmpty) {
      return {'count': _records.length, 'successCount': 0, 'message': '无成功记录'};
    }

    // 计算各阶段平均耗时
    final phaseAverages = <String, double>{};
    for (final phase in InitPhase.values) {
      if (phase == InitPhase.total) continue;
      final durations = successRecords
          .map((r) => r.phaseDurations[phase])
          .whereType<int>()
          .toList();
      if (durations.isNotEmpty) {
        phaseAverages[phase.name] = durations.reduce((a, b) => a + b) / durations.length;
      }
    }

    // 计算总耗时平均
    final totalAvg = successRecords.map((r) => r.totalDurationMs).reduce((a, b) => a + b) / successRecords.length;

    return {
      'count': _records.length,
      'successCount': successRecords.length,
      'avgTotalMs': totalAvg.toStringAsFixed(0),
      'phases': phaseAverages.map((k, v) => MapEntry(k, v.toStringAsFixed(0))),
    };
  }

  /// 重置所有记录
  void reset() {
    _records.clear();
    _totalTimer = null;
    _phaseTimers.clear();
    _phaseDurations.clear();
  }
}

/// 初始化性能 Provider
final initPerformanceProvider = Provider<InitPerformanceCollector>((ref) {
  return InitPerformanceCollector();
});

// ============================================================================
// 原有统计系统
// ============================================================================

/// 聚合统计数据
class ImAggregatedMetrics {
  // === 流量统计 ===
  int inboundMessageCount = 0;
  int outboundMessageCount = 0;
  int inboundBytes = 0;
  int outboundBytes = 0;

  // === 处理时延 (毫秒) ===
  final List<int> _totalLatencies = [];

  // === 异常统计 ===
  int totalErrors = 0;
  final Map<String, int> errorsByType = {};
  final Map<String, int> errorsBySource = {};

  // === 队列统计 ===
  int maxQueueDepth = 0;
  int totalEnqueued = 0;
  int totalProcessed = 0;

  // === 连接统计 ===
  int reconnectAttempts = 0;
  int connectionFailures = 0;

  // === 计算属性 ===

  double get avgTotalLatency {
    if (_totalLatencies.isEmpty) return 0;
    return _totalLatencies.reduce((a, b) => a + b) / _totalLatencies.length;
  }

  double get p95TotalLatency => _percentile(_totalLatencies, 95);
  double get p99TotalLatency => _percentile(_totalLatencies, 99);

  double get errorRate {
    final total = inboundMessageCount + outboundMessageCount;
    if (total == 0) return 0;
    return totalErrors / total;
  }

  int get pendingInQueue => totalEnqueued - totalProcessed;

  double _percentile(List<int> values, int p) {
    if (values.isEmpty) return 0;
    final sorted = List<int>.from(values)..sort();
    final index = (sorted.length * p / 100).floor();
    return sorted[index.clamp(0, sorted.length - 1)].toDouble();
  }

  /// 记录时延
  void recordLatency(int ms) {
    _totalLatencies.add(ms);
    // 保留最近 1000 条记录
    if (_totalLatencies.length > 1000) {
      _totalLatencies.removeAt(0);
    }
  }

  /// 重置所有统计
  void reset() {
    inboundMessageCount = 0;
    outboundMessageCount = 0;
    inboundBytes = 0;
    outboundBytes = 0;
    _totalLatencies.clear();
    totalErrors = 0;
    errorsByType.clear();
    errorsBySource.clear();
    maxQueueDepth = 0;
    totalEnqueued = 0;
    totalProcessed = 0;
    reconnectAttempts = 0;
    connectionFailures = 0;
  }
}

/// IM 统计收集器
class ImMetricsCollector {
  final ImAggregatedMetrics _metrics = ImAggregatedMetrics();

  /// 获取当前统计数据
  ImAggregatedMetrics get metrics => _metrics;

  // === 操作计时 ===

  /// 记录操作开始
  Stopwatch startOperation(String operation) {
    return Stopwatch()..start();
  }

  /// 记录操作完成
  void endOperation(
    String operation,
    Stopwatch stopwatch, {
    bool success = true,
    String? errorType,
    int? bytes,
  }) {
    stopwatch.stop();
    final ms = stopwatch.elapsedMilliseconds;

    switch (operation) {
      case 'message_inbound':
        _metrics.inboundMessageCount++;
        _metrics.recordLatency(ms);
        if (bytes != null) _metrics.inboundBytes += bytes;
        break;
      case 'message_outbound':
        _metrics.outboundMessageCount++;
        _metrics.recordLatency(ms);
        if (bytes != null) _metrics.outboundBytes += bytes;
        break;
    }

    if (!success) {
      recordError(errorType ?? 'Unknown', operation);
    }
  }

  // === 错误统计 ===

  /// 记录错误
  void recordError(String errorType, String source) {
    _metrics.totalErrors++;
    _metrics.errorsByType[errorType] =
        (_metrics.errorsByType[errorType] ?? 0) + 1;
    _metrics.errorsBySource[source] =
        (_metrics.errorsBySource[source] ?? 0) + 1;
  }

  // === 队列统计 ===

  /// 记录队列深度
  void recordQueueDepth(int depth) {
    _metrics.maxQueueDepth = max(_metrics.maxQueueDepth, depth);
  }

  /// 记录入队
  void recordEnqueue(int count) {
    _metrics.totalEnqueued += count;
  }

  /// 记录出队
  void recordDequeue(int count) {
    _metrics.totalProcessed += count;
  }

  // === 连接统计 ===

  /// 记录重连尝试
  void recordReconnectAttempt() {
    _metrics.reconnectAttempts++;
  }

  /// 记录连接失败
  void recordConnectionFailure() {
    _metrics.connectionFailures++;
  }

  // === 检查警告 ===

  /// 检查指标是否超过阈值
  List<String> checkThresholds(ImConfig config) {
    final warnings = <String>[];

    if (_metrics.avgTotalLatency > config.warnTotalLatencyMs) {
      warnings.add(
          '端到端时延过高: ${_metrics.avgTotalLatency.toStringAsFixed(0)}ms (阈值: ${config.warnTotalLatencyMs}ms)');
    }

    if (_metrics.maxQueueDepth > config.warnQueueDepth) {
      warnings.add(
          '队列深度过高: ${_metrics.maxQueueDepth} (阈值: ${config.warnQueueDepth})');
    }

    if (_metrics.errorRate > config.warnErrorRate) {
      warnings.add(
          '错误率过高: ${(_metrics.errorRate * 100).toStringAsFixed(1)}% (阈值: ${(config.warnErrorRate * 100).toStringAsFixed(0)}%)');
    }

    return warnings;
  }

  // === 导出 ===

  /// 导出为 JSON（用于调试页面）
  Map<String, dynamic> toJson() => {
        'traffic': {
          'inbound': {
            'count': _metrics.inboundMessageCount,
            'bytes': _metrics.inboundBytes,
          },
          'outbound': {
            'count': _metrics.outboundMessageCount,
            'bytes': _metrics.outboundBytes,
          },
        },
        'latency': {
          'avg_ms': _metrics.avgTotalLatency.toStringAsFixed(2),
          'p95_ms': _metrics.p95TotalLatency.toStringAsFixed(2),
          'p99_ms': _metrics.p99TotalLatency.toStringAsFixed(2),
        },
        'errors': {
          'total': _metrics.totalErrors,
          'rate': '${(_metrics.errorRate * 100).toStringAsFixed(2)}%',
          'by_type': _metrics.errorsByType,
          'by_source': _metrics.errorsBySource,
        },
        'queue': {
          'max_depth': _metrics.maxQueueDepth,
          'enqueued': _metrics.totalEnqueued,
          'processed': _metrics.totalProcessed,
          'pending': _metrics.pendingInQueue,
        },
        'connection': {
          'reconnect_attempts': _metrics.reconnectAttempts,
          'failures': _metrics.connectionFailures,
        },
      };

  /// 重置所有统计
  void reset() {
    _metrics.reset();
  }
}

/// IM 统计 Provider
///
/// 单例收集器，整个应用共享
final imMetricsProvider = Provider<ImMetricsCollector>((ref) {
  return ImMetricsCollector();
});
