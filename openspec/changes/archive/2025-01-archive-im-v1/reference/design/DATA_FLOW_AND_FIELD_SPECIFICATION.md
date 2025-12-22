# IM 数据流图与关键字段规范

> 创建日期: 2025-11-17
> 状态: 已确认
> 目标: 明确数据格式、JID 使用规范、消息处理流程

---

## 1. 核心决策

### 1.1 存储格式
- ❌ **不存储 XML** - 只存储结构化字段
- ✅ **存储 Object** - 提取关键字段后存入数据库
- ⚠️ **调试时可选保留 rawXml** - 仅 DEBUG 模式

### 1.2 JID 使用规范
- ✅ **数据库存储使用 bareJid** - 同一用户不同设备视为同一会话
- ✅ **消息 fromJid 保留 fullJid** - 可追踪来源设备
- ✅ **消息 toJid 使用 bareJid** - 统一格式
- ✅ **会话标识使用 bareJid** - 用于数据库查询和索引

---

## 2. 整体数据流

```
XMPP Server (XML)
      ↓
whixp Library (自动解析为 Object)
      ↓
XmppDataSource (转发，不处理)
      ↓
Stanza Parser (类型判断 + 字段提取 + JID 标准化)
      ↓
Pipeline (过滤 + 转换)
      ↓
Processor (业务逻辑 → PersistenceAction + Event)
      ↓
PersistenceQueue (事务性写入数据库)
      ↓
Database (触发 watch Stream) + EventBus (发送事件)
      ↓
Provider (监听 DB Stream + EventBus)
      ↓
UI (自动重建)
```

---

## 3. JID 格式说明

### 3.1 XMPP JID 结构

```
Full JID:   user@domain.com/resource
            ├─── localpart (用户名)
            ├─── domain (服务器)
            └─── resource (设备标识)

Bare JID:   user@domain.com (去掉 resource)

群组 JID:
  Room:     room@conference.domain.com
  Occupant: room@conference.domain.com/nickname
```

### 3.2 使用规范表

| 场景 | 使用格式 | 原因 |
|------|----------|------|
| 数据库会话标识 | **bareJid** | 同一用户不同设备视为同一会话 |
| 消息 fromJid | **fullJid** | 保留来源设备信息 |
| 消息 toJid | **bareJid** | 服务器自动路由 |
| conversationJid | **bareJid** | 数据库查询标识（⭐ 关键） |
| 联系人 JID | **bareJid** | 唯一用户标识 |
| 群组 JID | **bareJid** | room@conference.server |
| 群消息发送者 | **nickname** | 从 fullJid resource 提取 |
| 在线状态 | **fullJid** | 精确到设备 |

### 3.3 JID 工具类

```dart
class JidHelper {
  /// 提取 bareJid（去掉 resource）
  static String toBareJid(String jid) {
    return jid.split('/').first;
  }

  /// 提取 resource
  static String? getResource(String jid) {
    final parts = jid.split('/');
    return parts.length > 1 ? parts.sublist(1).join('/') : null;
  }

  /// 提取 localpart（用户名）
  static String getLocalpart(String jid) {
    return toBareJid(jid).split('@').first;
  }

  /// 提取 domain
  static String getDomain(String jid) {
    final bare = toBareJid(jid);
    final parts = bare.split('@');
    return parts.length > 1 ? parts[1] : bare;
  }

  /// 判断是否为群组 JID
  static bool isGroupJid(String jid) {
    return jid.contains('@conference.') || jid.contains('@muc.');
  }

  /// 从群组 occupant JID 提取 nickname
  static String? getGroupNickname(String occupantJid) {
    return getResource(occupantJid);
  }

  /// 获取会话 JID（用于数据库存储）
  static String getConversationJid(String jid) {
    return toBareJid(jid);
  }
}
```

---

## 4. 消息 ID 策略

### 4.1 问题场景

| 场景 | 问题 | 解决方案 |
|------|------|----------|
| 服务器不返回 ID | 消息无标识 | 客户端生成 UUID |
| Carbon 消息 | 多设备收到相同消息 | 使用原始 ID，去重 |
| MAM 历史消息 | ID 来自存档 | 使用存档中的 ID |
| 消息编辑 | 新 ID，replace 旧 ID | 两个 ID 都存储 |

### 4.2 ID 生成规范

