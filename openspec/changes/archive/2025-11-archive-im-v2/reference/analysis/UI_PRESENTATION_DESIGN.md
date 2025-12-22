# UI-Provider-Pipeline 三层整合架构设计

> **文档状态**: ✅ 设计完成
> **创建时间**: 2025-11-20
> **相关文档**: PIPELINE_REFACTORING_2025_01.md, MESSAGE_FLOW_ARCHITECTURE.md

---

## 1. 架构全景图

```
┌─────────────────────────────────────────────────────────────────┐
│                         UI Layer (Flutter)                       │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐          │
│  │ ChatDetailPage│  │ConversationList│  │ContactList  │          │
│  └───────┬──────┘  └───────┬──────┘  └───────┬──────┘          │
│          │ watch           │ watch            │ watch            │
│          ▼                 ▼                  ▼                  │
└─────────────────────────────────────────────────────────────────┘
           │                 │                  │
           │                 │                  │  ┌──────────┐
           │                 │                  │  │UI Actions│
           │                 │                  │  └────┬─────┘
           ▼                 ▼                  ▼       │
┌─────────────────────────────────────────────────────────────────┐
│                    Provider Layer (Riverpod)                     │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐          │
│  │MessagesNotifier│ │ConversationsN│ │ConnectionN   │          │
│  │              │  │              │  │              │          │
│  │ • watch DB  │  │ • watch DB  │  │ • listen     │          │
│  │ • listen Bus│  │ • listen Bus│  │   EventBus   │          │
│  └───────┬──────┘  └───────┬──────┘  └───────┬──────┘          │
│          │                 │                  │                  │
└─────────────────────────────────────────────────────────────────┘
           │                 │                  │
           │ sendMessage()   │ markAsRead()     │ connect()
           ▼                 ▼                  ▼
┌─────────────────────────────────────────────────────────────────┐
│                    Domain Layer (UseCases)                       │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐          │
│  │SendMessageUC │  │MarkAsReadUC  │  │  ConnectUC   │          │
│  └───────┬──────┘  └───────┬──────┘  └───────┬──────┘          │
└──────────┼──────────────────┼──────────────────┼─────────────────┘
           │                  │                  │
           ▼                  ▼                  ▼
┌─────────────────────────────────────────────────────────────────┐
│                      Data Layer                                  │
│  ┌──────────────────────────────────────────────────────────┐   │
│  │              XmppDataSourceSlim                          │   │
│  │  ┌────────────────┐              ┌──────────────────┐   │   │
│  │  │OutboundPipeline│              │ InboundPipeline  │   │   │
│  │  │                │              │                  │   │   │
│  │  │ • sendMessage()│              │ • ingestMessage()│   │   │
│  │  │ • sendReceipt()│              │ • ingestPresence│   │   │
│  │  └────────┬───────┘              └────────┬─────────┘   │   │
│  └───────────┼──────────────────────────────┼──────────────┘   │
└──────────────┼──────────────────────────────┼──────────────────┘
               │                              │
               ▼                              ▼
      ┌────────────────┐            ┌──────────────────┐
      │  Whixp (XMPP)  │◄──────────►│   EventBus       │
      │  • send()      │            │   • emit()       │
      │  • receive()   │            │   • on<T>()      │
      └────────────────┘            └──────────────────┘
                                             │
                                             ▼
                                    ┌──────────────────┐
                                    │ PersistenceQueue │
                                    │  (Drift write)   │
                                    └──────────────────┘
```

---

## 2. 双向数据流

### 2.1 Inbound Flow（接收数据）

```
XMPP Server
    ↓
Whixp Library (stanza received)
    ↓
XmppDataSourceSlim._handleMessage()
    ↓
InboundPipeline.ingestMessage()
    ↓
┌─────────────────────┐
│ MessageParser.parse()│ → ParsedMessage
└─────────────────────┘
    ↓
┌──────────────────────┐
│MessageProcessor      │ → ImMessage (Entity)
│  .process()          │
└──────────────────────┘
    ↓
┌──────────────────────┐
│PersistenceQueue      │ → 写入 Drift DB
│  .enqueue()          │
└──────────────────────┘
    ↓
┌──────────────────────┐
│EventBus.emit()       │ → NewMessageReceived
└──────────────────────┘
    ↓
Provider Layer
    ↓
┌──────────────────────┐
│MessagesNotifier      │
│  • StreamSubscription│ ← listen EventBus
│  • Drift watch()     │ ← watch DB changes
└──────────────────────┘
    ↓ notifyListeners()
UI Layer
    ↓
┌──────────────────────┐
│ChatDetailPage        │
│  • ref.watch()       │ ← 自动重建 UI
└──────────────────────┘
```

