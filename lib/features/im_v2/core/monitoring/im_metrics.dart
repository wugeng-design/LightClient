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

// ============================================================================
// v2 API 调用监控
// ============================================================================

/// API 端点类型
enum ApiEndpoint {
  /// 会话列表 /api/v2/im/conversations
  conversationList,

  /// 单个会话 /api/v2/im/conversations/by-jid/:jid
  conversationByJid,

  /// 群成员 /api/v2/im/conversations/:id/members
  members,
}

/// 单个 API 调用记录
class ApiCallRecord {
  final ApiEndpoint endpoint;
  final DateTime timestamp;
  final int durationMs;
  final bool success;
  final String? errorMessage;
  final String? param; // JID 或其他参数

  const ApiCallRecord({
    required this.endpoint,
    required this.timestamp,
    required this.durationMs,
    required this.success,
    this.errorMessage,
    this.param,
  });
}

/// v2 API 调用统计收集器
///
/// 用于跟踪和分析 v2 API 的调用频率和性能
///
/// 功能：
/// - 记录每个端点的调用次数、成功/失败
/// - 记录最近 N 次调用的详细信息
/// - 提供防抖检查（某个 JID 在 N 秒内是否已调用）
///
/// 使用方式：
/// ```dart
/// final collector = ref.read(apiCallMetricsProvider);
///
/// // 记录调用
/// final stopwatch = Stopwatch()..start();
/// try {
///   final result = await apiDatasource.getConversationByJid(jid);
///   stopwatch.stop();
///   collector.recordCall(ApiEndpoint.conversationByJid, stopwatch, param: jid);
/// } catch (e) {
///   stopwatch.stop();
///   collector.recordCall(ApiEndpoint.conversationByJid, stopwatch, param: jid, error: e.toString());
/// }
///
/// // 防抖检查
/// if (collector.shouldDebounce(ApiEndpoint.conversationByJid, jid, Duration(seconds: 10))) {
///   return; // 跳过调用
/// }
/// ```
class ApiCallMetricsCollector {
  /// 每个端点的统计
  final Map<ApiEndpoint, _EndpointStats> _stats = {
    for (final e in ApiEndpoint.values) e: _EndpointStats(),
  };

  /// 最近调用记录
  final List<ApiCallRecord> _recentCalls = [];
  static const int _maxRecentCalls = 50;

  /// 每个 JID 的最后调用时间（用于防抖）
  final Map<String, DateTime> _lastCallByJid = {};

  /// 记录 API 调用
  void recordCall(
    ApiEndpoint endpoint,
    Stopwatch stopwatch, {
    String? param,
    String? error,
  }) {
    final durationMs = stopwatch.elapsedMilliseconds;
    final success = error == null;
    final now = DateTime.now();

    // 更新端点统计
    final stats = _stats[endpoint]!;
    stats.totalCalls++;
    if (success) {
      stats.successCount++;
    } else {
      stats.failureCount++;
    }
    stats.totalDurationMs += durationMs;
    stats.lastCallTime = now;

    // 添加详细记录
    _recentCalls.add(ApiCallRecord(
      endpoint: endpoint,
      timestamp: now,
      durationMs: durationMs,
      success: success,
      errorMessage: error,
      param: param,
    ));
    if (_recentCalls.length > _maxRecentCalls) {
      _recentCalls.removeAt(0);
    }

    // 更新 JID 最后调用时间
    if (param != null) {
      final key = '${endpoint.name}:$param';
      _lastCallByJid[key] = now;
    }

    // 打印日志
    final status = success ? '✓' : '✗';
    imLog(
      '📡 API [$status] ${endpoint.name} ${durationMs}ms ${param ?? ''}',
      tag: 'ApiMetrics',
    );
  }

  /// 检查是否应该防抖（跳过调用）
  ///
  /// 如果同一个 JID 在指定时间内已经调用过，返回 true
  bool shouldDebounce(ApiEndpoint endpoint, String jid, Duration duration) {
    final key = '${endpoint.name}:$jid';
    final lastCall = _lastCallByJid[key];
    if (lastCall == null) return false;

    final elapsed = DateTime.now().difference(lastCall);
    return elapsed < duration;
  }

  /// 获取防抖剩余时间（毫秒），如果不需要防抖返回 0
  int getDebounceRemainingMs(ApiEndpoint endpoint, String jid, Duration duration) {
    final key = '${endpoint.name}:$jid';
    final lastCall = _lastCallByJid[key];
    if (lastCall == null) return 0;

    final elapsed = DateTime.now().difference(lastCall);
    if (elapsed >= duration) return 0;

    return (duration - elapsed).inMilliseconds;
  }

  /// 获取端点统计（返回 JSON 格式）
  Map<String, dynamic> getStatsJson(ApiEndpoint endpoint) => _stats[endpoint]!.toJson();

  /// 获取最近调用记录
  List<ApiCallRecord> get recentCalls => List.unmodifiable(_recentCalls);

  /// 导出为 JSON
  Map<String, dynamic> toJson() => {
        'endpoints': {
          for (final e in ApiEndpoint.values)
            e.name: _stats[e]!.toJson(),
        },
        'recentCallsCount': _recentCalls.length,
      };

  /// 重置所有统计
  void reset() {
    for (final stats in _stats.values) {
      stats.reset();
    }
    _recentCalls.clear();
    _lastCallByJid.clear();
    imLog('📡 API 调用统计已重置', tag: 'ApiMetrics');
  }
}

/// 端点统计数据
class _EndpointStats {
  int totalCalls = 0;
  int successCount = 0;
  int failureCount = 0;
  int totalDurationMs = 0;
  DateTime? lastCallTime;

  double get avgDurationMs =>
      totalCalls > 0 ? totalDurationMs / totalCalls : 0;

  double get successRate =>
      totalCalls > 0 ? successCount / totalCalls : 0;

  Map<String, dynamic> toJson() => {
        'totalCalls': totalCalls,
        'successCount': successCount,
        'failureCount': failureCount,
        'avgDurationMs': avgDurationMs.toStringAsFixed(1),
        'successRate': '${(successRate * 100).toStringAsFixed(1)}%',
        'lastCallTime': lastCallTime?.toIso8601String(),
      };

  void reset() {
    totalCalls = 0;
    successCount = 0;
    failureCount = 0;
    totalDurationMs = 0;
    lastCallTime = null;
  }
}

/// v2 API 调用统计 Provider
///
/// 单例收集器，整个应用共享
final apiCallMetricsProvider = Provider<ApiCallMetricsCollector>((ref) {
  return ApiCallMetricsCollector();
});
