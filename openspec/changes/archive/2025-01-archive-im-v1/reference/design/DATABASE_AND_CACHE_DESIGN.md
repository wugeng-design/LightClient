# IM 数据库、缓存与性能设计

> 创建日期: 2025-11-17
> 状态: 设计评审中
> 目标: 确保数据正确性、查询性能和多页面数据一致性

---

## 1. 设计原则

### 1.1 核心原则

1. **单一数据源** - 数据库是唯一真实来源，内存状态由 DB 驱动
2. **冗余换性能** - 关键查询字段冗余存储（如 lastMessageBody）
3. **事务性保证** - 关联操作原子执行，避免数据不一致
4. **幂等性设计** - 消息 ID 去重，避免重复处理
5. **多级缓存** - 内存 → DB → 网络，按需加载

### 1.2 一致性保障

```dart
// ✅ 正确：事务包装关联操作
Future<void> handleNewMessage(ImMessage message) async {
  await database.transaction(() async {
    await messagesDao.insert(message);
    await conversationsDao.updateLastMessage(
      message.conversationJid,
      message.body,
      message.timestamp,
    );
    if (!message.isSentByMe) {
      await conversationsDao.incrementUnread(message.conversationJid);
    }
  });
}

// ✅ 正确：幂等处理
await into(messages).insertOnConflictUpdate(
  message.toCompanion(),
  onConflict: DoUpdate((old) => MessagesCompanion(
    status: Value(message.status),
  )),
);
```

---

## 2. 数据库表结构设计

### 2.1 Messages 表（核心表）

```dart
@TableIndex(name: 'idx_messages_conversation_time', columns: {#conversationJid, #timestamp})
@TableIndex(name: 'idx_messages_status', columns: {#status})
@TableIndex(name: 'idx_messages_reply', columns: {#replyToId})
class Messages extends Table {
  // 主键
  TextColumn get id => text()();

  // 基本信息
  TextColumn get fromJid => text()();
  TextColumn get toJid => text()();
  TextColumn get conversationJid => text()(); // ⭐ 冗余字段，避免计算
  TextColumn get body => text()();
  TextColumn get type => text().withDefault(const Constant('chat'))();
  IntColumn get timestamp => integer()(); // 毫秒

  // 发送状态
  BoolColumn get isSentByMe => boolean().withDefault(const Constant(false))();
  TextColumn get status => text().withDefault(const Constant('sent'))();
  TextColumn get errorMessage => text().nullable()();

  // 群聊
  TextColumn get senderNickname => text().nullable()();

  // 内容类型
  TextColumn get contentType => text().withDefault(const Constant('text'))();
  TextColumn get fileUrl => text().nullable()();
  TextColumn get fileName => text().nullable()();
  IntColumn get fileSize => integer().nullable()();
  TextColumn get mimeType => text().nullable()();
  TextColumn get thumbnailUrl => text().nullable()();
  IntColumn get mediaWidth => integer().nullable()();
  IntColumn get mediaHeight => integer().nullable()();
  IntColumn get mediaDuration => integer().nullable()();
  TextColumn get audioWaveform => text().nullable()();

  // 编辑/撤回
  BoolColumn get isEdited => boolean().withDefault(const Constant(false))();
  BoolColumn get isRetracted => boolean().withDefault(const Constant(false))();
  IntColumn get lastEditedAt => integer().nullable()();

  // 回复
  TextColumn get replyToId => text().nullable()();
  TextColumn get replyToBody => text().nullable()();
  TextColumn get replyToSenderName => text().nullable()();

  // @提及
  TextColumn get mentions => text().nullable()(); // JSON: ["jid1", "jid2"]
  BoolColumn get mentionsMe => boolean().withDefault(const Constant(false))();

  // 软删除
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  IntColumn get deletedAt => integer().nullable()();

  // 时间戳
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}
```

### 2.2 Conversations 表（会话元数据）

