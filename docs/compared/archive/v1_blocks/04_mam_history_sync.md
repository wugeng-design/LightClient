# Block 04: MAM 历史同步 (XEP-0313)

> 对比 Conversations、whixp、arise_edx 的 MAM 历史消息同步实现

---

## 1. 功能概述

**XEP-0313 Message Archive Management** 允许客户端从服务器归档中检索历史消息。核心功能：

1. **历史查询**: 按时间/JID/stanzaId 范围查询消息
2. **分页处理**: 使用 RSM (XEP-0059) 进行结果分页
3. **增量同步**: 使用 stanzaId 进行增量拉取
4. **元数据查询**: 获取归档的边界信息（最早/最新消息）

---

## 2. 三方实现对比

### 2.1 Conversations (参考实现) - 完整成熟

**文件**: `xmpp/manager/MessageArchiveManager.java` (756 行)

**核心特性**:

```java
// 1. Catchup 机制 - 会话恢复时拉取离线消息
public void catchup() {
    // 使用 lastMessageReceived 和 lastClearDate 确定起点
    MamReference mamReference = MamReference.max(
        databaseBackend.getLastMessageReceived(getAccount()),
        databaseBackend.getLastClearDate(getAccount())
    );

    // 限制最大追赶范围 (Config.MAM_MAX_CATCHUP)
    if (endCatchup - mamReference.getTimestamp() >= Config.MAM_MAX_CATCHUP) {
        // 超过限制：为每个活跃会话单独创建查询
        for (Conversation conversation : conversations) {
            this.query(conversation, startCatchup, true);
        }
    }
    // 执行全局 catchup 查询
}

// 2. 智能分页 - 支持正向和反向
public enum PagingOrder { NORMAL, REVERSE }

// 3. Query 状态管理
public static class Query {
    private int totalCount = 0;
    private int actualCount = 0;  // 实际消息数（排除重复）
    private PagingOrder pagingOrder;
    private boolean catchup;
    private String reference;  // 分页游标
    private XmppConnectionService.OnMoreMessagesLoaded callback;
}

// 4. Fin 处理 - 分页结束判断
private void processFin(final Query query, final Fin fin) {
    boolean complete = fin.getAttributeAsBoolean("complete");
    Element last = set.findChild("last");

    // 判断是否需要继续分页
    boolean abort = query.getTotalCount() >= Config.MAM_MAX_MESSAGES;

    if (complete || relevant == null || abort) {
        finalizeQuery(query, done);
    } else {
        // 创建下一页查询
        Query nextQuery = query.next(last.getContent());
        this.execute(nextQuery);
    }
}
```

**关键设计**:
- 内存 Query 对象追踪查询状态
- `actualCount` vs `totalCount` 区分去重
- 支持查询取消 (`kill()`)
- 处理延迟的回执请求 (`pendingReceiptRequests`)

### 2.2 whixp - 基础 Stanza 支持

**文件**: `lib/src/plugins/mam/mam.dart` (144 行)

```dart
class MAM {
  // 查询归档
  static FutureOr<IQ> queryArchive<T>({
    Form? filter,
    RSMSet? pagination,
    bool flipPage = false,
    FutureOr<T> Function(IQ result)? callback,
  });

  // 获取元数据
  static FutureOr<IQ> retrieveMetadata<T>({...});

  // 创建过滤器
  Form createFilter({
    String? start,
    String? end,
    String? wth,  // with
    String? beforeID,
    String? afterID,
    List<String>? ids,
    bool includeGroupchats = false,
  });
}
```

**Stanza 定义** (`stanza.dart`):
- `MAMQuery`: 查询请求
- `MAMFin`: 查询结束响应
- `MAMResult`: 单条结果（包含 Forwarded 消息）
- `MAMMetadata`: 归档元数据

**特点**:
- ✅ 完整的 stanza 序列化/反序列化
- ✅ 支持 RSM 分页
- ✅ 支持 flip-page（反向传输）
- ❌ 无状态管理（由上层实现）

### 2.3 arise_edx - 完整业务层实现

