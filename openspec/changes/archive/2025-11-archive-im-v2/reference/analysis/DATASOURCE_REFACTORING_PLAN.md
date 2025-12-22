# XmppDataSource 架构问题与重构方案

> **文档状态**: 📋 待重构
> **创建时间**: 2025-11-20
> **优先级**: ⭐⭐⭐⭐ (高)

---

## 1. 问题诊断

### 1.1 当前架构（有问题）

```
┌─────────────────────────────────────────────────────────┐
│              XmppDataSourceSlim (混乱)                   │
├─────────────────────────────────────────────────────────┤
│  职责 1: 连接管理 ✅                                    │
│    • connect/disconnect/reconnect                        │
│    • 连接状态管理                                       │
│                                                          │
│  职责 2: 事件桥接 ✅                                    │
│    • whixp message → InboundPipeline                    │
│    • whixp presence → InboundPipeline                   │
│    • whixp iq → InboundPipeline                         │
│                                                          │
│  职责 3: 发送方法 ❌ (不应该在这里)                     │
│    • sendMessage() → whixp.sendMessage()                │
│    • sendChatState() → whixp.send()                     │
│    • sendReceipt() → whixp.send()                       │
│    • sendDisplayed() → whixp.send()                     │
│    • setPresence() → whixp.sendPresence()               │
│                                                          │
│  依赖:                                                   │
│    • InboundPipeline ✅                                 │
│    • EventBus ✅                                        │
│    • Whixp ✅                                           │
│    • OutboundPipeline ❌ (没有使用！)                   │
└─────────────────────────────────────────────────────────┘
```

**问题**:
1. **职责混乱**: XmppDataSourceSlim 做了太多事情（连接 + 桥接 + 发送）
2. **架构不对称**:
   - Inbound: whixp → InboundPipeline ✅
   - Outbound: Provider → XmppDataSourceSlim → whixp ❌（绕过了 OutboundPipeline）
3. **OutboundPipeline 未被使用**: 已实现完整逻辑，但 Provider 没有调用它
4. **发送流程不完整**:
   - XmppDataSourceSlim.sendMessage() 只发送，不保存到 DB
   - OutboundPipeline.sendMessage() 有完整流程（DB → Serialize → Send），但未使用

### 1.2 当前数据流（错误）

#### Outbound Flow（发送）:
```
❌ 当前流程（绕过了 OutboundPipeline）:

UI
  ↓
Provider.sendMessage()
  ↓
XmppDataSourceSlim.sendMessage()
  ├─ 生成 messageId
  ├─ 直接调用 whixp.sendMessage()
  └─ 返回 ImMessage (status: sending)
      ↓
Provider 自己插入 DB ← 不应该由 Provider 负责！
  ↓
Drift watch → UI
```

**问题**:
- OutboundPipeline 被跳过了
- Provider 需要自己管理 DB 写入
- 没有 Serializer、没有超时处理、没有错误处理统一流程

#### Inbound Flow（接收）:
```
✅ 当前流程（正确）:

whixp message event
  ↓
XmppDataSourceSlim._handleMessage()
  ↓
InboundPipeline.ingestMessage()
  ├─ MessageParser.parse()
  ├─ MessageProcessor.process()
  ├─ PersistenceQueue.enqueue() → DB
  └─ EventBus.emit()
      ↓
Provider (watch DB / listen EventBus)
  ↓
UI
```

**这个是正确的！**

### 1.3 OutboundPipeline 的完整实现（未被使用）

看 `lib/features/im_v2/data/pipeline/outbound_pipeline.dart:75-133`：

```dart
Future<void> sendMessage(ImMessage message) async {
  // 1. 保存到数据库 (status=sending) ✅
  await _queue.enqueue([SaveMessage(sendingMessage)]);

  // 2. 序列化 ✅
  final xml = _serializer.serializeMessage(message);

  // 3. 发送（带超时）✅
  await _sendXml(xml);

  // 4. 错误处理 ✅
  catch (e) {
    await _queue.enqueue([UpdateMessageStatus(..., MessageStatus.failed)]);
    _eventBus.emit(SystemError(...));
  }
}
```

**这才是正确的完整流程！但是没有被调用！**

---

## 2. 正确的架构设计

### 2.1 分离职责

