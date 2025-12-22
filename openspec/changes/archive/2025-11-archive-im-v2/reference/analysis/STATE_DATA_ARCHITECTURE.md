# 状态与数据架构设计

> **文档状态**: ✅ 设计完成
> **创建时间**: 2025-11-20
> **相关文档**: UI_PRESENTATION_DESIGN.md, MESSAGE_FLOW_ARCHITECTURE.md

---

## 1. 核心理念

### 1.1 双数据源策略

```
┌─────────────────────────────────────────────────────────┐
│                   数据源分类                             │
├─────────────────────────────────────────────────────────┤
│                                                          │
│  ┌──────────────────┐          ┌──────────────────┐    │
│  │  EventBus        │          │  Drift Database  │    │
│  │  (瞬时事件)      │          │  (持久化数据)    │    │
│  ├──────────────────┤          ├──────────────────┤    │
│  │ • 事件即逝       │          │ • SQLite 存储    │    │
│  │ • 触发副作用     │          │ • 自动推送变化   │    │
│  │ • 实时反馈       │          │ • UI 主数据源    │    │
│  │                  │          │                  │    │
│  │ 示例:            │          │ 示例:            │    │
│  │ - 打字状态       │          │ - 消息列表       │    │
│  │ - 在线状态       │          │ - 会话列表       │    │
│  │ - 连接状态       │          │ - 联系人列表     │    │
│  │ - 系统通知       │          │ - 用户资料       │    │
│  └──────────────────┘          └──────────────────┘    │
│            │                            │               │
│            └────────────┬───────────────┘               │
│                         ▼                               │
│              ┌──────────────────┐                       │
│              │  Provider 聚合   │                       │
│              │                  │                       │
│              │ • listen EventBus│                       │
│              │ • watch Drift    │                       │
│              │ • 统一暴露给 UI  │                       │
│              └──────────────────┘                       │
└─────────────────────────────────────────────────────────┘
```

### 1.2 选择决策树

```
数据需要持久化吗？
├─ 是 → 使用 Drift Database
│      └─ Provider 通过 watch() 暴露流
│
└─ 否 → 需要触发副作用吗？
       ├─ 是 → 使用 EventBus
       │      └─ Provider listen 事件，执行副作用
       │
       └─ 否 → 使用 Provider 内部状态
              └─ Riverpod state 字段
```

**示例**:

| 数据类型 | 持久化 | 副作用 | 使用方案 |
|---------|-------|-------|---------|
| 消息列表 | ✅ | ❌ | Drift watch |
| 新消息通知 | ❌ | ✅ | EventBus + 通知 |
| 打字状态 | ❌ | ❌ | Provider state |
| 连接状态 | ❌ | ✅ | EventBus + UI 提示 |
| 未读数 | ✅ | ❌ | Drift watch (计算属性) |

---

## 2. EventBus 事件分类

### 2.1 事件类型

```dart
// ============ 连接相关 ============
class ConnectionStateChanged extends ImEvent {
  final ConnectionState state;
  final String? errorMessage;
  final int? reconnectAttempt;
  final int? maxAttempts;
}

// ============ 消息相关 ============
class NewMessageReceived extends ImEvent {
  final ImMessage message;
}

class MessageStatusUpdated extends ImEvent {
  final String messageId;
  final MessageStatus newStatus;
}

class MessageDeleted extends ImEvent {
  final String messageId;
}

// ============ 瞬时状态相关 ============
class ChatStateChanged extends ImEvent {
  final String from;          // 对方 JID
  final String state;         // composing, paused, active
  final DateTime timestamp;
}

class PresenceChanged extends ImEvent {
  final String from;
  final String show;          // available, away, dnd
  final String? status;       // 自定义状态消息
  final int? priority;
}

// ============ 系统相关 ============
class SystemError extends ImEvent {
  final String source;
  final Object error;
  final ErrorSeverity severity;
  final bool recoverable;
}

class SystemNotification extends ImEvent {
  final String title;
  final String body;
  final NotificationType type;
}
```

### 2.2 事件生命周期

```
事件产生
    ↓
EventBus.emit()
    ↓
┌─────────────────────┐
│ 所有订阅者立即收到  │
│ (StreamController)  │
└─────────────────────┘
    ↓
┌─────────────────────┐
│ Provider listen 处理│
│ • 更新内部状态      │
│ • 触发副作用        │
│ • 记录日志          │
└─────────────────────┘
    ↓
事件丢弃（不持久化）
```

