# MAM 消息去重与同步优化实施方案

> **创建时间**: 2025-12-10
> **目标**: 防止 MAM 同步导致的消息大规模重复
> **参考实现**: Conversations (Android XMPP Client)

---

## 一、问题背景

### 核心问题场景

**场景 1：可接受的小规模重复** ✅
```
09:00 - 用户发送消息 "Hello"
09:00 - 实时收到自己的消息 echo (stanzaId: s123)
09:01 - MAM 增量同步，又拉到 "Hello" (stanzaId: s123)

处理：去重，只保留一条
影响：几乎无（几条消息的查询开销）
```

**场景 2：必须避免的大规模重复** ❌
```
Day 1  - 用户最后一次登录
Day 30 - 用户再次登录
       → MAM 开始同步 30 天消息（假设 3000 条）
       → 同步到 Day 5（已拉取 500 条）
       → 用户关闭应用（同步中断）

Day 31 - 用户再次登录
       → lastSyncedUntil = Day 1（❌ 没有更新！）
       → MAM 又从 Day 1 开始拉取
       → 前 5 天的 500 条消息重复插入！

问题：
1. 浪费流量：重复下载 500 条消息
2. 数据库污染：如果去重失败，重复记录
3. UI 闪烁：消息列表可能重复渲染
4. 性能问题：大量重复的去重查询
```

### 当前实现的问题

**问题 1**: `insertMessage` 使用 `InsertMode.replace`
```dart
// messages_dao.dart Line 47
Future<void> insertMessage(MessagesCompanion message) async {
  await into(messages).insert(message, mode: InsertMode.replace);
  // ❌ 问题：replace 基于主键 'id'（客户端 UUID）
  //    实时消息和 MAM 消息的 id 不同，即使 stanzaId 相同也会重复插入
}
```

**问题 2**: 首次同步使用本地消息时间
```dart
// mam_sync_manager.dart Line 336-342
final lastMessage = await _messagesDao.getLastMessage(conversationBareJid);
if (lastMessage != null) {
  rangeStartTime = DateTime.fromMillisecondsSinceEpoch(lastMessage.timestamp, isUtc: true);
}
// ❌ 问题：如果本地最后一条是实时消息，会跳过中间的历史消息
```

**问题 3**: 无中断恢复机制
- MAM 同步中断后，下次从头开始
- 没有保存中间进度（checkpoint）
- 导致大规模重复拉取

---

## 二、解决方案设计

### 核心设计原则

1. **增量同步 + 检查点恢复**
   - MAM 同步按小批次进行（如 7 天一批）
   - 每批完成后保存进度（checkpoint）
   - 中断后从上次检查点继续

2. **双锚点设计**
   - `lastSyncedUntil`：MAM 同步完成的锚点（只在完成时更新）
   - `currentSyncCursor`：当前同步的游标（中断时保存位置）

3. **消息去重 + 幂等插入**
   - 所有插入前检查 stanzaId
   - 已存在则更新状态，不存在则插入
   - 保证重复拉取不会污染数据库

### 技术方案对比

| 维度 | Conversations 方案 | 数据库 UNIQUE 约束 | **本方案（推荐）** |
|------|------------------|-------------------|----------------|
| 去重方式 | 内存检查 + 数据库查询 | UNIQUE INDEX | 数据库查询（统一） |
| 中断恢复 | ❌ 无 | - | ✅ 有（检查点） |
| 大规模重复 | ⚠️ 可能 | ✅ 避免 | ✅ 避免（分段） |
| 实现复杂度 | 中等（维护内存） | 简单 | 中等（维护游标） |
| 性能 | 热路径快/冷路径慢 | 稳定 | 稳定（索引支持） |
| 灵活性 | 高 | 低 | 高 |

---

## 三、详细实施步骤

### Phase 1: 数据库层修改

#### 1.1 修改 ConversationSyncMeta 表

**文件**: `arise_edx/lib/features/im_v2/data/database/tables.dart`

**新增字段**:
```dart
class ConversationSyncMeta extends Table {
  TextColumn get conversationBareJid => text()();

  // === MAM 同步锚点 ===
  DateTimeColumn get lastSyncedUntil => dateTime().nullable();      // 完成锚点

  // === 实时消息锚点（Gap Detection）===
  TextColumn get lastOnlineStanzaId => text().nullable();
  DateTimeColumn get lastOnlineTimestamp => dateTime().nullable();

  // === ⭐ 新增：中断恢复支持 ===
  TextColumn get currentSyncCursor => text().nullable();            // 当前同步游标
  DateTimeColumn get currentSyncRangeStart => dateTime().nullable(); // 当前批次起点
  DateTimeColumn get currentSyncRangeEnd => dateTime().nullable();   // 当前批次终点
  IntColumn get currentSyncedCount => integer().withDefault(const Constant(0))();
  BoolColumn get isSyncInProgress => boolean().withDefault(const Constant(false))();

  BoolColumn get syncEnabled => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {conversationBareJid};
}
```

