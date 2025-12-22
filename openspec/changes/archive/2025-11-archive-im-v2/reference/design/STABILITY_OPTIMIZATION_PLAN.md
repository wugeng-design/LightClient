# IM V2 稳定性优化方案

> **序号**: DOC-IM-007
> **创建日期**: 2025-11-19
> **最后更新**: 2025-11-20
> **状态**: ⏳ 待实施 (Phase 10 完成后)
> **前置文档**: DOC-IM-005
> **后续文档**: (待定)
>
> **创建原因**: 基于架构风险分析制定系统性优化计划，解决资源管理、错误处理等问题

---

## 1. 背景

### 1.1 问题发现

通过代码审查发现 IM V2 架构存在以下风险：

| 类别 | 严重性 | 数量 | 典型问题 |
|------|--------|------|----------|
| 资源管理 | 🔴 HIGH | 3 | 内存泄漏 |
| 错误处理 | 🟡 MEDIUM | 4 | 静默失败 |
| 并发问题 | 🟡 MEDIUM | 3 | 竞态条件 |
| 网络韧性 | 🟡 MEDIUM | 3 | 断线恢复 |

### 1.2 风险影响

**用户体验**:
- 消息发送失败但无提示
- 断网后需手动重连
- 长时间使用内存增长

**数据可靠性**:
- 乐观更新无回滚，重启后消息丢失
- 数据库写入失败无重试
- 状态分歧（UI vs 数据库）

**可维护性**:
- 错误只打印日志，无法监控
- 多层 catch 信息丢失
- 无法追踪订阅泄漏

---

## 2. 优化目标

### 2.1 核心原则

1. **单一真相源** - 数据库是唯一权威数据源
2. **失败可见** - 任何错误都要传播到 UI
3. **资源可控** - 所有订阅都要可追踪和释放
4. **自动恢复** - 网络问题自动重试

### 2.2 成功指标

| 指标 | 当前 | 目标 |
|------|------|------|
| 内存泄漏 | 可能 | 0 |
| 静默失败 | 多处 | 0 |
| 自动重连 | 无 | 支持 |
| 错误可见 | 否 | 是 |

---

## 3. 技术方案

### 3.0 架构简化: 单一真相源

#### 3.0.1 问题: 双重数据源

当前架构存在两个数据源：

```dart
// 问题：内存和数据库同时存储消息
class ImStateV2 {
  final Map<String, List<ImMessage>> conversations;  // 内存
  final Map<String, int> unreadCounts;               // 内存
}

// 同时数据库也存储
// 两条更新路径导致不一致风险
```

**不一致场景**:
- 消息顺序不一致（事件到达顺序 vs DB timestamp）
- 未读数不同步
- 重启后内存状态丢失

#### 3.0.2 解决方案: 数据库为唯一真相源

**核心改动**:
1. 移除 ImStateV2 中的 `conversations` 和 `unreadCounts`
2. 消息通过 Drift StreamProvider 直接获取
3. EventBus 只处理瞬态事件

```dart
// 简化后的 ImStateV2
class ImStateV2 {
  final ConnectionState connectionState;
  final Map<String, String> chatStates;    // 瞬态，不入库
  final Map<String, bool> presenceStates;  // 瞬态，不入库
  final SystemError? lastError;
  // 移除 conversations 和 unreadCounts
}

// 消息从数据库直接 watch
final conversationMessagesProvider = StreamProvider.family<List<ImMessage>, String>((ref, convId) {
  final dao = ref.watch(messagesDaoProvider);
  return dao.watchConversationMessages(convId);
});

// 未读数从数据库直接 watch
final unreadCountProvider = StreamProvider.family<int, String>((ref, convId) {
  final dao = ref.watch(conversationsDaoProvider);
  return dao.watchUnreadCount(convId);
});
```

#### 3.0.3 数据库优先发送流程

```dart
Future<void> sendMessage(String convId, String body) async {
  final message = ImMessage(
    id: MessageIdGenerator.generate(),
    conversationJid: convId,
    body: body,
    status: MessageStatus.sending,
    timestamp: DateTime.now(),
  );

  // 1. 先入库（UI 通过 Drift watch 自动更新）
  await _messagesDao.insertMessage(message.toCompanion());

  // 2. 发送到服务器
  try {
    await _xmppDataSource.sendMessage(...);
    await _messagesDao.updateStatus(message.id, MessageStatus.sent);
  } catch (e) {
    await _messagesDao.updateStatus(message.id, MessageStatus.failed);
  }
}
```

**收益**:
- 消除内存/数据库不一致风险
- 简化状态管理（不需要回滚机制）
- 减少代码量 ~150 行
- 减少测试用例 ~15 个
- 延迟增加仅 ~50ms（用户无感知）

---

### 3.1 Phase A: 基础稳定性

#### 3.1.1 EventBus 订阅追踪

**问题**:
```dart
// 当前：无法追踪订阅
final _controller = StreamController<IMEvent>.broadcast();

Stream<T> on<T extends IMEvent>() =>
    stream.where((event) => event is T).cast<T>();
```

**方案**:
```dart
class EventBus {
  final _controller = StreamController<IMEvent>.broadcast();
  final Set<StreamSubscription> _subscriptions = {};

  /// 注册订阅（自动追踪）
  StreamSubscription<T> subscribe<T extends IMEvent>(
    void Function(T) handler,
  ) {
    final sub = on<T>().listen(handler);
    _subscriptions.add(sub);
    return sub;
  }

  /// 取消订阅
  void unsubscribe(StreamSubscription sub) {
    sub.cancel();
    _subscriptions.remove(sub);
  }

  /// 释放所有资源
  void dispose() {
    for (final sub in _subscriptions) {
      sub.cancel();
    }
    _subscriptions.clear();
    _controller.close();
  }

  /// 调试：获取活跃订阅数
  int get activeSubscriptionCount => _subscriptions.length;
}
```

**为什么这样做**:
- 集中管理订阅，便于调试
- dispose 时确保全部取消
- 可监控订阅数量，发现泄漏

**潜在问题**:
- 订阅者需改用 `subscribe()` 而非 `on().listen()`
- 需要更新所有现有订阅代码

**缓解措施**:
- 保留 `on()` 方法兼容旧代码
- 在 debug 模式下警告未追踪的订阅

---

#### 3.1.2 错误事件传播

**问题**:
```dart
// 多处静默捕获
} catch (e, stack) {
  debugPrint('❌ Pipeline error: $e');
  // UI 不知道！
}
```

**方案**:

1. 定义错误事件:
```dart
/// 系统错误事件
class SystemError extends IMEvent {
  final String source;      // 错误来源：pipeline/persistence/network
  final String message;     // 错误信息
  final bool isRecoverable; // 是否可恢复
  final String? code;       // 错误代码（可选）

  SystemError({
    required this.source,
    required this.message,
    this.isRecoverable = true,
    this.code,
  });
}
```