**文件**: `data/coordinators/mam_sync_manager.dart` (1351 行)

**核心特性**:

```dart
// 1. 时间片任务系统
class MamSyncManager {
  // 任务队列管理
  final MamSyncTasksDao _tasksDao;

  // 同步元数据（断点续传）
  final ConversationSyncMetaDao _syncMetaDao;

  // 支持分段同步（长时间离线 >7天）
  Future<void> _createSegmentedTasks(
    String conversationBareJid,
    DateTime rangeStart,
    DateTime rangeEnd,
  ) async {
    const segmentDuration = Duration(days: 7);
    // 拆分为多个 7 天的段
  }
}

// 2. 双向分页支持
Future<void> _executeForwardPaginationWithCursor(task, afterId);  // 增量
Future<void> _executeBackwardPagination(task);  // 首次全量

// 3. Gap Detection - 空洞检测
Future<void> checkForGaps() async {
  // 对比 lastOnlineStanzaId 与服务器最新
  // 创建补全任务
}

// 4. 网络感知
void _subscribeToNetworkStatus() {
  // 断网暂停，恢复后继续
}

// 5. 重试机制
static const _maxRetryCount = 3;
static const _baseRetryDelayMs = 1000;  // 指数退避
```

**数据持久化** (`MamSyncTasksDao`):

| 字段 | 说明 |
|------|------|
| `conversationBareJid` | 会话 JID |
| `rangeStartTime/rangeEndTime` | 时间范围 |
| `startStanzaId/endStanzaId` | stanzaId 范围 |
| `currentCursor` | 分页游标（断点续传） |
| `isForward` | 分页方向 |
| `syncedCount` | 已同步消息数 |
| `status` | pending/in_progress/completed/failed |

---

## 3. 功能对比矩阵

| 功能 | Conversations | whixp | arise_edx | 状态 |
|------|---------------|-------|-----------|------|
| **基础查询** | ✅ | ✅ | ✅ | 完整 |
| **RSM 分页** | ✅ | ✅ | ✅ | 完整 |
| **正向分页** (after) | ✅ | ✅ | ✅ | 完整 |
| **反向分页** (before) | ✅ | ✅ | ✅ | 完整 |
| **Flip Page** | ✅ | ✅ | ❌ | arise_edx 未使用 |
| **元数据查询** | ✅ | ✅ | ✅ | 完整 |
| **会话隔离查询** | ✅ | - | ✅ | 完整 |
| **MUC 历史** | ✅ | - | ✅ | 完整 |
| **任务持久化** | ❌ 内存 | - | ✅ Drift | arise_edx 更健壮 |
| **断点续传** | ❌ | - | ✅ | arise_edx 独有 |
| **分段同步** | ❌ | - | ✅ | arise_edx 独有 |
| **Gap Detection** | ✅ catchup | - | ✅ | 完整 |
| **网络感知** | ✅ | - | ✅ | 完整 |
| **重试机制** | ✅ | - | ✅ | 完整 |
| **查询取消** | ✅ kill() | - | ⚠️ 部分 | 需验证 |

---

## 4. 同步策略对比

### 4.1 首次同步

| 步骤 | Conversations | arise_edx |
|------|---------------|-----------|
| 1. 确定起点 | `lastMessageReceived` | `lastMessage` from DB 或 1 天前 |
| 2. 分页方向 | REVERSE（从新到旧） | 反向分页 |
| 3. 限制 | `MAM_MAX_MESSAGES` | `mamInitialSyncLimit` |
| 4. 持久化 | 内存 Query 对象 | Drift MamSyncTask |

### 4.2 增量同步

| 步骤 | Conversations | arise_edx |
|------|---------------|-----------|
| 1. 确定起点 | `lastMessageReceived` | `lastOnlineStanzaId` |
| 2. 分页方向 | NORMAL (after) | 正向分页 |
| 3. 触发时机 | session_start catchup | `startSync()` |
| 4. 持久化 | - | `ConversationSyncMeta` |

### 4.3 长时间离线