#### 1.2 升级数据库版本

**文件**: `arise_edx/lib/features/im_v2/data/database/app_database.dart`

```dart
@override
int get schemaVersion => 4;  // 从 3 升级到 4

/// 变更历史：
/// - v3: 添加 stanzaId 唯一索引，基于 XMPP 标准实践（XEP-0359）实现消息去重
/// - v4: ConversationSyncMeta 添加中断恢复字段（currentSyncCursor 等）
```

#### 1.3 添加性能索引

**文件**: `arise_edx/lib/features/im_v2/data/database/app_database.dart`

**位置**: `_createIndexes()` 方法

```dart
// === ⭐ 新增：stanzaId 相关索引 ===

// 1. 单字段索引（基础查询）
await executor.runCustom(
  'CREATE INDEX IF NOT EXISTS idx_messages_stanza_id '
  'ON messages(stanza_id) '
  'WHERE stanza_id IS NOT NULL',  // 部分索引，只索引有值的
);

// 2. 联合索引（去重查询最优）
await executor.runCustom(
  'CREATE INDEX IF NOT EXISTS idx_messages_conversation_stanza '
  'ON messages(to_jid, stanza_id) '
  'WHERE stanza_id IS NOT NULL',
);
```

**说明**:
- **部分索引**: 只索引 `stanza_id IS NOT NULL` 的行，节省空间
- **联合索引**: `(to_jid, stanza_id)` 针对去重查询优化，查询性能 &lt;5ms

#### 1.4 创建 ConversationSyncMetaDao（如需要）

**文件**: `arise_edx/lib/features/im_v2/data/database/daos/conversation_sync_meta_dao.dart`

```dart
@DriftAccessor(tables: [ConversationSyncMeta])
class ConversationSyncMetaDao extends DatabaseAccessor<AppDatabase>
    with _$ConversationSyncMetaDaoMixin {
  ConversationSyncMetaDao(super.db);

  /// 获取同步元数据
  Future<ConversationSyncMetum?> get(String conversationBareJid) async {
    final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
    final query = select(conversationSyncMeta)
      ..where((m) => m.conversationBareJid.equals(bareJid));
    return await query.getSingleOrNull();
  }

  /// 更新同步进度（支持中断恢复）
  Future<void> updateSyncProgress(
    String conversationBareJid, {
    DateTime? lastSyncedUntil,
    bool? isSyncInProgress,
    DateTime? currentRangeStart,
    DateTime? currentRangeEnd,
    String? currentCursor,
    bool clearInProgress = false,
    bool clearCursor = false,
  }) async {
    final bareJid = JidHelper.normalizeBareJid(conversationBareJid);

    final companion = ConversationSyncMetaCompanion(
      conversationBareJid: Value(bareJid),
      lastSyncedUntil: lastSyncedUntil != null
          ? Value(lastSyncedUntil)
          : const Value.absent(),
      isSyncInProgress: clearInProgress
          ? const Value(false)
          : (isSyncInProgress != null ? Value(isSyncInProgress) : const Value.absent()),
      currentSyncRangeStart: currentRangeStart != null
          ? Value(currentRangeStart)
          : const Value.absent(),
      currentSyncRangeEnd: currentRangeEnd != null
          ? Value(currentRangeEnd)
          : const Value.absent(),
      currentSyncCursor: clearCursor
          ? const Value(null)
          : (currentCursor != null ? Value(currentCursor) : const Value.absent()),
    );

    await into(conversationSyncMeta).insertOnConflictUpdate(companion);
  }

  /// 更新当前游标
  Future<void> updateCurrentCursor(String conversationBareJid, String cursor) async {
    final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
    await (update(conversationSyncMeta)
          ..where((m) => m.conversationBareJid.equals(bareJid)))
        .write(ConversationSyncMetaCompanion(currentSyncCursor: Value(cursor)));
  }

  /// 更新完成锚点
  Future<void> updateLastSyncedUntil(
    String conversationBareJid,
    DateTime timestamp,
  ) async {
    final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
    await into(conversationSyncMeta).insertOnConflictUpdate(
      ConversationSyncMetaCompanion(
        conversationBareJid: Value(bareJid),
        lastSyncedUntil: Value(timestamp),
        isSyncInProgress: const Value(false),
        currentSyncCursor: const Value(null), // 清除游标
      ),
    );
  }
}
```