**关键特性**:
- **即时性**: 订阅者立即收到，无延迟
- **瞬时性**: 事件不存储，错过就错过
- **广播性**: 多个订阅者可同时收到
- **隔离性**: 事件之间互不影响

### 2.3 EventBus 使用规范

#### ✅ 应该使用 EventBus

1. **触发 UI 副作用**
   ```dart
   eventBus.on<NewMessageReceived>().listen((event) {
     showNotification(event.message); // 桌面通知
     playSound('new_message.mp3');   // 提示音
   });
   ```

2. **实时状态更新**（不需要持久化）
   ```dart
   eventBus.on<ChatStateChanged>().listen((event) {
     if (event.state == 'composing') {
       showTypingIndicator(event.from);
     }
   });
   ```

3. **跨模块通知**
   ```dart
   eventBus.on<SystemError>().listen((event) {
     logger.error(event.source, event.error);
     if (event.severity == ErrorSeverity.critical) {
       showErrorDialog(event.error);
     }
   });
   ```

#### ❌ 不应该使用 EventBus

1. **存储数据**（应使用 Drift）
   ```dart
   // ❌ 错误
   eventBus.on<NewMessageReceived>().listen((event) {
     _messages.add(event.message); // 状态泄漏
   });

   // ✅ 正确
   // InboundPipeline 已写入 DB，Provider watch DB 即可
   ```

2. **同步数据**（应使用 Drift watch）
   ```dart
   // ❌ 错误
   eventBus.on<MessageStatusUpdated>().listen((event) {
     final index = _messages.indexWhere((m) => m.id == event.messageId);
     _messages[index] = _messages[index].copyWith(status: event.newStatus);
   });

   // ✅ 正确
   // InboundPipeline 已更新 DB，Drift watch 自动推送新数据
   ```

3. **业务逻辑**（应在 Processor 或 UseCase）
   ```dart
   // ❌ 错误
   eventBus.on<NewMessageReceived>().listen((event) {
     if (event.message.body.contains('@all')) {
       // 复杂业务逻辑
     }
   });

   // ✅ 正确
   // 在 MessageProcessor 中处理
   ```

---

## 3. Drift Database 设计

### 3.1 表结构

```dart
// ============ 消息表 ============
@DataClassName('MessageEntity')
class Messages extends Table {
  TextColumn get id => text()();
  TextColumn get fromJid => text()();
  TextColumn get toJid => text()();
  TextColumn get body => text()();
  DateTimeColumn get timestamp => dateTime()();
  TextColumn get type => text()(); // chat, groupchat
  BoolColumn get isSentByMe => boolean()();
  IntColumn get status => intEnum<MessageStatus>()(); // sending, sent, delivered, read

  // 扩展字段
  TextColumn get replyToId => text().nullable()();
  TextColumn get mediaUrl => text().nullable()();
  TextColumn get mediaType => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

// ============ 会话表 ============
@DataClassName('ConversationEntity')
class Conversations extends Table {
  TextColumn get jid => text()();
  TextColumn get displayName => text()();
  TextColumn get avatarUrl => text().nullable()();
  TextColumn get lastMessageBody => text().nullable()();
  DateTimeColumn get lastMessageTime => dateTime().nullable()();
  IntColumn get unreadCount => integer().withDefault(const Constant(0))();
  BoolColumn get isPinned => boolean().withDefault(const Constant(false))();
  BoolColumn get isMuted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {jid};
}

// ============ 联系人表 ============
@DataClassName('ContactEntity')
class Contacts extends Table {
  TextColumn get jid => text()();
  TextColumn get name => text()();
  TextColumn get avatarUrl => text().nullable()();
  TextColumn get subscription => text()(); // none, to, from, both
  BoolColumn get isBlocked => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {jid};
}
```

### 3.2 DAO 查询

