# Block 20: 数据库设计对比

> 对比 Conversations 与 arise_edx 的数据库架构设计

---

## 1. 概述

数据库是 IM 应用的核心基础设施，负责：

1. **消息持久化**: 存储聊天记录，支持离线查看
2. **会话管理**: 会话列表、未读计数、草稿
3. **联系人/群组**: 用户信息缓存、群成员关系
4. **同步元数据**: MAM 分页游标、同步状态
5. **加密密钥**: OMEMO 密钥存储（Conversations 特有）

---

## 2. 技术选型对比

| 维度 | Conversations | arise_edx |
|------|---------------|-----------|
| **数据库** | SQLite (Android) | SQLite (Drift ORM) |
| **ORM/访问** | 原生 SQLiteOpenHelper | Drift (类型安全) |
| **表定义** | 字符串拼接 SQL | Dart 类声明 |
| **查询** | 原生 Cursor | Drift Query DSL |
| **响应式** | 手动通知 | Drift watch() 自动 |
| **迁移** | 手动 onUpgrade | MigrationStrategy |
| **多用户** | Account UUID 关联 | 独立数据库目录 |

---

## 3. 表结构对比

### 3.1 Conversations 表结构

**DatabaseBackend.java** (版本 54):

```java
// 核心表
- contacts          // 联系人（Account 关联）
- messages          // 消息（全文搜索支持）
- conversations     // 会话
- accounts          // 账户配置

// 加密相关（OMEMO/Axolotl）
- prekeys           // 预密钥
- signed_prekeys    // 签名预密钥
- sessions          // 加密会话
- identities        // 身份密钥

// 缓存表
- caps_cache        // Entity Capabilities 缓存
- resolver_results  // DNS 解析缓存
- presence_templates // Presence 模板
```

**索引策略**:

```sql
-- 消息查询优化
CREATE INDEX message_time_index ON messages(timeSent);
CREATE INDEX message_conversation_index ON messages(conversationUuid);
CREATE INDEX message_deleted_index ON messages(deleted);
CREATE INDEX message_file_path_index ON messages(relativeFilePath);

-- Entity Capabilities
CREATE INDEX idx_caps ON caps_cache(caps);
CREATE INDEX idx_caps2 ON caps_cache(caps2);
```

### 3.2 arise_edx 表结构

**tables.dart** + **app_database.dart** (版本 14):

```dart
// 核心表
Messages           // 消息（25+ 字段）
Conversations      // 会话元数据
Groups             // 群组信息
GroupMembers       // 群成员关系

// 用户数据
ImUserCache        // 用户详情缓存（昵称、头像）
ImRoster           // XMPP 好友关系

// 同步相关
MamSyncTasks           // MAM 同步任务
ConversationSyncMeta   // 会话同步元数据

// 功能表
UploadTasks        // 媒体上传任务（乐观更新）
RetractedOriginals // 撤回消息原文（5分钟内可重新编辑）
```

**索引策略**:

```sql
-- 会话内消息分页
CREATE INDEX idx_messages_conversation ON messages(to_jid, timestamp DESC);

-- MAM 去重（XEP-0359 规范）
CREATE INDEX idx_messages_conversation_stanza
  ON messages(to_jid, stanza_id, stanza_id_by)
  WHERE stanza_id IS NOT NULL;

-- 未读消息
CREATE INDEX idx_messages_is_read ON messages(is_read);

-- 失败消息重发
CREATE INDEX idx_messages_failed_retry
  ON messages(status, is_sent_by_me, is_deleted, retry_count, timestamp);
```

---

## 4. 多用户隔离策略

### 4.1 Conversations - Account UUID 关联

```java
// 每个表通过 FOREIGN KEY 关联 Account
FOREIGN KEY(account) REFERENCES accounts(uuid) ON DELETE CASCADE
```

- 所有数据在同一个数据库
- 通过 Account UUID 过滤查询
- 删除账户时级联删除

### 4.2 arise_edx - 独立数据库目录