---

### Phase 2: 消息去重逻辑（核心）

#### 2.1 添加辅助方法

**文件**: `arise_edx/lib/features/im_v2/data/database/daos/messages_dao.dart`

**位置**: 在 `// CRUD 操作` 部分之前添加

```dart
// ===========================================================================
// 辅助方法 - stanzaId 查询
// ===========================================================================

/// 通过 stanzaId 查找消息（用于去重）
///
/// 注意：需要同时传入 conversationBareJid 以利用联合索引
Future<Message?> _findByStanzaId({
  required String conversationBareJid,
  required String stanzaId,
}) async {
  final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
  final isGroupChat = JidHelper.isGroupJid(bareJid);

  Expression<bool> Function(Messages m) whereCondition;

  if (isGroupChat) {
    whereCondition = (m) =>
        m.stanzaId.equals(stanzaId) &
        m.type.equals('groupchat') &
        _matchGroupConversation(m, bareJid);
  } else {
    whereCondition = (m) =>
        m.stanzaId.equals(stanzaId) &
        m.type.equals('groupchat').not() &
        _matchDirectConversation(m, bareJid);
  }

  final query = select(messages)
    ..where(whereCondition)
    ..limit(1);

  final results = await query.get();
  return results.isNotEmpty ? results.first : null;
}

/// 从 MessagesCompanion 提取会话 JID
String? _extractConversationJid(MessagesCompanion message) {
  // 优先从 toJid 提取（发送的消息）
  if (message.toJid.present && message.toJid.value != null) {
    final toJid = message.toJid.value!;
    if (JidHelper.isGroupJid(toJid)) {
      return toJid;  // 群聊
    }
    return toJid;  // 单聊
  }

  // 从 fromJid 提取（接收的消息）
  if (message.fromJid.present && message.fromJid.value != null) {
    final fromJid = message.fromJid.value!;
    if (JidHelper.isGroupJid(fromJid)) {
      return JidHelper.toBareJid(fromJid);  // 群聊，去掉 resource
    }
    return fromJid;  // 单聊
  }

  return null;
}
```

#### 2.2 重构 insertMessage

**删除旧代码**:
```dart
// ❌ 删除 Line 45-48
/// 插入消息
Future<void> insertMessage(MessagesCompanion message) async {
  await into(messages).insert(message, mode: InsertMode.replace);
}
```

**替换为**:
```dart
/// 插入消息（幂等操作，自动去重）
///
/// 核心逻辑：
/// 1. 如果有 stanzaId，先检查是否已存在
/// 2. 已存在 → 更新状态（幂等）
/// 3. 不存在 → 插入新消息
Future<void> insertMessage(MessagesCompanion message) async {
  final stanzaId = message.stanzaId.value;

  // 1. 如果有 stanzaId，检查是否已存在
  if (stanzaId != null && stanzaId.isNotEmpty) {
    final conversationJid = _extractConversationJid(message);

    if (conversationJid != null) {
      final existing = await _findByStanzaId(
        conversationBareJid: conversationJid,
        stanzaId: stanzaId,
      );

      if (existing != null) {
        // 2. 已存在，更新状态（幂等操作）
        Logger.info('📝 MessagesDao: 消息已存在 (stanzaId: $stanzaId)，更新状态');

        await (update(messages)..where((m) => m.id.equals(existing.id)))
            .write(
          MessagesCompanion(
            status: message.status,
            isRead: message.isRead,
            stanzaId: message.stanzaId,
            body: message.body.present ? message.body : Value(existing.body),
          ),
        );
        return;
      }
    }
  }

  // 3. 不存在（或没有 stanzaId），插入新消息
  await into(messages).insert(message, mode: InsertMode.insertOrIgnore);
}
```

#### 2.3 重构 insertMessages（批量）

**删除旧代码**:
```dart
// ❌ 删除 Line 50-55
/// 批量插入消息
Future<void> insertMessages(List<MessagesCompanion> messageList) async {
  await batch((batch) {
    batch.insertAll(messages, messageList, mode: InsertMode.replace);
  });
}
```