**关键点**:
- **EventBus**: 传递瞬时事件（新消息通知、在线状态变化）
- **Drift watch**: 提供持久化数据流（消息列表、会话列表）
- **Provider**: 聚合两种数据源，统一暴露给 UI

### 2.2 Outbound Flow（发送数据）

```
UI Layer
    ↓
┌──────────────────────┐
│ChatDetailPage        │
│  onSendPressed()     │
└──────────────────────┘
    ↓
┌──────────────────────┐
│MessagesNotifier      │
│  .sendMessage()      │
└──────────────────────┘
    ↓
┌──────────────────────┐
│SendMessageUseCase    │ (可选，如果有复杂业务逻辑)
│  .execute()          │
└──────────────────────┘
    ↓
┌──────────────────────┐
│XmppDataSourceSlim    │
│  .sendMessage()      │
└──────────────────────┘
    ↓
┌──────────────────────┐
│OutboundPipeline      │ (目前直接调用 whixp.sendMessage)
│  (预留)              │
└──────────────────────┘
    ↓
Whixp.sendMessage()
    ↓
XMPP Server
```

**关键点**:
- UI 永远通过 Provider 发送动作，不直接访问 DataSource
- DataSource 返回的 `ImMessage` 包含客户端生成的 ID 和 `status: sending`
- Provider 立即将"发送中"的消息插入本地 DB（乐观更新）
- 收到服务器确认后更新状态为 `sent`

---

## 3. Provider 层设计详解

### 3.1 ConnectionNotifier（连接状态）

**职责**: 管理 XMPP 连接状态

```dart
@riverpod
class ConnectionNotifier extends _$ConnectionNotifier {
  StreamSubscription<ConnectionStateChanged>? _subscription;

  @override
  ConnectionState build() {
    ref.onDispose(() => _subscription?.cancel());

    // 监听 EventBus 的连接状态事件
    final eventBus = ref.watch(eventBusProvider);
    _subscription = eventBus.on<ConnectionStateChanged>().listen((event) {
      state = event.state;
    });

    // 初始状态
    return ConnectionState.disconnected;
  }

  Future<void> connect({
    required String jid,
    required String password,
    required String websocketUrl,
  }) async {
    final dataSource = ref.read(xmppDataSourceProvider);
    await dataSource.connect(
      jid: jid,
      password: password,
      websocketUrl: websocketUrl,
    );
  }

  Future<void> disconnect() async {
    final dataSource = ref.read(xmppDataSourceProvider);
    await dataSource.disconnect();
  }
}
```

**UI 使用**:
```dart
final connectionState = ref.watch(connectionNotifierProvider);

if (connectionState == ConnectionState.connecting) {
  return const CircularProgressIndicator();
}
```

### 3.2 MessagesNotifier（消息列表）

**职责**: 管理单个会话的消息列表

