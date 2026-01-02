# Block 22: 会话实体设计对比

> 对比 Conversations 与 arise_edx 的会话实体设计

---

## 1. 概述

会话（Conversation）是 IM 应用的核心聚合根，需要支持：

1. **会话列表展示**: 名称、头像、最后消息、未读数
2. **会话状态管理**: 置顶、免打扰、归档
3. **消息容器**: 内存中的消息列表（Conversations）
4. **草稿保存**: 未发送的输入内容
5. **群聊特性**: MUC 配置、成员列表

---

## 2. 实体设计对比

### 2.1 Conversations - Conversation.java

**继承结构**:

```java
public class Conversation extends AbstractEntity
        implements Blockable, Comparable<Conversation>,
                   Conversational, AvatarService.Avatar {
    // 支持拉黑、排序、头像接口
}
```

**状态常量**:

```java
public static final int STATUS_AVAILABLE = 0;  // 可用
public static final int STATUS_ARCHIVED = 1;   // 已归档
```

**属性存储** (JSONObject 灵活扩展):

```java
public static final String ATTRIBUTE_MUTED_TILL = "muted_till";
public static final String ATTRIBUTE_ALWAYS_NOTIFY = "always_notify";
public static final String ATTRIBUTE_LAST_CLEAR_HISTORY = "last_clear_history";
public static final String ATTRIBUTE_PINNED_ON_TOP = "pinned_on_top";
static final String ATTRIBUTE_MUC_PASSWORD = "muc_password";
static final String ATTRIBUTE_CAPS2_HASH = "muc_caps2_hash";
private static final String ATTRIBUTE_NEXT_MESSAGE = "next_message";
private static final String ATTRIBUTE_NEXT_MESSAGE_TIMESTAMP = "next_message_timestamp";
private static final String ATTRIBUTE_CRYPTO_TARGETS = "crypto_targets";
private static final String ATTRIBUTE_NEXT_ENCRYPTION = "next_encryption";
private static final String ATTRIBUTE_CORRECTING_MESSAGE = "correcting_message";
```

**核心字段**:

```java
// 标识
private final String name;
private final String contactUuid;
private final String accountUuid;
private Jid contactJid;
private int status;
private final long created;
private int mode;  // MODE_SINGLE / MODE_MULTI

// 灵活属性
private final JSONObject attributes;

// 内存中的消息列表
protected final ArrayList<Message> messages = new ArrayList<>();
public AtomicBoolean messagesLoaded = new AtomicBoolean(true);

// 账户关联
protected Account account = null;

// 草稿
private String draftMessage;

// MUC 相关
private Jid nextCounterpart;
private boolean messagesLeftOnServer = true;
private String mFirstMamReference = null;
private String displayState = null;
```

**消息管理方法**:

```java
// 内存中的消息操作
public Message getFirstUnreadMessage();
public String findMostRecentRemoteDisplayableId();
public int countFailedDeliveries();
public Message getLastEditableMessage();
public Message findUnsentMessageWithUuid(String uuid);
public void findWaitingMessages(OnMessageFound onMessageFound);
public void findUnreadMessagesAndCalls(OnMessageFound onMessageFound);
public Message findMessageWithFileAndUuid(String uuid);
public Message findMessageWithUuid(String uuid);

// 同步消息列表
synchronized (this.messages) {
    // 线程安全访问
}
```

### 2.2 arise_edx - Conversation

**设计理念**:

```dart
/// 会话实体
///
/// 用于会话列表展示
/// Phase 11: 简化版本，仅包含 UI 必需字段
class Conversation with Debuggable {
  const Conversation({ ... });
  // 不可变数据类
}
```

**核心字段**:

```dart
class Conversation {
  /// 会话标识（单聊: userBareJid, 群聊: roomBareJid）
  final String id;

  /// 名称（用户名/群名）
  final String name;

  /// 头像URL（null时显示占位符）
  final String? avatarUrl;

  /// 最后一条消息内容
  final String? lastMessage;

  /// 最后消息时间（UTC）
  final DateTime lastMessageTime;

  /// 未读消息数
  final int unreadCount;

  /// 是否置顶
  final bool isPinned;

  /// 是否免打扰
  final bool isMuted;

  /// 是否群聊
  final bool isGroup;

  /// 草稿内容
  final String? draft;

  /// 最后更新时间（UTC）
  final DateTime? updatedAt;
}
```

**数据库表** (分离设计):

```dart
// 会话元数据表（轻量）
class Conversations extends Table {
  TextColumn get bareJid => text()();           // 主键
  TextColumn get lastMessageBody => text()();
  IntColumn get lastMessageTimestamp => integer()();
  IntColumn get unreadCount => integer()();
  BoolColumn get isPinned => boolean()();
  BoolColumn get isMuted => boolean()();
  TextColumn get draft => text()();
  DateTimeColumn get updatedAt => dateTime()();
}

// 群组详情表（独立）
class Groups extends Table {
  TextColumn get roomBareJid => text()();
  TextColumn get xmppName => text()();
  TextColumn get businessName => text().nullable()();
  TextColumn get description => text().nullable()();
  TextColumn get subject => text().nullable()();
  TextColumn get myNickname => text().nullable()();
  TextColumn get myRole => text().nullable()();
  BoolColumn get isJoined => boolean()();
  IntColumn get classId => integer().nullable()();
  // ...
}
```

---

## 3. 功能对比矩阵

| 功能 | Conversations | arise_edx | 状态 |
|------|---------------|-----------|------|
| **会话标识** | UUID | bareJid | 都可用 |
| **会话状态** | AVAILABLE/ARCHIVED | ❌ | 可添加 |
| **置顶** | ATTRIBUTE_PINNED_ON_TOP | isPinned | ✅ |
| **免打扰** | ATTRIBUTE_MUTED_TILL | isMuted | ✅ |
| **草稿** | ATTRIBUTE_NEXT_MESSAGE | draft | ✅ |
| **清空历史** | ATTRIBUTE_LAST_CLEAR_HISTORY | ❌ | 可添加 |
| **内存消息列表** | ArrayList\<Message\> | ❌ 分离 | 设计不同 |
| **MUC 密码** | ATTRIBUTE_MUC_PASSWORD | Groups 表 | ✅ 分离 |
| **加密目标** | ATTRIBUTE_CRYPTO_TARGETS | ❌ 不需要 | 场景不同 |
| **正在编辑** | ATTRIBUTE_CORRECTING_MESSAGE | ❌ | 可添加 |
| **MAM 引用** | mFirstMamReference | ConversationSyncMeta | ✅ 分离 |
| **Blockable** | 实现接口 | ❌ | 需添加 |
| **Comparable** | 实现接口 | ❌ 通过 Query | 数据库排序 |

---

## 4. 架构差异

### 4.1 Conversations - 聚合根模式

```java
// 会话作为聚合根，包含消息列表
public class Conversation {
    protected final ArrayList<Message> messages = new ArrayList<>();

    // 会话持有完整消息列表
    public void addMessage(Message message) {
        synchronized (this.messages) {
            messages.add(message);
        }
    }

    // 直接在会话上查询消息
    public Message findMessageWithUuid(String uuid) {
        synchronized (this.messages) {
            for (Message m : messages) {
                if (m.getUuid().equals(uuid)) return m;
            }
        }
        return null;
    }
}
```

**优点**: 操作方便，减少查询
**缺点**: 内存占用大，需手动同步

### 4.2 arise_edx - 分离模式

