# Proposal: IM 初始化性能优化

> **优先级**: P1 (用户体验关键)
> **预估工时**: 4-6 小时
> **创建时间**: 2025-12-05

---

## 1. Why - 为什么做

### 背景

当前 IM 从点击连接到会话列表可交互需要 **~8 秒**，用户体验差。

主要瓶颈：
- 数据库在连接成功后才创建（串行等待）
- Roster 和 Bookmark 串行查询
- 群聊逐个加入 + 100ms 人工延迟
- MAM 全量同步，无增量机制

### 用户价值

- 连接到可用时间从 ~8s 降到 ~3.5s（提升 50%+）
- 置顶群优先可用，重要会话更快显示
- 增量同步减少流量消耗

---

## 2. What - 做什么

### 功能范围

| 优化项 | 包含 | 说明 |
|--------|------|------|
| 数据库预创建 | ✅ | JID 已知时立即创建，不等连接成功 |
| Roster + Bookmark 并行 | ✅ | 同时发起，不串行等待 |
| 群聊分批后台加入 | ✅ | 置顶群同步加入，普通群后台批量 |
| MAM 增量同步 | ✅ | 使用 lastMessageTimestamp 只拉新消息 |
| 单聊/群聊 MAM 并行 | ✅ | Roster 完成后单聊 MAM 可立即开始 |

### 不包含

| 项目 | 说明 |
|------|------|
| 消息预加载 | 不在本期范围 |
| 离线消息推送 | 需要服务端配合 |

---

## 3. How - 怎么做

### 当前流程（串行阻塞）

```
用户点击连接
    │
    ▼ [阻塞 2-3s]
XmppConnection.connect()
    │
    ▼ [触发]
connectedImJidProvider
    │
    ▼ [创建 ~0.5s]
appDatabaseProvider
    │
    ▼
DataSyncCoordinator.startSync()
    │
    ├─ _syncRoster() ────────────── [0.5s]
    ├─ _syncBookmarks() ─────────── [0.3s] (等 Roster)
    ├─ _joinBookmarkedRooms() ───── [2-4s] (N群×100ms 串行)
    └─ _syncMam() ───────────────── [1-2s] (全量)

总计: ~8s
```

### 优化后流程（并行 + 后台）

```
用户点击连接 (JID 已知)
    │
    ├──────────────────────────┐
    ▼ [并行]                    ▼ [并行]
pendingImJidProvider        XmppConnection.connect()
    │                             │
    ▼ [立即创建]                   │
appDatabaseProvider              │
    │                             │
    ▼ [链式初始化]                 │
DAO + Coordinators              │
    │                             │
    └────────────┬────────────────┘
                 │ 两者完成
                 ▼
    DataSyncCoordinator.startSync()
                 │
    ┌────────────┴────────────┐
    ▼ [并行]                   ▼ [并行]
_syncRoster()            _syncBookmarksAndJoin()
    │                          │
    │                    ┌─────┴─────┐
    │                    ▼ [同步]     ▼ [后台]
    │                 置顶群      普通群(并发)
    │                    │           │
    ▼                    ▼           └─ 不阻塞
Roster完成           置顶完成
    │                    │
    └────────┬───────────┘
             ▼
    _syncMam() [增量 + 并发]
             │
    ┌────────┴────────┐
    ▼                  ▼
单聊 MAM           群聊 MAM
(并发3)            (并发3)
    │                  │
    └────使用 start 参数，只拉新消息

总计: ~3.5s
```

### 关键实现

#### 3.1 数据库预创建

```dart
// 新增 Provider
final pendingImJidProvider = StateProvider<String?>((ref) => null);

// 修改 appDatabaseProvider
final appDatabaseProvider = Provider<AppDatabase?>((ref) {
  final connectedJid = ref.watch(connectedImJidProvider);
  final pendingJid = ref.watch(pendingImJidProvider);
  final jid = connectedJid ?? pendingJid;

  if (jid == null) return null;
  // 创建数据库...
});

// connect() 时立即设置 pendingJid
Future<ConnectResult> connect({...}) async {
  ref.read(pendingImJidProvider.notifier).state = jid;  // 触发预创建
  final result = await _connectUseCase.execute(request);
  ref.read(pendingImJidProvider.notifier).state = null;
  return result;
}
```

#### 3.2 Roster + Bookmark 并行

```dart
Future<void> startSync() async {
  // 并行执行
  await Future.wait([
    _syncRoster(),
    _syncBookmarksAndJoin(),
  ]);

  await _syncMam();
}
```

#### 3.3 群聊分批后台加入