```dart
@riverpod
class MessagesNotifier extends _$MessagesNotifier {
  StreamSubscription<NewMessageReceived>? _newMsgSubscription;
  StreamSubscription<MessageStatusUpdated>? _statusSubscription;

  @override
  Stream<List<ImMessage>> build(String conversationJid) {
    ref.onDispose(() {
      _newMsgSubscription?.cancel();
      _statusSubscription?.cancel();
    });

    // 订阅 EventBus 事件
    final eventBus = ref.read(eventBusProvider);

    _newMsgSubscription = eventBus.on<NewMessageReceived>().listen((event) {
      if (event.message.conversationJid == conversationJid) {
        // 触发 UI 刷新（Drift watch 会自动更新）
        // 或者发送桌面通知等副作用
      }
    });

    _statusSubscription = eventBus.on<MessageStatusUpdated>().listen((event) {
      // 消息状态更新（发送中 → 已发送 → 已送达 → 已读）
    });

    // 返回 Drift watch 流
    final db = ref.watch(imDatabaseProvider);
    return db.messageDao.watchConversationMessages(conversationJid);
  }

  Future<void> sendMessage(String body, {String? replyToId}) async {
    final dataSource = ref.read(xmppDataSourceProvider);

    // 1. 调用 DataSource 发送（返回包含客户端 ID 的消息）
    final message = await dataSource.sendMessage(
      to: conversationJid,
      body: body,
      replyToId: replyToId,
    );

    // 2. 立即插入本地 DB（乐观更新）
    final db = ref.read(imDatabaseProvider);
    await db.messageDao.insertMessage(message);

    // 3. 等待 InboundPipeline 收到 Carbons 副本或回执更新状态
  }

  Future<void> markAsRead(String messageId) async {
    final dataSource = ref.read(xmppDataSourceProvider);

    // 1. 发送 XMPP 已读标记
    dataSource.sendDisplayed(to: conversationJid, messageId: messageId);

    // 2. 更新本地 DB
    final db = ref.read(imDatabaseProvider);
    await db.messageDao.markAsRead(messageId);
  }
}
```

**UI 使用**:
```dart
final messagesAsync = ref.watch(messagesNotifierProvider(conversationJid));

messagesAsync.when(
  data: (messages) => ListView.builder(
    itemCount: messages.length,
    itemBuilder: (context, index) => MessageBubble(messages[index]),
  ),
  loading: () => const CircularProgressIndicator(),
  error: (err, stack) => ErrorWidget(err),
);

// 发送消息
onSendPressed: () {
  ref.read(messagesNotifierProvider(conversationJid).notifier)
    .sendMessage(textController.text);
}
```

### 3.3 TransientStateNotifier（瞬时状态）

**职责**: 管理不需要持久化的瞬时状态（打字状态、在线状态）

```dart
@riverpod
class TransientStateNotifier extends _$TransientStateNotifier {
  StreamSubscription<ChatStateChanged>? _chatStateSubscription;
  StreamSubscription<PresenceChanged>? _presenceSubscription;

  @override
  TransientState build() {
    ref.onDispose(() {
      _chatStateSubscription?.cancel();
      _presenceSubscription?.cancel();
    });

    final eventBus = ref.read(eventBusProvider);

    // 监听打字状态
    _chatStateSubscription = eventBus.on<ChatStateChanged>().listen((event) {
      state = state.copyWith(
        typingUsers: {
          ...state.typingUsers,
          event.from: event.state,
        },
      );

      // 5 秒后自动清除（防止状态泄漏）
      Future.delayed(const Duration(seconds: 5), () {
        state = state.copyWith(
          typingUsers: {...state.typingUsers}..remove(event.from),
        );
      });
    });

    // 监听在线状态
    _presenceSubscription = eventBus.on<PresenceChanged>().listen((event) {
      state = state.copyWith(
        presences: {
          ...state.presences,
          event.from: event.show,
        },
      );
    });

    return const TransientState();
  }
}

class TransientState {
  final Map<String, String> typingUsers; // jid → state
  final Map<String, String> presences;   // jid → show

  const TransientState({
    this.typingUsers = const {},
    this.presences = const {},
  });

  TransientState copyWith({
    Map<String, String>? typingUsers,
    Map<String, String>? presences,
  }) {
    return TransientState(
      typingUsers: typingUsers ?? this.typingUsers,
      presences: presences ?? this.presences,
    );
  }
}
```

**UI 使用**:
```dart
final transientState = ref.watch(transientStateNotifierProvider);

if (transientState.typingUsers[conversationJid] == 'composing') {
  return const TypingIndicator();
}

final presence = transientState.presences[userJid] ?? 'unavailable';
return PresenceBadge(presence);
```

---

## 4. 完整交互示例

### 4.1 发送消息流程