```
┌──────────────────────────────────────────────┐
│          XmppConnection (精简版)              │
│   职责：连接管理 + whixp 底层封装            │
├──────────────────────────────────────────────┤
│  • connect/disconnect/reconnect              │
│  • 连接状态管理                             │
│  • 注册 whixp 事件处理器                     │
│  • 提供底层发送接口:                         │
│    - sendXml(XmlElement) → whixp.send()     │
│                                              │
│  依赖:                                       │
│    • Whixp                                   │
│    • EventBus (只发送连接状态事件)           │
│                                              │
│  暴露:                                       │
│    • onMessage → Stream<XMLBase>            │
│    • onPresence → Stream<XMLBase>           │
│    • onIQ → Stream<XMLBase>                 │
│    • sendXml(XmlElement) → Future<void>     │
└──────────────────────────────────────────────┘
                    │
        ┌───────────┴───────────┐
        │                       │
        ▼                       ▼
┌──────────────┐        ┌──────────────┐
│InboundPipeline│        │OutboundPipeline│
│              │        │              │
│订阅:          │        │依赖:          │
│  connection.  │        │  connection. │
│  onMessage    │        │  sendXml()   │
│  onPresence   │        │              │
│  onIQ         │        │提供:          │
│              │        │  sendMessage()│
│处理:          │        │  sendReceipt()│
│  parse       │        │  sendChatState│
│  process     │        │  等...        │
│  persist     │        │              │
│  emit events │        │流程:          │
└──────────────┘        │  1. 保存 DB  │
                        │  2. 序列化   │
                        │  3. 发送 XML │
                        │  4. 错误处理 │
                        └──────────────┘
```

### 2.2 正确的数据流

#### Outbound Flow（发送）:
```
✅ 正确流程:

UI
  ↓
Provider.sendMessage(body)
  ↓
OutboundPipeline.sendMessage(message)
  ├─ 1. 保存到 DB (status: sending)
  │     ↓ Drift watch 自动推送
  │     ↓ UI 立即显示"发送中"
  ├─ 2. MessageSerializer.serialize(message) → XmlElement
  ├─ 3. XmppConnection.sendXml(xml)
  │     ↓ whixp.send()
  │     ↓ XMPP Server
  └─ 4. 错误处理
        ├─ 成功: 等待 Carbons/回执更新状态
        └─ 失败: 更新 DB (status: failed)
```

#### Inbound Flow（接收）:
```
✅ 保持不变:

whixp event
  ↓
XmppConnection.onMessage
  ↓
InboundPipeline.ingestMessage()
  ├─ parse
  ├─ process
  ├─ persist → DB
  └─ emit events
```

---

## 3. 重构方案

### 3.1 方案 A: 重命名 XmppDataSourceSlim → XmppConnection

**步骤**:

1. **重命名类**
   ```dart
   // 从
   class XmppDataSourceSlim { ... }

   // 改为
   class XmppConnection { ... }
   ```

2. **删除发送方法**（sendMessage, sendChatState 等）
   - 这些逻辑已在 OutboundPipeline 中
   - Provider 应调用 OutboundPipeline，而不是 XmppConnection

3. **简化接口**
   ```dart
   class XmppConnection {
     // ========== 连接管理 ==========
     Future<void> connect({...});
     Future<void> disconnect();
     Future<void> manualReconnect();

     // ========== 状态查询 ==========
     ConnectionState get connectionState;
     String? get currentJid;
     bool get isConnected;

     // ========== 底层发送接口 ==========
     Future<void> sendXml(XmlElement element);

     // ========== 事件流 ==========
     Stream<XMLBase> get onMessage;
     Stream<XMLBase> get onPresence;
     Stream<XMLBase> get onIQ;
   }
   ```

4. **更新依赖**
   - InboundPipeline: 订阅 `connection.onMessage` 等
   - OutboundPipeline: 使用 `connection.sendXml()`

### 3.2 方案 B: 保留 XmppDataSourceSlim，但重构接口

**步骤**:

1. **保留类名**（如果不想大规模重命名）
2. **删除高层发送方法**（sendMessage, sendChatState 等）
3. **只保留 sendXml()**
4. **添加事件流**

**区别**:
- 方案 A: 更彻底，类名更清晰
- 方案 B: 改动更小，但名称可能误导

