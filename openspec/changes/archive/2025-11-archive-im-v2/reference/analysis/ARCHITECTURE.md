# IM V2 架构设计

> 基于 Clean Architecture 的即时通讯模块

---

## 核心架构

### 分层结构

```
┌─────────────────────────────────┐
│      Presentation Layer         │  UI Pages, Widgets
│  ┌───────────┬───────────┐      │
│  │Data Provider│Action Provider│ │  Riverpod Providers
│  └─────┬─────┴─────┬─────┘      │
└────────┼───────────┼────────────┘
         │           │
┌────────┼───────────┼────────────┐
│        │  Domain   │            │
│        ↓           ↓            │
│   [Entities]  [UseCases]        │  业务规则
│                    │            │
└────────────────────┼────────────┘
                     │
┌────────────────────┼────────────┐
│       Data Layer   │            │
│                    ↓            │
│   ┌─────────────────────┐       │
│   │   MessagePipeline   │       │  统一网关
│   └──────────┬──────────┘       │
│              │                  │
│   ┌──────────┼──────────┐       │
│   ↓          ↓          ↓       │
│ [Parser] [Processor] [Queue]    │
│              │                  │
│   ┌──────────┼──────────┐       │
│   ↓          ↓          ↓       │
│ [DAOs]  [EventBus] [Cache]      │
└─────────────────────────────────┘
```

### 数据流向

```
单向数据流: UI → Action → UseCase → Pipeline → Database → UI

入站消息:
  XMPP Server → whixp → Pipeline.ingest() → Parser → Processor
    → PersistenceQueue → Database → Drift watch → UI

出站消息:
  UI tap → ActionProvider → UseCase → Pipeline.send()
    → Database (sending) → XMPP → ACK → Database (sent) → UI
```

---

## 层级职责

### 1. Presentation Layer

#### Data Providers (只读)

```dart
/// 消息列表 - 暴露数据流
final messagesProvider = StreamProvider.family<List<ImMessage>, String>((ref, convId) {
  return ref.watch(messagesDaoProvider).watchByConversation(convId);
});

/// 会话列表
final conversationsProvider = StreamProvider<List<Conversation>>((ref) {
  return ref.watch(conversationsDaoProvider).watchAll();
});

/// 连接状态
final connectionStateProvider = StreamProvider<ConnectionState>((ref) {
  return ref.watch(transientStateProvider).connectionStream;
});
```

#### Action Providers (操作)

```dart
/// 发送消息操作
final sendMessageActionProvider = Provider<SendMessageAction>((ref) {
  return SendMessageAction(ref.watch(sendMessageUseCaseProvider));
});

class SendMessageAction {
  final SendMessageUseCase _useCase;

  SendMessageAction(this._useCase);

  Future<void> call(String convId, String content) {
    return _useCase.execute(convId, content);
  }
}
```

#### UI Widgets

```dart
class ChatPage extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 1. 读取数据
    final messages = ref.watch(messagesProvider(conversationId));

    // 2. 获取操作
    final sendAction = ref.watch(sendMessageActionProvider);

    return messages.when(
      data: (list) => MessageList(
        messages: list,
        onSend: (content) => sendAction(conversationId, content),
      ),
      // ...
    );
  }
}
```

### 2. Domain Layer

#### Entities

纯数据类，无依赖：

- `ImMessage` - 消息实体
- `ImPresence` - 在线状态
- `Conversation` - 会话
- `Contact` - 联系人
- `GroupInfo` / `GroupMember` - 群组

#### UseCases

包含业务规则：

```dart
class SendMessageUseCase {
  final MessagePipeline _pipeline;

  SendMessageUseCase(this._pipeline);

  Future<void> execute(String convId, String content) async {
    // 业务规则验证
    if (content.trim().isEmpty) {
      throw ValidationError('消息不能为空');
    }

    if (content.length > 10000) {
      throw ValidationError('消息过长');
    }

    // 创建消息实体
    final message = ImMessage.create(
      id: _generateId(),
      conversationId: convId,
      body: content,
      status: MessageStatus.sending,
      timestamp: DateTime.now(),
    );

    // 委托 Pipeline 处理
    await _pipeline.sendMessage(message);
  }
}
```

#### Events

领域事件，通过 EventBus 传播：

- `MessageReceived` - 收到新消息
- `MessageStatusChanged` - 状态变化
- `PresenceChanged` - 在线状态变化
- `SystemError` - 系统错误

### 3. Data Layer

#### MessagePipeline

统一网关，处理所有 XMPP 数据：

```dart
class MessagePipeline {
  // 入站处理
  void ingestMessage(XmlElement element);
  void ingestPresence(XmlElement element);
  void ingestIQ(XmlElement element);

  // 出站处理 (待实现)
  Future<void> sendMessage(ImMessage message);
  Future<void> sendPresence(ImPresence presence);
}
```

#### Parsers (入站)

XML → ParsedStanza：

- `MessageParser` - 解析消息
- `PresenceParser` - 解析在线状态
- `IQParser` - 解析 IQ

#### Processors (入站)

ParsedStanza → ProcessResult(events, actions)：

- `MessageProcessor` - 处理消息
- `PresenceProcessor` - 处理在线状态
- `IQProcessor` - 处理 IQ

#### MessageSerializer (出站)

Domain → XML，与 Parser 对称：

```dart
class MessageSerializer {
  XmlElement serializeMessage(ImMessage message);
  XmlElement serializeReadReceipt(String messageId, String to);
  XmlElement serializePresence(ImPresence presence);
  XmlElement serializeChatState(String to, ChatState state);
  XmlElement serializeMamQuery(String convId, DateTime? before);
}
```