```dart
@DriftAccessor(tables: [Messages, Conversations])
class MessageDao extends DatabaseAccessor<ImDatabase> with _$MessageDaoMixin {
  MessageDao(ImDatabase db) : super(db);

  // ========== 查询方法 ==========

  /// 监听单个会话的消息列表（按时间倒序）
  Stream<List<ImMessage>> watchConversationMessages(
    String conversationJid, {
    int limit = 50,
  }) {
    return (select(messages)
          ..where((m) =>
              (m.fromJid.equals(conversationJid) |
               m.toJid.equals(conversationJid)))
          ..orderBy([(m) => OrderingTerm.desc(m.timestamp)])
          ..limit(limit))
        .watch()
        .map((rows) => rows.map(_toImMessage).toList());
  }

  /// 监听会话列表（按最后消息时间排序）
  Stream<List<ImConversation>> watchConversations() {
    return (select(conversations)
          ..orderBy([
            (c) => OrderingTerm.desc(c.isPinned),
            (c) => OrderingTerm.desc(c.lastMessageTime),
          ]))
        .watch()
        .map((rows) => rows.map(_toImConversation).toList());
  }

  /// 监听未读总数
  Stream<int> watchTotalUnreadCount() {
    final query = selectOnly(conversations)
      ..addColumns([conversations.unreadCount.sum()]);
    return query.watchSingle().map((row) => row.read(conversations.unreadCount.sum()) ?? 0);
  }

  // ========== 写入方法 ==========

  /// 插入或更新消息
  Future<void> insertOrUpdateMessage(ImMessage message) {
    return into(messages).insertOnConflictUpdate(_toCompanion(message));
  }

  /// 更新消息状态
  Future<void> updateMessageStatus(String messageId, MessageStatus status) {
    return (update(messages)..where((m) => m.id.equals(messageId)))
        .write(MessagesCompanion(status: Value(status)));
  }

  /// 标记会话已读
  Future<void> markConversationAsRead(String conversationJid) async {
    // 1. 更新消息状态
    await (update(messages)
          ..where((m) =>
              m.toJid.equals(conversationJid) &
              m.isSentByMe.equals(false) &
              m.status.isNotValue(MessageStatus.read.index)))
        .write(MessagesCompanion(status: Value(MessageStatus.read)));

    // 2. 重置未读数
    await (update(conversations)..where((c) => c.jid.equals(conversationJid)))
        .write(ConversationsCompanion(unreadCount: const Value(0)));
  }

  // ========== 删除方法 ==========

  /// 删除单条消息
  Future<void> deleteMessage(String messageId) {
    return (delete(messages)..where((m) => m.id.equals(messageId))).go();
  }

  /// 清空会话消息
  Future<void> clearConversation(String conversationJid) {
    return (delete(messages)
          ..where((m) =>
              m.fromJid.equals(conversationJid) |
              m.toJid.equals(conversationJid)))
        .go();
  }
}
```

### 3.3 Drift Watch 特性

**自动推送**:
```dart
// 初次 watch
final stream = db.messageDao.watchConversationMessages('alice@server');

// 任何 insert/update/delete 都会触发新数据推送
await db.messageDao.insertMessage(newMessage); // ← stream 自动推送新列表
await db.messageDao.updateMessageStatus(id, MessageStatus.read); // ← 再次推送
```

**智能缓存**:
```dart
// 相同查询共享结果
final stream1 = db.messageDao.watchConversationMessages('alice@server');
final stream2 = db.messageDao.watchConversationMessages('alice@server');
// ↑ 底层只执行一次 SQL，多个监听者共享结果
```

**事务支持**:
```dart
await db.transaction(() async {
  await db.messageDao.insertMessage(msg1);
  await db.messageDao.insertMessage(msg2);
  await db.conversationDao.updateLastMessage(jid, msg2);
  // ↑ 三个操作作为一个事务，watch 只推送一次
});
```

---

## 4. Provider 状态管理

### 4.1 Provider 类型选择

```
需要保持长期存活吗？
├─ 是 → @Riverpod(keepAlive: true)
│      示例: Database, EventBus, DataSource
│
└─ 否 → 需要按参数区分实例吗？
       ├─ 是 → @riverpod (Family Provider)
       │      示例: MessagesNotifier(conversationJid)
       │
       └─ 否 → @riverpod (AutoDispose Provider)
              示例: ConnectionNotifier, TransientStateNotifier
```

### 4.2 Provider 生命周期