```dart
@TableIndex(name: 'idx_conversations_sort', columns: {#isPinned, #lastMessageTimestamp})
@TableIndex(name: 'idx_conversations_unread', columns: {#unreadCount})
class Conversations extends Table {
  TextColumn get jid => text()();
  TextColumn get type => text().withDefault(const Constant('direct'))(); // direct/group

  // 显示信息（冗余）
  TextColumn get displayName => text().nullable()();
  TextColumn get avatar => text().nullable()();

  // 最后消息（冗余）
  TextColumn get lastMessageBody => text().withDefault(const Constant(''))();
  TextColumn get lastMessageType => text().withDefault(const Constant('text'))();
  IntColumn get lastMessageTimestamp => integer().withDefault(const Constant(0))();
  TextColumn get lastMessageSender => text().nullable()();

  // 未读数
  IntColumn get unreadCount => integer().withDefault(const Constant(0))();
  BoolColumn get hasMention => boolean().withDefault(const Constant(false))();

  // 用户设置
  BoolColumn get isPinned => boolean().withDefault(const Constant(false))();
  BoolColumn get isMuted => boolean().withDefault(const Constant(false))();

  // 草稿
  TextColumn get draft => text().nullable()();
  IntColumn get draftUpdatedAt => integer().nullable()();

  // 归档
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();

  // 时间戳
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {jid};
}
```

### 2.3 Contacts 表

```dart
@TableIndex(name: 'idx_contacts_name', columns: {#name})
@TableIndex(name: 'idx_contacts_pinyin', columns: {#pinyinInitial})
class Contacts extends Table {
  TextColumn get jid => text()();
  TextColumn get name => text()();
  TextColumn get nickname => text().nullable()(); // 用户备注名
  TextColumn get avatar => text().nullable()();
  TextColumn get subscription => text().nullable()(); // both/to/from/none
  TextColumn get groups => text().withDefault(const Constant('[]'))();

  // 在线状态
  TextColumn get presence => text().nullable()(); // online/away/dnd/xa/offline
  TextColumn get statusText => text().nullable()();
  IntColumn get lastSeenAt => integer().nullable()();

  // 排序辅助
  TextColumn get pinyinInitial => text().nullable()(); // "Z" for "张三"

  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {jid};
}
```

### 2.4 Groups 表

```dart
@TableIndex(name: 'idx_groups_joined', columns: {#isJoined, #lastActiveAt})
class Groups extends Table {
  TextColumn get jid => text()();
  TextColumn get name => text()();
  TextColumn get subject => text().nullable()();
  TextColumn get avatar => text().nullable()();

  TextColumn get myNickname => text().nullable()();
  TextColumn get myRole => text().nullable()();
  TextColumn get myAffiliation => text().nullable()();

  BoolColumn get isJoined => boolean().withDefault(const Constant(false))();
  IntColumn get memberCount => integer().nullable()();

  BoolColumn get isPublic => boolean().withDefault(const Constant(false))();
  BoolColumn get allowInvites => boolean().withDefault(const Constant(true))();

  IntColumn get createdAt => integer().nullable()();
  IntColumn get lastActiveAt => integer()();
  IntColumn get syncedAt => integer()();

  @override
  Set<Column> get primaryKey => {jid};
}
```

### 2.5 GroupMembers 表

```dart
@TableIndex(name: 'idx_group_members_group', columns: {#groupJid, #role})
class GroupMembers extends Table {
  TextColumn get groupJid => text()();
  TextColumn get memberJid => text()();
  TextColumn get nickname => text()();
  TextColumn get role => text()();
  BoolColumn get isOnline => boolean().withDefault(const Constant(false))();
  IntColumn get joinedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {groupJid, memberJid};
}
```

### 2.6 PendingMessages 表（离线队列）

```dart
@TableIndex(name: 'idx_pending_retry', columns: {#nextRetryAt})
class PendingMessages extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get messageId => text()();
  TextColumn get conversationJid => text()();
  TextColumn get toJid => text()();
  TextColumn get body => text()();
  TextColumn get type => text()();

  TextColumn get contentType => text().withDefault(const Constant('text'))();
  TextColumn get localFilePath => text().nullable()();

  IntColumn get retryCount => integer().withDefault(const Constant(0))();
  IntColumn get maxRetries => integer().withDefault(const Constant(3))();
  IntColumn get nextRetryAt => integer()();
  TextColumn get lastError => text().nullable()();

  IntColumn get createdAt => integer()();
}
```