```dart
// ============ UI Layer ============
class ChatDetailPage extends ConsumerWidget {
  void _handleSendPressed(WidgetRef ref) {
    final text = _textController.text;
    if (text.isEmpty) return;

    // 调用 Provider 方法
    ref.read(messagesNotifierProvider(conversationJid).notifier)
      .sendMessage(text);

    _textController.clear();
  }
}

// ============ Provider Layer ============
class MessagesNotifier extends _$MessagesNotifier {
  Future<void> sendMessage(String body) async {
    // 1. 调用 DataSource
    final message = await ref.read(xmppDataSourceProvider).sendMessage(
      to: conversationJid,
      body: body,
    );

    // 2. 插入本地 DB（状态: sending）
    await ref.read(imDatabaseProvider).messageDao.insertMessage(message);

    // 3. Drift watch 自动触发 UI 更新
  }
}

// ============ Data Layer ============
class XmppDataSourceSlim {
  Future<ImMessage> sendMessage({required String to, required String body}) async {
    final messageId = MessageIdGenerator.generate();

    // 1. 通过 whixp 发送
    _whixp!.sendMessage(JabberID(to), body: body);

    // 2. 返回客户端消息实体
    return ImMessage(
      id: messageId,
      fromJid: _currentJid!,
      toJid: to,
      body: body,
      timestamp: DateTime.now(),
      type: 'chat',
      isSentByMe: true,
      status: MessageStatus.sending, // 初始状态
    );
  }
}

// ============ Inbound Pipeline (后续处理) ============
// 当收到 Carbons 副本或回执时：
InboundPipeline.ingestMessage() {
  // ... 解析消息
  if (message is ReceiptReceived) {
    // 更新数据库状态
    await db.messageDao.updateStatus(message.id, MessageStatus.delivered);

    // 发送事件
    eventBus.emit(MessageStatusUpdated(message.id, MessageStatus.delivered));
  }
}

// Provider 监听到事件后，Drift watch 自动更新 UI
```

### 4.2 接收消息流程

```dart
// ============ Data Layer ============
// Whixp 收到消息后回调
XmppDataSourceSlim._handleMessage(Message message) {
  final element = message.toXML();
  _inbound.ingestMessage(element); // 转发给 InboundPipeline
}

// ============ InboundPipeline ============
void ingestMessage(XMLBase element) {
  // 1. Parser: XML → ParsedMessage
  final parsed = _messageParser.parse(element);
  if (parsed == null) return;

  // 2. Processor: ParsedMessage → ImMessage
  final processed = _registry.messageProcessor.process(parsed);
  if (processed == null) return;

  // 3. Persistence: 写入数据库
  _persistenceQueue.enqueue(() async {
    await db.messageDao.insertOrUpdateMessage(processed);
  });

  // 4. Event: 发送事件
  _eventBus.emit(NewMessageReceived(processed));
}

// ============ Provider Layer ============
class MessagesNotifier extends _$MessagesNotifier {
  @override
  Stream<List<ImMessage>> build(String conversationJid) {
    // 订阅 EventBus（可选：用于副作用）
    eventBus.on<NewMessageReceived>().listen((event) {
      if (event.message.conversationJid == conversationJid) {
        // 显示通知、播放声音等副作用
        showNotification(event.message);
      }
    });

    // 返回 Drift watch 流（主数据源）
    return db.messageDao.watchConversationMessages(conversationJid);
  }
}

// ============ UI Layer ============
final messagesAsync = ref.watch(messagesNotifierProvider(conversationJid));

// Drift watch 流自动推送新数据 → Provider 自动通知 → UI 自动重建
```

---

## 5. 关键设计原则

### 5.1 数据流单向性

- **下行**（接收）: Whixp → Pipeline → DB/EventBus → Provider → UI
- **上行**（发送）: UI → Provider → DataSource → Whixp
- **禁止**: UI 直接访问 DataSource，Provider 直接访问 Whixp

### 5.2 职责分离

| 层级 | 职责 | 不应该做 |
|------|------|---------|
| **UI** | 展示数据、响应交互 | 不处理业务逻辑、不直接访问 DB |
| **Provider** | 聚合数据源、管理订阅 | 不解析 XMPP、不直接操作 whixp |
| **UseCase** | 复杂业务逻辑 | 不访问 UI、不发送 EventBus |
| **Pipeline** | 解析/处理 stanza | 不知道 UI 存在、不直接更新 UI |
| **DataSource** | 与 whixp 交互 | 不持有业务状态 |