```dart
// 每个用户有独立的数据库文件
// 目录结构：im/{jidHash}/db/im.db

AppDatabase({this.userBareJid})
    : super(openDatabaseConnection(userBareJid: userBareJid));
```

- 物理隔离，不同用户不同文件
- 用户切换时切换数据库实例
- 更彻底的数据隔离

---

## 5. 迁移策略

### 5.1 Conversations

```java
@Override
public void onUpgrade(SQLiteDatabase db, int oldVersion, int newVersion) {
    if (oldVersion < 2) {
        // 添加新列
        db.execSQL("ALTER TABLE " + Message.TABLENAME + " ADD COLUMN ...");
    }
    if (oldVersion < 3) {
        // 创建新表
        db.execSQL(CREATE_NEW_TABLE);
    }
    // ... 54 个版本的迁移代码
}
```

### 5.2 arise_edx

```dart
@override
MigrationStrategy get migration => MigrationStrategy(
  onCreate: (Migrator m) async {
    await m.createAll();
    await _createIndexes();
  },
  onUpgrade: (Migrator m, int from, int to) async {
    // Debug 模式：破坏性迁移（删库重建）
    if (!kReleaseMode && ImDebugSettings.destructiveMigrationEnabled) {
      for (final table in allTables) {
        await m.deleteTable(table.actualTableName);
      }
      await m.createAll();
    } else {
      // Release 模式：手动写迁移或抛异常
      throw StateError('需要迁移 v$from → v$to');
    }
  },
);
```

---

## 6. 功能对比矩阵

| 功能 | Conversations | arise_edx | 评估 |
|------|---------------|-----------|------|
| **类型安全** | ❌ 字符串 SQL | ✅ Drift 类型安全 | arise_edx 更好 |
| **响应式查询** | ❌ 手动 | ✅ watch() 自动 | arise_edx 更好 |
| **全文搜索** | ✅ FTS | ❌ 未实现 | 可改进 |
| **加密密钥存储** | ✅ OMEMO | ❌ 不需要 | 场景不同 |
| **Entity Caps 缓存** | ✅ caps_cache | ❌ 未实现 | 可改进 |
| **DNS 缓存** | ✅ resolver_results | ❌ 不需要 | 场景不同 |
| **MAM 同步元数据** | ⚠️ 内存 | ✅ 持久化 | arise_edx 更好 |
| **上传任务持久化** | ❌ | ✅ UploadTasks | arise_edx 更好 |
| **撤回消息缓存** | ❌ | ✅ RetractedOriginals | arise_edx 更好 |
| **多用户隔离** | ⚠️ UUID 关联 | ✅ 独立数据库 | arise_edx 更好 |

---

## 7. arise_edx 表详解

### 7.1 Messages 表（25+ 字段）

```dart
class Messages extends Table {
  // 核心字段
  TextColumn get id => text()();           // 主键：客户端 UUID
  TextColumn get fromJid => text()();      // 发送者 JID
  TextColumn get toJid => text()();        // 接收者/群 JID
  TextColumn get body => text()();         // 消息内容
  IntColumn get timestamp => integer()();  // 发送时间戳
  TextColumn get type => text()();         // chat/groupchat

  // 状态字段
  BoolColumn get isRead => boolean()();
  BoolColumn get isSentByMe => boolean()();
  TextColumn get status => text()();       // sending/sent/failed

  // 媒体字段
  TextColumn get contentType => text()();  // text/image/file
  TextColumn get fileUrl => text().nullable()();
  TextColumn get thumbnailUrl => text().nullable()();
  IntColumn get mediaWidth => integer().nullable()();
  IntColumn get mediaDuration => integer().nullable()();

  // 编辑/撤回
  BoolColumn get isEdited => boolean()();
  BoolColumn get isRetracted => boolean()();
  TextColumn get originalMessageId => text().nullable()();

  // 回复
  TextColumn get replyToId => text().nullable()();
  TextColumn get replyToBody => text().nullable()();

  // MAM 相关
  TextColumn get stanzaId => text().nullable()();
  TextColumn get stanzaIdBy => text().nullable()();

  // 软删除
  BoolColumn get isDeleted => boolean()();
}
```