---

## 3. 索引设计

### 3.1 索引设计原则

1. **覆盖高频查询** - WHERE、ORDER BY、JOIN 条件
2. **复合索引顺序** - 高选择性列在前，范围查询列在后
3. **避免过度索引** - 每个索引增加写入开销

### 3.2 查询场景与索引

| 场景 | SQL | 索引 |
|------|-----|------|
| 会话消息列表 | `WHERE conversationJid=? ORDER BY timestamp DESC` | `(conversationJid, timestamp DESC)` |
| 会话列表排序 | `ORDER BY isPinned DESC, lastMessageTimestamp DESC` | `(isPinned, lastMessageTimestamp)` |
| 联系人搜索 | `WHERE name LIKE ?` | `(name)` |
| 群组成员 | `WHERE groupJid=? ORDER BY role` | `(groupJid, role)` |
| 重试队列 | `WHERE nextRetryAt <= ?` | `(nextRetryAt)` |

### 3.3 完整索引创建

```sql
-- Messages 表
CREATE INDEX idx_messages_conversation_time ON messages(conversationJid, timestamp DESC);
CREATE INDEX idx_messages_status ON messages(status);
CREATE INDEX idx_messages_reply ON messages(replyToId);

-- Conversations 表
CREATE INDEX idx_conversations_sort ON conversations(isArchived, isPinned DESC, lastMessageTimestamp DESC);
CREATE INDEX idx_conversations_unread ON conversations(unreadCount);

-- Contacts 表
CREATE INDEX idx_contacts_name ON contacts(name COLLATE NOCASE);
CREATE INDEX idx_contacts_pinyin ON contacts(pinyinInitial);

-- Groups 表
CREATE INDEX idx_groups_joined ON groups(isJoined, lastActiveAt DESC);

-- PendingMessages 表
CREATE INDEX idx_pending_retry ON pending_messages(nextRetryAt);
```

---

## 4. 多页面数据共享

### 4.1 Provider 层次设计

```dart
// 全局单例（应用生命周期）
final eventBusProvider = Provider<EventBus>((ref) => EventBus());
final connectionProvider = StateNotifierProvider<ConnectionNotifier, ConnectionState>(...);

// 会话级别（自动管理生命周期）
final conversationListProvider = StateNotifierProvider<ConversationListNotifier, ConversationListState>(...);

// 聊天页（带参数，每个会话独立）
final messageProviderFamily = StateNotifierProvider.family<MessageNotifier, MessageState, String>(...);
```

### 4.2 数据流向

```
EventBus (全局单例)
    │
    ├─→ ConversationListProvider (监听 ConversationUpdated)
    │
    ├─→ MessageProvider (监听 MessageReceived，按 conversationJid 过滤)
    │
    ├─→ ContactProvider (监听 PresenceChanged)
    │
    └─→ BadgeProvider (监听 UnreadCountChanged)
```

### 4.3 页面间导航

```dart
// ✅ 只传递 ID，Provider 自动加载
Navigator.push(
  context,
  MaterialPageRoute(
    builder: (_) => ChatPage(conversationJid: conversation.jid),
  ),
);

class ChatPage extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(messageProviderFamily(conversationJid));
    // 自动订阅该会话的消息
  }
}
```

---

## 5. 缓存策略

### 5.1 多级缓存架构

```
UI Layer (Provider State) ← 内存，页面存活期间
        │
Repository Cache ← LRU 缓存，热数据
        │
Local Database ← SQLite，持久化
        │
XMPP Server ← MAM 存档，远程
```

### 5.2 缓存生命周期

| 数据类型 | 缓存位置 | 生命周期 | 更新策略 |
|----------|----------|----------|----------|
| 消息列表 | Provider State | 页面存活 | 增量更新 |
| 会话列表 | State + DB | 应用生命周期 | DB 驱动 |
| 联系人 | State + DB | 应用生命周期 | 定期同步（1小时） |
| 在线状态 | 内存 | 5分钟过期 | Presence 事件 |
| 头像图片 | 磁盘 | 30天过期 | LRU 淘汰 |
| 消息媒体 | 磁盘 | 500MB限制 | LRU 淘汰 |

