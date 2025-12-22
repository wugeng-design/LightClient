# Design: Write-behind Cache 方案

> **状态**: 待评估（Phase 1-4 完成后决定是否实施）
> **前置条件**: Phase 4 MAM 增量同步完成

---

## 1. 问题背景

### 当前 PersistenceQueue 的写入模式

```
消息到达 → 加入队列 → 逐条写入 DB
```

**问题**：
- 高频消息场景（如群聊刷屏）产生大量 DB 写入
- 每条消息独立事务，开销较大
- 同一会话的 `lastMessageTimestamp` 多次更新

### Write-behind 的风险（原始方案）

```
风险场景：
1. 消息 A, B, C 写入缓存
2. lastMessageTimestamp 更新为 C 的时间
3. 缓存刷新失败（只写入了 A）
4. 下次 MAM 请求 start=C.timestamp
5. 消息 B, C 永久丢失 ❌
```

---

## 2. 改进方案：发消息触发刷新

### 核心思路

```
接收消息 → 写入内存缓存（按会话分组）
              ↓
         用户发消息
              ↓
    刷新该会话所有缓存消息
              ↓
    消息 + lastMessageTimestamp 同一事务
              ↓
         发送新消息
```

### 为什么安全？

1. **发消息前必须刷新**: 确保该会话历史消息已持久化
2. **同一事务**: 消息和 `lastMessageTimestamp` 原子写入
3. **MAM 安全**: 下次增量同步基于准确的时间戳

---

## 3. 触发时机

| 触发条件 | 刷新范围 | 优先级 |
|---------|---------|--------|
| 用户发消息 | 该会话 | 必须 |
| 切换会话 | 上一个会话 | 推荐 |
| 定时器 (5s) | 所有会话 | 兜底 |
| 缓存达到阈值 (100条) | 最旧会话 | 保护 |
| App 进入后台 | 所有会话 | 必须 |
| App 退出 | 所有会话 | 必须 |

---

## 4. 数据结构

```dart
/// 按会话分组的写入缓存
class ConversationWriteBuffer {
  /// 会话 JID -> 待写入消息列表
  final _buffers = <String, List<ImMessage>>{};

  /// 会话 JID -> 最后消息时间戳（用于更新 lastMessageTimestamp）
  final _lastTimestamps = <String, DateTime>{};

  /// 定时刷新计时器
  Timer? _flushTimer;

  /// 配置
  static const flushInterval = Duration(seconds: 5);
  static const maxBufferSize = 100;  // 单会话最大缓存条数
  static const maxTotalSize = 500;   // 总缓存条数
}
```

---

## 5. 核心方法

### 5.1 缓存消息

```dart
void bufferMessage(ImMessage message) {
  final jid = message.conversationJid;

  // 添加到缓存
  _buffers.putIfAbsent(jid, () => []).add(message);

  // 更新该会话最后时间戳
  final current = _lastTimestamps[jid];
  if (current == null || message.timestamp.isAfter(current)) {
    _lastTimestamps[jid] = message.timestamp;
  }

  // 检查是否需要立即刷新
  _checkThreshold();

  // 确保定时器运行
  _ensureTimer();
}
```

### 5.2 刷新单个会话

```dart
/// 刷新指定会话的缓存（发消息前调用）
Future<void> flushConversation(String conversationJid) async {
  final messages = _buffers.remove(conversationJid);
  final lastTimestamp = _lastTimestamps.remove(conversationJid);

  if (messages == null || messages.isEmpty) return;

  await _db.transaction(() async {
    // 1. 批量写入消息
    await _messagesDao.batchInsert(messages);

    // 2. 更新会话的 lastMessageTimestamp（同一事务）
    if (lastTimestamp != null) {
      await _conversationsDao.updateLastMessageTimestamp(
        conversationJid,
        lastTimestamp,
      );
    }
  });

  imLog('📝 Flushed ${messages.length} messages for $conversationJid');
}
```

### 5.3 刷新所有会话

```dart
/// 刷新所有缓存（定时器/后台/退出时调用）
Future<void> flushAll() async {
  final jids = _buffers.keys.toList();

  for (final jid in jids) {
    await flushConversation(jid);
  }
}
```

### 5.4 发消息集成

