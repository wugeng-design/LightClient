# 数据同步指南

> 创建时间: 2026-01-11
> 适用范围: 消息同步、联系人同步、群组同步
> 目标读者: 全栈开发、同步功能维护者

---

## 1. 概述

### 1.1 同步架构

```
┌─────────────────────────────────────────────────────────────────┐
│                    DataSyncOrchestrator                          │
│                        (编排层)                                  │
│                                                                  │
│  职责: 协调同步流程，管理进度状态，支持取消                       │
├─────────────────────────────────────────────────────────────────┤
│                                                                  │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────────────────┐  │
│  │RosterManager│  │ MucManager  │  │      MamManager         │  │
│  │  联系人同步  │  │  群组同步   │  │     历史消息同步        │  │
│  └──────┬──────┘  └──────┬──────┘  └───────────┬─────────────┘  │
│         │                │                     │                 │
│         │                │           ┌─────────┴─────────┐       │
│         │                │           │                   │       │
│         │                │    ┌──────┴──────┐  ┌────────┴──────┐│
│         │                │    │MamTaskExecutor│ │MamGapDetector ││
│         │                │    │  任务执行器   │ │  Gap 检测器   ││
│         │                │    └─────────────┘  └───────────────┘│
│         │                │                                       │
│  ┌──────┴──────────────┴────────────────────────────────────┐   │
│  │                   ClassSyncManager                        │   │
│  │                    班级群成员同步                          │   │
│  └───────────────────────────────────────────────────────────┘   │
│                                                                  │
│  ┌───────────────────────────────────────────────────────────┐   │
│  │                     RetryManager                          │   │
│  │                    失败消息重试                            │   │
│  └───────────────────────────────────────────────────────────┘   │
│                                                                  │
└────────────────────────────────┬────────────────────────────────┘
                                 │
                                 ▼
┌─────────────────────────────────────────────────────────────────┐
│                         Database                                 │
│  ┌──────────┐ ┌──────────┐ ┌──────────┐ ┌──────────────────────┐│
│  │ Contacts │ │  Groups  │ │ Messages │ │ ConversationSyncMeta ││
│  └──────────┘ └──────────┘ └──────────┘ └──────────────────────┘│
└─────────────────────────────────────────────────────────────────┘
```

### 1.2 设计原则

| 原则 | 说明 |
|-----|------|
| **首屏优先** | 置顶会话和最近会话优先同步，用户更快看到内容 |
| **渐进刷新** | 后台持续同步，不阻塞 UI |
| **可取消** | 支持 CancellationToken 中断任何阶段 |
| **可观察** | 提供同步进度流供 UI 展示 |
| **幂等性** | 重复同步不会产生副作用 |

### 1.3 文件位置

| 组件 | 文件 |
|-----|------|
| `DataSyncOrchestrator` | `data/features/sync/data_sync_orchestrator.dart` |
| `MamManager` | `data/features/sync/mam/mam_manager.dart` |
| `MamTaskExecutor` | `data/features/sync/mam/mam_task_executor.dart` |
| `MamGapDetector` | `data/features/sync/mam/mam_gap_detector.dart` |
| `RosterSyncService` | `data/features/sync/services/roster_sync_service.dart` |
| `BookmarksSyncService` | `data/features/sync/services/bookmarks_sync_service.dart` |
| `ClassSyncManager` | `data/features/sync/class/class_sync_manager.dart` |

---

## 2. 同步阶段

### 2.1 同步流程概览