```dart
// 会话只是元数据，不持有消息
class Conversation {
  final String id;
  final String name;
  final int unreadCount;
  // ... 无消息列表
}

// 消息通过 Repository 独立查询
class MessageRepository {
  Future<List<ImMessage>> getMessages(String conversationId);
  Stream<List<ImMessage>> watchMessages(String conversationId);
}

// 会话列表通过 DAO 响应式查询
class ConversationsDao {
  Stream<List<Conversation>> watchConversations();
}
```

**优点**: 低内存、响应式、职责清晰
**缺点**: 需要更多查询

---

## 5. 数据流对比

### 5.1 Conversations - 内存驱动

```
                    ┌─────────────────┐
                    │   Conversation  │
                    │   (聚合根)       │
                    ├─────────────────┤
新消息 ─────────────►│ messages.add()  │
                    │                 │
                    │ ArrayList<Msg>  │
UI 订阅 ◄───────────│                 │
                    └─────────────────┘
                           │
                           ▼ 异步持久化
                    ┌─────────────────┐
                    │    Database     │
                    └─────────────────┘
```

### 5.2 arise_edx - 数据库驱动

```
                    ┌─────────────────┐
新消息 ─────────────►│    Database     │
                    │   (单一真相源)   │
                    └────────┬────────┘
                             │ Drift watch()
                    ┌────────▼────────┐
                    │   Provider       │
                    │  (AsyncValue)   │
                    └────────┬────────┘
                             │
UI 订阅 ◄────────────────────┘
```

---

## 6. 草稿实现对比

### 6.1 Conversations

```java
// 存储在 JSONObject attributes 中
public void setNextMessage(String message) {
    this.draftMessage = message;
    setAttribute(ATTRIBUTE_NEXT_MESSAGE, message);
}

public String getNextMessage() {
    if (draftMessage == null) {
        draftMessage = getAttribute(ATTRIBUTE_NEXT_MESSAGE);
    }
    return draftMessage;
}
```

### 6.2 arise_edx

```dart
// 存储在 Conversations 表的 draft 字段
class ConversationsDao {
  Future<void> saveDraft(String conversationBareJid, String draft) async {
    final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
    await (update(conversations)
      ..where((c) => c.bareJid.equals(bareJid)))
      .write(ConversationsCompanion(draft: Value(draft)));
  }

  Future<String?> getDraft(String conversationBareJid) async {
    final conversation = await getConversationByJid(conversationBareJid);
    if (conversation?.draft.isEmpty ?? true) return null;
    return conversation!.draft;
  }
}
```

---

## 7. 最后消息更新

### 7.1 Conversations

```java
// 从消息列表中获取
public Message getLatestMessage() {
    synchronized (this.messages) {
        if (messages.isEmpty()) return null;
        return messages.get(messages.size() - 1);
    }
}
```

### 7.2 arise_edx - UPSERT 原子操作

```dart
// 使用 SQLite UPSERT，避免竞态条件
Future<void> updateLastMessage(
    String conversationBareJid,
    String lastMessageBody,
    int lastMessageTimestamp) async {

  final bareJid = JidHelper.normalizeBareJid(conversationBareJid);

  // 先检查是否需要更新（避免 MAM 历史覆盖新消息）
  final existing = await getConversationByJid(bareJid);
  if (existing != null &&
      existing.lastMessageTimestamp >= lastMessageTimestamp) {
    return; // 本地已有更新的消息
  }

  await customStatement('''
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
  ''', [bareJid, lastMessageBody, lastMessageTimestamp]);
}
```

---

## 8. 未读计数管理

### 8.1 Conversations

```java
// 从消息列表计算
public int unreadCount() {
    synchronized (this.messages) {
        int count = 0;
        for (Message m : messages) {
            if (!m.isRead() && m.getStatus() == Message.STATUS_RECEIVED) {
                count++;
            }
        }
        return count;
    }
}
```

### 8.2 arise_edx - 原子计数器