**推荐**: 方案 A（重命名为 XmppConnection）

---

## 4. 重构后的正确架构

### 4.1 Provider 层设计（关键）

**核心原则**：Provider 层负责连接各个组件，自动处理订阅。

```dart
// ========== 1. Connection Provider (单例) ==========
@Riverpod(keepAlive: true)
XmppConnection xmppConnection(XmppConnectionRef ref) {
  final connection = XmppConnection(
    eventBus: ref.watch(eventBusProvider),
  );

  // 当 Provider 被销毁时清理资源
  ref.onDispose(() => connection.dispose());

  return connection;
}

// ========== 2. InboundPipeline Provider (单例 + 自动订阅) ==========
@Riverpod(keepAlive: true)
InboundPipeline inboundPipeline(InboundPipelineRef ref) {
  final connection = ref.watch(xmppConnectionProvider);
  final registry = ref.watch(processorRegistryProvider);
  final queue = ref.watch(persistenceQueueProvider);
  final eventBus = ref.watch(eventBusProvider);

  final pipeline = InboundPipeline(
    messageParser: MessageParser(),
    presenceParser: PresenceParser(),
    iqParser: IQParser(),
    registry: registry,
    persistenceQueue: queue,
    eventBus: eventBus,
  );

  // ✅ 关键：在 Provider 层自动订阅 Connection 事件流
  // UI 层和 debug page 都不需要手动订阅
  final subscriptions = [
    connection.onMessage.listen(pipeline.ingestMessage),
    connection.onPresence.listen(pipeline.ingestPresence),
    connection.onIQ.listen(pipeline.ingestIQ),
  ];

  // 清理订阅
  ref.onDispose(() {
    for (final sub in subscriptions) {
      sub.cancel();
    }
    pipeline.dispose();
  });

  return pipeline;
}

// ========== 3. OutboundPipeline Provider (单例) ==========
@Riverpod(keepAlive: true)
OutboundPipeline outboundPipeline(OutboundPipelineRef ref) {
  final connection = ref.watch(xmppConnectionProvider);
  final queue = ref.watch(persistenceQueueProvider);
  final serializer = ref.watch(messageSerializerProvider);
  final eventBus = ref.watch(eventBusProvider);

  return OutboundPipeline(
    queue: queue,
    serializer: serializer,
    sendXml: connection.sendXml, // ✅ 传入底层发送方法
    eventBus: eventBus,
    config: ImConfig(),
  );
}

// ========== 4. MessagesNotifier Provider (Family) ==========
@riverpod
class MessagesNotifier extends _$MessagesNotifier {
  StreamSubscription<NewMessageReceived>? _subscription;

  @override
  Stream<List<ImMessage>> build(String conversationJid) {
    ref.onDispose(() => _subscription?.cancel());

    final eventBus = ref.watch(eventBusProvider);

    // 订阅 EventBus 处理副作用
    _subscription = eventBus.on<NewMessageReceived>().listen((event) {
      if (event.message.conversationJid == conversationJid) {
        showNotification(event.message);
      }
    });

    // 返回 Drift watch（主数据源）
    final db = ref.watch(imDatabaseProvider);
    return db.messageDao.watchConversationMessages(conversationJid);
  }

  // ========== 发送消息 ==========
  Future<void> sendMessage(String body, {String? replyToId}) async {
    // ✅ 正确：调用 OutboundPipeline（不操作 XML）
    final outbound = ref.read(outboundPipelineProvider);
    final currentUser = ref.read(currentUserProvider);

    final message = ImMessage(
      id: MessageIdGenerator.generate(),
      fromJid: currentUser.jid,
      toJid: conversationJid,
      body: body,
      timestamp: DateTime.now(),
      type: 'chat',
      isSentByMe: true,
      status: MessageStatus.sending, // 初始状态
      reply: replyToId != null ? MessageReplyInfo(replyToId: replyToId) : null,
    );

    // OutboundPipeline 会自动：
    // 1. 保存到 DB (status: sending) → Drift watch 自动更新 UI
    // 2. 序列化为 XML
    // 3. 调用 connection.sendXml() 发送
    // 4. 错误处理 → 更新 DB (status: failed)
    await outbound.sendMessage(message);
  }
}
```