```dart
// ============ keepAlive: true (单例) ============
@Riverpod(keepAlive: true)
ImDatabase imDatabase(ImDatabaseRef ref) => ImDatabase();
// 特点：
// - 创建后永不销毁
// - 全局共享单一实例
// - 适用于 Database, EventBus, Config

// ============ AutoDispose (自动释放) ============
@riverpod
class ConnectionNotifier extends _$ConnectionNotifier {
  StreamSubscription<ConnectionStateChanged>? _subscription;

  @override
  ConnectionState build() {
    ref.onDispose(() {
      _subscription?.cancel(); // 自动清理
    });

    _subscription = eventBus.on<ConnectionStateChanged>().listen(...);
    return ConnectionState.disconnected;
  }
}
// 特点：
// - 无监听者时自动释放
// - 再次访问时重新创建
// - 适用于 UI 相关状态

// ============ Family (按参数区分) ============
@riverpod
class MessagesNotifier extends _$MessagesNotifier {
  @override
  Stream<List<ImMessage>> build(String conversationJid) {
    // 每个 conversationJid 创建独立实例
    return db.messageDao.watchConversationMessages(conversationJid);
  }
}
// 特点：
// - 根据参数创建不同实例
// - 参数相同则共享实例
// - 适用于列表、详情页
```

### 4.3 Provider 订阅模式

#### 模式 1: 纯 Drift Watch（只读数据）

```dart
@riverpod
class MessagesNotifier extends _$MessagesNotifier {
  @override
  Stream<List<ImMessage>> build(String conversationJid) {
    // 仅返回 Drift watch 流，无 EventBus 订阅
    final db = ref.watch(imDatabaseProvider);
    return db.messageDao.watchConversationMessages(conversationJid);
  }
}
```

**适用场景**:
- UI 只需要展示数据
- 无副作用（通知、提示音）
- 数据已由 InboundPipeline 写入 DB

#### 模式 2: EventBus + Drift Watch（读 + 副作用）

```dart
@riverpod
class MessagesNotifier extends _$MessagesNotifier {
  StreamSubscription<NewMessageReceived>? _subscription;

  @override
  Stream<List<ImMessage>> build(String conversationJid) {
    ref.onDispose(() => _subscription?.cancel());

    final eventBus = ref.watch(eventBusProvider);
    _subscription = eventBus.on<NewMessageReceived>().listen((event) {
      if (event.message.conversationJid == conversationJid) {
        // 副作用：通知、提示音、震动
        _showNotification(event.message);
      }
    });

    // 主数据源：Drift watch
    final db = ref.watch(imDatabaseProvider);
    return db.messageDao.watchConversationMessages(conversationJid);
  }
}
```

**适用场景**:
- 需要在新数据到达时触发副作用
- 数据源仍是 Drift（EventBus 只触发副作用）

#### 模式 3: 纯 EventBus（瞬时状态）

```dart
@riverpod
class TransientStateNotifier extends _$TransientStateNotifier {
  StreamSubscription<ChatStateChanged>? _subscription;

  @override
  TransientState build() {
    ref.onDispose(() => _subscription?.cancel());

    final eventBus = ref.watch(eventBusProvider);
    _subscription = eventBus.on<ChatStateChanged>().listen((event) {
      // 直接更新 state
      state = state.copyWith(
        typingUsers: {...state.typingUsers, event.from: event.state},
      );
    });

    return const TransientState();
  }
}
```

**适用场景**:
- 不需要持久化的瞬时状态
- 数据源完全来自 EventBus

---

## 5. 完整数据流示例

### 5.1 接收新消息

```
Step 1: Whixp 收到消息
━━━━━━━━━━━━━━━━━━━━━━━
Whixp Library
  ↓ Message event
XmppDataSourceSlim._handleMessage()
  ↓ toXML()
InboundPipeline.ingestMessage(XMLBase)

Step 2: Pipeline 处理
━━━━━━━━━━━━━━━━━━━━━━━
MessageParser.parse()
  ↓ ParsedMessage
MessageProcessor.process()
  ↓ ImMessage (Entity)

Step 3: 持久化 + 事件
━━━━━━━━━━━━━━━━━━━━━━━
PersistenceQueue.enqueue()
  ↓ 写入 Drift DB
EventBus.emit(NewMessageReceived)

Step 4a: Drift Watch 路径
━━━━━━━━━━━━━━━━━━━━━━━
Drift DB 变化
  ↓ watch() 自动推送
Provider (Stream<List<ImMessage>>)
  ↓ ref.watch()
UI 自动重建

Step 4b: EventBus 路径
━━━━━━━━━━━━━━━━━━━━━━━
EventBus.emit(NewMessageReceived)
  ↓ on<T>().listen()
Provider 收到事件
  ↓ 执行副作用
showNotification() / playSound()
```

### 5.2 发送消息