```
┌─────────────────────────────────────────────────────────────────┐
│                    startSync() 触发                              │
│              (session_start / 应用恢复)                          │
└────────────────────────────────┬────────────────────────────────┘
                                 │
                                 ▼
┌─────────────────────────────────────────────────────────────────┐
│  Phase 1: 首屏优先                                               │
│                                                                  │
│  1. 查询本地会话（置顶 + 最近 10 条）                            │
│  2. 批量并发拉取 MAM（优先模式）                                 │
│  3. 用户立即看到最新消息                                        │
│                                                                  │
│  ⏱️ 约 1-2 秒完成                                               │
└────────────────────────────────┬────────────────────────────────┘
                                 │
                                 ▼
┌─────────────────────────────────────────────────────────────────┐
│  Phase 2: Roster + Bookmarks 并行                                │
│                                                                  │
│  ┌───────────────────┐     ┌───────────────────┐                │
│  │  Roster 同步      │     │  Bookmarks 同步   │                │
│  │  - 获取联系人列表  │ 并行 │  - 获取群组书签  │                │
│  │  - 更新本地数据库  │     │  - 自动加入群聊  │                │
│  └───────────────────┘     └───────────────────┘                │
│                                                                  │
│  发现的新会话传递给 Phase 3                                      │
└────────────────────────────────┬────────────────────────────────┘
                                 │
                                 ▼
┌─────────────────────────────────────────────────────────────────┐
│  Phase 3: 新会话 MAM                                             │
│                                                                  │
│  1. 合并 Roster 和 Bookmarks 发现的新会话                        │
│  2. 与历史会话合并排序                                           │
│  3. 分批拉取 MAM（非优先模式）                                   │
│                                                                  │
└────────────────────────────────┬────────────────────────────────┘
                                 │
                                 ▼
┌─────────────────────────────────────────────────────────────────┐
│  Phase 4: 后台任务（不阻塞）                                     │
│                                                                  │
│  ┌───────────────────┐     ┌───────────────────┐                │
│  │  班级群成员同步   │     │  失败消息重发     │                │
│  │  (过期的需刷新)   │     │  (24小时内的)     │                │
│  └───────────────────┘     └───────────────────┘                │
│                                                                  │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │                     Gap Detection                          │  │
│  │              (检测并修复消息空洞)                           │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
```

### 2.2 同步状态

```dart
enum SyncStatus {
  idle,      // 空闲
  syncing,   // 同步中
  completed, // 完成
  failed,    // 失败
}

class SyncProgress {
  final SyncStatus status;
  final String? currentStep;      // 当前步骤描述
  final int completedSteps;       // 已完成步骤数
  final int totalSteps;           // 总步骤数（默认 4）
  final String? errorMessage;

  double get progress => completedSteps / totalSteps;
}
```

### 2.3 事件通知

| 事件 | 触发时机 | 用途 |
|-----|---------|------|
| `DataSyncCompleted(mamPending: true)` | Phase 1 开始 | UI 可显示已有数据 |
| `DataSyncCompleted(mamPending: false)` | Phase 4 完成 | 同步全部完成 |
| `RosterSyncCompleted` | Roster 请求完成 | 联系人列表已更新 |
| `BookmarksSyncCompleted` | Bookmarks 请求完成 | 群组列表已更新 |

---

## 3. MAM 消息同步 (XEP-0313)

### 3.1 MAM 概述

MAM (Message Archive Management) 是 XMPP 的历史消息存档协议：

```
┌─────────────────────────────────────────────────────────────────┐
│                      MAM 工作原理                                │
│                                                                  │
│  客户端                          服务器                          │
│     │                              │                             │
│     │  <iq type="set">             │                             │
│     │    <query xmlns="mam">       │                             │
│     │      <x><field var="with">   │                             │
│     │        user@server</field>   │                             │
│     │      </x>                    │                             │
│     │      <set><max>50</max></set>│                             │
│     │    </query>                  │                             │
│     │  </iq>                       │                             │
│     │ ─────────────────────────────►                             │
│     │                              │                             │
│     │  <message>                   │  多条历史消息               │
│     │    <result>                  │                             │
│     │      <forwarded>...</forwarded>                            │
│     │    </result>                 │                             │
│     │  </message>                  │                             │
│     │ ◄─────────────────────────────                             │
│     │                              │                             │
│     │  <iq type="result">          │  完成信号                   │
│     │    <fin>                     │                             │
│     │      <set>                   │                             │
│     │        <first>id1</first>    │  分页信息                   │
│     │        <last>id50</last>     │                             │
│     │        <count>100</count>    │                             │
│     │      </set>                  │                             │
│     │    </fin>                    │                             │
│     │  </iq>                       │                             │
│     │ ◄─────────────────────────────                             │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
```