**替换为**:
```dart
/// 批量插入消息（幂等操作，自动去重）
Future<void> insertMessages(List<MessagesCompanion> messageList) async {
  int duplicateCount = 0;
  int insertedCount = 0;

  for (final message in messageList) {
    final stanzaId = message.stanzaId.value;

    if (stanzaId != null && stanzaId.isNotEmpty) {
      final conversationJid = _extractConversationJid(message);

      if (conversationJid != null) {
        final existing = await _findByStanzaId(
          conversationBareJid: conversationJid,
          stanzaId: stanzaId,
        );

        if (existing != null) {
          duplicateCount++;
          continue; // 跳过重复消息
        }
      }
    }

    await into(messages).insert(message, mode: InsertMode.insertOrIgnore);
    insertedCount++;
  }

  Logger.info(
    '📦 MessagesDao: 批量插入完成 - 插入: $insertedCount, 跳过重复: $duplicateCount',
  );
}
```

---

### Phase 3: MAM 同步优化

#### 3.1 修复首次同步逻辑

**文件**: `arise_edx/lib/features/im_v2/data/coordinators/mam_sync_manager.dart`

**位置**: `_createInitialSyncTask` 方法（约 Line 328-348）

**删除旧代码**:
```dart
// ❌ 删除 Line 336-342
final lastMessage = await _messagesDao.getLastMessage(conversationBareJid);
if (lastMessage != null) {
  rangeStartTime = DateTime.fromMillisecondsSinceEpoch(lastMessage.timestamp, isUtc: true);
}
```

**替换为**:
```dart
DateTime rangeStartTime;

if (lastSyncedUntil != null) {
  // 有同步记录，从上次完成的地方继续
  rangeStartTime = lastSyncedUntil;
} else {
  // ⭐ 修复：首次同步，从固定时间点开始（7 天前）
  // 不要用本地消息时间，因为可能是实时消息导致跳过历史
  const daysToSync = 7;
  rangeStartTime = now.subtract(const Duration(days: daysToSync));

  Logger.info(
    '🆕 首次同步会话 $conversationBareJid，起点: ${rangeStartTime.toIso8601String()}',
  );
}
```

#### 3.2 添加分段同步逻辑

**新增方法**:
```dart
/// 同步会话（支持分段 + 中断恢复）
Future<void> syncConversation(String conversationBareJid) async {
  final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
  final now = DateTime.now().toUtc();

  // 1. 检查是否正在同步
  final meta = await _syncMetaDao.get(bareJid);
  if (meta?.isSyncInProgress == true) {
    Logger.warn('⚠️ 会话 $bareJid 正在同步中，跳过');
    return;
  }

  // 2. 确定同步起点
  final lastSyncedUntil = meta?.lastSyncedUntil;
  final currentSyncCursor = meta?.currentSyncCursor;

  DateTime syncStartTime;
  String? resumeCursor;

  if (currentSyncCursor != null && currentSyncCursor.isNotEmpty) {
    // ⭐ 场景 A：有中断游标，恢复同步
    syncStartTime = meta!.currentSyncRangeStart!;
    resumeCursor = currentSyncCursor;
    Logger.info('🔄 恢复同步 $bareJid，游标: $resumeCursor');
  } else if (lastSyncedUntil != null) {
    // 场景 B：增量同步
    syncStartTime = lastSyncedUntil;
    Logger.info('➕ 增量同步 $bareJid，起点: ${syncStartTime.toIso8601String()}');
  } else {
    // 场景 C：首次同步（固定 7 天）
    syncStartTime = now.subtract(const Duration(days: 7));
    Logger.info('🆕 首次同步 $bareJid，起点: ${syncStartTime.toIso8601String()}');
  }

  // 3. 分段同步（防止超长时间跨度）
  const maxDaysPerBatch = 7;
  final totalDays = now.difference(syncStartTime).inDays;

  if (totalDays > maxDaysPerBatch) {
    Logger.info('📅 时间跨度 $totalDays 天，分段同步（每批 $maxDaysPerBatch 天）');

    DateTime batchStart = syncStartTime;
    while (batchStart.isBefore(now)) {
      final batchEnd = batchStart.add(const Duration(days: maxDaysPerBatch));
      final actualEnd = batchEnd.isAfter(now) ? now : batchEnd;

      await _syncBatch(
        conversationBareJid: bareJid,
        rangeStart: batchStart,
        rangeEnd: actualEnd,
        resumeCursor: resumeCursor,
      );

      // ⭐ 每批完成后更新进度（检查点）
      await _syncMetaDao.updateSyncProgress(
        bareJid,
        lastSyncedUntil: actualEnd,
        clearInProgress: true,
      );

      batchStart = actualEnd;
      resumeCursor = null; // 下一批从头开始
    }
  } else {
    // 单批次同步
    await _syncBatch(
      conversationBareJid: bareJid,
      rangeStart: syncStartTime,
      rangeEnd: now,
      resumeCursor: resumeCursor,
    );
  }

  Logger.info('✅ 同步完成 $bareJid');
}

/// 同步单个批次（带中断恢复）
Future<void> _syncBatch({
  required String conversationBareJid,
  required DateTime rangeStart,
  required DateTime rangeEnd,
  String? resumeCursor,
}) async {
  final task = MamSyncTasksCompanion.insert(
    conversationBareJid: conversationBareJid,
    rangeStartTime: rangeStart,
    rangeEndTime: rangeEnd,
    startStanzaId: Value(resumeCursor),
    currentCursor: Value(resumeCursor),
    isForward: const Value(true),
    status: const Value('pending'),
  );

  final taskId = await _tasksDao.create(task);

  await _syncMetaDao.updateSyncProgress(
    conversationBareJid,
    isSyncInProgress: true,
    currentRangeStart: rangeStart,
    currentRangeEnd: rangeEnd,
  );

  try {
    await executeTask(taskId);

    await _syncMetaDao.updateSyncProgress(
      conversationBareJid,
      lastSyncedUntil: rangeEnd,
      clearInProgress: true,
      clearCursor: true,
    );
  } catch (e) {
    Logger.error('❌ 同步批次失败: $e');
    // 游标已保存，下次可恢复
  }
}
```