### 5.3 双数据源策略

**EventBus（瞬时事件）**:
- 用途：触发副作用（通知、提示音）、实时 UI 反馈
- 生命周期：事件即逝，不持久化
- 示例：`NewMessageReceived`, `ChatStateChanged`, `ConnectionStateChanged`

**Drift watch（持久化流）**:
- 用途：UI 的主数据源
- 生命周期：持续推送，跟随 DB 变化
- 示例：消息列表、会话列表、联系人列表

**Provider 的聚合作用**:
```dart
@override
Stream<List<ImMessage>> build(String jid) {
  // 订阅 EventBus 处理副作用
  _subscription = eventBus.on<NewMessageReceived>().listen((event) {
    if (event.message.conversationJid == jid) {
      showNotification(event.message); // 副作用
    }
  });

  // 返回 Drift watch 作为主数据源
  return db.messageDao.watchConversationMessages(jid);
}
```

### 5.4 乐观更新 + 最终一致性

**发送消息**:
1. 立即插入本地 DB（状态: `sending`）
2. UI 立即显示"发送中"
3. whixp 发送到服务器
4. 收到回执后更新状态（`sent` → `delivered` → `read`）

**好处**:
- UI 响应迅速（无延迟）
- 网络失败也能本地查看
- 最终状态由服务器决定

---

## 6. Provider 依赖关系图

```
┌──────────────────┐
│ imDatabaseProvider│ (Singleton)
└────────┬─────────┘
         │
         ├─────────────────────────────┐
         │                             │
         ▼                             ▼
┌──────────────────┐          ┌──────────────────┐
│eventBusProvider  │          │ xmppDataSourceP  │
│  (Singleton)     │          │  (Singleton)     │
└────────┬─────────┘          └────────┬─────────┘
         │                             │
         │                             │
         ├──────────┬──────────────────┤
         │          │                  │
         ▼          ▼                  ▼
┌─────────────┐ ┌─────────────┐ ┌─────────────┐
│ConnectionN  │ │TransientN   │ │MessagesN    │
│             │ │             │ │  (Family)   │
└─────────────┘ └─────────────┘ └─────────────┘
         │          │                  │
         └──────────┴──────────────────┘
                    │
                    ▼
            ┌───────────────┐
            │  UI Widgets   │
            └───────────────┘
```

**Provider 定义**:
```dart
// 单例 Providers（全局共享）
@Riverpod(keepAlive: true)
ImDatabase imDatabase(ImDatabaseRef ref) => ImDatabase();

@Riverpod(keepAlive: true)
EventBus eventBus(EventBusRef ref) => EventBus();

@Riverpod(keepAlive: true)
XmppDataSourceSlim xmppDataSource(XmppDataSourceRef ref) {
  final inbound = ref.watch(inboundPipelineProvider);
  final eventBus = ref.watch(eventBusProvider);
  return XmppDataSourceSlim(inbound: inbound, eventBus: eventBus);
}

// 状态 Providers（自动管理）
@riverpod
class ConnectionNotifier extends _$ConnectionNotifier { ... }

@riverpod
class TransientStateNotifier extends _$TransientStateNotifier { ... }

// Family Providers（按参数区分）
@riverpod
class MessagesNotifier extends _$MessagesNotifier {
  @override
  Stream<List<ImMessage>> build(String conversationJid) { ... }
}
```

---

## 7. 测试策略

### 7.1 单元测试（已有 544 个）

- **Pipeline 层**: 已覆盖（InboundPipeline, OutboundPipeline）
- **Parser 层**: 已覆盖（MessageParser, PresenceParser, IQParser）
- **Processor 层**: 已覆盖（MessageProcessor, PresenceProcessor, IQProcessor）

### 7.2 Provider 集成测试（待完成）

