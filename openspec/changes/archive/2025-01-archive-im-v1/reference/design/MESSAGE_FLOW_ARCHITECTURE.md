# IM 消息流架构设计 v2.0

> 创建日期: 2025-11-17
> 状态: 设计评审中
> 目标: 统一消息处理，解决代码膨胀和扩展性问题

---

## 1. 问题背景

### 1.1 当前代码规模（严重超标）

| 文件 | 行数 | 红线(300) | 超标倍数 |
|------|------|-----------|----------|
| `xmpp_datasource_native.dart` | 3552 | 300 | **11.8x** |
| `im_provider.dart` | 3612 | 300 | **12x** |
| `im_repository_impl.dart` | 1598 | 300 | **5.3x** |

### 1.2 核心问题

1. **硬编码 if-else 链**：消息类型判定散落在 DataSource 的大型回调中
2. **7 个独立 Stream**：messageStream, receiptStream, correctionStream 等分散处理
3. **Provider 重复订阅**：监听多个流，代码分散不聚焦
4. **不可扩展**：新增消息类型需要修改多处 if-else
5. **难以测试**：巨型类难以单元测试

---

## 2. 架构设计目标

1. **单一入口**：所有 XMPP stanza 进入统一 Pipeline
2. **类型化处理**：使用 Processor 模式，每种类型一个处理器
3. **关注点分离**：解析 → 过滤 → 转换 → 处理 → 持久化 → 通知
4. **可扩展**：新增消息类型只需添加 Processor
5. **代码精简**：每个文件 < 300 行

---

## 3. 架构总览

```
XMPP Layer (whixp)
         │
    Raw Stanza
         ▼
┌─────────────────┐
│  Stanza Parser  │  → ParsedXmppStanza (统一类型)
└─────────────────┘
         │
         ▼
┌─────────────────┐
│ Message Pipeline│  → Filter → Transform → Dispatch
└─────────────────┘
         │
         ▼
┌─────────────────┐
│Processor Registry│ → 各类型 Processor 处理
└─────────────────┘
         │
         ▼
┌─────────────────┐
│ Persistence Queue│ → 批量异步持久化
└─────────────────┘
         │
         ▼
┌─────────────────┐
│    Event Bus    │  → 统一事件分发
└─────────────────┘
         │
         ▼
┌─────────────────┐
│ Provider Layer  │  → 订阅事件，更新 UI
└─────────────────┘
```

---

## 4. 核心组件设计

### 4.1 ParsedXmppStanza（统一类型抽象）

```dart
/// 消息分类枚举
enum XmppMessageCategory {
  chat,           // 普通聊天消息
  receipt,        // 消息回执
  correction,     // 编辑/撤回
  error,          // 错误消息
  chatState,      // 聊天状态
  groupInvitation,// 群组邀请
  carbon,         // Carbon 转发
  mamResult,      // MAM 历史
  presence,       // 在线状态
  headline,       // 服务器公告
  unknown,        // 未知类型
}

/// 基类（sealed class）
sealed class ParsedXmppStanza {
  XmppMessageCategory get category;
  DateTime get timestamp;
  String? get rawXml;
}

/// 聊天消息
final class ChatMessageStanza extends ParsedXmppStanza {
  @override XmppMessageCategory get category => XmppMessageCategory.chat;
  final String id;
  final String fromJid;
  final String toJid;
  final String body;
  final MessageType type; // direct / groupchat
  final bool isSentByMe;
  final String? senderNickname;
  final MessageContentType contentType;
  final FileInfo? fileInfo;
  final ReplyInfo? replyInfo;
  @override final DateTime timestamp;
  @override final String? rawXml;
}

/// 消息回执
final class ReceiptStanza extends ParsedXmppStanza { ... }

/// 消息编辑/撤回
final class CorrectionStanza extends ParsedXmppStanza { ... }

// ... 其他类型
```

### 4.2 MessageProcessor（处理器模式）

```dart
/// 处理结果
class ProcessingResult {
  final bool success;
  final List<IMEvent> events;
  final List<PersistenceAction> persistenceActions;
  final String? errorMessage;
}

/// 处理器接口
abstract class MessageProcessor {
  XmppMessageCategory get supportedCategory;
  Future<ProcessingResult> process(ParsedXmppStanza stanza);
}

/// 聊天消息处理器示例
class ChatMessageProcessor implements MessageProcessor {
  @override
  XmppMessageCategory get supportedCategory => XmppMessageCategory.chat;

  @override
  Future<ProcessingResult> process(ParsedXmppStanza stanza) async {
    final chatStanza = stanza as ChatMessageStanza;
    final message = chatStanza.toImMessage();

    return ProcessingResult(
      success: true,
      events: [
        MessageReceived(message),
        ConversationUpdated(message.conversationJid),
      ],
      persistenceActions: [
        SaveMessage(message),
        UpdateConversation(message.conversationJid, message.body, message.timestamp),
        if (!message.isSentByMe) IncrementUnread(message.conversationJid),
      ],
    );
  }
}
```

### 4.3 ProcessorRegistry（处理器注册表）

```dart
class ProcessorRegistry {
  final Map<XmppMessageCategory, MessageProcessor> _processors = {};

  void register(MessageProcessor processor) {
    _processors[processor.supportedCategory] = processor;
  }

  Future<ProcessingResult> process(ParsedXmppStanza stanza) async {
    final processor = _processors[stanza.category]
                      ?? UnknownProcessor();
    return processor.process(stanza);
  }
}
```