```
Step 1: UI 触发
━━━━━━━━━━━━━━━━━━━━━━━
ChatDetailPage.onSendPressed()
  ↓
ref.read(messagesNotifierProvider.notifier).sendMessage()

Step 2: Provider 调用 DataSource
━━━━━━━━━━━━━━━━━━━━━━━
MessagesNotifier.sendMessage()
  ↓
XmppDataSourceSlim.sendMessage()
  ↓ 返回 ImMessage (status: sending)

Step 3: 乐观更新
━━━━━━━━━━━━━━━━━━━━━━━
db.messageDao.insertMessage(message)
  ↓ Drift watch 自动推送
UI 立即显示"发送中"消息

Step 4: Whixp 发送
━━━━━━━━━━━━━━━━━━━━━━━
Whixp.sendMessage()
  ↓ XMPP 协议
XMPP Server

Step 5: 收到确认（Carbons 或回执）
━━━━━━━━━━━━━━━━━━━━━━━
InboundPipeline.ingestMessage() ← Carbons 副本
  ↓ 更新状态
db.messageDao.updateStatus(id, MessageStatus.sent)
  ↓ Drift watch 推送
UI 显示"已发送"（✓✓）
```

---

## 6. 性能优化

### 6.1 避免重复查询

```dart
// ❌ 错误：每次 build 都创建新的 watch
@override
Widget build(BuildContext context, WidgetRef ref) {
  final messages = ref.watch(imDatabaseProvider)
    .messageDao
    .watchConversationMessages(jid); // ← 重复 watch

  return StreamBuilder(stream: messages, ...);
}

// ✅ 正确：使用 Provider 缓存
@riverpod
Stream<List<ImMessage>> conversationMessages(
  ConversationMessagesRef ref,
  String jid,
) {
  final db = ref.watch(imDatabaseProvider);
  return db.messageDao.watchConversationMessages(jid);
}

@override
Widget build(BuildContext context, WidgetRef ref) {
  final messagesAsync = ref.watch(conversationMessagesProvider(jid));
  // ↑ Riverpod 自动缓存，相同 jid 只 watch 一次
}
```

### 6.2 分页加载

```dart
@riverpod
Stream<List<ImMessage>> conversationMessages(
  ConversationMessagesRef ref,
  String jid, {
  int page = 0,
  int pageSize = 50,
}) {
  final db = ref.watch(imDatabaseProvider);
  return db.messageDao.watchConversationMessages(
    jid,
    limit: pageSize,
    offset: page * pageSize,
  );
}
```

### 6.3 虚拟滚动

```dart
ListView.builder(
  itemCount: messages.length,
  itemBuilder: (context, index) {
    // 只构建可见区域的 Widget
    return MessageBubble(messages[index]);
  },
)
```

### 6.4 EventBus 订阅清理

```dart
@override
Stream<List<ImMessage>> build(String jid) {
  // ✅ 正确：使用 ref.onDispose 自动清理
  ref.onDispose(() {
    _subscription?.cancel();
  });

  _subscription = eventBus.on<NewMessageReceived>().listen(...);
  return db.messageDao.watchConversationMessages(jid);
}

// ❌ 错误：忘记取消订阅 → 内存泄漏
@override
Stream<List<ImMessage>> build(String jid) {
  eventBus.on<NewMessageReceived>().listen(...); // ← 泄漏
  return db.messageDao.watchConversationMessages(jid);
}
```

---

## 7. 测试策略

### 7.1 EventBus 单元测试

```dart
test('EventBus 应正确广播事件', () async {
  final eventBus = EventBus();
  final events = <NewMessageReceived>[];

  eventBus.on<NewMessageReceived>().listen(events.add);

  eventBus.emit(NewMessageReceived(mockMessage));
  await Future.delayed(const Duration(milliseconds: 10));

  expect(events, hasLength(1));
  expect(events.first.message, equals(mockMessage));
});
```

### 7.2 Drift Watch 测试

```dart
test('insertMessage 应触发 watch 更新', () async {
  final db = ImDatabase.forTest();
  final messagesStream = db.messageDao.watchConversationMessages('alice@server');

  final emittedLists = <List<ImMessage>>[];
  messagesStream.listen(emittedLists.add);

  // 插入消息
  await db.messageDao.insertMessage(mockMessage);
  await Future.delayed(const Duration(milliseconds: 50));

  expect(emittedLists, hasLength(2)); // 初始 [] + 插入后 [mockMessage]
  expect(emittedLists.last, contains(mockMessage));
});
```

### 7.3 Provider 集成测试