### 4.2 UI 层使用（完全不感知底层）

```dart
class ChatDetailPage extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final conversationJid = 'alice@server';

    // 1. 监听消息列表（Drift watch 自动更新）
    final messagesAsync = ref.watch(messagesNotifierProvider(conversationJid));

    return messagesAsync.when(
      data: (messages) => ListView.builder(
        itemCount: messages.length,
        itemBuilder: (context, index) => MessageBubble(messages[index]),
      ),
      loading: () => CircularProgressIndicator(),
      error: (err, stack) => ErrorWidget(err),
    );
  }

  void _handleSendPressed(WidgetRef ref, String text) {
    // 2. 发送消息（调用 Provider 方法，不操作 XML）
    ref.read(messagesNotifierProvider(conversationJid).notifier)
      .sendMessage(text);
  }
}
```

### 4.3 Debug Page 使用（简化版）

```dart
class ImDebugPageV2 extends ConsumerStatefulWidget {
  @override
  ConsumerState<ImDebugPageV2> createState() => _ImDebugPageV2State();
}

class _ImDebugPageV2State extends ConsumerState<ImDebugPageV2> {
  // ❌ 不再需要手动管理 InboundPipeline 和订阅
  // late InboundPipeline _inbound;
  // late XmppConnection _connection;

  Future<void> _connect() async {
    final connection = ref.read(xmppConnectionProvider);

    await connection.connect(
      jid: _jidController.text,
      password: _passwordController.text,
      websocketUrl: _wsUrlController.text,
    );

    // ✅ InboundPipeline 已自动订阅，无需手动处理
  }

  Future<void> _sendMessage() async {
    // ✅ 调用 OutboundPipeline（不操作 XML）
    final outbound = ref.read(outboundPipelineProvider);

    await outbound.sendMessage(ImMessage(
      id: MessageIdGenerator.generate(),
      toJid: _currentConversation!,
      body: _messageController.text,
      timestamp: DateTime.now(),
      type: 'chat',
      isSentByMe: true,
      status: MessageStatus.sending,
    ));

    _messageController.clear();
  }
}
```

### 4.2 OutboundPipeline 使用 XmppConnection.sendXml()

```dart
@Riverpod(keepAlive: true)
OutboundPipeline outboundPipeline(OutboundPipelineRef ref) {
  final connection = ref.watch(xmppConnectionProvider);
  final queue = ref.watch(persistenceQueueProvider);
  final serializer = ref.watch(messageSerializerProvider);
  final eventBus = ref.watch(eventBusProvider);

  return OutboundPipeline(
    queue: queue,
    serializer: serializer,
    sendXml: connection.sendXml, // ← 只负责底层发送
    eventBus: eventBus,
    config: ImConfig(),
  );
}
```

### 4.3 InboundPipeline 订阅 XmppConnection 事件

```dart
@Riverpod(keepAlive: true)
InboundPipeline inboundPipeline(InboundPipelineRef ref) {
  final connection = ref.watch(xmppConnectionProvider);
  final registry = ref.watch(processorRegistryProvider);
  final queue = ref.watch(persistenceQueueProvider);
  final eventBus = ref.watch(eventBusProvider);

  final pipeline = InboundPipeline(
    messageParser: MessageParser(),
    presenceParser: PresenceParser(),
    iqParser: IQParser(),
    registry: registry,
    persistenceQueue: queue,
    eventBus: eventBus,
  );

  // 订阅 XmppConnection 的事件流
  connection.onMessage.listen(pipeline.ingestMessage);
  connection.onPresence.listen(pipeline.ingestPresence);
  connection.onIQ.listen(pipeline.ingestIQ);

  return pipeline;
}
```

---

## 5. 文件重命名

```bash
# 重命名文件
mv lib/features/im_v2/data/datasources/xmpp_datasource_slim.dart \
   lib/features/im_v2/data/datasources/xmpp_connection.dart

mv test/features/im_v2/unit/data/datasources/xmpp_datasource_slim_test.dart \
   test/features/im_v2/unit/data/datasources/xmpp_connection_test.dart
```

---

## 6. 优先级和影响范围

### 6.1 优先级评估