### 4.4 MessagePipeline（消息管道）

```dart
class MessagePipeline {
  final StanzaParser _parser;
  final List<MessageFilter> _filters;
  final List<MessageTransformer> _transformers;
  final ProcessorRegistry _registry;
  final PersistenceQueue _persistenceQueue;
  final EventBus _eventBus;

  void initialize() {
    _stanzaController.stream
      .asyncMap(_parser.parse)         // 解析
      .where(_applyFilters)             // 过滤
      .map(_applyTransformers)          // 转换
      .asyncMap(_registry.process)      // 处理
      .listen((result) {
        _persistenceQueue.enqueue(result.persistenceActions);
        result.events.forEach(_eventBus.emit);
      });
  }
}
```

### 4.5 EventBus（统一事件总线）

```dart
sealed class IMEvent {
  DateTime get timestamp;
}

class MessageReceived extends IMEvent {
  final ImMessage message;
  @override DateTime get timestamp => message.timestamp;
}

class MessageStatusUpdated extends IMEvent {
  final String messageId;
  final MessageStatus newStatus;
  @override DateTime get timestamp => DateTime.now();
}

class ConversationUpdated extends IMEvent {
  final String conversationJid;
  @override DateTime get timestamp => DateTime.now();
}

// Event Bus
class EventBus {
  final _controller = StreamController<IMEvent>.broadcast();

  Stream<IMEvent> get stream => _controller.stream;
  Stream<T> on<T extends IMEvent>() => stream.whereType<T>();
  void emit(IMEvent event) => _controller.add(event);
}
```

### 4.6 拆分后的 Provider

```dart
// ConnectionProvider (~150行)
class ConnectionProvider extends StateNotifier<ConnectionState> {
  // 连接状态管理、自动重连
}

// ConversationListProvider (~200行)
class ConversationListProvider extends StateNotifier<ConversationListState> {
  void _initialize() {
    _eventBus.on<ConversationUpdated>().listen(_handleUpdate);
  }
}

// MessageProvider (~300行)
class MessageProvider extends StateNotifier<MessageState> {
  final String conversationJid;

  void _initialize() {
    _eventBus.on<MessageReceived>()
      .where((e) => e.message.conversationJid == conversationJid)
      .listen(_handleNewMessage);
  }
}

// ContactProvider (~200行)
// GroupProvider (~200行)
```

---

## 5. 文件结构

```
lib/features/im/
├── domain/
│   ├── entities/
│   │   ├── parsed_stanza/           # 解析后的 stanza 类型
│   │   │   ├── parsed_xmpp_stanza.dart
│   │   │   ├── chat_message_stanza.dart
│   │   │   └── ...
│   │   └── events/                   # 领域事件
│   │       ├── im_event.dart
│   │       └── ...
│   ├── processors/                   # 处理器接口
│   │   ├── message_processor.dart
│   │   └── processing_result.dart
│   └── repositories/
│
├── data/
│   ├── parsers/                      # 解析器
│   │   ├── stanza_parser.dart
│   │   └── ...
│   ├── pipeline/                     # 消息管道
│   │   ├── message_pipeline.dart
│   │   ├── filters/
│   │   └── transformers/
│   ├── processors/                   # 处理器实现
│   │   ├── processor_registry.dart
│   │   └── ...
│   ├── persistence/                  # 持久化队列
│   │   └── persistence_queue.dart
│   ├── events/                       # 事件总线
│   │   └── event_bus.dart
│   └── datasources/
│       └── xmpp_datasource.dart      # 精简：只暴露单一 stanza 流
│
└── presentation/
    └── providers/                    # 拆分：每个 <300 行
        ├── connection_provider.dart
        ├── conversation_list_provider.dart
        ├── message_provider.dart
        ├── contact_provider.dart
        └── group_provider.dart
```

---

## 6. 预期收益

| 指标 | 改造前 | 改造后 | 改善 |
|------|--------|--------|------|
| DataSource 行数 | 3552 | ~800 | **-77%** |
| Provider 行数 | 3612 | ~1000 | **-72%** |
| 独立 Stream | 7 | 1 | **统一** |
| 消息类型扩展 | 修改 if-else | 添加 Processor | **可扩展** |
| 单元测试难度 | 高 | 低 | **易测试** |

---

## 7. 实现计划

### Phase 1: 定义类型系统（1-2天）
- [ ] ParsedXmppStanza 类型层次
- [ ] IMEvent 事件类型
- [ ] 不改动现有代码

### Phase 2: 实现 Parser 和 Pipeline（2-3天）
- [ ] StanzaParser 解析器
- [ ] MessagePipeline 管道
- [ ] 并行运行，逐步迁移

### Phase 3: 实现 Processor（2-3天）
- [ ] ProcessorRegistry
- [ ] 各类型 Processor
- [ ] 持久化队列

### Phase 4: 引入 EventBus（1天）
- [ ] 替换现有多流模式
- [ ] Provider 订阅 EventBus

### Phase 5: 拆分 Provider（3-4天）
- [ ] 逐个抽取职责
- [ ] 保持向后兼容

---

## 8. 待讨论

1. 业务功能完整性分析
2. 优先级确认
3. 风险评估
4. 测试策略

---

## 修订历史

| 日期 | 版本 | 描述 |
|------|------|------|
| 2025-11-17 | 1.0 | 初稿，技术架构设计 |
