# IM 数据库指南

> 本文档详细说明 IM 模块的数据库架构，包括表结构、索引、DAO 模式、数据隔离和迁移策略。

---

## 目录

1. [架构总览](#1-架构总览)
2. [表结构设计](#2-表结构设计)
3. [索引策略](#3-索引策略)
4. [DAO 层](#4-dao-层)
5. [数据隔离](#5-数据隔离)
6. [迁移策略](#6-迁移策略)
7. [查询模式](#7-查询模式)
8. [最佳实践](#8-最佳实践)

---

## 1. 架构总览

### 1.1 技术栈

| 组件 | 技术 | 说明 |
|------|------|------|
| ORM | Drift (moor) | 类型安全的 SQLite 封装 |
| 数据库 | SQLite | 轻量级嵌入式数据库 |
| 代码生成 | build_runner | 生成 DAO 和 Companion 类 |

### 1.2 目录结构

```
lib/features/im_v2/data/infrastructure/database/
├── app_database.dart           # 数据库定义和迁移
├── app_database.g.dart         # 生成的代码
├── tables.dart                 # 所有表定义
├── database_connection.dart    # 平台适配入口
├── database_connection_native.dart  # Native 实现
├── database_connection_web.dart     # Web 实现
└── daos/                       # DAO 层
    ├── conversations_dao.dart
    ├── messages_dao.dart
    ├── groups_dao.dart
    ├── vcards_dao.dart
    ├── roster_dao.dart
    ├── api_users_dao.dart
    ├── api_groups_dao.dart
    ├── api_group_members_dao.dart
    ├── upload_tasks_dao.dart
    ├── mam_sync_tasks_dao.dart
    ├── conversation_sync_meta_dao.dart
    ├── retracted_originals_dao.dart
    └── muc_invitations_dao.dart
```

### 1.3 双数据源架构

```
┌─────────────────────────────────────────────────────────────┐
│                      数据表架构                              │
├─────────────────────────────────────────────────────────────┤
│                                                              │
│  ┌─────────────────────┐    ┌─────────────────────┐         │
│  │   XMPP 表（协议）    │    │   API 表（业务）     │         │
│  ├─────────────────────┤    ├─────────────────────┤         │
│  │ VCards              │◄───│ ApiUsers            │         │
│  │ Roster              │    │                     │         │
│  │ Groups              │◄───│ ApiGroups           │         │
│  │ GroupMembers        │◄───│ ApiGroupMembers     │         │
│  └─────────────────────┘    └─────────────────────┘         │
│         │                          │                        │
│         │      通过 bareJid        │                        │
│         └──────── JOIN ────────────┘                        │
│                                                              │
│  ┌─────────────────────────────────────────────────────────┐│
│  │                 核心业务表                               ││
│  │  Messages | Conversations | MamSyncTasks | UploadTasks  ││
│  └─────────────────────────────────────────────────────────┘│
└─────────────────────────────────────────────────────────────┘
```

**设计原则**：
- XMPP 表只存储协议数据（VCards, Roster, Groups, GroupMembers）
- API 表只存储业务数据（ApiUsers, ApiGroups, ApiGroupMembers）
- 两类表通过 bareJid JOIN 关联，但数据互不覆盖

---

## 2. 表结构设计

### 2.1 核心业务表

#### Messages - 消息记录

```dart
class Messages extends Table {
  // === 主键 ===
  TextColumn get id => text()();  // 客户端生成的 UUID

  // === 基本信息 ===
  TextColumn get fromJid => text()();      // 发送者 JID
  TextColumn get toJid => text()();        // 接收者 JID（单聊）或群 JID
  TextColumn get body => text()();         // 消息内容
  TextColumn get type => text()();         // 'chat' | 'groupchat' | 'normal'
  IntColumn get timestamp => integer()();  // 毫秒时间戳

  // === 状态 ===
  BoolColumn get isRead => boolean().withDefault(const Constant(false))();
  BoolColumn get isSentByMe => boolean().withDefault(const Constant(false))();
  TextColumn get status => text().withDefault(const Constant('sent'))();
  // status: 'sending' | 'sent' | 'delivered' | 'read' | 'failed' | 'pendingSend'
  TextColumn get errorMessage => text().nullable()();
  IntColumn get retryCount => integer().withDefault(const Constant(0))();

  // === 内容类型 ===
  TextColumn get contentType => text().withDefault(const Constant('text'))();
  // contentType: 'text' | 'image' | 'file' | 'audio' | 'video' | 'system'

  // === 媒体信息 ===
  TextColumn get fileUrl => text().nullable()();
  TextColumn get fileName => text().nullable()();
  IntColumn get fileSize => integer().nullable()();
  TextColumn get mimeType => text().nullable()();
  TextColumn get thumbnailUrl => text().nullable()();
  IntColumn get mediaWidth => integer().nullable()();
  IntColumn get mediaHeight => integer().nullable()();
  IntColumn get mediaDuration => integer().nullable()();   // 音频/视频时长（毫秒）
  TextColumn get audioWaveform => text().nullable()();     // 波形 JSON

  // === 编辑/撤回 ===
  BoolColumn get isEdited => boolean().withDefault(const Constant(false))();
  TextColumn get originalMessageId => text().nullable()();
  BoolColumn get isRetracted => boolean().withDefault(const Constant(false))();
  IntColumn get lastEditedAt => integer().nullable()();

  // === 回复 (XEP-0461) ===
  TextColumn get replyToId => text().nullable()();
  TextColumn get replyToBody => text().nullable()();
  TextColumn get replyToSenderName => text().nullable()();

  // === MAM 去重 (XEP-0359) ===
  TextColumn get stanzaId => text().nullable()();    // 服务器分配的唯一 ID
  TextColumn get stanzaIdBy => text().nullable()();  // 生成 stanzaId 的实体

  // === 软删除 ===
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  // === 元数据 ===
  TextColumn get senderNickname => text().nullable()();  // 群消息发送者昵称
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}
```

#### Conversations - 会话元数据

```dart
class Conversations extends Table {
  // 主键：会话的 bareJid
  // - 单聊：对方的 userBareJid（如 user123@xmpp.server.com）
  // - 群聊：房间的 roomBareJid（如 room@conference.server.com）
  TextColumn get bareJid => text()();

  // 最后消息摘要
  TextColumn get lastMessageBody => text().withDefault(const Constant(''))();
  IntColumn get lastMessageTimestamp => integer().withDefault(const Constant(0))();

  // 会话状态
  IntColumn get unreadCount => integer().withDefault(const Constant(0))();
  BoolColumn get isPinned => boolean().withDefault(const Constant(false))();
  BoolColumn get isMuted => boolean().withDefault(const Constant(false))();

  // 草稿
  TextColumn get draft => text().withDefault(const Constant(''))();

  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {bareJid};
}
```

### 2.2 XMPP 协议表

#### VCards - vCard 用户信息 (XEP-0054)

```dart
/// 纯 XMPP 数据表，不存储任何业务字段
class VCards extends Table {
  TextColumn get bareJid => text()();     // 主键：用户的 bareJid
  TextColumn get nickname => text().nullable()();  // vCard NICKNAME
  TextColumn get fullName => text().nullable()();  // vCard FN
  TextColumn get avatar => text().nullable()();    // vCard PHOTO（哈希或 URL）
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {bareJid};
}
```

#### Roster - 好友关系 (XEP-0144)

```dart
class Roster extends Table {
  TextColumn get bareJid => text()();  // 主键：用户的 bareJid

  // XMPP 订阅状态：none | to | from | both
  TextColumn get subscription => text().withDefault(const Constant('none'))();

  // Roster 中设置的名称（与 VCards.nickname 独立）
  TextColumn get name => text().nullable()();

  // XMPP 分组（JSON 数组）
  TextColumn get rosterGroups => text().withDefault(const Constant('[]'))();

  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {bareJid};
}
```

#### Groups - 群组信息 (XEP-0045)

```dart
class Groups extends Table {
  TextColumn get roomBareJid => text()();  // 主键：群组的 roomBareJid

  TextColumn get name => text()();           // XMPP 群名（来自 Bookmarks/disco#info）
  TextColumn get description => text().nullable()();
  TextColumn get subject => text().nullable()();  // 群主题（动态）

  TextColumn get myNickname => text().nullable()();  // 我在群中的昵称
  TextColumn get myRole => text().nullable()();      // owner | admin | member | visitor

  BoolColumn get isJoined => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime().nullable()();
  DateTimeColumn get lastActiveAt => dateTime().nullable()();
  DateTimeColumn get syncedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {roomBareJid};
}
```

#### GroupMembers - 群成员 (XEP-0045)

```dart
class GroupMembers extends Table {
  TextColumn get roomBareJid => text()();  // 所属群组
  TextColumn get memberJid => text()();    // 成员 JID

  // XMPP Affiliation：owner | admin | member | none | outcast
  TextColumn get affiliation => text().withDefault(const Constant('none'))();

  // XMPP Role：moderator | participant | visitor | none
  TextColumn get role => text().withDefault(const Constant('none'))();

  TextColumn get nick => text().nullable()();  // 群内昵称
  BoolColumn get isOnline => boolean().withDefault(const Constant(false))();
  BoolColumn get isAnonymous => boolean().withDefault(const Constant(false))();

  DateTimeColumn get joinedAt => dateTime().nullable()();
  DateTimeColumn get leftAt => dateTime().nullable()();  // 软删除

  @override
  Set<Column> get primaryKey => {roomBareJid, memberJid};  // 复合主键
}
```

### 2.3 业务 API 表

#### ApiUsers - 业务用户信息

```dart
class ApiUsers extends Table {
  TextColumn get bareJid => text()();  // 主键，与 VCards/Roster 关联

  IntColumn get uid => integer().nullable()();     // 业务系统用户 ID
  TextColumn get name => text().nullable()();      // 业务侧用户名称
  TextColumn get avatar => text().nullable()();    // 业务侧头像 URL
  TextColumn get role => text().nullable()();      // 全局角色：admin | teacher | student
  TextColumn get gender => text().nullable()();    // male | female | unknown

  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {bareJid};
}
```

#### ApiGroups - 业务群列表

```dart
class ApiGroups extends Table {
  TextColumn get roomBareJid => text()();  // 主键，与 Groups 关联

  TextColumn get title => text()();         // 业务侧群标题（与 Groups.name 独立）
  TextColumn get communityId => text().nullable()();   // 社群 ID
  TextColumn get communityName => text().nullable()();
  IntColumn get memberVersion => integer().withDefault(const Constant(0))();  // 增量同步用

  // 我在群中的业务角色：admin | teacher | student | member
  TextColumn get myBusinessRole => text().withDefault(const Constant('member'))();

  // 群状态：active | frozen | hidden
  TextColumn get status => text().withDefault(const Constant('active'))();

  IntColumn get classId => integer().nullable()();  // 班级 ID（班级群特有）
  TextColumn get extra => text().nullable()();      // 扩展字段 JSON

  DateTimeColumn get syncedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {roomBareJid};
}
```

#### ApiGroupMembers - 业务群成员

```dart
class ApiGroupMembers extends Table {
  TextColumn get roomBareJid => text()();  // 所属群组
  TextColumn get memberJid => text()();    // 成员 bareJid

  IntColumn get uid => integer().nullable()();  // 业务系统用户 ID

  // 群内业务角色：admin | teacher | student | member
  TextColumn get businessRole => text().withDefault(const Constant('member'))();

  DateTimeColumn get joinedAt => dateTime().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();  // 软删除

  DateTimeColumn get syncedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {roomBareJid, memberJid};
}
```

### 2.4 同步与任务表

#### MamSyncTasks - MAM 同步任务

```dart
class MamSyncTasks extends Table {
  IntColumn get id => integer().autoIncrement()();  // 自增主键

  TextColumn get conversationBareJid => text()();

  // 范围定义（stanzaId 优先）
  TextColumn get startStanzaId => text().nullable()();
  TextColumn get endStanzaId => text().nullable()();
  DateTimeColumn get rangeStartTime => dateTime()();
  DateTimeColumn get rangeEndTime => dateTime()();

  // 进度追踪
  TextColumn get currentCursor => text().nullable()();  // 当前分页游标
  BoolColumn get isForward => boolean().withDefault(const Constant(false))();
  IntColumn get syncedCount => integer().withDefault(const Constant(0))();
  IntColumn get maxCount => integer().nullable()();

  // 状态：pending | in_progress | completed | failed
  TextColumn get status => text().withDefault(const Constant('pending'))();
  TextColumn get errorMessage => text().nullable()();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}
```

#### ConversationSyncMeta - 会话同步元数据

```dart
class ConversationSyncMeta extends Table {
  TextColumn get conversationBareJid => text()();  // 主键

  // MAM 同步锚点
  DateTimeColumn get lastSyncedUntil => dateTime().nullable()();

  // 实时消息锚点（Gap Detection）
  TextColumn get lastOnlineStanzaId => text().nullable()();
  DateTimeColumn get lastOnlineTimestamp => dateTime().nullable()();

  // 中断恢复支持
  TextColumn get currentSyncCursor => text().nullable()();
  DateTimeColumn get currentSyncRangeStart => dateTime().nullable()();
  DateTimeColumn get currentSyncRangeEnd => dateTime().nullable()();
  IntColumn get currentSyncedCount => integer().withDefault(const Constant(0))();
  BoolColumn get isSyncInProgress => boolean().withDefault(const Constant(false))();

  // MAM Catchup 增强
  BoolColumn get hasMessagesLeftOnServer => boolean().withDefault(const Constant(false))();
  TextColumn get mamReferenceCatchup => text().nullable()();  // Catchup 锚点
  TextColumn get mamReferenceAlways => text().nullable()();   // 服务器最新消息位置

  BoolColumn get syncEnabled => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {conversationBareJid};
}
```

#### UploadTasks - 媒体上传任务

```dart
class UploadTasks extends Table {
  TextColumn get messageId => text()();  // 主键，关联 Messages.id

  TextColumn get conversationBareJid => text()();
  TextColumn get localFilePath => text()();
  TextColumn get contentType => text()();  // image | video | file
  IntColumn get totalBytes => integer()();

  // 状态：pending | processing | uploading | completed | failed
  TextColumn get status => text().withDefault(const Constant('pending'))();
  RealColumn get progress => real().withDefault(const Constant(0.0))();
  TextColumn get errorMessage => text().nullable()();

  // 断点续传（Phase 2）
  IntColumn get uploadedBytes => integer().withDefault(const Constant(0))();
  TextColumn get uploadSessionId => text().nullable()();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {messageId};
}
```

### 2.5 辅助表

#### RetractedOriginals - 撤回消息原文（临时）

```dart
/// 用于"重新编辑"功能，仅保存 5 分钟内撤回的消息原文
class RetractedOriginals extends Table {
  TextColumn get messageId => text()();
  TextColumn get originalBody => text()();
  IntColumn get retractedAt => integer()();  // 毫秒时间戳

  @override
  Set<Column> get primaryKey => {messageId};
}
```

#### MucInvitations - MUC 群邀请

```dart
class MucInvitations extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get roomBareJid => text()();
  TextColumn get inviterJid => text()();
  TextColumn get reason => text().nullable()();
  TextColumn get password => text().nullable()();

  DateTimeColumn get receivedAt => dateTime().withDefault(currentDateAndTime)();
  TextColumn get status => text().withDefault(const Constant('pending'))();
  // status: pending | accepted | declined
}
```

---

## 3. 索引策略

### 3.1 索引定义

所有索引在 `app_database.dart` 的 `_createIndexes()` 方法中统一创建：

```dart
Future<void> _createIndexes() async {
  // === Messages 表索引 ===

  // 会话内消息查询（分页）
  await executor.runCustom(
    'CREATE INDEX IF NOT EXISTS idx_messages_conversation '
    'ON messages(to_jid, timestamp DESC)',
  );

  // 发送者消息查询
  await executor.runCustom(
    'CREATE INDEX IF NOT EXISTS idx_messages_from '
    'ON messages(from_jid, timestamp DESC)',
  );

  // 时间排序查询
  await executor.runCustom(
    'CREATE INDEX IF NOT EXISTS idx_messages_timestamp '
    'ON messages(timestamp DESC)',
  );

  // 未读消息查询
  await executor.runCustom(
    'CREATE INDEX IF NOT EXISTS idx_messages_is_read ON messages(is_read)',
  );

  // 按类型和时间查询
  await executor.runCustom(
    'CREATE INDEX IF NOT EXISTS idx_messages_type_timestamp '
    'ON messages(type, timestamp)',
  );

  // 失败消息查询（自动重发）
  await executor.runCustom(
    'CREATE INDEX IF NOT EXISTS idx_messages_failed_retry '
    'ON messages(status, is_sent_by_me, is_deleted, retry_count, timestamp)',
  );

  // ⭐ MAM 去重索引（XEP-0359）
  // 联合索引：(to_jid, stanza_id, stanza_id_by)
  await executor.runCustom(
    'CREATE INDEX IF NOT EXISTS idx_messages_conversation_stanza '
    'ON messages(to_jid, stanza_id, stanza_id_by) '
    'WHERE stanza_id IS NOT NULL',
  );

  // === 其他表索引 ===
  // VCards
  await executor.runCustom(
    'CREATE INDEX IF NOT EXISTS idx_vcards_updated ON v_cards(updated_at)',
  );

  // Roster
  await executor.runCustom(
    'CREATE INDEX IF NOT EXISTS idx_roster_subscription ON roster(subscription)',
  );

  // ApiUsers
  await executor.runCustom(
    'CREATE INDEX IF NOT EXISTS idx_api_users_uid ON api_users(uid)',
  );

  // GroupMembers
  await executor.runCustom(
    'CREATE INDEX IF NOT EXISTS idx_group_members_group ON group_members(room_bare_jid)',
  );

  // MamSyncTasks
  await executor.runCustom(
    'CREATE INDEX IF NOT EXISTS idx_mam_sync_tasks_conversation ON mam_sync_tasks(conversation_bare_jid)',
  );
  await executor.runCustom(
    'CREATE INDEX IF NOT EXISTS idx_mam_sync_tasks_status ON mam_sync_tasks(status)',
  );

  // ApiGroups
  await executor.runCustom(
    'CREATE INDEX IF NOT EXISTS idx_api_groups_community ON api_groups(community_id)',
  );
  await executor.runCustom(
    'CREATE INDEX IF NOT EXISTS idx_api_groups_status ON api_groups(status)',
  );

  // ApiGroupMembers
  await executor.runCustom(
    'CREATE INDEX IF NOT EXISTS idx_api_group_members_room ON api_group_members(room_bare_jid)',
  );
  await executor.runCustom(
    'CREATE INDEX IF NOT EXISTS idx_api_group_members_active ON api_group_members(room_bare_jid, is_active)',
  );
}
```

### 3.2 索引使用场景

| 索引 | 查询场景 | 性能 |
|------|---------|------|
| `idx_messages_conversation` | 会话消息分页 | <5ms |
| `idx_messages_conversation_stanza` | MAM 消息去重 | <5ms |
| `idx_messages_failed_retry` | 获取可重试消息 | <10ms |
| `idx_api_group_members_active` | 活跃群成员查询 | <5ms |

---

## 4. DAO 层

### 4.1 DAO 定义模式

```dart
/// DAO 使用 @DriftAccessor 注解声明访问的表
@DriftAccessor(tables: [Conversations])
class ConversationsDao extends DatabaseAccessor<AppDatabase>
    with _$ConversationsDaoMixin {
  ConversationsDao(super.db);

  // DAO 方法...
}
```

### 4.2 核心 DAO 方法

#### ConversationsDao

```dart
class ConversationsDao {
  /// 监听所有会话（响应式查询）
  Stream<List<Conversation>> watchConversations();

  /// 获取单个会话
  Future<Conversation?> getConversationByJid(String bareJid);

  /// 增加未读数（原子操作）
  Future<void> incrementUnreadCount(String bareJid, {int delta = 1});

  /// 重置未读数
  Future<void> resetUnreadCount(String bareJid);

  /// 更新最后消息（原子 UPSERT，防止历史消息覆盖）
  Future<void> updateLastMessage(
    String bareJid,
    String body,
    int timestamp,
    {bool force = false},  // 强制更新（删除消息场景）
  );

  /// 确保会话存在（原子 insertOrIgnore）
  Future<void> ensureExists(String bareJid);

  /// 批量确保会话存在（单次 Stream 更新）
  Future<void> ensureExistsBatch(List<String> bareJids);

  /// 草稿操作
  Future<void> saveDraft(String bareJid, String draft);
  Future<String?> getDraft(String bareJid);
}
```

#### MessagesDao

```dart
class MessagesDao {
  /// 插入消息（三重去重策略）
  ///
  /// 返回 true = 新消息，false = 已存在
  Future<bool> insertMessage(MessagesCompanion message);

  /// 批量插入消息
  Future<void> insertMessages(List<MessagesCompanion> messages);

  /// 获取会话消息（分页）
  Future<List<Message>> getConversationMessages(
    String bareJid,
    {int limit = 50, int offset = 0},
  );

  /// 监听会话消息（响应式）
  Stream<List<Message>> watchConversationMessages(
    String bareJid,
    {int limit = 50},
  );

  /// 游标分页：获取指定时间戳之前的消息
  Future<List<Message>> getMessagesBefore(
    String bareJid,
    {required int beforeTimestamp, int limit = 50},
  );

  /// 游标分页：获取指定时间戳之后的消息
  Future<List<Message>> getMessagesAfter(
    String bareJid,
    {required int afterTimestamp, int limit = 50},
  );

  /// 消息状态更新
  Future<void> updateMessageStatus(String id, String status);
  Future<void> markMessageAsRetracted(String id);
  Future<void> updateMessageContent(String id, String body, DateTime editedAt);
  Future<void> updateMessageMedia(String id, String fileUrl, String? thumbnailUrl);

  /// 软删除消息
  Future<void> deleteMessage(String id);

  /// 搜索消息
  Future<List<Message>> searchMessages(String keyword, {int limit = 100});
  Future<List<Message>> searchMessagesInConversation(
    String keyword,
    {required String conversationBareJid, int limit = 100},
  );

  /// 重试队列
  Future<List<Message>> getRetryableFailedMessages({
    int maxRetryCount = 3,
    int expireHours = 24,
    int limit = 50,
  });
  Future<void> incrementRetryCount(String id);
}
```

### 4.3 三重去重策略

```dart
/// MessagesDao.insertMessage() 实现的三重去重：

Future<bool> insertMessage(MessagesCompanion message) async {
  // 1. stanzaId 去重（XEP-0359）
  //    使用 (stanzaId, stanzaIdBy) 元组，符合规范
  if (stanzaId != null) {
    final existing = await _findByStanzaId(
      conversationBareJid: conversationJid,
      stanzaId: stanzaId,
      stanzaIdBy: stanzaIdBy,
    );
    if (existing != null) {
      // 更新状态，返回 false（不增加未读）
      return false;
    }
  }

  // 2. messageId 去重（群聊回显场景）
  final existingById = await getById(messageId);
  if (existingById != null) {
    // 更新 stanzaId，返回 false
    return false;
  }

  // 3. 时间窗口去重（兜底）
  //    (fromJid, body, timestamp±5秒)
  if (stanzaId == null) {
    final existingByTime = await _findByTimeWindow(...);
    if (existingByTime != null) {
      return false;
    }
  }

  // 插入新消息
  await into(messages).insert(message, mode: InsertMode.insertOrIgnore);
  return true;  // 新消息，返回 true
}
```

### 4.4 JID 规范化

```dart
/// 所有 DAO 方法入口处都进行 JID 规范化
Future<Conversation?> getConversationByJid(String conversationBareJid) async {
  // ⭐ 入口规范化：确保 JID 小写化
  final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
  // ...
}
```

### 4.5 customStatement 通知

```dart
/// 使用 customStatement 执行原生 SQL 后，需要手动通知 Drift
Future<void> incrementUnreadCount(String bareJid, {int delta = 1}) async {
  await customStatement(
    'INSERT INTO conversations (...) ON CONFLICT DO UPDATE SET ...',
    [...],
  );

  // ⭐ 手动通知 Drift：customStatement 不会自动触发 watch 更新
  db.notifyUpdates({TableUpdate.onTable(conversations)});
}
```

---

## 5. 数据隔离

### 5.1 用户级数据库隔离

每个用户有独立的数据库文件，通过 userId 隔离：

```dart
/// app_database.dart
class AppDatabase extends _$AppDatabase {
  final int? userId;

  /// 创建用户专属的数据库实例
  AppDatabase({this.userId}) : super(openDatabaseConnection(userId: userId));
}
```

```dart
/// database_connection_native.dart
LazyDatabase openDatabaseConnection({int? userId}) {
  return LazyDatabase(() async {
    final storageManager = StorageManager();

    final String dbPath;
    if (userId != null) {
      // 用户专属目录：users/{userId}/im/db/im.db
      dbPath = await storageManager.getImDbPath(userId);
    } else {
      // Fallback: 测试/调试用
      final root = await storageManager.rootDirectory;
      dbPath = '${root.path}/im_database.db';
    }

    return NativeDatabase(File(dbPath));
  });
}
```

### 5.2 Provider 层隔离

```dart
/// 按 userId 缓存数据库实例
final userDatabaseProvider = Provider.family<AppDatabase, int>((ref, userId) {
  final database = AppDatabase(userId: userId);

  ref.onDispose(() {
    database.close();
  });

  return database;
});

/// 当前用户数据库（依赖 currentUserIdProvider）
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final currentUserId = ref.watch(currentUserIdProvider);
  if (currentUserId == null) {
    throw StateError('未登录，无法访问数据库');
  }
  return ref.watch(userDatabaseProvider(currentUserId));
}, dependencies: [currentUserIdProvider, userDatabaseProvider]);
```

### 5.3 目录结构

```
应用数据目录/
├── users/
│   ├── 123/                    # userId = 123
│   │   └── im/
│   │       └── db/
│   │           └── im.db       # 该用户的 IM 数据库
│   ├── 456/                    # userId = 456
│   │   └── im/
│   │       └── db/
│   │           └── im.db
│   └── ...
└── ...
```

---

## 6. 迁移策略

### 6.1 版本历史

```dart
/// 当前版本：20
@override
int get schemaVersion => 20;

/// 版本历史：
/// v1:  初始版本
/// v2:  JID 命名规范化
/// v3:  MAM 去重优化，添加 stanzaId 索引
/// v4:  Messages 添加 stanzaIdBy 字段
/// v5:  Groups 添加 classId、memberSyncTime
/// v6-8: 用户数据表重构
/// v9:  GroupMembers 添加 leftAt（软删除）
/// v10: Groups 添加 businessName
/// v11: classId 类型 Text → Int
/// v12: Groups.name → xmppName
/// v13: GroupMembers 删除 nickname
/// v14: Messages 添加 retryCount
/// v15: 新增 ApiGroups、ApiGroupMembers
/// v16: ImUserCache 添加 role
/// v17: ImUserCache → ImContacts
/// v18: 数据层架构重构（XMPP/业务分离）
/// v19: 新增 MucInvitations
/// v20: Groups.xmppName → name（纯 XMPP 表）
```

### 6.2 迁移策略

```dart
@override
MigrationStrategy get migration => MigrationStrategy(
  onCreate: (Migrator m) async {
    await m.createAll();
    await _createIndexes();
  },
  onUpgrade: (Migrator m, int from, int to) async {
    debugPrint('📦 [IM数据库] 检测到 schema 变化 ($from → $to)');

    // Debug/Profile 模式：检查是否启用破坏性迁移
    if (!kReleaseMode && ImDebugSettings.destructiveMigrationEnabled) {
      debugPrint('🗑️ [IM数据库] 破坏性迁移已启用，删库重建...');

      // 删除所有表
      for (final table in allTables) {
        await m.deleteTable(table.actualTableName);
      }

      // 重新创建
      await m.createAll();
      await _createIndexes();
      debugPrint('✅ [IM数据库] 重建完成');
    } else {
      // 未启用破坏性迁移，抛出异常提示手动处理
      throw StateError(
        'IM 数据库需要迁移 v$from → v$to\n\n'
        '解决方案：\n'
        '1. 打开 IM Debug 页面 → 工具箱\n'
        '2. 启用「schema 变化时清空数据库」\n'
        '3. 重启应用',
      );
    }
  },
);
```

### 6.3 开发阶段迁移

开发阶段使用破坏性迁移（删库重建）：

1. 修改 `tables.dart` 中的表结构
2. 递增 `schemaVersion`
3. 运行 `flutter pub run build_runner build`
4. 在 IM Debug 页面启用"schema 变化时清空数据库"
5. 重启应用

### 6.4 生产环境迁移

生产环境需要编写增量迁移脚本：

```dart
onUpgrade: (Migrator m, int from, int to) async {
  if (from < 15) {
    // v15: 新增业务 API 表
    await m.createTable(apiGroups);
    await m.createTable(apiGroupMembers);
  }

  if (from < 18) {
    // v18: 重命名表
    await m.renameTable('im_contacts', 'v_cards');
    await m.renameTable('im_roster', 'roster');
  }

  // 重新创建索引（幂等）
  await _createIndexes();
}
```

---

## 7. 查询模式

### 7.1 响应式查询（Watch）

```dart
/// DAO 层
Stream<List<Conversation>> watchConversations() {
  final query = select(conversations)
    ..orderBy([(c) => OrderingTerm.desc(c.lastMessageTimestamp)]);
  return query.watch();  // 返回 Stream
}

/// Provider 层
final conversationProvider = StreamProvider<List<Conversation>>((ref) {
  final dao = ref.watch(conversationDaoProvider);
  return dao.watchConversations();
});

/// Widget 层
ref.watch(conversationProvider).when(
  data: (list) => ListView.builder(...),
  loading: () => CircularProgressIndicator(),
  error: (e, s) => ErrorWidget(e),
);
```

### 7.2 游标分页

```dart
/// 比 offset 分页更高效，避免深分页性能问题
Future<List<Message>> getMessagesBefore(
  String conversationBareJid, {
  required int beforeTimestamp,
  int limit = 50,
}) async {
  final query = select(messages)
    ..where((m) =>
        m.timestamp.isSmallerThanValue(beforeTimestamp) &
        m.isDeleted.equals(false))
    ..orderBy([(m) => OrderingTerm.desc(m.timestamp)])
    ..limit(limit);

  return await query.get();
}
```

### 7.3 UPSERT 模式

```dart
/// 原子的"存在则更新，不存在则插入"
Future<void> updateLastMessage(String bareJid, String body, int timestamp) async {
  await customStatement(
    '''
    INSERT INTO conversations (bare_jid, last_message_body, last_message_timestamp)
    VALUES (?, ?, ?)
    ON CONFLICT (bare_jid) DO UPDATE SET
      last_message_body = CASE
        WHEN excluded.last_message_timestamp > conversations.last_message_timestamp
        THEN excluded.last_message_body
        ELSE conversations.last_message_body
      END,
      last_message_timestamp = CASE
        WHEN excluded.last_message_timestamp > conversations.last_message_timestamp
        THEN excluded.last_message_timestamp
        ELSE conversations.last_message_timestamp
      END
    ''',
    [bareJid, body, timestamp],
  );

  db.notifyUpdates({TableUpdate.onTable(conversations)});
}
```

### 7.4 批量操作

```dart
/// 使用 batch API 减少 Stream 更新次数
Future<void> ensureExistsBatch(List<String> bareJids) async {
  await batch((b) {
    for (final jid in bareJids) {
      b.insert(
        conversations,
        ConversationsCompanion(bareJid: Value(jid)),
        mode: InsertMode.insertOrIgnore,
      );
    }
  });
  // batch 会合并为单次 notifyUpdates
}
```

---

## 8. 最佳实践

### 8.1 JID 处理

```dart
// ✅ 好：在 DAO 入口处规范化
Future<void> someMethod(String jid) async {
  final bareJid = JidHelper.normalizeBareJid(jid);  // 小写化
  // 使用 bareJid 进行查询...
}

// ❌ 避免：直接使用原始 JID
Future<void> someMethod(String jid) async {
  // jid 可能包含大小写混合，导致查询失败
}
```

### 8.2 空值处理

```dart
// ✅ 好：使用 nullable 字段和 Value
await into(messages).insert(
  MessagesCompanion(
    id: Value(uuid),
    body: Value(text),
    fileUrl: const Value.absent(),  // 可选字段不传
  ),
);

// ✅ 好：查询时处理 null
final avatar = vcard?.avatar ?? defaultAvatarUrl;
```

### 8.3 事务使用

```dart
// ✅ 好：相关操作放在事务中
await db.transaction(() async {
  await messagesDao.insertMessage(message);
  await conversationsDao.updateLastMessage(jid, body, timestamp);
});

// ❌ 避免：独立操作可能导致不一致
await messagesDao.insertMessage(message);
// 如果这里崩溃，lastMessage 不会更新
await conversationsDao.updateLastMessage(jid, body, timestamp);
```

### 8.4 调试技巧

```dart
// 打印 SQL 语句（开发时）
await executor.runCustom(
  'SELECT * FROM messages WHERE ...',
  [...],
);

// 在终端中直接查询数据库
// sqlite3 "/path/to/im.db" "SELECT COUNT(*) FROM messages;"

// 数据库路径会在启动时打印：
// 📁 [IM数据库] userId: 123
//    路径: /Users/.../users/123/im/db/im.db
//    💡 sqlite3 "/Users/.../im.db" "SELECT COUNT(*) FROM messages;"
```

### 8.5 性能优化

```dart
// ✅ 好：使用索引覆盖的查询
final query = select(messages)
  ..where((m) => m.toJid.equals(jid) & m.stanzaId.equals(stanzaId));
  // 使用 idx_messages_conversation_stanza 索引

// ✅ 好：限制返回数量
..limit(50);

// ✅ 好：只选择需要的列
final query = selectOnly(messages)
  ..addColumns([messages.id, messages.body]);

// ❌ 避免：全表扫描
final all = await select(messages).get();  // 可能很慢
```

---

## 附录 A：表关系图

```
                     ┌──────────────────┐
                     │   Conversations   │
                     │   (会话元数据)    │
                     └────────┬─────────┘
                              │ bareJid
                              ▼
┌─────────────────────────────────────────────────────────────┐
│                        Messages                              │
│                      (消息记录)                               │
│  fromJid ─────────────────────────────────────────────┐     │
│  toJid ───────────────────────────────────────────────┼──┐  │
└─────────────────────────────────────────────────────────┼──┼─┘
                                                          │  │
     ┌────────────────────────────────────────────────────┘  │
     │                                                        │
     ▼                                                        ▼
┌─────────────┐     JOIN      ┌─────────────┐          ┌─────────────┐
│   VCards    │◄─────────────►│  ApiUsers   │          │   Groups    │
│ (XMPP vCard)│   bareJid     │  (业务用户) │          │  (XMPP 群)  │
└─────────────┘               └─────────────┘          └──────┬──────┘
                                                              │
     ┌────────────────────────────────────────────────────────┤
     │                                                        │
     ▼                                                        ▼
┌─────────────┐               ┌─────────────┐          ┌─────────────┐
│   Roster    │               │  ApiGroups  │◄────────►│ GroupMembers│
│ (XMPP 好友) │               │  (业务群)   │          │ (XMPP 成员) │
└─────────────┘               └─────────────┘          └──────┬──────┘
                                                              │
                                                              ▼
                                                       ┌──────────────┐
                                                       │ApiGroupMembers│
                                                       │  (业务成员)   │
                                                       └──────────────┘
```

---

## 附录 B：代码生成

### 运行代码生成

```bash
# 生成 *.g.dart 文件
flutter pub run build_runner build --delete-conflicting-outputs

# 监听模式（开发时）
flutter pub run build_runner watch
```

### 生成的文件

- `app_database.g.dart` - 数据库类和表实体
- `*_dao.g.dart` - DAO mixin 类

---

**文档版本**: 1.0
**最后更新**: 2026-01-11
**相关文档**:
- [ARCHITECTURE_OVERVIEW.md](./ARCHITECTURE_OVERVIEW.md) - 整体架构
- [DATA_SYNC_GUIDE.md](./DATA_SYNC_GUIDE.md) - 数据同步
- [PROTOCOL_GUIDE.md](./PROTOCOL_GUIDE.md) - 协议处理