```dart
class MessageIdStrategy {
  /// 生成本地消息 ID（发送时使用）
  static String generateLocalId() {
    return const Uuid().v4();
  }

  /// 处理服务器返回的消息 ID
  static String resolveMessageId(Message whixpMessage, {String? localId}) {
    // 1. 优先使用服务器返回的 ID
    if (whixpMessage.id != null && whixpMessage.id!.isNotEmpty) {
      return whixpMessage.id!;
    }

    // 2. 使用本地生成的 ID
    if (localId != null) {
      return localId;
    }

    // 3. 最后方案：基于时间戳生成
    return DateTime.now().millisecondsSinceEpoch.toString();
  }

  /// 检查是否为重复消息
  static bool isDuplicate(String messageId, Set<String> processedIds) {
    if (processedIds.contains(messageId)) {
      return true;
    }
    processedIds.add(messageId);

    // 限制大小，避免内存泄漏
    if (processedIds.length > 10000) {
      final toRemove = processedIds.take(5000).toList();
      processedIds.removeAll(toRemove);
    }

    return false;
  }
}
```

---

## 5. 时间戳处理规范

### 5.1 问题场景

| 场景 | 时间来源 | 处理方式 |
|------|----------|----------|
| 实时消息 | 本地时间 | DateTime.now() |
| MAM 历史消息 | 存档时间 | 使用存档中的时间 |
| Carbon 消息 | 原始发送时间 | 使用原始时间 |
| 延迟投递 | `<delay>` 元素 | 解析 delay stamp |

### 5.2 时间戳规范

```dart
class TimestampStrategy {
  /// 解析消息时间戳
  static DateTime resolveTimestamp(Message whixpMessage) {
    // 1. 优先使用 Delayed Delivery 时间（XEP-0203）
    final delay = whixpMessage.get<DelayInformation>().firstOrNull;
    if (delay != null && delay.stamp != null) {
      return delay.stamp!;
    }

    // 2. 默认使用本地时间
    return DateTime.now();
  }

  /// 存储格式：毫秒时间戳（避免时区问题）
  static int toStorageFormat(DateTime dateTime) {
    return dateTime.millisecondsSinceEpoch;
  }

  /// 从存储格式恢复
  static DateTime fromStorageFormat(int timestamp) {
    return DateTime.fromMillisecondsSinceEpoch(timestamp);
  }
}
```

---

## 6. 消息类型判断优先级

### 6.1 Parser 判断顺序（重要！）

```dart
ParsedXmppStanza _parseMessage(Message message) {
  // ⚠️ 顺序很重要，不能改变！

  // 1. Carbon 消息（包装层，需要先拆包）
  if (_isCarbonMessage(message)) {
    return _parseCarbonMessage(message);
  }

  // 2. MAM 结果（包装层）
  if (_isMAMResult(message)) {
    return _parseMAMResult(message);
  }

  // 3. 错误消息（type='error'）
  if (message.type == 'error') {
    return _parseErrorMessage(message);
  }

  // 4. 群组邀请（特殊结构）
  if (_hasGroupInvitation(message)) {
    return _parseGroupInvitation(message);
  }

  // 5. 消息回执（只有回执标签，无 body）
  if (_isReceiptOnly(message)) {
    return _parseReceipt(message);
  }

  // 6. 消息编辑/撤回（有 replace 标签）
  if (_hasCorrection(message)) {
    return _parseCorrection(message);
  }

  // 7. 聊天状态（无 body，只有状态标签）
  if (_isChatStateOnly(message)) {
    return _parseChatState(message);
  }

  // 8. 普通聊天消息
  if (message.body != null && message.body!.isNotEmpty) {
    if (message.type == 'groupchat') {
      return _parseGroupChatMessage(message);
    } else {
      return _parseDirectChatMessage(message);
    }
  }

  // 9. 未知/空消息
  return UnknownStanza(message);
}
```

---

## 7. 关键字段对照表

| 层级 | 字段 | 来源 | 格式/类型 | 用途 |
|------|------|------|-----------|------|
| **whixp** | `message.from` | 服务器 | fullJid | 消息来源 |
| **whixp** | `message.to` | 服务器 | fullJid/bareJid | 消息目标 |
| **whixp** | `message.id` | 服务器/客户端 | String | 消息标识 |
| **whixp** | `message.type` | 服务器 | chat/groupchat/error | 消息类型 |
| **whixp** | `message.body` | 服务器 | String | 消息内容 |
| | | | | |
| **Parser** | `fromJid` | 提取 | fullJid | 保留完整信息 |
| **Parser** | `toJid` | 提取 | bareJid | 统一格式 |
| **Parser** | `conversationJid` | ⭐ **计算** | bareJid | 会话标识（关键） |
| **Parser** | `isSentByMe` | ⭐ **计算** | bool | 发送方向 |
| **Parser** | `senderNickname` | 提取(群聊) | String | 群消息发送者 |
| **Parser** | `timestamp` | 解析 | DateTime | 消息时间 |
| | | | | |
| **Database** | `id` | 透传 | String (PK) | 主键 |
| **Database** | `conversationJid` | ⭐ **透传** | bareJid (Index) | 查询会话 |
| **Database** | `timestamp` | 转换 | Int (ms) | 排序 |
| **Database** | `status` | 业务逻辑 | String/Enum | 消息状态 |

