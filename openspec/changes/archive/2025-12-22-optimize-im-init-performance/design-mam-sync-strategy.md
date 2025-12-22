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