### 3.2 stanzaId 的重要性

`stanzaId` 是消息的唯一标识，由服务器分配：

```dart
class ImMessage {
  /// MAM stanza-id（用于历史消息分页）
  final String? stanzaId;

  /// stanza-id 的 'by' 属性
  final String? stanzaIdBy;
}
```

**用途**:
- **去重**: 相同 stanzaId 的消息不重复入库
- **分页**: 使用 `before/after` 参数进行增量查询
- **Gap 检测**: 比较本地和服务器的最新 stanzaId

### 3.3 MAM 同步类型

#### 3.3.1 首屏同步（优先模式）

```dart
await mamManager.fetchForConversations(
  firstScreenJids,
  token,
  priority: true,  // 优先模式
);
```

**特点**:
- 更高的并发数
- 更短的批次延迟
- 用于首屏快速加载

#### 3.3.2 增量同步

```dart
await mamManager.requestChatMam(
  bareJid: conversationJid,
  afterId: lastSyncedStanzaId,  // 从此 ID 之后开始
  max: 50,
);
```

**用于**:
- 登录后获取离线期间的新消息
- 应用恢复时补全消息

#### 3.3.3 历史加载

```dart
await mamManager.requestChatMam(
  bareJid: conversationJid,
  beforeId: oldestStanzaId,  // 获取此 ID 之前的消息
  max: 50,
);
```

**用于**:
- 用户上滑加载更多历史
- 服务器还有更多消息时

### 3.4 Catchup 限制

防止长时间离线后同步过多消息：

| 参数 | 默认值 | 说明 |
|-----|-------|------|
| `mamCatchupDays` | 3 | 最多同步最近 N 天 |
| `mamCatchupMaxMessages` | 750 | 最多同步 N 条消息 |

**超出限制时**:
- 标记 `hasMessagesLeftOnServer = true`
- 用户可手动触发加载更多

### 3.5 配置参数

| 参数 | 默认值 | 说明 |
|-----|-------|------|
| `mamInitialSyncLimit` | 50 | 初始同步消息数 |
| `mamBatchConcurrency` | 3 | 批量并发数 |
| `mamBatchDelayMs` | 100 | 批次间延迟 |
| `mamPageSize` | 50 | 分页大小 |
| `mamTimeoutSeconds` | 30 | 请求超时 |
| `mamMetadataTimeoutMs` | 5000 | Metadata 查询超时 |

---

## 4. Gap Detection (消息空洞检测)

### 4.1 概述

Gap Detection 检测并修复消息空洞（服务器有但本地没有的消息）：

```
┌─────────────────────────────────────────────────────────────────┐
│                     Gap Detection 原理                           │
│                                                                  │
│  本地消息:  [M1] [M2] [M3] ─────────────────────── [M8] [M9]    │
│                            │                     │               │
│                            └─────── Gap ─────────┘               │
│                                                                  │
│  服务器:    [M1] [M2] [M3] [M4] [M5] [M6] [M7] [M8] [M9]        │
│                            │                     │               │
│                            └─ 需要补全的消息 ────┘               │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
```

### 4.2 触发时机（事件驱动）

Gap Detection **不使用定时轮询**，而是在特定事件时触发：

| 事件 | 触发条件 | 原因 |
|-----|---------|------|
| **应用恢复** | 从后台切回前台 | 后台期间可能错过消息 |
| **网络恢复** | 网络从断开到连接 | 断网期间可能错过消息 |

**为什么不用定时轮询？**
- SM (XEP-0198) 确保实时消息送达
- Ping 心跳检测连接状态
- session_start 时的 catchup 同步