---

## 8. 数据流示例

### 8.1 收到单聊消息

```
1. XMPP Server → whixp
   <message from="bob@server.com/mobile" to="alice@server.com" id="msg123">
     <body>Hello</body>
   </message>

2. whixp → DataSource
   Message {
     from: "bob@server.com/mobile" (fullJid),
     to: "alice@server.com" (bareJid),
     id: "msg123",
     body: "Hello"
   }

3. DataSource → Pipeline (原样转发)

4. Pipeline → Parser
   ChatMessageStanza {
     id: "msg123",
     fromJid: "bob@server.com/mobile",  // fullJid（保留）
     toJid: "alice@server.com",          // bareJid
     conversationJid: "bob@server.com",  // ⭐ bareJid（计算得出）
     body: "Hello",
     isSentByMe: false,                  // ⭐ 计算得出
     timestamp: DateTime.now(),
   }

5. Parser → Processor
   ProcessingResult {
     events: [
       MessageReceived(message),
       ConversationUpdated("bob@server.com"),
     ],
     actions: [
       SaveMessage(message),
       UpdateConversation("bob@server.com", "Hello", timestamp),
       IncrementUnread("bob@server.com"),
     ]
   }

6. Processor → Database (事务)
   BEGIN TRANSACTION;
   INSERT INTO messages (...) VALUES (...);
   UPDATE conversations SET lastMessageBody = 'Hello' WHERE jid = 'bob@server.com';
   UPDATE conversations SET unreadCount = unreadCount + 1 WHERE jid = 'bob@server.com';
   COMMIT;

7. Database → Provider
   watchByConversation("bob@server.com") Stream 触发
   conversationsDao.watchAll() Stream 触发

8. Provider → UI
   State 更新，Widget 自动重建
```

### 8.2 收到群聊消息

```
1. XMPP Server → whixp
   <message from="room@conference.server/bob" to="alice@server.com" type="groupchat">
     <body>Hi everyone</body>
   </message>

2. Parser 处理
   ChatMessageStanza {
     id: "...",
     fromJid: "room@conference.server/bob",     // fullJid（含 nickname）
     toJid: "alice@server.com",
     conversationJid: "room@conference.server",  // ⭐ 群组 bareJid
     body: "Hi everyone",
     senderNickname: "bob",                      // ⭐ 从 resource 提取
     isSentByMe: (bob == myNickname),            // ⭐ 比较昵称
     type: MessageType.groupchat,
   }

3. Database 存储
   conversationJid = "room@conference.server"  // 群组标识
   senderNickname = "bob"                       // 用于 UI 显示
```

### 8.3 发送消息（自己发出）

```
1. UI → Provider
   sendMessage("bob@server.com", "Hi Bob")

2. Provider → Repository → DataSource
   生成本地消息 ID: "local-uuid-xxx"
   发送到 XMPP Server

3. 同时保存到数据库（乐观更新）
   SaveMessage(message, status: 'sending')

4. 服务器回传（或 Carbon）
   Message {
     from: "alice@server.com/desktop",  // 自己的 fullJid
     to: "bob@server.com",
     id: "server-assigned-id" or "local-uuid-xxx",
     body: "Hi Bob"
   }

5. Parser 处理
   ChatMessageStanza {
     conversationJid: "bob@server.com",  // 发送给对方，对方是会话标识
     isSentByMe: true,                   // from == currentUser
   }

6. Processor 处理
   // 如果消息 ID 已存在（乐观更新），更新状态
   // 如果不存在，插入新消息
   InsertOrUpdateMessage(message, status: 'sent')
```

---

## 9. 完整数据流图