2. 各层发送错误:
```dart
// MessagePipeline
} catch (e, stack) {
  debugPrint('❌ Pipeline error: $e');
  _eventBus.emit(SystemError(
    source: 'pipeline',
    message: '消息处理失败: ${e.toString()}',
    isRecoverable: true,
  ));
}

// PersistenceQueue
} catch (e, stack) {
  debugPrint('❌ PersistenceQueue error: $e');
  _eventBus.emit(SystemError(
    source: 'persistence',
    message: '数据保存失败: ${e.toString()}',
    isRecoverable: false,  // 数据库错误通常不可恢复
  ));
}
```

3. UI 层处理:
```dart
// ImNotifierV2
_eventBus.subscribe<SystemError>((error) {
  state = state.copyWith(
    lastError: error,
    hasError: true,
  );

  // 不可恢复错误需要用户处理
  if (!error.isRecoverable) {
    // 触发 UI 显示错误对话框
  }
});
```

**为什么这样做**:
- 统一错误传播路径
- 区分可恢复/不可恢复错误
- UI 可以根据错误类型采取不同处理

**潜在问题**:
- 错误事件过多可能淹没 UI
- 需要定义错误去重策略

**缓解措施**:
- 相同错误短时间内只发送一次（debounce）
- 可恢复错误不显示对话框，只显示 toast

---

#### 3.1.3 PersistenceQueue 同步锁

**问题**:
```dart
// 竞态条件
if (_isProcessing || _queue.isEmpty) return;
_isProcessing = true;  // 检查和设置不是原子的
```

**方案**:
```dart
class PersistenceQueue {
  Completer<void>? _processingLock;

  Future<void> enqueue(List<PersistenceAction> actions) async {
    if (actions.isEmpty) return;
    _queue.addAll(actions);
    await _processQueue();
  }

  Future<void> _processQueue() async {
    // 如果正在处理，等待完成后再检查
    if (_processingLock != null) {
      await _processingLock!.future;
      // 递归检查是否还有待处理
      if (_queue.isNotEmpty) {
        return _processQueue();
      }
      return;
    }

    if (_queue.isEmpty) return;

    // 获取锁
    _processingLock = Completer<void>();

    try {
      await _db.transaction(() async {
        while (_queue.isNotEmpty) {
          final action = _queue.removeFirst();
          await _executeAction(action);
        }
      });
    } catch (e, stack) {
      debugPrint('❌ PersistenceQueue error: $e');
      _eventBus.emit(SystemError(
        source: 'persistence',
        message: e.toString(),
        isRecoverable: false,
      ));
    } finally {
      // 释放锁
      _processingLock!.complete();
      _processingLock = null;
    }
  }
}
```

**为什么这样做**:
- Completer 作为异步锁，保证串行执行
- 等待现有处理完成后再检查队列
- 避免多个事务同时运行

**潜在问题**:
- 高并发时可能造成等待链
- 死锁风险（如果 complete() 未调用）

**缓解措施**:
- 使用 try-finally 确保锁释放
- 添加超时机制防止永久等待

---

### 3.2 Phase B: 可靠性增强

#### 3.2.1 ImNotifierV2 简化（配合单一真相源）

**改动**:
移除 MessageReceived 处理，消息通过 Drift watch 自动更新

```dart
class ImNotifierV2 extends StateNotifier<ImStateV2> {
  ImNotifierV2(...) : super(ImStateV2.initial()) {
    // 只订阅瞬态事件
    _eventBus.on<ConnectionStateChanged>().listen(_handleConnection);
    _eventBus.on<ChatStateChanged>().listen(_handleChatState);
    _eventBus.on<PresenceChanged>().listen(_handlePresence);
    _eventBus.on<SystemError>().listen(_handleError);

    // 不再订阅 MessageReceived
    // 消息通过 Drift watch 自动更新 UI
  }

  // 移除 _handleMessageReceived
  // 移除 _handleConversationUpdated
}
```

**UI 层改造**:
```dart
class ConversationPage extends ConsumerWidget {
  final String conversationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 消息直接从数据库 watch
    final messagesAsync = ref.watch(conversationMessagesProvider(conversationId));

    // 瞬态状态从 notifier 获取
    final chatState = ref.watch(
      imNotifierProvider.select((s) => s.chatStates[conversationId])
    );

    return messagesAsync.when(
      data: (messages) => MessageListView(messages: messages),
      loading: () => LoadingIndicator(),
      error: (e, _) => ErrorView(e),
    );
  }
}
```

**工作量**: 1 小时（主要是删代码）

---

#### 3.2.2 智能重连机制

**场景区分**:

| 场景 | 行为 | 原因 |
|------|------|------|
| 手动连接失败 | 不重连，直接报错 | 可能是配置错误（地址/密码） |
| 使用中断线 | 自动重连 2 次 | 可能是网络抖动 |
| 重连失败 | 停止，等待手动触发 | 避免无限循环 |

**问题**:
- 手动连接失败时自动重连会掩盖配置错误
- 使用中断线需要自动恢复

**方案**:
```dart
class XmppDataSourceSlim {
  int _reconnectAttempts = 0;
  static const int maxReconnectAttempts = 2;  // 只重试 2 次
  Timer? _reconnectTimer;

  String? _lastJid;
  String? _lastPassword;
  String? _lastHost;

  // 区分手动连接和运行时断线
  bool _hasConnectedSuccessfully = false;

  Future<void> connect({
    required String jid,
    required String password,
    required String host,
  }) async {
    _lastJid = jid;
    _lastPassword = password;
    _lastHost = host;

    _connectionState = ConnectionState.connecting;
    _eventBus.emit(ConnectionStateChanged(_connectionState));

    try {
      await _whixp!.connect();
    } catch (e) {
      _connectionState = ConnectionState.error;
      _eventBus.emit(ConnectionStateChanged(
        _connectionState,
        errorMessage: e.toString(),
      ));

      // 手动连接失败：不自动重连
      if (!_hasConnectedSuccessfully) {
        rethrow;  // 让调用方显示错误
      }
    }
  }

  void _setupEventHandlers() {
    _whixp!.addEventHandler('session_started', (_) {
      _hasConnectedSuccessfully = true;  // 标记成功连接过
      _reconnectAttempts = 0;
    });

    _whixp!.addEventHandler('disconnected', (_) async {
      _connectionState = ConnectionState.disconnected;
      _eventBus.emit(ConnectionStateChanged(_connectionState));

      // 只有成功连接过才自动重连
      if (_hasConnectedSuccessfully) {
        _scheduleReconnect();
      }
    });
  }

  void _scheduleReconnect() {
    if (_reconnectAttempts >= maxReconnectAttempts) {
      _eventBus.emit(SystemError(
        source: 'network',
        message: '网络连接失败，请手动重试',
        isRecoverable: true,
      ));
      return;
    }

    final delay = Duration(seconds: 2 * (_reconnectAttempts + 1));  // 2s, 4s
    _reconnectAttempts++;

    _connectionState = ConnectionState.reconnecting;
    _eventBus.emit(ConnectionStateChanged(
      _connectionState,
      reconnectAttempt: _reconnectAttempts,
      maxAttempts: maxReconnectAttempts,
    ));

    _reconnectTimer = Timer(delay, () async {
      try {
        await _reconnect();
      } catch (e) {
        _scheduleReconnect();
      }
    });
  }

  /// 用户手动触发重连
  Future<void> manualReconnect() async {
    cancelReconnect();
    _reconnectAttempts = 0;
    await _reconnect();
  }

  void cancelReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
  }
}
```