### 4.3 检测流程

```
┌─────────────────────────────────────────────────────────────────┐
│                    checkForGaps()                                │
├─────────────────────────────────────────────────────────────────┤
│                                                                  │
│  1. 获取所有需要检查的会话                                       │
│     └─ 有 lastOnlineStanzaId 的会话                              │
│                                                                  │
│  2. 批量并发检查（5 个会话同时）                                 │
│     ┌───────────────────────────────────────────────────────┐   │
│     │ 对于每个会话:                                          │   │
│     │                                                        │   │
│     │ a. 查询 MAM Metadata（获取服务器最新 stanzaId）        │   │
│     │    <iq type="get">                                     │   │
│     │      <metadata xmlns="mam"/>                           │   │
│     │    </iq>                                               │   │
│     │                                                        │   │
│     │ b. 比较本地 lastOnlineStanzaId 与服务器最新             │   │
│     │    └─ 不匹配 → 发现 Gap                                │   │
│     │                                                        │   │
│     │ c. 创建 Gap 修复任务                                   │   │
│     │    - startId: 本地最新 stanzaId                        │   │
│     │    - endId: 服务器最新 stanzaId                        │   │
│     └───────────────────────────────────────────────────────┘   │
│                                                                  │
│  3. 执行修复任务（拉取缺失的消息）                               │
│                                                                  │
│  4. 返回检测结果                                                 │
│     GapDetectionResult(                                          │
│       conversationsChecked: 10,                                  │
│       gapsFound: 2,                                              │
│       repairTasksCreated: 2,                                     │
│       failedChecks: 0,                                           │
│     )                                                            │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
```

### 4.4 限流机制

| 机制 | 参数 | 说明 |
|-----|------|------|
| 批量并发控制 | 5 个会话 | 同时检查的会话数量 |
| 批次间延迟 | 200ms | 批次之间的间隔 |
| Circuit Breaker | 5 次失败 | 连续失败后停止检查 |

### 4.5 ConversationSyncMeta

每个会话有一个同步元数据记录：

```dart
class ConversationSyncMeta {
  /// 会话 JID
  final String conversationBareJid;

  /// 最后在线时同步到的 stanzaId
  final String? lastOnlineStanzaId;

  /// 是否服务器还有更多消息
  final bool hasMessagesLeftOnServer;

  /// 最后同步时间
  final DateTime? lastSyncTime;
}
```

---

## 5. Roster 同步

### 5.1 概述

Roster 是 XMPP 的联系人列表：

```
┌─────────────────────────────────────────────────────────────────┐
│                      Roster 同步流程                             │
│                                                                  │
│  1. 发送 Roster 请求                                             │
│     <iq type="get">                                              │
│       <query xmlns="jabber:iq:roster"/>                          │
│     </iq>                                                        │
│                                                                  │
│  2. 服务器返回联系人列表                                         │
│     <iq type="result">                                           │
│       <query xmlns="jabber:iq:roster">                           │
│         <item jid="friend1@server" name="好友1"/>                │
│         <item jid="friend2@server" name="好友2"/>                │
│       </query>                                                   │
│     </iq>                                                        │
│                                                                  │
│  3. 更新本地数据库                                               │
│     - 新增的联系人 → 插入                                        │
│     - 删除的联系人 → 移除                                        │
│     - 变更的联系人 → 更新                                        │
│                                                                  │
│  4. 发送 RosterSyncCompleted 事件                                │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
```

### 5.2 与会话的关系

Roster 同步发现的新联系人会：
1. 添加到 Phase 3 的 MAM 同步队列
2. 创建对应的会话记录（如果不存在）

---

## 6. Bookmarks 同步

### 6.1 概述

Bookmarks 是 XMPP 的群组书签：