```dart
/// 发送消息（集成到 SendCoordinator）
Future<void> sendMessage(ImMessage message) async {
  // 1. 先刷新该会话缓存（确保历史消息已持久化）
  await _writeBuffer.flushConversation(message.conversationJid);

  // 2. 发送消息（走原有流程，直接写入 DB）
  await _originalSendMessage(message);
}
```

---

## 6. 生命周期管理

### 6.1 初始化

```dart
void initialize() {
  // 启动定时刷新
  _flushTimer = Timer.periodic(flushInterval, (_) => flushAll());

  // 监听 App 生命周期
  WidgetsBinding.instance.addObserver(_lifecycleObserver);
}
```

### 6.2 App 生命周期

```dart
void didChangeAppLifecycleState(AppLifecycleState state) {
  if (state == AppLifecycleState.paused ||
      state == AppLifecycleState.inactive) {
    // App 进入后台，立即刷新所有缓存
    flushAll();
  }
}
```

### 6.3 销毁

```dart
Future<void> dispose() async {
  _flushTimer?.cancel();
  await flushAll();  // 确保所有数据写入
}
```

---

## 7. 与现有代码集成

### 修改点

| 文件 | 修改 |
|------|------|
| `persistence_queue.dart` | 接收消息时调用 `bufferMessage()` 而非直接写入 |
| `send_coordinator.dart` | `sendMessage()` 前调用 `flushConversation()` |
| `data_sync_coordinator.dart` | MAM 同步完成后调用 `flushAll()` |
| `connection_notifier.dart` | 断开连接前调用 `flushAll()` |

### 新增文件

```
data/cache/
└── conversation_write_buffer.dart
```

---

## 8. 性能对比

### 场景：群聊收到 50 条消息

| 方案 | DB 操作 | 事务数 |
|------|---------|--------|
| 当前（逐条写入） | 50 INSERT + 50 UPDATE | 50 |
| Write-behind（5s 后刷新） | 1 批量 INSERT + 1 UPDATE | 1 |
| Write-behind（发消息触发） | 1 批量 INSERT + 1 UPDATE | 1 |

### 场景：用户快速切换 5 个会话

| 方案 | 行为 |
|------|------|
| 当前 | 无影响（已写入） |
| Write-behind | 切换时刷新上一个会话，共 5 次小批量写入 |

---

## 9. 风险与缓解

| 风险 | 概率 | 缓解措施 |
|------|------|---------|
| App 崩溃丢失缓存 | 低 | 5s 定时刷新限制最大丢失量 |
| 内存占用过大 | 低 | maxTotalSize 限制 + 阈值刷新 |
| 事务失败 | 低 | 重试机制 + 错误日志 |

### 最大丢失量分析

```
最坏情况：App 崩溃时刚好在定时器刷新前
最大丢失：5s 内收到的消息

实际影响：
- 消息在服务端仍有（MAM 可重新拉取）
- 下次启动 MAM 同步会补回
- 用户无感知
```

---

## 10. 实施步骤

### Phase A: 基础实现 (1h)

- [ ] A.1 创建 `ConversationWriteBuffer` 类
- [ ] A.2 实现 `bufferMessage()` 和 `flushConversation()`
- [ ] A.3 实现定时刷新和阈值检查

### Phase B: 集成 (1h)

- [ ] B.1 修改 `PersistenceQueue` 使用缓存
- [ ] B.2 修改 `SendCoordinator` 发消息前刷新
- [ ] B.3 添加 App 生命周期监听

### Phase C: 验证 (0.5h)

- [ ] C.1 测试高频消息场景
- [ ] C.2 测试发消息触发刷新
- [ ] C.3 测试 App 后台/退出
- [ ] C.4 验证 MAM 增量同步正确性

---

## 11. 验收标准

- [ ] 高频消息场景 DB 写入减少 80%+
- [ ] 发消息前该会话缓存已清空
- [ ] MAM 增量同步无消息丢失
- [ ] App 崩溃后重启，消息通过 MAM 补回
- [ ] 内存占用可控（< 10MB）

---

## 12. 决策点

**何时实施？**

- 完成 Phase 1-4 后测量性能
- 如果 DB 写入仍是瓶颈（> 20% 耗时），则实施
- 如果优化后总耗时已 < 3s，可暂缓

**是否与 Phase 4 冲突？**

- 不冲突，Write-behind 是 Phase 4 的增强
- Phase 4 做 MAM 增量，Write-behind 优化写入性能
- 两者配合使用效果更好