### 5.3 具体实现

#### A. 消息缓存（滑动窗口）

```dart
class MessageCache {
  static const int _maxCacheSize = 500;
  final Map<String, List<ImMessage>> _cache = {};

  void addMessage(String jid, ImMessage message) {
    final messages = _cache.putIfAbsent(jid, () => []);
    messages.insert(0, message);
    if (messages.length > _maxCacheSize) {
      messages.removeLast();
    }
  }
}
```

#### B. 在线状态缓存（带过期）

```dart
class PresenceCache {
  static const Duration _expiration = Duration(minutes: 5);
  final Map<String, _CachedPresence> _cache = {};

  String? getPresence(String jid) {
    final cached = _cache[jid];
    if (cached == null) return null;
    if (DateTime.now().difference(cached.updatedAt) > _expiration) {
      _cache.remove(jid);
      return null;
    }
    return cached.presence;
  }
}
```

#### C. 媒体文件缓存（LRU + 大小限制）

```dart
class MediaCacheManager {
  static const int _maxCacheSize = 500 * 1024 * 1024; // 500MB

  Future<File> cacheFile(String url, Uint8List data) async {
    await _ensureSpace(data.length);
    // ... LRU 淘汰最久未访问的文件
  }
}
```

### 5.4 缓存失效策略

1. **主动失效**
   - 用户删除会话 → 清除该会话消息缓存
   - 用户退出登录 → 清除所有缓存

2. **被动失效**
   - 消息缓存超过大小限制 → LRU 淘汰
   - 媒体缓存超过 500MB → LRU 淘汰
   - 在线状态超过 5 分钟 → 自动过期

3. **数据库清理**
   ```dart
   Future<void> cleanOldMessages({int keepDays = 90}) async {
     // 清理 90 天前的消息
   }
   ```

---

## 6. 性能优化

### 6.1 查询优化

```dart
// ❌ N+1 查询
for (final conv in conversations) {
  conv.lastMessage = await dao.getLastMessage(conv.jid);
}

// ✅ JOIN 查询
final query = select(conversations).join([
  leftOuterJoin(messages, ...),
]);
```

### 6.2 批量操作

```dart
// ✅ 批量插入
await batch((b) {
  b.insertAll(messages, messageList);
});
```

### 6.3 分页加载

```dart
class MessageProvider {
  static const _pageSize = 50;

  Future<void> loadMore() async {
    final newMessages = await _repository.getMessages(
      jid: conversationJid,
      before: oldestTimestamp,
      limit: _pageSize,
    );
  }
}
```

### 6.4 性能预期

- 会话消息查询：< 10ms（50条）
- 会话列表加载：< 50ms（100个会话）
- 总未读数统计：< 5ms
- 联系人搜索：< 20ms

---

## 7. 数据库大小估算

假设活跃用户（6个月使用）：
- 联系人：100 人
- 群组：10 个
- 每日消息：200 条

```
Messages: 36,000 条 × 1KB = ~36MB
Conversations: 110 条 × 0.5KB = ~55KB
Contacts: 100 条 × 0.3KB = ~30KB
Groups: ~50KB

总计：~40MB（不含媒体文件）
```

**结论**：SQLite 完全可以处理，无需分表。

---

## 8. 数据迁移策略

```dart
@override
MigrationStrategy get migration => MigrationStrategy(
  onCreate: (m) async {
    await m.createAll();
    await _createIndexes(m);
  },

  onUpgrade: (m, from, to) async {
    if (from < 2) {
      await m.addColumn(messages, messages.conversationJid);
      // 填充冗余字段
      await customStatement('''
        UPDATE messages SET conversationJid =
        CASE WHEN isSentByMe = 1 THEN toJid ELSE fromJid END
      ''');
      await _createIndexes(m);
    }
  },

  beforeOpen: (details) async {
    await customStatement('PRAGMA journal_mode = WAL');
    await customStatement('PRAGMA synchronous = NORMAL');
  },
);
```

---

## 修订历史

| 日期 | 版本 | 描述 |
|------|------|------|
| 2025-11-17 | 1.0 | 初稿，数据库和缓存设计 |