**流程**:
```
手动连接失败 → 直接报错，用户检查配置
使用中断线 → 自动重连 2 次 → 停止，等待手动重试
```

**为什么这样做**:
- 首次失败可能是配置错误，不应自动重试
- 运行时断线可能是网络抖动，值得重试
- 2 次重试足够应对短暂网络问题
- 超过 2 次说明问题严重，需要用户介入

**潜在问题**:
- 密码存储在内存中有安全风险

**缓解措施**:
- 后续可改用 FlutterSecureStorage

---

### 3.3 Phase C: 性能优化

#### 3.3.1 背压处理

**问题**:
- MAM 同步大量消息可能 OOM
- 队列无限增长

**方案**:
```dart
class PersistenceQueue {
  static const int maxQueueSize = 100;
  static const Duration backpressureDelay = Duration(milliseconds: 50);

  Future<void> enqueue(List<PersistenceAction> actions) async {
    if (actions.isEmpty) return;

    // 背压：队列满时等待
    while (_queue.length >= maxQueueSize) {
      await Future.delayed(backpressureDelay);
    }

    _queue.addAll(actions);
    await _processQueue();
  }
}
```

**为什么这样做**:
- 简单有效的背压机制
- 限制内存使用
- 生产者自动减速

**潜在问题**:
- 可能阻塞消息接收
- 延迟增加

**缓解措施**:
- 阈值可配置
- 监控队列大小并告警

---

### 3.4 可观测性: ImMetrics 统计系统

#### 3.4.1 需求分析

**监控场景**:
- 消息处理是否有瓶颈？
- 哪个阶段耗时最长？
- 异常发生频率和分布？
- 系统负载情况？

**核心指标**:

| 类别 | 指标 | 用途 |
|------|------|------|
| 流量 | 入站/出站消息数 | 了解系统负载 |
| 时延 | 各阶段处理时长 | 发现瓶颈 |
| 异常 | 错误次数和类型 | 问题诊断 |
| 队列 | 队列深度和等待时间 | 背压监控 |

#### 3.4.2 数据模型

```dart
/// 单次操作的统计记录
class ImOperationMetric {
  final String operation;      // 操作名称
  final DateTime startTime;
  final Duration duration;
  final bool success;
  final String? errorType;
  final Map<String, dynamic>? extra;  // 扩展数据

  ImOperationMetric({
    required this.operation,
    required this.startTime,
    required this.duration,
    required this.success,
    this.errorType,
    this.extra,
  });
}

/// 聚合统计数据
class ImAggregatedMetrics {
  // === 流量统计 ===
  int inboundMessageCount = 0;
  int outboundMessageCount = 0;
  int inboundBytes = 0;
  int outboundBytes = 0;

  // === 处理时延 (毫秒) ===
  final List<int> parseLatencies = [];      // XML 解析
  final List<int> processLatencies = [];    // 业务处理
  final List<int> persistLatencies = [];    // 数据库写入
  final List<int> totalLatencies = [];      // 端到端

  // === 异常统计 ===
  int totalErrors = 0;
  final Map<String, int> errorsByType = {}; // 按类型分组
  final Map<String, int> errorsByStage = {}; // 按阶段分组

  // === 队列统计 ===
  int maxQueueDepth = 0;
  int totalEnqueued = 0;
  int totalProcessed = 0;
  final List<int> queueWaitTimes = [];

  // === 计算属性 ===
  double get avgParseLatency => _average(parseLatencies);
  double get avgProcessLatency => _average(processLatencies);
  double get avgPersistLatency => _average(persistLatencies);
  double get avgTotalLatency => _average(totalLatencies);

  double get p95TotalLatency => _percentile(totalLatencies, 95);
  double get p99TotalLatency => _percentile(totalLatencies, 99);

  double get errorRate => totalErrors / (inboundMessageCount + 1);

  double _average(List<int> values) {
    if (values.isEmpty) return 0;
    return values.reduce((a, b) => a + b) / values.length;
  }

  double _percentile(List<int> values, int p) {
    if (values.isEmpty) return 0;
    final sorted = List<int>.from(values)..sort();
    final index = (sorted.length * p / 100).floor();
    return sorted[index.clamp(0, sorted.length - 1)].toDouble();
  }
}
```

#### 3.4.3 收集器实现

```dart
/// IM 统计收集器
class ImMetricsCollector {
  final ImAggregatedMetrics _metrics = ImAggregatedMetrics();
  final List<ImOperationMetric> _recentOperations = [];
  static const int maxRecentOperations = 100;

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
    Map<String, dynamic>? extra,
  }) {
    stopwatch.stop();
    final metric = ImOperationMetric(
      operation: operation,
      startTime: DateTime.now().subtract(stopwatch.elapsed),
      duration: stopwatch.elapsed,
      success: success,
      errorType: errorType,
      extra: extra,
    );

    _recordMetric(metric);
  }

  void _recordMetric(ImOperationMetric metric) {
    // 保留最近操作
    _recentOperations.add(metric);
    if (_recentOperations.length > maxRecentOperations) {
      _recentOperations.removeAt(0);
    }

    // 更新聚合数据
    final ms = metric.duration.inMilliseconds;

    switch (metric.operation) {
      case 'parse':
        _metrics.parseLatencies.add(ms);
        break;
      case 'process':
        _metrics.processLatencies.add(ms);
        break;
      case 'persist':
        _metrics.persistLatencies.add(ms);
        break;
      case 'message_inbound':
        _metrics.inboundMessageCount++;
        _metrics.totalLatencies.add(ms);
        if (metric.extra?['bytes'] != null) {
          _metrics.inboundBytes += metric.extra!['bytes'] as int;
        }
        break;
      case 'message_outbound':
        _metrics.outboundMessageCount++;
        if (metric.extra?['bytes'] != null) {
          _metrics.outboundBytes += metric.extra!['bytes'] as int;
        }
        break;
    }

    // 记录错误
    if (!metric.success) {
      _metrics.totalErrors++;
      if (metric.errorType != null) {
        _metrics.errorsByType[metric.errorType!] =
            (_metrics.errorsByType[metric.errorType!] ?? 0) + 1;
      }
      _metrics.errorsByStage[metric.operation] =
          (_metrics.errorsByStage[metric.operation] ?? 0) + 1;
    }
  }

  /// 记录队列状态
  void recordQueueDepth(int depth) {
    if (depth > _metrics.maxQueueDepth) {
      _metrics.maxQueueDepth = depth;
    }
  }

  void recordEnqueue() => _metrics.totalEnqueued++;
  void recordDequeue(int waitTimeMs) {
    _metrics.totalProcessed++;
    _metrics.queueWaitTimes.add(waitTimeMs);
  }

  /// 获取当前统计
  ImAggregatedMetrics get metrics => _metrics;

  /// 获取最近操作
  List<ImOperationMetric> get recentOperations =>
      List.unmodifiable(_recentOperations);

  /// 重置统计
  void reset() {
    _recentOperations.clear();
    // 重置 _metrics 各字段...
  }

  /// 导出为 JSON (用于调试页面)
  Map<String, dynamic> toJson() => {
    'inbound': {
      'count': _metrics.inboundMessageCount,
      'bytes': _metrics.inboundBytes,
    },
    'outbound': {
      'count': _metrics.outboundMessageCount,
      'bytes': _metrics.outboundBytes,
    },
    'latency': {
      'parse_avg_ms': _metrics.avgParseLatency.toStringAsFixed(2),
      'process_avg_ms': _metrics.avgProcessLatency.toStringAsFixed(2),
      'persist_avg_ms': _metrics.avgPersistLatency.toStringAsFixed(2),
      'total_avg_ms': _metrics.avgTotalLatency.toStringAsFixed(2),
      'total_p95_ms': _metrics.p95TotalLatency.toStringAsFixed(2),
      'total_p99_ms': _metrics.p99TotalLatency.toStringAsFixed(2),
    },
    'errors': {
      'total': _metrics.totalErrors,
      'rate': '${(_metrics.errorRate * 100).toStringAsFixed(2)}%',
      'by_type': _metrics.errorsByType,
      'by_stage': _metrics.errorsByStage,
    },
    'queue': {
      'max_depth': _metrics.maxQueueDepth,
      'total_enqueued': _metrics.totalEnqueued,
      'total_processed': _metrics.totalProcessed,
      'avg_wait_ms': _metrics.queueWaitTimes.isEmpty
          ? 0
          : (_metrics.queueWaitTimes.reduce((a, b) => a + b) /
              _metrics.queueWaitTimes.length).toStringAsFixed(2),
    },
  };
}
```