```
┌─────────────────────────────────────────────────────────────────┐
│                         XMPP Server                              │
│                    (XML over WebSocket)                          │
└─────────────────────────────────────────────────────────────────┘
                              │
                    XML String (网络传输)
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│                         whixp Library                            │
│  ┌─────────────────────────────────────────────────────────┐    │
│  │  XML → Dart Object (自动解析)                           │    │
│  │  输出: Message / Presence / IQ                          │    │
│  │  字段: from(fullJid), to, id, body, type, ...          │    │
│  └─────────────────────────────────────────────────────────┘    │
└─────────────────────────────────────────────────────────────────┘
                              │
                    whixp Object (内存)
                              │
                    字段: fullJid, nullable
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│                    XmppDataSource (精简版)                       │
│  ┌─────────────────────────────────────────────────────────┐    │
│  │  职责:                                                  │    │
│  │    ✅ 注册 whixp 事件回调                               │    │
│  │    ✅ 转发原始 Object 到 Pipeline                       │    │
│  │    ❌ 不解析消息内容                                    │    │
│  │    ❌ 不判断消息类型                                    │    │
│  │    ❌ 不存储任何数据                                    │    │
│  │                                                         │    │
│  │  代码量: ~500-800 行 (现在 3552 行)                     │    │
│  └─────────────────────────────────────────────────────────┘    │
└─────────────────────────────────────────────────────────────────┘
                              │
                    whixp Object (原样转发)
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│                    Stanza Parser                                 │
│  ┌─────────────────────────────────────────────────────────┐    │
│  │  职责:                                                  │    │
│  │    ✅ 类型判断（按优先级顺序）                          │    │
│  │    ✅ 字段提取（from, to, body, ...）                   │    │
│  │    ✅ JID 标准化（fullJid → bareJid）                   │    │
│  │    ✅ 计算 conversationJid（核心！）                    │    │
│  │    ✅ 计算 isSentByMe                                   │    │
│  │    ✅ 时间戳解析（Delayed Delivery）                    │    │
│  │    ✅ 消息 ID 处理                                      │    │
│  │                                                         │    │
│  │  输出: ParsedXmppStanza (领域对象)                      │    │
│  │  字段: bareJid, typed, validated                        │    │
│  └─────────────────────────────────────────────────────────┘    │
└─────────────────────────────────────────────────────────────────┘
                              │
                    ParsedXmppStanza
                              │
                    字段: bareJid, 类型化, 已验证
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│                    Message Pipeline                              │
│  ┌─────────────────────────────────────────────────────────┐    │
│  │  Stage 1: Filter (过滤)                                 │    │
│  │    - 空消息过滤                                         │    │
│  │    - 重复消息过滤（基于 ID）                            │    │
│  │    - 垃圾消息过滤（可选）                               │    │
│  │                                                         │    │
│  │  Stage 2: Transform (转换)                              │    │
│  │    - 文件 URL 提取                                      │    │
│  │    - 回复信息填充                                       │    │
│  │    - @提及检测                                          │    │
│  │                                                         │    │
│  │  Stage 3: Dispatch (分发)                               │    │
│  │    - 根据 category 分发到 Processor                     │    │
│  └─────────────────────────────────────────────────────────┘    │
└─────────────────────────────────────────────────────────────────┘
                              │
                    ParsedXmppStanza (已验证, 已转换)
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│                    Processor Registry                            │
│  ┌─────────────────────────────────────────────────────────┐    │
│  │  Map<XmppMessageCategory, MessageProcessor>              │    │
│  │                                                         │    │
│  │  ChatMessageProcessor:                                  │    │
│  │    输入: ChatMessageStanza                              │    │
│  │    输出: ProcessingResult {                             │    │
│  │      events: [MessageReceived, ConversationUpdated],    │    │
│  │      actions: [SaveMessage, UpdateConv, IncUnread],     │    │
│  │    }                                                    │    │
│  │                                                         │    │
│  │  ReceiptProcessor:                                      │    │
│  │    输入: ReceiptStanza                                  │    │
│  │    输出: ProcessingResult {                             │    │
│  │      events: [MessageStatusUpdated],                    │    │
│  │      actions: [UpdateMessageStatus],                    │    │
│  │    }                                                    │    │
│  │                                                         │    │
│  │  ... 其他 Processors                                    │    │
│  └─────────────────────────────────────────────────────────┘    │
└─────────────────────────────────────────────────────────────────┘
                              │
                    ProcessingResult
                              │
                    包含: events + persistenceActions
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│                    Persistence Queue                             │
│  ┌─────────────────────────────────────────────────────────┐    │
│  │  职责:                                                  │    │
│  │    ✅ 事务性执行所有 actions                            │    │
│  │    ✅ 失败重试                                          │    │
│  │    ✅ 成功后发送 events                                 │    │
│  │                                                         │    │
│  │  执行顺序:                                              │    │
│  │    1. database.transaction() {                         │    │
│  │         for (action in actions) {                       │    │
│  │           action.execute(database)                      │    │
│  │         }                                              │    │
│  │       }                                                 │    │
│  │    2. if (success) {                                    │    │
│  │         for (event in events) {                         │    │
│  │           eventBus.emit(event)                          │    │
│  │         }                                              │    │
│  │       }                                                 │    │
│  │                                                         │    │
│  │  ⚠️ 先持久化，后发事件（确保数据一致性）               │    │
│  └─────────────────────────────────────────────────────────┘    │
└─────────────────────────────────────────────────────────────────┘
                              │
                    ┌─────────┴─────────┐
                    │                   │
            Database Updated      EventBus Events
                    │                   │
                    ▼                   ▼
┌─────────────────────────┐ ┌─────────────────────────┐
│    Database (SQLite)    │ │      EventBus           │
│                         │ │                         │
│  Tables:                │ │  Events:                │
│  - messages             │ │  - MessageReceived      │
│    ├ id (PK)           │ │  - MessageStatusUpdated │
│    ├ conversationJid   │ │  - MessageEdited        │
│    ├ (bareJid, Index)  │ │  - MessageRetracted     │
│    ├ timestamp (Int)   │ │  - ConversationUpdated  │
│    └ status            │ │  - PresenceChanged      │
│                         │ │  - ChatStateChanged     │
│  - conversations        │ │  - InvitationReceived   │
│    ├ jid (bareJid, PK) │ │                         │
│    ├ lastMessageBody   │ │                         │
│    └ unreadCount       │ │                         │
│                         │ │                         │
│  Reactive Queries:      │ │  Subscription:          │
│  - watchAll()           │ │  - on<T>() → Stream<T> │
│  - watchByConv(jid)     │ │                         │
└─────────────────────────┘ └─────────────────────────┘
            │                           │
            │                           │
    Stream<List<T>>              Stream<Event>
            │                           │
            └───────────┬───────────────┘
                        ▼
┌─────────────────────────────────────────────────────────────────┐
│                         Providers                                │
│  ┌─────────────────────────────────────────────────────────┐    │
│  │  数据来源: 主要监听数据库 Stream (Reactive)             │    │
│  │                                                         │    │
│  │  ConversationListProvider:                              │    │
│  │    - database.conversationsDao.watchAll()               │    │
│  │    - eventBus.on<ConversationUpdated>() (补充逻辑)      │    │
│  │                                                         │    │
│  │  MessageProvider(conversationJid):                      │    │
│  │    - database.messagesDao.watchByConversation(jid)      │    │
│  │    - eventBus.on<MessageReceived>() (滚动到底部等)      │    │
│  │                                                         │    │
│  │  ContactProvider:                                       │    │
│  │    - database.contactsDao.watchAll()                    │    │
│  │    - 内存缓存在线状态（简单策略）                       │    │
│  │                                                         │    │
│  │  ⚠️ 数据库驱动，EventBus 辅助                          │    │
│  └─────────────────────────────────────────────────────────┘    │
└─────────────────────────────────────────────────────────────────┘
                              │
                    State<T> 更新
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│                           UI Layer                               │
│  ┌─────────────────────────────────────────────────────────┐    │
│  │  ConsumerWidget:                                        │    │
│  │    ref.watch(provider) → 自动重建                       │    │
│  │                                                         │    │
│  │  数据流向:                                              │    │
│  │    Database → Provider State → Widget                   │    │
│  │                                                         │    │
│  │  ⚠️ UI 不直接访问数据库，通过 Provider 间接获取        │    │
│  └─────────────────────────────────────────────────────────┘    │
└─────────────────────────────────────────────────────────────────┘
```

---

## 10. 实现检查清单

### 10.1 JID 处理检查
- [ ] 所有 conversationJid 使用 bareJid
- [ ] 数据库索引基于 conversationJid (bareJid)
- [ ] 群消息正确提取 senderNickname
- [ ] isSentByMe 计算逻辑正确（单聊 vs 群聊）

### 10.2 消息 ID 检查
- [ ] 发送时生成本地 ID
- [ ] 接收时优先使用服务器 ID
- [ ] 重复消息正确去重
- [ ] Carbon 消息 ID 一致性

### 10.3 时间戳检查
- [ ] 使用毫秒级整数存储
- [ ] 正确解析 Delayed Delivery
- [ ] 排序基于 timestamp 字段

### 10.4 类型判断检查
- [ ] Parser 判断顺序正确
- [ ] 所有消息类型都有对应 Parser
- [ ] 未知类型有兜底处理

---

## 修订历史

| 日期 | 版本 | 描述 |
|------|------|------|
| 2025-11-17 | 1.0 | 初稿，数据流图和字段规范 |