| 策略 | Conversations | arise_edx |
|------|---------------|-----------|
| 检测 | `MAM_MAX_CATCHUP` | `> 7 天` |
| 处理 | 为活跃会话单独查询 | 分段任务（每段 7 天） |
| 优势 | 简单 | 可断点续传 |

---

## 5. 问题与差距分析

### 5.1 arise_edx 相对 Conversations 的优势

| 特性 | 说明 |
|------|------|
| **任务持久化** | 应用重启后可恢复未完成的同步 |
| **断点续传** | 网络中断后从 `currentCursor` 继续 |
| **分段同步** | 长时间离线分段处理，降低单次压力 |
| **进度追踪** | `ConversationSyncMeta` 双重记录 |

### 5.2 潜在问题

| 问题 | 严重度 | 说明 |
|------|--------|------|
| Flip Page 未使用 | P3 | 反向分页时可优化传输顺序 |
| 查询取消不完整 | P2 | `_activeTasks` 预留但未实现 |
| MUC Metadata 不支持 | P2 | ejabberd mod_muc_mam 不支持，已跳过 |

### 5.3 待验证项

- [ ] 消息去重与 MAM 同步的协调
- [ ] 分页超时后的重试行为
- [ ] 多设备同时同步时的冲突处理

---

## 6. 代码流程

### 6.1 arise_edx MAM 同步流程

```
Session Start
    ↓
MamSyncManager.startSync()
    ↓
_initializeSyncMeta() ─→ ConversationSyncMetaDao
    ↓
_createTimeSliceTasks()
    │
    ├─ 短时间离线: 单任务
    │
    └─ 长时间离线 (>7天): 分段任务
    ↓
_executeTasks(tasks)
    ↓
_executeTask(task)
    │
    ├─ 有 lastOnlineStanzaId: _executeForwardPagination (增量)
    │
    └─ 无 lastOnlineStanzaId: _executeBackwardPagination (首次)
    ↓
_queryMamPage() → SendCoordinator → whixp
    ↓
等待 MamPageCompleted 事件
    ↓
更新进度: MamSyncTasksDao + ConversationSyncMetaDao
    ↓
继续分页 或 完成
    ↓
startGapDetection() ─→ 定时检查空洞
```

### 6.2 Conversations MAM 流程

```
Session Established
    ↓
MessageArchiveManager.catchup()
    ↓
计算 mamReference (lastMessageReceived)
    ↓
检查 MAM_MAX_CATCHUP
    │
    ├─ 超限: 为活跃会话单独查询
    │
    └─ 未超: 全局 catchup 查询
    ↓
execute(query) → sendIqPacket
    ↓
processFin(query, fin)
    │
    ├─ complete=true: finalizeQuery
    │
    └─ 需继续: query.next() → execute
    ↓
更新会话消息 + 通知 UI
```

---

## 7. 文件索引

| 项目 | 文件 | 职责 |
|------|------|------|
| Conversations | `xmpp/manager/MessageArchiveManager.java` | MAM 管理器 |
| Conversations | `xmpp/mam/MamReference.java` | MAM 引用（时间/ID） |
| whixp | `lib/src/plugins/mam/mam.dart` | MAM 查询 API |
| whixp | `lib/src/plugins/mam/stanza.dart` | MAM stanza 定义 |
| arise_edx | `data/coordinators/mam_sync_manager.dart` | MAM 同步管理器 |
| arise_edx | `data/database/daos/mam_sync_tasks_dao.dart` | 任务持久化 |
| arise_edx | `data/database/daos/conversation_sync_meta_dao.dart` | 同步元数据 |
| arise_edx | `data/processors/iq_processor.dart` | MAM 响应处理 |

---

## 8. 总结

| 维度 | 评估 |
|------|------|
| **功能完整性** | ✅ arise_edx 实现完整，部分功能超越 Conversations |
| **健壮性** | ✅ 任务持久化 + 断点续传 + 重试机制 |
| **性能** | ✅ 分段同步 + 批量限流 |
| **待改进** | 查询取消、Flip Page 优化 |

**arise_edx 的 MAM 实现已达到生产可用水平。**

---

**最后更新**: 2026-01-01