```dart
// 原子增加（避免 N+1）
Future<void> incrementUnreadCount(
    String conversationBareJid,
    {int delta = 1}) async {

  final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
  await customStatement(
    'INSERT INTO conversations (bare_jid, unread_count) VALUES (?, ?) '
    'ON CONFLICT (bare_jid) DO UPDATE SET unread_count = unread_count + ?',
    [bareJid, delta, delta],
  );
  db.notifyUpdates({TableUpdate.onTable(conversations)});
}

// 重置
Future<void> resetUnreadCount(String conversationBareJid) async {
  final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
  await (update(conversations)
    ..where((c) => c.bareJid.equals(bareJid)))
    .write(const ConversationsCompanion(unreadCount: Value(0)));
}
```

---

## 9. 会话 Mapper

### 9.1 arise_edx - 组合查询

```dart
/// 会话 Mapper
///
/// 负责将数据库记录转换为 Domain 实体
/// 会话需要关联查询：
/// - Conversations 表：元数据
/// - Groups 表：群聊详情
/// - ImUserCache 表：单聊用户信息
class ConversationMapper {

  /// 从数据库查询结果构建会话实体
  static Conversation fromDatabase({
    required Conversation dbConversation,
    Group? group,
    ImUserCacheData? userCache,
  }) {
    final isGroup = group != null;

    return Conversation(
      id: dbConversation.bareJid,
      name: isGroup
        ? (group.businessName ?? group.xmppName)
        : (userCache?.nickname ?? _extractLocalpart(dbConversation.bareJid)),
      avatarUrl: isGroup ? null : userCache?.avatar,
      lastMessage: dbConversation.lastMessageBody,
      lastMessageTime: DateTime.fromMillisecondsSinceEpoch(
        dbConversation.lastMessageTimestamp,
      ),
      unreadCount: dbConversation.unreadCount,
      isPinned: dbConversation.isPinned,
      isMuted: dbConversation.isMuted,
      isGroup: isGroup,
      draft: dbConversation.draft.isNotEmpty ? dbConversation.draft : null,
    );
  }
}
```

---

## 10. 改进建议

### 10.1 添加归档状态

```dart
class Conversation {
  final bool isArchived;  // 添加归档支持

  // 或使用枚举
  // final ConversationStatus status; // available, archived
}

// 数据库表
BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
```

### 10.2 添加清空历史支持

```dart
class Conversation {
  final DateTime? lastClearHistoryAt;

  // 查询消息时过滤
  // WHERE timestamp > lastClearHistoryAt
}
```

### 10.3 添加正在编辑追踪

```dart
class Conversation {
  final String? correctingMessageId;  // 正在编辑的消息 ID
}
```

---

## 11. 文件索引

| 项目 | 文件 | 职责 |
|------|------|------|
| Conversations | `entities/Conversation.java` | 会话实体 + 消息容器 |
| Conversations | `entities/MucOptions.java` | MUC 配置 |
| arise_edx | `domain/entities/conversation.dart` | 会话实体（纯 UI） |
| arise_edx | `data/database/tables.dart` | Conversations 表 |
| arise_edx | `data/database/daos/conversations_dao.dart` | 会话 DAO |
| arise_edx | `data/mappers/conversation_mapper.dart` | 实体映射 |
| arise_edx | `data/repositories/conversation_repository_impl.dart` | Repository |

---

## 12. 总结

| 维度 | 评估 |
|------|------|
| **Conversations** | 聚合根模式，会话持有消息列表，功能完整 |
| **arise_edx** | 分离模式，会话只是元数据，数据库驱动 |
| **arise_edx 优势** | 低内存、响应式、原子操作、职责清晰 |
| **arise_edx 待改进** | 归档状态、清空历史、正在编辑追踪 |

**arise_edx 采用了更现代化的数据库驱动架构，会话实体专注于 UI 展示，消息存储和查询通过独立的 Repository 处理。这种设计更适合响应式 UI 框架（Flutter + Riverpod）。**

---

**最后更新**: 2026-01-01