#### 3.4.4 埋点示例

```dart
// MessagePipeline 埋点
class MessagePipeline {
  final ImMetricsCollector _metrics;

  Future<void> ingestMessage(XmlElement stanza) async {
    final totalWatch = _metrics.startOperation('message_inbound');

    try {
      // 解析阶段
      final parseWatch = _metrics.startOperation('parse');
      final parsed = _parseStanza(stanza);
      _metrics.endOperation('parse', parseWatch);

      // 处理阶段
      final processWatch = _metrics.startOperation('process');
      final actions = await _processMessage(parsed);
      _metrics.endOperation('process', processWatch);

      // 持久化阶段
      final persistWatch = _metrics.startOperation('persist');
      await _persistenceQueue.enqueue(actions);
      _metrics.endOperation('persist', persistWatch);

      // 完成
      _metrics.endOperation('message_inbound', totalWatch, extra: {
        'bytes': stanza.toXmlString().length,
      });
    } catch (e) {
      _metrics.endOperation(
        'message_inbound',
        totalWatch,
        success: false,
        errorType: e.runtimeType.toString(),
      );
      rethrow;
    }
  }
}

// PersistenceQueue 埋点
class PersistenceQueue {
  final ImMetricsCollector _metrics;

  Future<void> enqueue(List<PersistenceAction> actions) async {
    final enqueueTime = DateTime.now();
    _metrics.recordEnqueue();
    _metrics.recordQueueDepth(_queue.length);

    // ... 入队逻辑

    // 处理时记录等待时间
    final waitTime = DateTime.now().difference(enqueueTime).inMilliseconds;
    _metrics.recordDequeue(waitTime);
  }
}

// 发送消息埋点
Future<void> sendMessage(String to, String body) async {
  final watch = _metrics.startOperation('message_outbound');

  try {
    await _xmppDataSource.sendMessage(to, body);
    _metrics.endOperation('message_outbound', watch, extra: {
      'bytes': body.length,
    });
  } catch (e) {
    _metrics.endOperation(
      'message_outbound',
      watch,
      success: false,
      errorType: e.runtimeType.toString(),
    );
    rethrow;
  }
}
```

#### 3.4.5 调试页面展示

在 `ImDebugPage` 中添加统计面板：

```dart
class ImMetricsPanel extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final metrics = ref.watch(imMetricsProvider);
    final data = metrics.toJson();

    return Card(
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('IM 统计', style: Theme.of(context).textTheme.titleLarge),
            Divider(),

            // 流量
            _buildSection('流量', [
              '入站: ${data['inbound']['count']} 条 (${_formatBytes(data['inbound']['bytes'])})',
              '出站: ${data['outbound']['count']} 条 (${_formatBytes(data['outbound']['bytes'])})',
            ]),

            // 时延
            _buildSection('时延', [
              '解析: ${data['latency']['parse_avg_ms']} ms',
              '处理: ${data['latency']['process_avg_ms']} ms',
              '持久化: ${data['latency']['persist_avg_ms']} ms',
              '端到端: ${data['latency']['total_avg_ms']} ms (P95: ${data['latency']['total_p95_ms']} ms)',
            ]),

            // 错误
            _buildSection('错误', [
              '总数: ${data['errors']['total']} (${data['errors']['rate']})',
              '按类型: ${data['errors']['by_type']}',
            ]),

            // 队列
            _buildSection('队列', [
              '最大深度: ${data['queue']['max_depth']}',
              '平均等待: ${data['queue']['avg_wait_ms']} ms',
            ]),

            // 重置按钮
            ElevatedButton(
              onPressed: () => ref.read(imMetricsProvider).reset(),
              child: Text('重置统计'),
            ),
          ],
        ),
      ),
    );
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }
}
```

#### 3.4.6 关键指标警告阈值

```dart
class ImMetricsThresholds {
  static const int warnTotalLatencyMs = 500;    // 端到端超过 500ms 警告
  static const int warnPersistLatencyMs = 100;  // 持久化超过 100ms 警告
  static const int warnQueueDepth = 50;         // 队列深度超过 50 警告
  static const double warnErrorRate = 0.05;     // 错误率超过 5% 警告

  static List<String> checkMetrics(ImAggregatedMetrics metrics) {
    final warnings = <String>[];

    if (metrics.avgTotalLatency > warnTotalLatencyMs) {
      warnings.add('端到端时延过高: ${metrics.avgTotalLatency.toStringAsFixed(0)}ms');
    }
    if (metrics.avgPersistLatency > warnPersistLatencyMs) {
      warnings.add('持久化时延过高: ${metrics.avgPersistLatency.toStringAsFixed(0)}ms');
    }
    if (metrics.maxQueueDepth > warnQueueDepth) {
      warnings.add('队列深度过高: ${metrics.maxQueueDepth}');
    }
    if (metrics.errorRate > warnErrorRate) {
      warnings.add('错误率过高: ${(metrics.errorRate * 100).toStringAsFixed(1)}%');
    }

    return warnings;
  }
}
```

**收益**:
- 实时了解系统健康状态
- 快速定位性能瓶颈
- 量化优化效果
- 异常可追溯

**工作量**: 2 小时

---

### 3.5 配置管理: ImConfig 统一配置