```dart
Future<void> _syncBookmarksAndJoin() async {
  await _syncBookmarks();

  final groups = await _groupsDao.getAllGroups();
  final pinnedGroups = groups.where((g) => g.isPinned).toList();
  final regularGroups = groups.where((g) => !g.isPinned).toList();

  // 置顶群：同步加入（阻塞等待）
  await _joinGroupsConcurrent(pinnedGroups, concurrent: 5);

  // 普通群：后台加入（不阻塞）
  _joinGroupsInBackground(regularGroups);
}

void _joinGroupsInBackground(List<Group> groups) {
  Future(() async {
    for (var i = 0; i < groups.length; i += 5) {
      final batch = groups.skip(i).take(5);
      await Future.wait(batch.map((g) => joinRoom(g.jid)));
      await Future.delayed(Duration(milliseconds: 50));
    }
  });
}
```

#### 3.4 MAM 增量同步

**使用 stanzaId 作为同步锚点**（比时间戳更精确）：

```dart
// conversations 表
class Conversation {
  DateTime lastMessageTimestamp;   // UI 显示、会话排序（收/发都更新）
  String? lastSyncedStanzaId;      // MAM 同步锚点（只有 MAM 返回的消息更新）
}
```

**前置修复：stanzaId 提取**

当前问题：`ParsedMessage` 没有单独的 `stanzaId` 字段

```dart
// 修复 MessageParser - 始终提取 stanzaId
String? id = message.id ?? stanzaId ?? originId;
String? extractedStanzaId = message.get<StanzaID>().firstOrNull?.id;  // 始终提取，单独保存
```

**MAM 请求使用 RSM after（比 start 时间戳更精确）**

```dart
Future<void> _syncMam() async {
  final conversations = await _conversationsDao.getAllConversations();

  // 分类
  final chatConvs = convs.where((c) => !isMuc(c.jid)).toList();
  final mucConvs = convs.where((c) => isMuc(c.jid)).toList();

  // 并发同步
  await Future.wait([
    _syncChatMamBatch(chatConvs),
    _syncMucMamBatch(mucConvs),
  ]);
}

// MAM 请求使用 stanzaId（RSM after）
await _sendCoordinator.requestMamHistory(
  with_: conv.jid,
  max: 20,
  after: conv.lastSyncedStanzaId,  // 精确定位，服务端保证顺序
);

// MAM 返回后更新 lastSyncedStanzaId
await _conversationsDao.updateLastSyncedStanzaId(
  conv.jid,
  mamMessages.last.stanzaId,
);
```

**stanzaId vs 时间戳对比**

| 方案 | 问题 |
|------|------|
| `start` 时间戳 | 时间精度、时区、同一秒多条消息 |
| `after` stanzaId | 精确定位，服务端保证唯一顺序 ✅ |

**去重策略**

- 如果 ejabberd 实时消息带 stanzaId → 不需要去重，MAM `after` 精确定位
- 如果 ejabberd 实时消息不带 stanzaId → MAM 消息需要批量去重（一次查询）

---

## 4. Impact - 影响范围

### 文件变更

| 类型 | 文件 | 变更 |
|------|------|------|
| 修改 | `connection_provider.dart` | 新增 `pendingImJidProvider` |
| 修改 | `conversation_provider.dart` | `appDatabaseProvider` 支持预创建 |
| 修改 | `data_sync_coordinator.dart` | 并行化、分批后台、增量同步 |
| 修改 | `send_coordinator.dart` | MAM 方法增加 `start` 参数 |
| 可选 | `im_config.dart` | 调整并发参数 |

### 性能对比

| 阶段 | 优化前 | 优化后 | 节省 |
|------|--------|--------|------|
| 连接 + DB | 3s | 2.5s | 0.5s |
| Roster + Bookmark | 0.8s | 0.5s | 0.3s |
| 群加入 | 2-4s | 0.5s | 1.5-3.5s |
| MAM 同步 | 1-2s | 0.5-1s | 0.5-1s |
| **总计** | **~8s** | **~3.5s** | **~50%** |

---

## 5. Risks - 风险

| 风险 | 概率 | 影响 | 缓解措施 |
|------|------|------|----------|
| 后台群加入失败 | 中 | 低 | 单个失败不影响其他，可重试 |
| MAM start 参数服务端不支持 | 低 | 中 | 检测能力，降级为全量 |
| 并发过高服务器限流 | 低 | 中 | 使用配置控制并发数 |

---

## 6. 验收标准

- [ ] 连接到会话可见 < 4s（当前 ~8s）
- [ ] 置顶群消息优先显示
- [ ] 后台群加入不阻塞 UI
- [ ] 重复连接不重复拉取已有消息
- [ ] 单个群/会话失败不影响整体同步

---

## 7. References

- [XEP-0313 MAM](https://xmpp.org/extensions/xep-0313.html) - start 参数定义
- [XEP-0045 MUC](https://xmpp.org/extensions/xep-0045.html) - 群加入协议
