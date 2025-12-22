# 现有 MAM 代码审查

> 审查时间: 2025-12-05
> 目的: 识别现有实现的问题，为重构提供依据

---

## 现有实现位置

### 1. DataSyncCoordinator

**文件**: `data/coordinators/data_sync_coordinator.dart`

**主要方法**:
- `_incrementalSyncMam()` - MAM 增量同步入口
- `_syncConversationMam()` - 单会话 MAM 同步

**问题**:

```dart
// Line 579 - 问题代码
final latestStanzaId = await _messagesDao.getLatestStanzaId(jid);
```

这里使用消息表获取最新 stanzaId 作为同步锚点。问题是：
1. 消息表包含用户发送的消息（有服务器分配的 stanzaId）
2. 如果用户在 MAM 同步过程中发送消息，新消息的 stanzaId 会成为"最新"
3. 下次同步会从这个"错误的锚点"开始，跳过中间的历史消息

### 2. MessagesDao

**文件**: `data/database/daos/messages_dao.dart`

**相关方法**:
```dart
Future<String?> getLatestStanzaId(String conversationJid) async {
  final query = selectOnly(messages)
    ..addColumns([messages.stanzaId])
    ..where(messages.toJid.equals(conversationJid.toLowerCase()))
    ..where(messages.stanzaId.isNotNull())
    ..orderBy([OrderingTerm.desc(messages.timestamp)])
    ..limit(1);

  final result = await query.getSingleOrNull();
  return result?.read(messages.stanzaId);
}
```

**问题**: 此方法不区分消息来源（MAM vs 实时 vs 用户发送），返回的可能是用户发送消息的 stanzaId。

### 3. ConversationsDao

**文件**: `data/database/daos/conversations_dao.dart`

**相关方法**:
```dart
Future<String?> getLastSyncedStanzaId(String jid) async { ... }
Future<void> updateLastSyncedStanzaId(String jid, String stanzaId) async { ... }
```

**问题**:
- 字段名为 `lastSyncedStanzaId`，但实际存储的是时间戳对应的 stanzaId
- 没有记录"同步到哪个时间点"，只有 stanzaId
- 无法判断是否完成同步（是中断还是真正完成）

### 4. Tables

**文件**: `data/database/tables.dart`

**当前 Conversations 表结构**:
```dart
class Conversations extends Table {
  // ... 其他字段 ...

  /// MAM 增量同步锚点 (v9 新增)
  TextColumn get lastSyncedStanzaId => text().nullable()();
}
```

**问题**:
- 只有一个字段，无法表达完整的同步状态
- 没有任务管理概念，无法支持中断恢复

---

## 问题总结

| 问题 | 严重程度 | 影响 |
|------|---------|------|
| stanzaId 锚点污染 | 🔴 高 | 消息丢失 |
| 无时间片隔离 | 🟡 中 | 无法中断恢复 |
| 无完整性验证 | 🟡 中 | 无法检测在线丢失 |
| 无群聊重入处理 | 🟡 中 | 拉取无权限数据 |

---

## 重构方向

1. **引入任务管理**: 用独立的 `MamSyncTasks` 表管理同步任务
2. **分离同步元数据**: 用 `ConversationSyncMeta` 表存储同步状态
3. **时间片隔离**: 每次启动创建新任务，互不干扰
4. **在线 stanzaId 追踪**: 记录在线收到的消息，用于 gap detection

---

## 需要修改的文件

1. `tables.dart` - 添加新表，迁移旧字段
2. `app_database.dart` - 添加迁移逻辑
3. `data_sync_coordinator.dart` - 替换 MAM 同步逻辑
4. 新增 `mam_sync_manager.dart` - 同步管理器
5. 新增 `mam_sync_tasks_dao.dart` - 任务 DAO
6. 新增 `conversation_sync_meta_dao.dart` - 同步元数据 DAO