#### 3.5.1 问题: 配置分散

当前硬编码数字散落在各文件中：

```dart
// persistence_queue.dart
await Future.delayed(Duration(milliseconds: 10));

// xmpp_datasource_slim.dart
static const int maxReconnectAttempts = 2;
final delay = Duration(seconds: 2 * (_reconnectAttempts + 1));

// message_processor.dart
const previewMaxLength = 50;

// im_notifier.dart
Timer(Duration(milliseconds: 300), () => ...);  // debounce
```

**问题**:
- 难以找到所有可调参数
- 测试时无法模拟不同配置
- 生产/开发环境无法区分
- 调优时需要修改多处代码

#### 3.5.2 解决方案: 统一配置类

```dart
/// IM 模块统一配置
class ImConfig {
  // === 连接相关 ===
  final int maxReconnectAttempts;
  final int reconnectBaseDelaySec;
  final int connectionTimeoutSec;

  // === 持久化相关 ===
  final int persistenceQueueMaxSize;
  final int backpressureDelayMs;
  final int flushPollIntervalMs;

  // === 消息相关 ===
  final int messagePreviewMaxLength;
  final int messageRetractLimitMin;

  // === UI 相关 ===
  final int errorToastDurationMs;
  final int chatStateDebounceMs;

  const ImConfig({
    // 连接
    this.maxReconnectAttempts = 2,
    this.reconnectBaseDelaySec = 2,
    this.connectionTimeoutSec = 30,
    // 持久化
    this.persistenceQueueMaxSize = 100,
    this.backpressureDelayMs = 50,
    this.flushPollIntervalMs = 10,
    // 消息
    this.messagePreviewMaxLength = 50,
    this.messageRetractLimitMin = 2,
    // UI
    this.errorToastDurationMs = 3000,
    this.chatStateDebounceMs = 300,
  });

  /// 开发环境配置
  static const dev = ImConfig(
    connectionTimeoutSec: 10,   // 更短超时
    maxReconnectAttempts: 1,    // 更少重试
  );

  /// 生产环境配置
  static const prod = ImConfig();  // 使用默认值

  /// 测试环境配置
  static const test = ImConfig(
    maxReconnectAttempts: 1,
    reconnectBaseDelaySec: 0,   // 无延迟
    flushPollIntervalMs: 1,     // 快速 flush
    chatStateDebounceMs: 0,     // 无 debounce
  );
}
```

#### 3.5.3 使用方式

```dart
// 通过 Provider 注入
final imConfigProvider = Provider<ImConfig>((ref) {
  // 根据环境选择配置
  if (kDebugMode) return ImConfig.dev;
  return ImConfig.prod;
});

// 使用配置
class XmppDataSourceSlim {
  final ImConfig _config;

  XmppDataSourceSlim(this._config);

  void _scheduleReconnect() {
    if (_reconnectAttempts >= _config.maxReconnectAttempts) {
      // ...
    }
    final delay = Duration(
      seconds: _config.reconnectBaseDelaySec * (_reconnectAttempts + 1)
    );
    // ...
  }
}

// 测试中覆盖配置
testWidgets('should reconnect once', (tester) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        imConfigProvider.overrideWithValue(ImConfig.test),
      ],
      child: MyApp(),
    ),
  );
});
```

**收益**:
- 所有配置一目了然
- 测试可覆盖任意参数
- 环境差异化配置
- 调优只需改一处

**工作量**: 1 小时

---

## 4. 实施计划

### 4.1 时间线

```
Week 1: Phase A + 基础设施 (8.5h)
├── Day 1 AM: EventBus 订阅追踪 (1h)
├── Day 1 PM: 错误事件传播 (2h)
├── Day 2 AM: PresenceCache + 同步锁 (1.5h)
├── Day 2 PM: ImNotifierV2 简化 - 移除消息内存管理 (1h)
├── Day 3 AM: ImMetrics 统计系统 (2h)
├── Day 3 PM: ImConfig 统一配置 (1h)
└── 测试验证

Week 2: UI 集成
├── Day 4-5: UI 改用 StreamProvider.family 获取消息
├── Day 5: 数据库优先发送流程
└── Day 6: ImDebugPage 集成统计面板

Week 3: Phase B + 测试
├── Day 7: 自动重连 (3h)
├── Day 8: Carbons 通知 (1h)
└── Day 9: 集成测试

Week 4: Phase C + 优化
├── Day 10: 压力测试 + 根据统计数据优化
└── 背压处理 (按需)
```

**总工作量**:
- Phase A + 基础设施: 8.5h
- Phase B (自动重连等): 4h
- Phase C (背压优化): 按需
- **总计**: ~15 小时

**新增基础设施**:
- ImMetrics 统计系统（可观测性）
- ImConfig 统一配置（可维护性）

### 4.2 测试策略

每个改动都需要对应测试：

```dart
// EventBus 订阅追踪测试
group('EventBus 订阅管理', () {
  test('subscribe 应追踪订阅', () {
    final bus = EventBus();
    bus.subscribe<MessageReceived>((_) {});
    expect(bus.activeSubscriptionCount, 1);
  });

  test('dispose 应取消所有订阅', () {
    final bus = EventBus();
    bus.subscribe<MessageReceived>((_) {});
    bus.subscribe<PresenceChanged>((_) {});
    bus.dispose();
    expect(bus.activeSubscriptionCount, 0);
  });
});

// 错误传播测试
group('错误传播', () {
  test('Pipeline 错误应发送 SystemError', () async {
    final bus = EventBus();
    final pipeline = MessagePipeline(eventBus: bus, ...);

    final errors = <SystemError>[];
    bus.subscribe<SystemError>((e) => errors.add(e));

    // 触发错误
    pipeline.ingestMessage(invalidXml);

    await Future.delayed(Duration.zero);
    expect(errors.length, 1);
    expect(errors.first.source, 'pipeline');
  });
});

// 自动重连测试
group('自动重连', () {
  test('断线后应尝试重连', () async {
    final ds = XmppDataSourceSlim(...);
    await ds.connect(...);

    // 模拟断线
    ds.simulateDisconnect();

    // 应该开始重连
    expect(ds.connectionState, ConnectionState.reconnecting);
  });

  test('超过最大次数应停止', () async {
    final ds = XmppDataSourceSlim(...);
    ds.maxReconnectAttempts = 2;

    // 模拟多次失败
    for (var i = 0; i < 3; i++) {
      ds.simulateDisconnect();
      await Future.delayed(Duration(seconds: 5));
    }

    expect(ds.connectionState, ConnectionState.disconnected);
  });
});
```

### 4.3 回滚计划

如果优化引入新问题：

| 阶段 | 回滚方式 |
|------|----------|
| Phase A | Git revert，恢复原有代码 |
| Phase B | Feature flag 关闭新功能 |
| Phase C | 调整阈值或禁用背压 |

---

## 5. 风险评估

### 5.1 改动引入的新风险