#### OutboundHandler (出站)

编排出站消息流程：

```dart
class OutboundHandler {
  /// Type A: 有状态消息 (需要 DB 追踪)
  Future<void> sendMessage(ImMessage message);

  /// Type B: 无状态信号 (不需要 DB)
  Future<void> sendReadReceipt(String messageId, String to);
  Future<void> sendChatState(String convId, ChatState state);
  Future<void> sendPresence(ImPresence presence);

  /// Type C: 请求/响应
  Future<void> requestMamHistory(String convId, {DateTime? before});
}
```

**出站消息分类**:

| 类型 | 示例 | 流程 |
|------|------|------|
| Type A | 聊天消息 | Save(sending) → Send → ACK(inbound) → Update(sent) |
| Type B | 已读回执 | Serialize → Send |
| Type C | MAM 查询 | Send Query → Response(inbound) → Parse → Save |

#### PersistenceQueue

批量执行数据库操作：

- 幂等性检查
- 事务原子性
- 背压控制

#### DAOs

数据库访问对象：

- `MessagesDao`
- `ConversationsDao`
- `ContactsDao`
- `GroupsDao`

---

## 关键设计决策

### 1. Database-driven UI

**决策**: UI 通过 Drift watch 监听数据库，不使用乐观更新

**原因**:
- 数据库是唯一真相源
- 无需回滚机制
- 离线消息自动同步

**实现**:
```dart
// DAO 暴露 watch 方法
Stream<List<MessageData>> watchByConversation(String convId);

// Provider 直接使用
final messagesProvider = StreamProvider.family((ref, convId) {
  return ref.watch(messagesDaoProvider).watchByConversation(convId);
});
```

### 2. 分离 Data/Action Providers

**决策**: 数据和操作分开，不使用 AsyncNotifier

**原因**:
- 职责单一
- 心智模型简单
- 易于测试

**模式**:
```dart
// ❌ 避免: 混合数据和操作
class MessagesNotifier extends AsyncNotifier {
  Future<void> send(...) { }  // 操作
  AsyncValue<List> state;     // 数据
}

// ✅ 推荐: 分离
final messagesProvider = StreamProvider(...);        // 只有数据
final sendMessageActionProvider = Provider(...);     // 只有操作
```

### 3. EventBus 订阅追踪

**决策**: 使用 `Map<String, Subscription>` 按 key 追踪

**原因**:
- 防止订阅泄漏
- 可按 key 取消
- dispose 时自动清理

### 4. PersistenceQueue 并发控制

**决策**: 使用 `Completer` 锁

**原因**:
- 保证串行执行
- 事务原子性
- 简单可靠

### 5. 背压机制

**决策**: 使用 while 循环等待

**原因**:
- 防止内存溢出
- 自动限流
- 保持顺序

### 6. 自动重连

**决策**: 指数退避，首次失败不重连

**原因**:
- 首次失败可能是配置错误
- 指数退避防止服务器过载
- 可配置上限

---

## 代码位置

```
lib/features/im_v2/
├── core/
│   ├── im_config.dart          # 统一配置
│   ├── im_metrics.dart         # 指标收集
│   └── event_bus.dart          # 事件总线
│
├── domain/
│   ├── entities/               # 实体类
│   │   ├── im_message.dart
│   │   ├── im_presence.dart
│   │   └── ...
│   │
│   ├── events/                 # 领域事件
│   │   └── im_event.dart
│   │
│   ├── actions/                # 持久化操作
│   │   └── persistence_action.dart
│   │
│   ├── processors/             # 处理器
│   │   ├── message_processor.dart
│   │   ├── presence_processor.dart
│   │   ├── iq_processor.dart
│   │   └── processor_registry.dart
│   │
│   ├── stanzas/                # 解析结果
│   │   └── parsed_xmpp_stanza.dart
│   │
│   └── usecases/               # 用例 (待实现)
│       ├── send_message_usecase.dart
│       └── ...
│
├── data/
│   ├── database/
│   │   ├── app_database.dart   # Drift 数据库
│   │   └── daos/               # 数据访问对象
│   │
│   ├── datasources/
│   │   └── xmpp_datasource_slim.dart
│   │
│   ├── parsers/                # XML 解析器 (入站)
│   │   ├── message_parser.dart
│   │   ├── presence_parser.dart
│   │   └── iq_parser.dart
│   │
│   ├── outbound/               # 出站处理
│   │   ├── outbound_handler.dart
│   │   └── message_serializer.dart
│   │
│   ├── pipeline/
│   │   └── message_pipeline.dart
│   │
│   ├── persistence/
│   │   └── persistence_queue.dart
│   │
│   └── cache/
│       └── presence_cache.dart
│
└── presentation/
    ├── providers/              # Riverpod Providers
    │   ├── data/               # 数据 Providers
    │   └── actions/            # 操作 Providers
    │
    ├── pages/                  # 页面
    └── widgets/                # 组件
```

---

## 测试策略

### 单元测试

- Entities: 创建、序列化、边界值
- Processors: 输入 → 输出映射
- UseCases: 业务规则验证
- DAOs: CRUD 操作

### 集成测试

- Pipeline: 完整数据流
- Provider: 状态更新

### 当前覆盖

- 501 个测试
- 100% 通过率
- 覆盖核心数据层

---

**最后更新**: 2025-11-20