| 因素 | 评分 | 说明 |
|------|------|------|
| **架构一致性** | ⭐⭐⭐⭐⭐ | 当前 Inbound 和 Outbound 不对称 |
| **代码重复** | ⭐⭐⭐⭐ | 发送逻辑在两个地方 |
| **可维护性** | ⭐⭐⭐⭐⭐ | 职责不清晰，难以扩展 |
| **影响范围** | ⭐⭐ | 只影响 Provider 层调用 |
| **测试覆盖** | ⭐⭐⭐ | OutboundPipeline 有完整测试 |

**总体优先级**: ⭐⭐⭐⭐ (高)

### 6.2 影响范围

**需要修改的文件**:
- `lib/features/im_v2/data/datasources/xmpp_datasource_slim.dart` → 重构/重命名
- `lib/features/im_v2/presentation/pages/im_debug_page_v2.dart` → 更新调用
- `test/features/im_v2/unit/data/datasources/xmpp_datasource_slim_test.dart` → 更新测试

**不需要修改**:
- InboundPipeline ✅
- OutboundPipeline ✅
- Parser/Processor ✅
- Domain 层 ✅

---

## 7. 实施计划

### Phase 1: 重构 XmppDataSourceSlim → XmppConnection（2-3 小时）

- [ ] 重命名文件和类
- [ ] 删除高层发送方法（sendMessage, sendChatState 等）
- [ ] 添加 `sendXml(XmlElement)` 作为唯一发送接口
- [ ] 添加事件流（onMessage, onPresence, onIQ）
- [ ] 更新构造函数，移除不需要的依赖

### Phase 2: 更新 InboundPipeline 订阅方式（1 小时）

- [ ] 订阅 `connection.onMessage` 等流
- [ ] 移除直接调用 `ingest*()` 的方式

### Phase 3: 更新 Provider 调用 OutboundPipeline（1-2 小时）

- [ ] 创建 OutboundPipeline Provider
- [ ] Provider.sendMessage() 调用 OutboundPipeline
- [ ] 删除 Provider 中的 DB 写入逻辑

### Phase 4: 更新测试（1 小时）

- [ ] 更新 XmppConnection 测试
- [ ] 验证 OutboundPipeline 集成
- [ ] 端到端测试

### Phase 5: 文档更新（30 分钟）

- [ ] 更新 UI_PRESENTATION_DESIGN.md
- [ ] 更新 STATE_DATA_ARCHITECTURE.md
- [ ] 更新架构图

**总工期**: 约 6-8 小时（1 天）

---

## 8. 验收标准

重构完成后，应达到：

- [ ] ✅ XmppConnection 职责单一（连接管理 + 底层发送）
- [ ] ✅ OutboundPipeline 被 Provider 正确调用
- [ ] ✅ Inbound 和 Outbound 架构对称
- [ ] ✅ 所有测试通过 (544/544 ✅)
- [ ] ✅ 没有代码重复（发送逻辑只在 OutboundPipeline）
- [ ] ✅ Provider 不直接管理 DB 写入
- [ ] ✅ 文档同步更新

---

## 9. 风险评估

| 风险 | 可能性 | 影响 | 缓解措施 |
|------|-------|------|---------|
| 破坏现有测试 | 低 | 中 | 先运行测试，逐步重构 |
| 影响 im_debug_page | 中 | 低 | 优先更新此页面 |
| 遗漏调用点 | 低 | 中 | 使用 grep 查找所有引用 |
| 重连逻辑受影响 | 低 | 高 | 保持连接管理逻辑不变 |

---

## 10. 总结

### 当前问题

| 问题 | 严重性 |
|------|--------|
| 架构不对称（Inbound 用 Pipeline，Outbound 不用） | ⭐⭐⭐⭐⭐ |
| 职责混乱（XmppDataSourceSlim 做了太多事） | ⭐⭐⭐⭐ |
| OutboundPipeline 未被使用（浪费） | ⭐⭐⭐⭐ |
| Provider 需要自己管理 DB 写入 | ⭐⭐⭐ |

### 正确架构