### 7.2 同步元数据表

```dart
// MAM 同步任务（支持中断续传）
class MamSyncTasks extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get conversationBareJid => text()();

  // 范围定义（stanzaId 优先）
  TextColumn get startStanzaId => text().nullable()();
  TextColumn get endStanzaId => text().nullable()();
  DateTimeColumn get rangeStartTime => dateTime()();
  DateTimeColumn get rangeEndTime => dateTime()();

  // 进度追踪
  TextColumn get currentCursor => text().nullable()();
  IntColumn get syncedCount => integer()();
  TextColumn get status => text()();  // pending/in_progress/completed
}

// 会话同步锚点
class ConversationSyncMeta extends Table {
  TextColumn get conversationBareJid => text()();

  // MAM 锚点
  DateTimeColumn get lastSyncedUntil => dateTime().nullable()();

  // Gap Detection
  TextColumn get lastOnlineStanzaId => text().nullable()();

  // 中断恢复
  TextColumn get currentSyncCursor => text().nullable()();
  BoolColumn get isSyncInProgress => boolean()();
}
```

---

## 8. 查询模式对比

### 8.1 Conversations - 原生 Cursor

```java
public List<Message> getMessages(Conversation conversation, int limit) {
    final Cursor cursor = db.rawQuery(
        "SELECT * FROM messages WHERE conversationUuid=? " +
        "ORDER BY timeSent DESC LIMIT ?",
        new String[]{conversation.getUuid(), String.valueOf(limit)}
    );

    ArrayList<Message> list = new ArrayList<>();
    while (cursor.moveToNext()) {
        list.add(Message.fromCursor(cursor, conversation));
    }
    cursor.close();
    return list;
}
```

### 8.2 arise_edx - Drift Query DSL

```dart
// 类型安全查询
Future<List<Message>> getMessages(String conversationBareJid, int limit) {
  return (select(messages)
    ..where((m) => m.toJid.equals(conversationBareJid))
    ..orderBy([(m) => OrderingTerm.desc(m.timestamp)])
    ..limit(limit))
    .get();
}

// 响应式查询
Stream<List<Message>> watchMessages(String conversationBareJid) {
  return (select(messages)
    ..where((m) => m.toJid.equals(conversationBareJid))
    ..orderBy([(m) => OrderingTerm.desc(m.timestamp)]))
    .watch();  // 数据变化时自动触发
}
```

---

## 9. 改进建议

### 9.1 添加全文搜索

```dart
// arise_edx 可添加 FTS 支持
// 使用 Drift 的 fts5 模块
await executor.runCustom('''
  CREATE VIRTUAL TABLE IF NOT EXISTS messages_fts
  USING fts5(body, content=messages, content_rowid=rowid);
''');
```

### 9.2 添加 Entity Capabilities 缓存

```dart
// 参考 Conversations 的 caps_cache
class CapsCache extends Table {
  TextColumn get caps => text()();
  TextColumn get caps2 => text()();
  TextColumn get discoInfo => text()();

  @override
  Set<Column> get primaryKey => {caps};
}
```

---

## 10. 总结

| 维度 | 评估 |
|------|------|
| **Conversations** | 成熟的 SQLite 实现，支持 OMEMO 加密和全文搜索 |
| **arise_edx** | 现代化 Drift ORM，类型安全、响应式、多用户隔离 |
| **arise_edx 优势** | 类型安全、响应式查询、MAM 元数据持久化、上传任务管理 |
| **arise_edx 待改进** | 全文搜索、Entity Caps 缓存 |

**arise_edx 的数据库设计采用了更现代化的方案（Drift ORM），具有更好的类型安全性和响应式支持。MAM 同步元数据持久化是一个重要优势，支持中断续传。**

---

**最后更新**: 2026-01-01