| 改动 | 潜在风险 | 缓解措施 |
|------|----------|----------|
| EventBus 订阅追踪 | 需要更新所有订阅代码 | 保留兼容 API |
| 错误事件 | 错误淹没 UI | Debounce 去重 |
| 同步锁 | 死锁 | try-finally + 超时 |
| 乐观回滚 | 状态转换复杂 | 状态机 + 测试 |
| 自动重连 | 密码内存存储 | Secure storage |
| 背压 | 消息延迟 | 可配置阈值 |

### 5.2 兼容性考虑

**向后兼容**:
- EventBus.on() 保留
- ConnectionState 枚举扩展（添加 reconnecting）
- MessageStatus 枚举扩展

**破坏性变更**:
- 无（所有改动都是扩展）

### 5.3 性能影响

| 组件 | 影响 | 预期 |
|------|------|------|
| EventBus | 订阅追踪开销 | 可忽略 (<1ms) |
| PersistenceQueue | 锁等待 | 串行化，可能延迟 |
| 自动重连 | Timer 开销 | 可忽略 |
| 背压 | 生产者阻塞 | 高负载时延迟增加 |

---

## 6. 监控指标

上线后需要监控：

```dart
// 新增监控点
class ImMetrics {
  // EventBus 健康度
  int activeSubscriptions;
  int eventsEmittedPerMinute;
  int errorsPerMinute;

  // PersistenceQueue 健康度
  int queueSize;
  int actionsProcessedPerMinute;
  int failedActions;

  // 连接健康度
  int reconnectAttempts;
  Duration averageReconnectTime;
  int connectionFailures;

  // 消息健康度
  int pendingMessages;
  int failedMessages;
  double deliverySuccessRate;
}
```

---

## 7. 总结

### 核心改进

**架构简化: 单一真相源**
- 数据库是唯一权威数据源
- 移除内存中的消息和未读数
- 使用 Drift watch 自动刷新 UI
- 消除双重数据源不一致风险

### 优化收益

1. **简洁性**: 单一真相源，减少 150 行代码
2. **一致性**: 消除内存/数据库不一致风险
3. **稳定性**: 消除内存泄漏和静默失败
4. **可靠性**: 数据库优先，自动重连
5. **可见性**: 所有错误传播到 UI
6. **可维护性**: 统一的数据流和错误处理

### 工作量

- Phase A + 基础设施: 8.5 小时
  - EventBus 订阅追踪: 1h
  - 错误事件传播: 2h
  - PresenceCache + 同步锁: 1.5h
  - ImNotifierV2 简化: 1h
  - ImMetrics 统计系统: 2h
  - ImConfig 统一配置: 1h
- Phase B (自动重连等): 4 小时
- Phase C (背压优化): 按需
- **总计**: ~15 小时

### 关键决策

| 决策 | 选择 | 理由 |
|------|------|------|
| 数据源 | 数据库优先 | 避免不一致，简化代码 |
| 消息更新 | Drift watch | Riverpod 最佳实践 |
| 发送延迟 | 接受 50ms | 用户无感知 |
| 状态管理 | 简化状态 | 无需状态机和回滚 |

### 实施建议

1. **Phase A 优先** - 消除内存泄漏和静默失败
2. **架构简化同步进行** - 移除内存消息管理
3. **UI 改造配合** - 改用 StreamProvider.family
4. **Phase B/C 迭代** - 根据实际需求调整

---

---

## 8. 评审补充（多 Skills 评审发现）

### 8.1 技术栈补充

#### 8.1.1 Drift watch 分页

```dart
// 大量消息时需要分页，避免性能问题
Stream<List<ImMessage>> watchConversationMessages(
  String convId, {
  int limit = 50,  // 默认只加载最近 50 条
}) {
  return (select(messages)
        ..where((m) => m.conversationId.equals(convId))
        ..orderBy([(m) => OrderingTerm.desc(m.timestamp)])
        ..limit(limit))
      .watch();
}
```

#### 8.1.2 指数退避重连

```dart
// 当前：线性 2s, 4s
// 建议：指数 2s, 4s, 8s, 16s, 最大 30s
final delay = Duration(
  seconds: min(30, 2 * pow(2, _reconnectAttempts).toInt())
);
```

#### 8.1.3 发送超时处理

```dart
Future<void> sendMessage(...) async {
  await _xmppDataSource.sendMessage(...).timeout(
    Duration(seconds: _config.connectionTimeoutSec),
    onTimeout: () => throw TimeoutException('发送超时'),
  );
}
```

### 8.2 安全加固（🔴 必须实现）

#### 8.2.1 密码安全存储

**问题**: 当前密码存储在内存中用于重连，存在安全风险（后面会使用token，在auth处下发，这里先跳过)

```dart
// lib/features/im_v2/core/secure_credential_storage.dart
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SecureCredentialStorage {
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  Future<void> saveCredentials(String jid, String password) async {
    await _storage.write(key: 'xmpp_pwd_$jid', value: password);
  }

  Future<String?> getPassword(String jid) async {
    return await _storage.read(key: 'xmpp_pwd_$jid');
  }

  Future<void> clearCredentials(String jid) async {
    await _storage.delete(key: 'xmpp_pwd_$jid');
  }
}
```

**依赖**: 需要在 `pubspec.yaml` 添加
```yaml
dependencies:
  flutter_secure_storage: ^9.0.0
```

#### 8.2.2 错误信息脱敏

```dart
class SystemError extends IMEvent {
  final String source;
  final String internalMessage;  // 内部日志用
  final String userMessage;      // 用户显示用
  final bool isRecoverable;

  SystemError({
    required this.source,
    required this.internalMessage,
    String? userMessage,
    this.isRecoverable = true,
  }) : userMessage = userMessage ?? _sanitize(internalMessage);

  static String _sanitize(String message) {
    return message
        .replaceAll(RegExp(r'password=\S+'), 'password=***')
        .replaceAll(RegExp(r'token=\S+'), 'token=***')
        .replaceAll(RegExp(r'@\S+\.\S+'), '@***');  // 隐藏 JID
  }
}
```

### 8.3 测试补充

#### 8.3.1 覆盖率目标

| 层级 | 目标 | 说明 |
|------|------|------|
| Core (ImConfig, ImMetrics) | >= 95% | 基础设施必须可靠 |
| Data 层 | >= 85% | 包括错误路径 |
| Presentation 层 | >= 75% | 核心 Widget 和 Provider |

#### 8.3.2 ImMetrics 测试用例