```
┌─────────────┐     ┌──────────────┐     ┌──────────────┐
│  UI/Widget  │────▶│   Provider   │────▶│   OutboundP  │
└─────────────┘     └──────────────┘     └──────┬───────┘
                           ▲                     │
                           │                     ▼
                           │              ┌──────────────┐
                    ┌──────┴──────┐       │XmppConnection│
                    │ InboundP    │◀──────┤              │
                    └─────────────┘       │ • sendXml()  │
                                          │ • onMessage  │
                                          │ • onPresence │
                                          │ • onIQ       │
                                          └──────────────┘
```

**关键点**:
1. **XmppConnection**: 只负责连接 + 底层发送/接收
2. **InboundPipeline**: 处理接收逻辑
3. **OutboundPipeline**: 处理发送逻辑（DB → Serialize → Send）
4. **Provider**: 聚合数据源，调用 OutboundPipeline

---

## 11. 关键设计决策总结

### 决策 1: Provider 层自动订阅

**问题**：每个使用 InboundPipeline 的地方都需要手动订阅 Connection 事件流

```dart
// ❌ 问题：手动订阅太繁琐，容易遗漏
_connection.onMessage.listen(_inbound.ingestMessage);
_connection.onPresence.listen(_inbound.ingestPresence);
_connection.onIQ.listen(_inbound.ingestIQ);
```

**解决方案**：在 InboundPipeline Provider 中统一处理订阅

```dart
// ✅ 解决：Provider 层自动订阅，UI 层无需关心
@Riverpod(keepAlive: true)
InboundPipeline inboundPipeline(InboundPipelineRef ref) {
  final connection = ref.watch(xmppConnectionProvider);
  final pipeline = InboundPipeline(...);

  // 自动订阅
  final subscriptions = [
    connection.onMessage.listen(pipeline.ingestMessage),
    connection.onPresence.listen(pipeline.ingestPresence),
    connection.onIQ.listen(pipeline.ingestIQ),
  ];

  ref.onDispose(() {
    for (final sub in subscriptions) {
      sub.cancel();
    }
  });

  return pipeline;
}
```

**优势**：
- ✅ 避免重复代码
- ✅ 自动管理订阅生命周期
- ✅ UI 层和 Debug Page 都不需要手动处理

### 决策 2: UI 层不操作 XML

**问题**：UI 层需要手动构造 whixp Message 对象和 XML

```dart
// ❌ 问题：UI 层不应该知道 whixp 和 XML
final message = Message()
  ..to = JabberID(_currentConversation!)
  ..type = MessageType.chat
  ..body = text;

final xml = message.toXML();
await _connection.sendXml(xml);
```

**解决方案**：UI 层调用 OutboundPipeline 的高层 API

```dart
// ✅ 解决：UI 层只操作 Domain 实体
await ref.read(outboundPipelineProvider).sendMessage(
  ImMessage(
    toJid: _currentConversation,
    body: text,
    ...
  ),
);
```

**优势**：
- ✅ UI 层不依赖 whixp 库
- ✅ 不需要了解 XMPP 协议细节
- ✅ OutboundPipeline 统一处理序列化、持久化、错误处理

### 决策 3: 职责分离

| 组件 | 职责 | 不应该做 |
|------|------|---------|
| **XmppConnection** | 连接管理 + 暴露事件流 | 不知道 Pipeline 存在 |
| **InboundPipeline** | 解析 + 处理 + 持久化 | 不直接依赖 Connection |
| **OutboundPipeline** | 序列化 + 持久化 + 发送 | 不直接依赖 Connection |
| **Provider** | 连接各组件 + 自动订阅 | 不包含业务逻辑 |
| **UI** | 展示 + 交互 | 不操作 XML/whixp |

### 决策 4: 数据流单向性

**Inbound**:
```
XMPP Server
  → XmppConnection.onMessage (Stream)
  → InboundPipeline.ingestMessage (自动订阅)
  → Parser → Processor → DB + EventBus
  → Provider (watch)
  → UI
```

**Outbound**:
```
UI
  → Provider.sendMessage()
  → OutboundPipeline.sendMessage()
  → DB (status: sending)
  → Serializer → XML
  → XmppConnection.sendXml()
  → XMPP Server
```

---

**下一步**：
1. ✅ 文档已更新（正确的 Provider 设计）
2. ⏳ 调用 arch-guardian 评审架构
3. ⏳ 调用 tech-expert 评审技术方案
4. ⏳ 实现 Provider 层（基于评审结果）