#### 3.3 修改任务执行（保存游标）

**位置**: `executeTask` 方法的 RSM 分页处理部分

**新增**: 每次分页后保存游标
```dart
// 在收到 MAM 结果后
if (result.fin.isComplete) {
  await _tasksDao.updateStatus(taskId, 'completed');
} else {
  // 还有更多，保存游标
  final nextCursor = result.fin.set?.after;
  if (nextCursor != null) {
    // ⭐ 保存游标
    await _tasksDao.updateCursor(taskId, nextCursor);
    await _syncMetaDao.updateCurrentCursor(task.conversationBareJid, nextCursor);
  }

  // 继续下一页...
}
```

#### 3.4 MamSyncTasksDao 补充方法

**文件**: `arise_edx/lib/features/im_v2/data/database/daos/mam_sync_tasks_dao.dart`

```dart
/// 更新任务游标
Future<void> updateCursor(int taskId, String cursor) async {
  await (update(mamSyncTasks)..where((t) => t.id.equals(taskId)))
      .write(MamSyncTasksCompanion(currentCursor: Value(cursor)));
}
```

---

### Phase 4: 清理废弃代码

#### 4.1 messages_dao.dart
- ✅ 已删除：`InsertMode.replace` 的旧实现

#### 4.2 mam_sync_manager.dart
- ✅ 已删除：使用本地消息时间的逻辑（Line 336-342）

---

### Phase 5: 测试验证

#### 5.1 首次登录测试
```dart
// 场景：新用户首次登录
// 预期：拉取最近 7 天消息
// 验证：检查 lastSyncedUntil 是否正确更新
```

#### 5.2 长时间未登录测试
```dart
// 场景：30 天未登录
// 预期：分 5 批同步（每批 7 天）
// 验证：每批完成后 lastSyncedUntil 递增
```

#### 5.3 中断恢复测试
```dart
// 场景：
// 1. 开始同步 30 天消息
// 2. 同步到第 10 天时强制退出应用
// 3. 再次登录
// 预期：从第 10 天继续，不会重复拉取前 10 天
// 验证：检查 currentSyncCursor 是否保存
```

#### 5.4 消息去重测试
```dart
// 场景：
// 1. 实时收到消息（stanzaId: s123）
// 2. MAM 同步又拉到相同消息
// 预期：数据库只有 1 条记录
// 验证：SELECT COUNT(*) WHERE stanza_id='s123' = 1
```

#### 5.5 性能测试
```dart
// 场景：批量插入 1000 条消息（其中 500 条重复）
// 预期：耗时 &lt; 5 秒
// 验证：统计重复跳过数量 = 500
```

---

## 四、实施检查清单

### Phase 1: 数据库层修改 ✅ 已完成
- [x] 1.1 修改 tables.dart - ConversationSyncMeta 新字段
- [x] 1.2 修改 app_database.dart - schemaVersion 升级到 14
- [x] 1.3 修改 app_database.dart - 添加 stanzaId 索引 (`idx_messages_conversation_stanza`)
- [x] 1.4 创建/更新 conversation_sync_meta_dao.dart