```dart
// test/features/im_v2/unit/core/im_metrics_test.dart
group('ImMetricsCollector', () {
  late ImMetricsCollector collector;

  setUp(() {
    collector = ImMetricsCollector();
  });

  test('should record inbound message count', () {
    final watch = collector.startOperation('message_inbound');
    collector.endOperation('message_inbound', watch);

    expect(collector.metrics.inboundMessageCount, 1);
  });

  test('should calculate average latency', () async {
    for (var i = 0; i < 3; i++) {
      final watch = collector.startOperation('message_inbound');
      await Future.delayed(Duration(milliseconds: 10));
      collector.endOperation('message_inbound', watch);
    }

    expect(collector.metrics.avgTotalLatency, greaterThanOrEqualTo(10));
  });

  test('should track errors by type', () {
    final watch = collector.startOperation('message_inbound');
    collector.endOperation(
      'message_inbound',
      watch,
      success: false,
      errorType: 'TimeoutException',
    );

    expect(collector.metrics.totalErrors, 1);
    expect(collector.metrics.errorsByType['TimeoutException'], 1);
  });

  test('should record queue depth', () {
    collector.recordQueueDepth(10);
    collector.recordQueueDepth(50);
    collector.recordQueueDepth(30);

    expect(collector.metrics.maxQueueDepth, 50);
  });

  test('should reset all metrics', () {
    collector.startOperation('message_inbound');
    collector.reset();

    expect(collector.metrics.inboundMessageCount, 0);
    expect(collector.metrics.totalErrors, 0);
  });
});
```

#### 8.3.3 集成测试场景

```dart
// test/features/im_v2/integration/send_message_flow_test.dart
group('Send Message Flow', () {
  testWidgets('complete send flow updates DB and UI', (tester) async {
    // 1. Setup
    final container = ProviderContainer(overrides: [...]);

    // 2. Send message
    await container.read(imRepositoryProvider).sendMessage(
      'conv123',
      'Hello',
    );

    // 3. Verify DB
    final messages = await container
        .read(messagesDaoProvider)
        .getConversationMessages('conv123');
    expect(messages.length, 1);
    expect(messages.first.status, MessageStatus.sent);

    // 4. Verify metrics
    final metrics = container.read(imMetricsProvider);
    expect(metrics.metrics.outboundMessageCount, 1);
  });
});
```

### 8.4 YAGNI 精简建议

#### 8.4.1 Phase A 精简版 ImMetrics

```dart
/// Phase A: 只实现基础统计
class ImMetricsCollector {
  int inboundCount = 0;
  int outboundCount = 0;
  int totalErrors = 0;
  int maxQueueDepth = 0;
  final List<int> _latencies = [];

  double get avgLatency => _latencies.isEmpty
      ? 0
      : _latencies.reduce((a, b) => a + b) / _latencies.length;

  void recordLatency(int ms) => _latencies.add(ms);
  void recordError() => totalErrors++;

  Map<String, dynamic> toJson() => {
    'inbound': inboundCount,
    'outbound': outboundCount,
    'errors': totalErrors,
    'avg_latency_ms': avgLatency.toStringAsFixed(2),
    'max_queue_depth': maxQueueDepth,
  };

  void reset() {
    inboundCount = 0;
    outboundCount = 0;
    totalErrors = 0;
    maxQueueDepth = 0;
    _latencies.clear();
  }
}

// Phase C 再添加:
// - P95/P99 百分位
// - 按类型/阶段分组
// - 最近操作列表
// - 警告阈值
```

---

## 9. 执行指南（会话独立执行用）

### 9.1 新增文件清单

```
lib/features/im_v2/
├── core/                                    # 新建目录
│   ├── im_config.dart                       # 统一配置
│   └── im_metrics_collector.dart            # 统计收集器
├── domain/
│   └── events/
│       └── system_error.dart                # 系统错误事件
├── data/
│   ├── event_bus.dart                       # 修改：添加订阅追踪
│   ├── persistence/
│   │   └── persistence_queue.dart           # 修改：添加同步锁、背压、埋点
│   └── datasources/
│       └── xmpp_datasource_slim.dart        # 修改：添加智能重连
└── presentation/
    ├── providers/
    │   ├── im_config_provider.dart          # 新增
    │   ├── im_metrics_provider.dart         # 新增
    │   ├── conversation_messages_provider.dart  # 新增：Drift watch
    │   └── im_notifier_v2.dart              # 修改：简化状态
    └── widgets/
        └── im_metrics_panel.dart            # 新增：调试面板
```

### 9.2 修改文件清单

| 文件 | 修改内容 |
|------|----------|
| `event_bus.dart` | 添加 `_subscriptions` Set，实现 `subscribe()`、`unsubscribe()`、`dispose()` |
| `persistence_queue.dart` | 添加 `Completer` 锁、背压检查、`ImMetricsCollector` 埋点 |
| `xmpp_datasource_slim.dart` | 添加 `_hasConnectedSuccessfully`、`_reconnectAttempts`、`_scheduleReconnect()` |
| `im_notifier_v2.dart` | 移除 `conversations`/`unreadCounts`，添加 `SystemError` 订阅 |
| `message_pipeline.dart` | 添加各阶段 `ImMetricsCollector` 埋点 |

### 9.3 数据库迁移

**无需迁移** - 本方案不涉及数据库 schema 变更

### 9.4 依赖关系图

```
                    ┌─────────────┐
                    │  ImConfig   │
                    └──────┬──────┘
                           │ 被所有组件依赖
        ┌──────────────────┼──────────────────┐
        ▼                  ▼                  ▼
┌───────────────┐  ┌───────────────┐  ┌───────────────┐
│  EventBus     │  │XmppDataSource │  │PersistenceQueue│
└───────┬───────┘  └───────┬───────┘  └───────┬───────┘
        │                  │                  │
        └──────────────────┼──────────────────┘
                           ▼
                  ┌─────────────────┐
                  │ImMetricsCollector│
                  └─────────────────┘
                           │
                           ▼
                  ┌─────────────────┐
                  │  ImNotifierV2   │
                  └─────────────────┘
```

### 9.5 执行顺序检查清单

#### Phase A: 基础设施

**独立任务（可并行）**:
- [ ] **A1**: 创建 `im_config.dart` 和 Provider
- [ ] **A3**: 创建 `system_error.dart`
- [ ] **A4**: 修改 `event_bus.dart` 添加订阅追踪
- [ ] **A5**: 修改 `persistence_queue.dart` 添加同步锁

**依赖链 1（ImMetrics）**:
- [ ] **A2**: 创建 `im_metrics_collector.dart`（依赖 A1）
- [ ] **A6**: 在 Pipeline/Queue 添加埋点（依赖 A2, A5）

**依赖链 2（状态简化）**:
- [ ] **A7**: 创建 `conversation_messages_provider.dart`（Drift watch）
- [ ] **A8**: 修改 `im_notifier_v2.dart` 简化状态（依赖 A3, A4, A7）

**验证**:
- [ ] **A9**: 运行测试验证（依赖全部）

#### Phase B: 可靠性

- [ ] **B1**: 修改 `xmpp_datasource_slim.dart` 智能重连
- [ ] **B2**: UI 集成统计面板（依赖 A2）
- [ ] **B3**: 集成测试

> Note: 密码安全存储已决定由 Auth Token 替代，不在此阶段实现

#### Phase C: 优化（按需）

- [ ] **C1**: 添加 P95/P99 统计
- [ ] **C2**: 背压阈值调优
- [ ] **C3**: 性能压测

### 9.6 测试验证点

每个 Phase 完成后必须验证：

