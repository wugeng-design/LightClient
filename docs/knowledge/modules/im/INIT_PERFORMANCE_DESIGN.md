# Design: MAM 同步策略配置

> **状态**: 待实现
> **关联**: Phase 4 MAM 增量同步

---

## 1. 策略配置

```dart
/// MAM 同步策略配置
///
/// 位置: lib/features/im_v2/core/im_config.dart
class MamSyncConfig {
  const MamSyncConfig({
    this.syncScope = MamSyncScope.localConversations,
    this.syncNewGroupHistory = false,
    this.maxHistoryPerConversation = 50,
    this.concurrentRequests = 3,
    this.batchDelayMs = 50,
    this.retryOnFailure = true,
    this.maxRetryCount = 2,
  });

  /// 同步范围
  final MamSyncScope syncScope;

  /// 新加入群聊是否拉取入群前的历史消息
  /// - true: 拉取群聊完整历史（可能很多）
  /// - false: 只从入群时间点开始同步（推荐）
  final bool syncNewGroupHistory;

  /// 每个会话最多拉取多少条历史消息（首次同步时）
  final int maxHistoryPerConversation;

  /// MAM 请求并发数
  final int concurrentRequests;

  /// 批次间延迟（毫秒），避免服务器压力
  final int batchDelayMs;

  /// 单个会话同步失败是否重试
  final bool retryOnFailure;

  /// 最大重试次数
  final int maxRetryCount;
}

/// 同步范围枚举
enum MamSyncScope {
  /// 只同步当前 Roster + Bookmark 中的会话
  /// - 优点：不同步已删除/退出的会话
  /// - 缺点：历史会话可能漏消息
  activeOnly,

  /// 同步所有本地存在的会话（推荐）
  /// - 优点：历史会话也能同步
  /// - 缺点：流量稍多
  localConversations,

  /// 同步本地会话 + 主动清理无效会话
  /// - 同步完成后，标记不在 Roster/Bookmark 中的会话为"已归档"
  localWithArchive,
}
```

---

## 2. 当前策略（默认值）

| 配置项 | 值 | 说明 |
|--------|-----|------|
| `syncScope` | `localConversations` | 同步所有本地会话 |
| `syncNewGroupHistory` | `false` | 新群不拉入群前历史 |
| `maxHistoryPerConversation` | `50` | 首次最多 50 条 |
| `concurrentRequests` | `3` | 并发 3 个请求 |
| `batchDelayMs` | `50` | 批次间 50ms |
| `retryOnFailure` | `true` | 失败重试 |
| `maxRetryCount` | `2` | 最多重试 2 次 |

---

## 3. 会话生命周期规则

### 3.1 会话创建

| 场景 | 创建时机 | 拉取历史？ |
|------|---------|-----------|
| 收到新消息（单聊） | 收到第一条消息时 | 否，只有这条 |
| 收到新消息（群聊） | 收到第一条消息时 | 否，只有这条 |
| 主动发起聊天 | 用户点击联系人时 | 可选（按需拉取） |
| 加入群聊 | Bookmark 同步时 | 否（`syncNewGroupHistory=false`） |
| MAM 同步 | 登录时 | 是（增量） |

### 3.2 会话删除

| 场景 | 行为 | 说明 |
|------|------|------|
| 用户主动删除会话 | 删除本地数据 | 下次 MAM 不再同步该会话 |
| 好友被删除 | **保留会话** | 会话变为"历史"，仍可查看 |
| 退出群聊 | **保留会话** | 会话变为"历史"，仍可查看 |
| 被踢出群聊 | **保留会话** | 会话变为"历史"，仍可查看 |

### 3.3 历史会话处理

```dart
// 判断会话是否为"历史会话"
bool isHistoricalConversation(Conversation conv) {
  if (conv.isGroup) {
    // 群聊：不在 Bookmark 中
    return !_bookmarkJids.contains(conv.jid);
  } else {
    // 单聊：不在 Roster 中
    return !_rosterJids.contains(conv.jid);
  }
}

// 历史会话的 UI 表现（可选）
// - 显示"对方已不是好友"提示
// - 显示"已退出群聊"提示
// - 禁用发送消息
// - 移到会话列表底部或单独分组
```

---

## 4. 同步流程

```dart
Future<void> syncMam(MamSyncConfig config) async {
  // 1. 获取需要同步的会话
  final conversations = switch (config.syncScope) {
    MamSyncScope.activeOnly => await _getActiveConversations(),
    MamSyncScope.localConversations => await _getAllLocalConversations(),
    MamSyncScope.localWithArchive => await _getAllLocalConversations(),
  };

  // 2. 过滤：新群聊如果 syncNewGroupHistory=false，跳过首次同步
  final toSync = conversations.where((conv) {
    if (conv.isGroup && conv.lastSyncedStanzaId == null) {
      // 新群聊，从未同步过
      return config.syncNewGroupHistory;
    }
    return true;
  }).toList();

  // 3. 并发同步
  await _syncBatch(
    toSync,
    concurrent: config.concurrentRequests,
    delayMs: config.batchDelayMs,
    maxMessages: config.maxHistoryPerConversation,
    retry: config.retryOnFailure,
    maxRetry: config.maxRetryCount,
  );

  // 4. 如果是 localWithArchive，标记历史会话
  if (config.syncScope == MamSyncScope.localWithArchive) {
    await _markHistoricalConversations();
  }
}
```

---

## 5. 配置使用

```dart
// im_config.dart 中定义默认配置
class ImConfig {
  // ... 其他配置

  /// MAM 同步策略
  static const mamSync = MamSyncConfig(
    syncScope: MamSyncScope.localConversations,
    syncNewGroupHistory: false,
    maxHistoryPerConversation: 50,
    concurrentRequests: 3,
    batchDelayMs: 50,
  );
}

// 使用
await syncMam(ImConfig.mamSync);
```

---

## 6. 未来可调整项

| 配置 | 当前值 | 可能的调整 |
|------|--------|-----------|
| `syncScope` | `localConversations` | 改为 `localWithArchive` 自动归档 |
| `syncNewGroupHistory` | `false` | 改为 `true` 如果用户需要完整历史 |
| `maxHistoryPerConversation` | `50` | 增大到 100 如果需要更多历史 |
| `concurrentRequests` | `3` | 减小到 2 如果服务器压力大 |

---

## 7. 边界情况

### 7.1 会话在 Roster/Bookmark 中恢复

```
场景：用户删除好友后又重新添加

1. 删除好友 → 会话变为"历史"
2. 重新添加 → Roster 同步时发现该 JID
3. 会话恢复为"活跃"
4. MAM 同步拉取删除期间的消息
```

### 7.2 本地会话被清理

```
场景：用户主动删除会话

1. 用户删除会话 → 本地数据清除
2. 下次 MAM 同步 → 该会话不在 localConversations 中
3. 除非收到新消息，否则不会重新创建
```

### 7.3 服务端会话归档过期

```
场景：服务端 MAM 只保留 30 天

1. 用户 30 天未登录
2. MAM 请求 after=旧stanzaId
3. 服务端返回"该 stanzaId 已过期"或空结果
4. 客户端处理：忽略错误，从当前开始同步
```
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