### Phase 2: 消息去重逻辑 ✅ 已完成
- [x] 2.1 messages_dao.dart - 添加 `_findByStanzaId()`
- [x] 2.2 messages_dao.dart - 添加 `_extractConversationJid()`
- [x] 2.3 messages_dao.dart - 重构 `insertMessage()`（三重去重策略）
- [x] 2.4 messages_dao.dart - 重构 `insertMessages()`（三重去重策略）

### Phase 3: MAM 同步优化 ✅ 已完成 (2026-01-03)
- [x] 3.1 mam_sync_manager.dart - 修复首次同步逻辑
- [x] 3.2 mam_sync_manager.dart - 重构为三个组件（<500行）
  - `MamSyncManager` (485行) - 编排层
  - `MamTaskExecutor` (517行) - 任务执行层
  - `MamGapDetector` (540行) - 间隙检测层
- [x] 3.3 mam_sync_manager.dart - 添加 `performCatchup()` 时间上限检查
- [x] 3.4 messages_dao.dart - **三重去重策略**:
  1. stanzaId 去重（XEP-0359，使用 (stanzaId, stanzaIdBy) 元组）
  2. messageId 去重（群聊回显场景）
  3. 时间窗口去重（兜底：fromJid + body + timestamp±5秒）
- [x] 3.5 UI 提示 "加载更多历史消息" - `LoadMoreFromServerButton`, `LoadMoreFromServerBanner`
- [x] 3.6 MUC 能力缓存 - disco#info 查询前检查本地数据库

### Phase 4: 清理废弃代码 ✅ 已完成
- [x] 4.1 删除 messages_dao.dart 旧 replace 代码
- [x] 4.2 删除 mam_sync_manager.dart 本地时间逻辑

### Phase 5: 测试验证 ⏳ 待验证
- [ ] 5.1 首次登录测试
- [ ] 5.2 长时间未登录测试（30 天+）
- [ ] 5.3 中断恢复测试
- [ ] 5.4 消息去重测试
- [ ] 5.5 性能测试（批量插入）

---

## 五、预期成果

### 性能指标
- **去重查询**: &lt; 5ms（有联合索引）
- **批量插入**: 1000 条 &lt; 5s
- **中断恢复**: 无需重复拉取历史

### 质量指标
- **消息重复率**: &lt; 0.01%（仅极端边界情况）
- **流量节省**: 避免大规模重复下载（节省 50%+）
- **用户体验**: 无消息闪烁、无 UI 卡顿

### 可维护性
- **代码清晰**: 去重逻辑集中在 DAO 层
- **可测试**: 每个方法独立可测
- **可扩展**: 支持未来添加更多去重策略

---

## 六、风险与缓解

### 风险 1: 索引空间占用
- **风险**: 新增 2 个索引，可能增加数据库体积
- **缓解**: 使用部分索引（WHERE NOT NULL），只索引有值的行

### 风险 2: 查询性能
- **风险**: 每次插入都查询，可能影响性能
- **缓解**: 联合索引优化，查询 &lt; 5ms，可接受

### 风险 3: 游标失效
- **风险**: 服务器重启，游标可能失效
- **缓解**: 检测到游标失效后，从时间戳继续（降级策略）

### 风险 4: 数据迁移
- **风险**: schema 升级可能导致数据丢失
- **缓解**: Debug 模式自动重建，Release 模式提示用户

---

## 七、参考资料

- **XEP-0313**: Message Archive Management (MAM)
- **XEP-0359**: Unique and Stable Stanza IDs
- **XEP-0059**: Result Set Management (RSM)
- **Conversations 源码**: `/Users/ange/workspace/shine/ariseEdxWorkplace/github codes/conversations`

---

**最后更新**: 2026-01-03
**维护者**: IM 开发组
**状态**: Phase 1-4 已完成，Phase 5 待验证

### 实施提交记录
| 日期 | 提交 | 说明 |
|------|------|------|
| 2026-01-03 | e188047 | Phase 3: 服务器历史消息加载 UI |
| 2026-01-03 | 9b77f8d | Phase 3: 拆分 MamSyncManager 为三组件 |
| 2026-01-03 | c7bfa40 | Phase 3: 消息三重去重策略 |
| 2026-01-03 | 642412c | Phase 3: MUC 能力缓存 |