| Phase | 验证内容 | 命令 |
|-------|----------|------|
| A | 单元测试全通过 | `flutter test test/features/im_v2/` |
| A | 无内存泄漏 | EventBus.activeSubscriptionCount = 0（dispose 后）|
| A | 错误可见 | 触发错误 → UI 显示 toast |
| B | 重连工作 | 断网 → 自动重连 2 次 → 停止 |
| B | 密码安全 | FlutterSecureStorage 存储 |
| C | 统计准确 | ImDebugPage 显示正确数据 |

### 9.7 回滚检查点

| 阶段 | Git Tag | 回滚命令 |
|------|---------|----------|
| Phase A 前 | `pre-stability-opt` | `git checkout pre-stability-opt` |
| Phase A 后 | `post-phase-a` | `git checkout post-phase-a` |
| Phase B 后 | `post-phase-b` | `git checkout post-phase-b` |

---

## 10. 一期数据模型确认

### 10.1 数据库表设计

```
一期采用方案:
├── contacts          # 联系人基础信息
├── groups            # 群组基础信息
├── group_members     # 群成员关系（多对多）
└── messages          # 消息（单表 + 索引）

Conversation = 内存聚合概念（Domain 层组装）
```

### 10.2 核心设计决策

| 决策 | 方案 | 理由 |
|------|------|------|
| Conversation 表 | ❌ 一期不建 | 先用内存聚合，简化实现 |
| 消息分表 | ❌ 不采用 | 单表 + 索引足够，避免复杂度 |
| 冷热分离 | ❌ 延迟到二期 | YAGNI，先跑起来再优化 |
| 用户偏好（置顶/免打扰） | ❌ 延迟到二期 | 一期先实现核心功能 |

### 10.3 索引设计

```dart
// messages 表
@TableIndex(name: 'idx_messages_conv_time', columns: {#conversationId, #createdAt})
@TableIndex(name: 'idx_messages_unread', columns: {#conversationId, #isRead})

// group_members 表
@TableIndex(name: 'idx_group_members_group', columns: {#groupJid})
@TableIndex(name: 'idx_group_members_member', columns: {#memberJid})
```

### 10.4 Conversation 内存聚合

```dart
/// Domain 层聚合实体（非数据库表）
class Conversation {
  final String id;              // targetJid
  final ConversationType type;  // single/group
  final String displayName;
  final String? avatarUrl;
  final Contact? contact;       // 单聊
  final Group? group;           // 群聊
  final int unreadCount;        // 查询计算
  final ImMessage? lastMessage; // 查询获取
  final DateTime? lastActiveAt; // 从 lastMessage 获取
}

/// Repository 层组装
Future<List<Conversation>> getConversationList() async {
  // 1. 查询有消息的会话 ID
  final convIds = await messagesDao.getDistinctConversationIds();

  // 2. 批量查询相关数据
  final contacts = await contactsDao.getByJids(convIds);
  final groups = await groupsDao.getByJids(convIds);
  final unreads = await messagesDao.getUnreadCounts(convIds);
  final lastMsgs = await messagesDao.getLastMessages(convIds);

  // 3. 组装 Conversation 列表
  return convIds.map((id) => Conversation(
    id: id,
    type: contacts.containsKey(id) ? ConversationType.single : ConversationType.group,
    contact: contacts[id],
    group: groups[id],
    unreadCount: unreads[id] ?? 0,
    lastMessage: lastMsgs[id],
    // ...
  )).toList()
    ..sort((a, b) => (b.lastActiveAt ?? DateTime(0)).compareTo(a.lastActiveAt ?? DateTime(0)));
}
```

### 10.5 数据流

```
收到新消息:
1. MessageParser → ImMessage entity
2. PersistenceQueue → 插入 messages 表
3. Drift watch → messagesDao.watchConversationList() 触发
4. Repository → 重新组装 Conversation 列表
5. UI 自动更新
```

### 10.6 一期功能边界

**支持**:
- 会话列表显示（按最后消息时间排序）
- 未读数显示
- 单聊/群聊区分
- 置顶会话（存储在 contacts.isPinned / groups.isPinned）
- 免打扰（存储在 contacts.isMuted / groups.isMuted）
- 草稿保存（存储在 contacts.draft / groups.draft）

**不支持（延迟到二期）**:
- 会话归档

---

## 11. 二期优化备忘

> 以下优化延迟到二期，当遇到实际性能问题时再实施

### 11.1 Conversations 表（性能缓存）

**触发条件**:
- 会话列表查询性能不足（聚合计算太慢）
- 需要实现会话归档功能

**方案**:

```dart
class Conversations extends Table {
  TextColumn get id => text()();              // = targetJid
  TextColumn get type => text()();            // single/group
  IntColumn get unreadCount => integer().withDefault(const Constant(0))();
  TextColumn get lastMessageId => text().nullable()();
  DateTimeColumn get lastActiveAt => dateTime().nullable()();
  BoolColumn get isPinned => boolean().withDefault(const Constant(false))();
  BoolColumn get isMuted => boolean().withDefault(const Constant(false))();
  TextColumn get draft => text().nullable()();
}

// 索引
@TableIndex(name: 'idx_conversations_sort', columns: {#isPinned, #lastActiveAt})
```

**迁移**: 从内存聚合迁移到数据库缓存，PersistenceQueue 负责同步更新。

### 11.2 消息冷热分离

**触发条件**:
- 单会话消息 > 10,000 条
- 数据库文件 > 500MB
- 用户反馈明显卡顿

**方案**:

```dart
// 热数据：最近 3 个月
class Messages extends Table { ... }

// 冷数据：归档表
class ArchivedMessages extends Table { ... }

// 访问时加载策略
Future<List<Message>> loadMessages(String convId, {int limit = 50}) async {
  // 1. 先查热表
  var messages = await messagesDao.getRecent(convId, limit: limit);

  // 2. 如果不够，再查冷表
  if (messages.length < limit) {
    final archived = await archivedMessagesDao.getRecent(
      convId,
      limit: limit - messages.length,
    );
    messages = [...messages, ...archived];
  }

  return messages;
}

// 定期归档任务
Future<void> archiveOldMessages() async {
  final cutoff = DateTime.now().subtract(Duration(days: 90));
  await db.transaction(() async {
    final old = await messagesDao.getOlderThan(cutoff);
    await archivedMessagesDao.insertAll(old);
    await messagesDao.deleteOlderThan(cutoff);
  });
}
```

**注意**: 会话列表不受影响，conversations 表始终保留所有会话。

### 11.2 全文搜索优化

**触发条件**:
- 用户需要搜索消息内容
- 当前 LIKE 查询太慢

**方案**:
- 使用 SQLite FTS5 扩展
- 创建虚拟表索引消息内容

### 11.3 数据库文件优化

**触发条件**:
- 数据库文件过大
- 删除大量数据后空间未释放

**方案**:
- 定期执行 VACUUM
- 考虑 VACUUM INTO 创建压缩副本

---

**文档版本**: 2.2
**创建时间**: 2025-11-19
**更新时间**: 2025-11-19
**作者**: Claude
**审核状态**: 已通过多 Skills 评审
**评审 Skills**: tech-expert, arch-guardian, quality-enforcer, security-auditor, scope-guardian