```
┌─────────────────────────────────────────────────────────────────┐
│                    Bookmarks 同步流程                            │
│                                                                  │
│  1. 发送 Bookmarks 请求（私有 XML 存储）                         │
│                                                                  │
│  2. 服务器返回群组书签列表                                       │
│     - room@conference.server                                     │
│     - autojoin="true"                                            │
│                                                                  │
│  3. 对于每个群组:                                                │
│     ┌───────────────────────────────────────────────────────┐   │
│     │ a. 检查是否已加入                                      │   │
│     │ b. 如果 autojoin=true 且未加入 → 发送 Presence 加入   │   │
│     │ c. 更新本地群组数据库                                  │   │
│     └───────────────────────────────────────────────────────┘   │
│                                                                  │
│  4. 发送 BookmarksSyncCompleted 事件                             │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
```

### 6.2 MUC 加入流程

```dart
// 发送 Presence 加入群聊
<presence to="room@conference.server/nickname">
  <x xmlns="http://jabber.org/protocol/muc">
    <history maxstanzas="0"/>  // 不请求历史（由 MAM 处理）
  </x>
</presence>
```

**注意**: `maxstanzas="0"` 表示不通过 Presence 请求历史消息，历史消息由 MAM 统一处理。

---

## 7. 班级群成员同步

### 7.1 概述

班级群是特殊的群组，成员信息来自 API 而非 XMPP：

```
┌─────────────────────────────────────────────────────────────────┐
│                   ClassSyncManager                               │
│                                                                  │
│  职责:                                                           │
│  - 从 API 获取班级成员列表                                       │
│  - 更新本地成员数据库                                            │
│  - 定期刷新过期的成员信息                                        │
│                                                                  │
│  触发时机:                                                       │
│  - 进入群聊详情页                                                │
│  - 后台任务（成员信息过期时）                                    │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
```

### 7.2 缓存策略

| 参数 | 默认值 | 说明 |
|-----|-------|------|
| `memberSyncExpiryDays` | 30 | 成员信息过期天数 |

过期后会在 Phase 4 后台任务中自动刷新。

---

## 8. 失败消息重试

### 8.1 RetryManager

```
┌─────────────────────────────────────────────────────────────────┐
│                      RetryManager                                │
│                                                                  │
│  职责:                                                           │
│  - 查找失败的消息                                                │
│  - 过滤过期的消息（超过 24 小时）                                │
│  - 重新发送消息                                                  │
│                                                                  │
│  配置:                                                           │
│  - maxMessageRetryCount: 3（最大重试次数）                       │
│  - messageRetryExpireHours: 24（重试过期时间）                   │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
```

### 8.2 重试条件

消息满足以下条件才会重试：
1. 状态为 `failed`
2. 重试次数 < `maxMessageRetryCount`
3. 发送时间在 `messageRetryExpireHours` 内
4. 当前网络可用
5. XMPP 已连接

---

## 9. 取消机制

### 9.1 CancellationToken

所有同步操作都支持取消：

```dart
class CancellationToken {
  bool get isCancelled;
  void cancel();
  void throwIfCancelled();  // 抛出 CancelledException
}
```

### 9.2 使用示例

```dart
Future<void> syncRoster(CancellationToken token) async {
  token.throwIfCancelled();

  // 执行同步...

  if (token.isCancelled) {
    return; // 提前退出
  }

  // 继续下一步...
}
```

### 9.3 停止方式

| 方法 | 行为 | 适用场景 |
|-----|------|---------|
| `requestStop()` | 非阻塞，立即发送取消信号 | 快速断开 |
| `stopSync()` | 阻塞等待（最多 10 秒） | 正常断开 |

---

## 10. 配置参数汇总

### 10.1 MAM 相关

| 参数 | 默认值 | 说明 |
|-----|-------|------|
| `mamInitialSyncLimit` | 50 | 初始同步消息数 |
| `mamBatchConcurrency` | 3 | 批量并发数 |
| `mamBatchDelayMs` | 100 | 批次间延迟 |
| `mamPageSize` | 50 | 分页大小 |
| `mamTimeoutSeconds` | 30 | 请求超时 |
| `mamMetadataTimeoutMs` | 5000 | Metadata 查询超时 |
| `mamCatchupDays` | 3 | Catchup 天数上限 |
| `mamCatchupMaxMessages` | 750 | Catchup 消息数上限 |