```dart
test('MessagesNotifier 应正确处理新消息', () async {
  final container = ProviderContainer(
    overrides: [
      imDatabaseProvider.overrideWithValue(mockDatabase),
      eventBusProvider.overrideWithValue(mockEventBus),
    ],
  );

  final notifier = container.read(
    messagesNotifierProvider('alice@server').notifier,
  );

  // 模拟收到新消息
  mockEventBus.emit(NewMessageReceived(mockMessage));

  // 等待 Drift watch 更新
  await Future.delayed(const Duration(milliseconds: 100));

  // 验证消息列表包含新消息
  final messages = await container.read(
    messagesNotifierProvider('alice@server').future,
  );
  expect(messages, contains(mockMessage));
});
```

### 7.3 端到端测试（可选）

```dart
testWidgets('发送消息应更新 UI', (tester) async {
  await tester.pumpWidget(ProviderScope(child: MyApp()));

  // 输入消息
  await tester.enterText(find.byType(TextField), 'Hello');

  // 点击发送
  await tester.tap(find.byIcon(Icons.send));
  await tester.pump();

  // 验证消息显示在列表中
  expect(find.text('Hello'), findsOneWidget);

  // 验证消息状态为"发送中"
  expect(find.byIcon(Icons.access_time), findsOneWidget);
});
```

---

## 8. 下一步实现计划

### Phase 1: 完成基础 Providers（1-2 天）

- [ ] `ConnectionNotifier` - 连接状态管理
- [ ] `TransientStateNotifier` - 瞬时状态管理
- [ ] `MessagesNotifier` - 消息列表（单个会话）
- [ ] `ConversationsNotifier` - 会话列表

### Phase 2: UI 集成（2-3 天）

- [ ] `ChatDetailPage` - 使用 `MessagesNotifier`
- [ ] `ConversationListPage` - 使用 `ConversationsNotifier`
- [ ] `ConnectionIndicator` - 使用 `ConnectionNotifier`
- [ ] `TypingIndicator` - 使用 `TransientStateNotifier`

### Phase 3: 测试（1-2 天）

- [ ] Provider 单元测试
- [ ] UI 集成测试
- [ ] 端到端测试

### Phase 4: 文档和示例（1 天）

- [ ] Provider 使用文档
- [ ] 代码示例
- [ ] 最佳实践指南

**总工期**: 约 5-8 天

---

## 9. 常见问题

### Q1: EventBus 和 Drift watch 有什么区别？

**EventBus**:
- 瞬时事件，触发副作用（通知、提示音）
- 不持久化，事件即逝
- 用于实时反馈（打字状态、在线状态）

**Drift watch**:
- 持久化数据流，UI 的主数据源
- 自动推送 DB 变化
- 用于展示列表数据（消息、会话）

### Q2: Provider 应该什么时候调用 DataSource？

**发送操作**（写）:
- Provider 直接调用 DataSource
- 示例：`sendMessage()`, `markAsRead()`, `connect()`

**接收操作**（读）:
- Provider 通过 Drift watch 获取数据
- DataSource → Pipeline → DB → Drift watch → Provider

### Q3: 如何处理错误？

**网络错误**:
- DataSource 抛出异常
- Provider catch 后更新消息状态为 `failed`
- UI 显示重试按钮

**解析错误**:
- Pipeline 内部处理，记录日志
- 发送 `SystemError` 事件
- UI 显示错误提示

### Q4: 如何优化性能？

**分页加载**:
```dart
@override
Stream<List<ImMessage>> build(String jid, {int limit = 50}) {
  return db.messageDao.watchConversationMessages(jid, limit: limit);
}
```

**虚拟滚动**:
- 使用 `ListView.builder` 按需构建
- 只渲染可见区域的消息

**缓存**:
- Riverpod 自动缓存 Provider 结果
- Drift 查询结果自动缓存

---

## 10. 总结

**三层整合的核心**:
1. **Pipeline** 负责数据转换（XMPP ↔ Domain）
2. **Provider** 负责状态聚合（EventBus + Drift watch）
3. **UI** 负责响应式展示（ref.watch）

**数据流向**:
- **下行**: XMPP → Pipeline → DB/EventBus → Provider → UI
- **上行**: UI → Provider → DataSource → XMPP

**关键优势**:
- 清晰的职责分离
- 响应式 UI（自动更新）
- 可测试（每层独立）
- 可扩展（新功能只需加 Provider）

**下一步**: 实现 Phase 1 的基础 Providers，完成 IM 功能的完整闭环。
