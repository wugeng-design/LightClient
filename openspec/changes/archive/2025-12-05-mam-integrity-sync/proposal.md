# MAM 完整性同步系统

> 状态: 📝 Draft
> 创建: 2025-12-05
> 优先级: P0 (核心功能)

---

## 背景

### 当前问题

1. **stanzaId 锚点污染**: 当前实现使用 `messagesDao.getLatestStanzaId()` 获取同步锚点，但此方法返回消息表中的最新 stanzaId，包括用户在 MAM 同步过程中发送的消息。这会导致同步跳过部分历史消息。

2. **无时间片隔离**: 当前同步在应用启动时一次性执行，如果中途中断（网络问题/用户切换），无法从中断点恢复。

3. **缺少完整性验证**: 无法检测在线状态下因网络抖动丢失的消息（stanzaId 空洞）。

4. **群聊重入问题**: 用户被踢出后重新加入群聊时，需要重置同步起点，否则会尝试拉取无权限的历史消息。

### 目标

设计一套 MAM 完整性同步系统，确保：
- 离线期间的消息 100% 补全
- 在线状态下丢失的消息可检测和补救
- 同步任务可中断恢复
- 正确处理群聊权限变化

---

## 设计方案

### 核心概念

#### 1. 时间片任务 (Time Slice Task)

每次应用启动创建一个新的时间片任务：
- `rangeStartTime`: 上次同步完成时间 (lastSyncedUntil)
- `rangeEndTime`: 当前时间
- 任务相互隔离，互不干扰

```
启动 1: [T0 -------- T1]  → Task 1
              同步中断

启动 2: [T1 -------- T2]  → Task 2 (新)
        [T0 --- T1]       → Task 1 (继续)
```

#### 2. 反向分页 (Reverse Pagination)

MAM 使用 `before` 参数从最新消息向历史分页：
- 首次请求: `before=""` (空字符串，表示从最新开始)
- 后续请求: `before="{lastStanzaId}"` (上一页最后一条的 stanzaId)
- 直到收到空结果或 `complete=true`

#### 3. stanzaId 空洞检测 (Gap Detection)

在线状态下，记录收到的每条消息的 stanzaId。定期检查是否存在空洞：
- 比较 `lastOnlineStanzaId` 与服务器最新 stanzaId
- 如果不匹配，触发增量补全

---

## 数据库设计

### 新增表: MamSyncTasks

```dart
class MamSyncTasks extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// 目标会话 JID (bareJid)
  TextColumn get conversationJid => text()();

  /// 同步范围开始时间
  DateTimeColumn get rangeStartTime => dateTime()();

  /// 同步范围结束时间
  DateTimeColumn get rangeEndTime => dateTime()();

  /// 分页游标 (RSM before id)
  TextColumn get pagingBeforeId => text().nullable()();

  /// 任务状态: pending, in_progress, completed, failed
  TextColumn get status => text().withDefault(const Constant('pending'))();

  /// 已同步消息数
  IntColumn get syncedCount => integer().withDefault(const Constant(0))();

  /// 创建时间
  DateTimeColumn get createdAt => dateTime()();

  /// 最后更新时间
  DateTimeColumn get updatedAt => dateTime()();

  /// 失败原因
  TextColumn get errorMessage => text().nullable()();
}
```

### 新增表: ConversationSyncMeta

```dart
class ConversationSyncMeta extends Table {
  /// 会话 JID (主键)
  TextColumn get conversationJid => text()();

  /// 最后完成同步的时间点
  /// 新任务的 rangeStartTime 从这里读取
  DateTimeColumn get lastSyncedUntil => dateTime().nullable()();

  /// 是否启用同步 (默认 true)
  BoolColumn get syncEnabled => boolean().withDefault(const Constant(true))();

  /// 在线时最后收到的 stanzaId (用于 gap detection)
  TextColumn get lastOnlineStanzaId => text().nullable()();

  /// 在线时最后收到消息的时间戳
  DateTimeColumn get lastOnlineTimestamp => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {conversationJid};
}
```

### 迁移: Conversations 表

移除现有的 `lastSyncedStanzaId` 字段（迁移到 ConversationSyncMeta）。

---

## 核心流程

### 1. 会话启动时 (onSessionStart)

```dart
Future<void> onSessionStart() async {
  final conversations = await _conversationsDao.getAllWithSyncMeta();

  for (final conv in conversations) {
    if (!conv.syncEnabled) continue;

    // 检查是否有未完成的任务
    final pendingTask = await _syncTasksDao.getPendingTask(conv.jid);
    if (pendingTask != null) {
      // 继续执行未完成任务
      _taskQueue.add(pendingTask);
    }

    // 创建新的时间片任务
    final now = DateTime.now().toUtc();
    final lastSyncedUntil = conv.lastSyncedUntil ?? conv.createdAt;

    if (lastSyncedUntil.isBefore(now)) {
      final newTask = MamSyncTask(
        conversationJid: conv.jid,
        rangeStartTime: lastSyncedUntil,
        rangeEndTime: now,
        status: 'pending',
        createdAt: now,
      );
      await _syncTasksDao.insert(newTask);
      _taskQueue.add(newTask);
    }
  }

  // 开始执行任务队列
  _processTaskQueue();
}
```

### 2. 执行任务 (executeTask)