```dart
test('MessagesNotifier 应在收到新消息时更新', () async {
  final container = ProviderContainer(
    overrides: [
      imDatabaseProvider.overrideWithValue(mockDatabase),
      eventBusProvider.overrideWithValue(mockEventBus),
    ],
  );

  final messagesProvider = messagesNotifierProvider('alice@server');

  // 初始应为空
  final initial = await container.read(messagesProvider.future);
  expect(initial, isEmpty);

  // 插入消息
  await mockDatabase.messageDao.insertMessage(mockMessage);
  await Future.delayed(const Duration(milliseconds: 50));

  // 应自动更新
  final updated = await container.read(messagesProvider.future);
  expect(updated, contains(mockMessage));
});
```

---

## 8. 常见陷阱

### 8.1 状态泄漏

```dart
// ❌ 错误：在 Provider 中维护状态列表
class MessagesNotifier extends _$MessagesNotifier {
  final List<ImMessage> _messages = []; // ← 状态泄漏

  @override
  List<ImMessage> build(String jid) {
    eventBus.on<NewMessageReceived>().listen((event) {
      _messages.add(event.message); // ← 与 DB 不同步
    });
    return _messages;
  }
}

// ✅ 正确：使用 Drift watch 作为唯一数据源
class MessagesNotifier extends _$MessagesNotifier {
  @override
  Stream<List<ImMessage>> build(String jid) {
    return db.messageDao.watchConversationMessages(jid);
  }
}
```

### 8.2 忘记清理订阅

```dart
// ❌ 错误：订阅泄漏
@override
Stream<List<ImMessage>> build(String jid) {
  eventBus.on<NewMessageReceived>().listen((event) {
    showNotification(event.message);
  }); // ← 忘记取消

  return db.messageDao.watchConversationMessages(jid);
}

// ✅ 正确：使用 ref.onDispose
@override
Stream<List<ImMessage>> build(String jid) {
  StreamSubscription<NewMessageReceived>? sub;

  ref.onDispose(() => sub?.cancel());

  sub = eventBus.on<NewMessageReceived>().listen((event) {
    showNotification(event.message);
  });

  return db.messageDao.watchConversationMessages(jid);
}
```

### 8.3 滥用 EventBus

```dart
// ❌ 错误：使用 EventBus 传递数据
eventBus.on<NewMessageReceived>().listen((event) {
  state = [...state, event.message]; // ← 应使用 Drift watch
});

// ✅ 正确：EventBus 只触发副作用
eventBus.on<NewMessageReceived>().listen((event) {
  showNotification(event.message); // ← 副作用
  // 数据由 Drift watch 提供
});
```

---

## 9. 最佳实践总结

### ✅ 应该做的

1. **Drift watch 作为主数据源**
   - UI 展示的所有列表数据来自 Drift
   - Provider 返回 `Stream<List<T>>`

2. **EventBus 触发副作用**
   - 通知、提示音、震动
   - 日志记录
   - 跨模块通信

3. **使用 ref.onDispose 清理资源**
   - 取消 StreamSubscription
   - 关闭 Timer
   - 释放其他资源

4. **乐观更新 + 最终一致性**
   - 发送消息立即插入 DB（状态: sending）
   - 收到确认后更新状态
   - UI 始终展示 DB 数据

5. **Provider 缓存相同查询**
   - 使用 Family Provider 按参数区分
   - 避免在 UI 中直接 watch DB

### ❌ 不应该做的

1. **在 Provider 中维护状态列表**
   - 会与 DB 不同步
   - 内存泄漏风险

2. **使用 EventBus 传递数据**
   - 应持久化到 DB
   - 通过 Drift watch 获取

3. **忘记清理订阅**
   - 使用 ref.onDispose
   - 或使用 Riverpod 的 AutoDispose

4. **重复创建 watch**
   - 应通过 Provider 缓存
   - 相同查询共享结果

---

## 10. 总结

**核心原则**:
1. **Drift = 数据**, **EventBus = 事件**
2. **持久化 → Drift**, **瞬时 → EventBus**
3. **读取 → watch DB**, **写入 → DataSource → Pipeline → DB**
4. **Provider 聚合双数据源，统一暴露给 UI**

**数据流**:
- **下行**: Pipeline → DB/EventBus → Provider → UI
- **上行**: UI → Provider → DataSource → Whixp

**优势**:
- 清晰的职责分离
- 自动的数据同步
- 可靠的状态管理
- 可测试的架构

**下一步**: 实现基础 Providers，完成 UI 集成。