### 10.2 同步相关

| 参数 | 默认值 | 说明 |
|-----|-------|------|
| `syncResponseWaitMs` | 3000 | Roster/Bookmarks 等待时间 |
| `memberSyncExpiryDays` | 30 | 成员缓存过期天数 |
| `defaultMessageLoadLimit` | 50 | 默认消息加载数量 |

### 10.3 重试相关

| 参数 | 默认值 | 说明 |
|-----|-------|------|
| `maxMessageRetryCount` | 3 | 最大重试次数 |
| `messageRetryExpireHours` | 24 | 重试过期时间 |

---

## 11. 最佳实践

### 11.1 监听同步进度

```dart
// 订阅进度流
syncOrchestrator.progressStream.listen((progress) {
  if (progress.isSyncing) {
    showSyncIndicator(progress.currentStep);
  } else if (progress.isCompleted) {
    hideSyncIndicator();
  }
});
```

### 11.2 处理同步事件

```dart
// 监听同步完成事件
eventBus.on<DataSyncCompleted>((event) {
  if (!event.mamPending) {
    // 全部同步完成
    refreshConversationList();
  }
});
```

### 11.3 手动触发 Gap 检测

```dart
// 应用恢复时
await mamManager.onAppResumed();

// 或手动检查
final result = await mamManager.checkForGaps();
print('发现 ${result.gapsFound} 个消息空洞');
```

### 11.4 加载更多历史

```dart
// 用户上滑加载更多
final result = await mamManager.requestChatMam(
  bareJid: conversationJid,
  beforeId: oldestMessageStanzaId,
  max: 50,
);

if (result.hasMore) {
  showLoadMoreButton();
}
```

---

## 12. 调试技巧

### 12.1 日志标签

| 标签 | 内容 |
|-----|------|
| `DataSyncOrchestrator` | 同步编排日志 |
| `MamManager` | MAM 请求日志 |
| `MamGapDetector` | Gap 检测日志 |
| `RosterSync` | Roster 同步日志 |
| `BookmarksSync` | Bookmarks 同步日志 |

### 12.2 调试页面

使用调试页面可以：
- 查看当前同步状态
- 手动触发同步
- 查看 ConversationSyncMeta

---

## 13. FAQ

### Q1: 为什么首屏加载很快？

首屏优先策略：
1. 只加载置顶 + 最近 10 条会话
2. 使用优先模式（更高并发、更短延迟）
3. 后台继续同步其他会话

### Q2: 离线很久后为什么不同步所有消息？

有 Catchup 限制：
- 最多同步最近 3 天
- 最多同步 750 条消息
- 超出部分用户可手动加载

### Q3: 如何知道服务器还有更多消息？

检查 `hasMessagesLeftOnServer` 标志。当 MAM 返回的消息数达到 Catchup 限制时，会设置此标志。

### Q4: Gap Detection 会漏检吗？

理论上不会，因为：
- SM (XEP-0198) 确保实时消息
- 应用恢复时触发检测
- 网络恢复时触发检测

### Q5: 如何处理群聊重入？

调用 `mamManager.onRejoinedRoom(roomJid)`：
- 重置同步起点
- 取消未完成的 MAM 任务
- 重新从最新消息开始同步

---

## 14. 相关文档

| 文档 | 说明 |
|-----|------|
| `ARCHITECTURE_OVERVIEW.md` | 整体架构 |
| `CONNECTION_LIFECYCLE.md` | 连接管理 |
| `MESSAGE_OPERATION_DESIGN.md` | 消息操作 |
| XEP-0313 | MAM 协议规范 |
| XEP-0059 | RSM 分页规范 |

---

**最后更新**: 2026-01-11