```dart
Future<void> executeTask(MamSyncTask task) async {
  try {
    await _syncTasksDao.updateStatus(task.id, 'in_progress');

    String? beforeId = task.pagingBeforeId ?? ''; // 空字符串 = 从最新开始
    bool complete = false;

    while (!complete) {
      final result = await _mam.queryArchive(
        with_: task.conversationJid,
        before: beforeId,
        start: task.rangeStartTime,
        end: task.rangeEndTime,
        max: 50,
      );

      // 处理消息
      for (final message in result.messages) {
        await _messagesDao.insertIfNotExists(message);
      }

      // 更新进度
      await _syncTasksDao.updateProgress(
        task.id,
        pagingBeforeId: result.messages.lastOrNull?.stanzaId,
        syncedCount: task.syncedCount + result.messages.length,
      );

      // 检查是否完成
      complete = result.complete || result.messages.isEmpty;
      beforeId = result.messages.lastOrNull?.stanzaId;

      // 检查是否已到达 rangeStartTime
      if (result.messages.isNotEmpty) {
        final oldest = result.messages.last.timestamp;
        if (oldest.isBefore(task.rangeStartTime)) {
          complete = true;
        }
      }
    }

    // 任务完成
    await _syncTasksDao.updateStatus(task.id, 'completed');

    // 更新 lastSyncedUntil
    await _syncMetaDao.updateLastSyncedUntil(
      task.conversationJid,
      task.rangeEndTime,
    );

  } catch (e) {
    await _syncTasksDao.updateStatus(task.id, 'failed', error: e.toString());
    rethrow;
  }
}
```

### 3. 群聊重入处理 (onRejoinedRoom)

```dart
Future<void> onRejoinedRoom(String roomJid) async {
  // 重置同步元数据
  await _syncMetaDao.reset(roomJid);

  // 取消该会话的所有 pending/in_progress 任务
  await _syncTasksDao.cancelAllForConversation(roomJid);

  // 创建新的同步任务（从现在开始）
  final now = DateTime.now().toUtc();
  final newTask = MamSyncTask(
    conversationJid: roomJid,
    rangeStartTime: now,
    rangeEndTime: now,
    status: 'completed', // 标记为完成，等待下次启动创建新任务
    createdAt: now,
  );
  await _syncTasksDao.insert(newTask);

  // 更新 lastSyncedUntil 为当前时间
  await _syncMetaDao.updateLastSyncedUntil(roomJid, now);
}
```

### 4. stanzaId 空洞检测 (Gap Detection)

```dart
/// 在线收到消息时调用
Future<void> onMessageReceived(ImMessage message) async {
  if (message.stanzaId == null) return;

  // 更新在线 stanzaId
  await _syncMetaDao.updateOnlineStanzaId(
    message.conversationJid,
    message.stanzaId!,
    message.timestamp,
  );
}

/// 定期检查（或应用切到前台时）
Future<void> checkForGaps() async {
  final conversations = await _conversationsDao.getAllWithSyncMeta();

  for (final conv in conversations) {
    if (conv.lastOnlineStanzaId == null) continue;

    // 查询 MAM Metadata 获取服务器最新 stanzaId
    final serverMeta = await _mam.queryMetadata(with_: conv.jid);

    if (serverMeta.lastStanzaId != conv.lastOnlineStanzaId) {
      // 检测到空洞，创建补全任务
      debugPrint('⚠️ Gap detected for ${conv.jid}');

      final now = DateTime.now().toUtc();
      final gapTask = MamSyncTask(
        conversationJid: conv.jid,
        rangeStartTime: conv.lastOnlineTimestamp ?? now.subtract(Duration(hours: 1)),
        rangeEndTime: now,
        status: 'pending',
        createdAt: now,
      );
      await _syncTasksDao.insert(gapTask);
      _taskQueue.add(gapTask);
    }
  }
}
```

---

## 实现计划

### Phase 1: 数据库迁移 (1h)

- [ ] 创建 `MamSyncTasks` 表
- [ ] 创建 `ConversationSyncMeta` 表
- [ ] 迁移 `Conversations.lastSyncedStanzaId` 数据
- [ ] 移除旧字段

### Phase 2: 核心同步管理器 (3h)

- [ ] 创建 `MamSyncManager` 类
- [ ] 实现 `onSessionStart` 创建时间片任务
- [ ] 实现 `executeTask` 反向分页逻辑
- [ ] 实现任务队列和并发控制

### Phase 3: 群聊重入处理 (1h)

- [ ] 监听 MUC 重新加入事件
- [ ] 实现 `onRejoinedRoom` 重置逻辑

### Phase 4: Gap Detection (2h)

- [ ] 实现在线 stanzaId 记录
- [ ] 实现 MAM Metadata 查询
- [ ] 实现空洞检测和补全

### Phase 5: 测试和优化 (2h)

- [ ] 单元测试
- [ ] 集成测试
- [ ] 性能优化

---

## 风险和缓解

| 风险 | 影响 | 缓解措施 |
|------|------|---------|
| 大量历史任务积压 | 启动慢 | 限制并发任务数，后台执行 |
| 网络抖动导致任务失败 | 数据不完整 | 自动重试，指数退避 |
| 群聊权限变化检测不准 | 拉取无权限数据 | 捕获 403/forbidden 错误，标记任务失败 |

---

## 验收标准

1. **离线补全**: 离线 24 小时后启动，所有消息 100% 同步
2. **中断恢复**: 同步过程中杀进程，重启后从中断点继续
3. **群聊重入**: 被踢后重新加入，不尝试拉取无权限消息
4. **Gap Detection**: 在线丢失的消息在 5 分钟内检测并补全
