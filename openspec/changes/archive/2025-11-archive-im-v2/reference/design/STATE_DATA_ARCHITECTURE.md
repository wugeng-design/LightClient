# IM V2 状态与数据架构设计

> **序号**: DOC-IM-005
> **创建日期**: 2025-11-18
> **最后更新**: 2025-11-20
> **状态**: 🔄 探索中 (基于 Pipeline 实现后的连接层设计)
> **前置文档**: DOC-IM-006, DOC-IM-008
> **后续文档**: DOC-IM-007
>
> **创建原因**: 定义 AsyncNotifier + Pipeline 双层架构，明确状态管理策略（UI 层设计后再设计连接方式）

---

## 1. 背景

### 1.1 问题

当前 IM V1 存在的问题：

- **ImNotifier 臃肿**: 3600+ 行，包含所有业务逻辑
- **职责不清**: UI 状态管理与业务流程混杂
- **难以测试**: 耦合度高，无法单独测试业务逻辑
- **数据流混乱**: 入站/出站处理分散各处
- **状态耦合 UI**: 状态随 Widget 销毁而丢失

### 1.2 目标

- 简化 Provider/Notifier 职责
- 清晰的数据流和职责边界
- 状态独立于 Widget，支持缓存
- 统一的 UI 访问入口
- 符合 Riverpod 惯用法

### 1.3 核心理念

**状态独立于 Widget 存在**

```dart
// 状态生命周期独立于 Widget
// Widget 只是状态的订阅者，不是拥有者
ref.watch(someProvider)  // 订阅，不拥有
```

这带来的好处：
- 后台可以更新状态（XMPP 消息到达）
- 状态跨页面持久
- 缓存机制天然支持
- 快速恢复 UI

---

## 2. 架构概览

### 2.1 分层结构（简化版）

```
┌─────────────────────────────────────────────────────┐
│              Presentation Layer                     │
│                (Pages / Widgets)                    │
│                                                     │
│  职责: UI 渲染、用户交互                             │
│  特点: 只是状态的订阅者，随时可销毁重建               │
└──────────────────┬──────────────────────────────────┘
                   │ watch / read
                   ▼
┌─────────────────────────────────────────────────────┐
│              State Layer (独立于 UI)                │
│              (AsyncNotifiers)                       │
│                                                     │
│  职责: 状态管理、业务逻辑、缓存                       │
│  特点: keepAlive 控制生命周期                        │
│                                                     │
│  - ConversationsNotifier (会话列表)                  │
│  - ConversationMessagesNotifier (单个会话消息)       │
│  - ImTransientStateNotifier (瞬态状态)               │
└──────────────────┬──────────────────────────────────┘
                   │ 调用 Pipeline
                   ▼
┌─────────────────────────────────────────────────────┐
│            Data Gateway Layer                       │
│               (Pipelines)                           │
│                                                     │
│  职责: 数据转换、协议处理、持久化                     │
│  特点: 统一的数据进出口                              │
│                                                     │
│  - MessagePipeline                                  │
│  - ConversationPipeline                             │
│  - PresencePipeline                                 │
└──────────────────┬──────────────────────────────────┘
                   │
              ┌────┴────┐
              ▼         ▼
┌─────────────────┐ ┌─────────────────┐
│   XMPP (whixp)  │ │ Database (Drift)│
└─────────────────┘ └─────────────────┘
```

### 2.2 数据流

#### 出站流程（用户操作）

```
User Action → Widget → Notifier.method() → Pipeline → XMPP/DB
```

#### 入站流程（服务器推送）

```
XMPP → Pipeline → Database
                     ↓
              Drift watch 触发
                     ↓
              Notifier.state 更新
                     ↓
              Widget 自动重建
```

#### 瞬态状态流程（输入指示等）

```
XMPP → Pipeline → Notifier.updateTransient() → Widget
```

### 2.3 为什么去掉 Orchestrator？

| Orchestrator 方案 | AsyncNotifier 方案 |
|-------------------|-------------------|
| UI → Orchestrator → Notifier | UI → Notifier |
| 多一层间接调用 | 直接调用 |
| 需要协调多个组件 | 内聚在 Notifier |
| 3 个 Provider 入口 | 1 个 Provider 入口 |

**结论**: AsyncNotifier 已经可以承担业务逻辑，不需要额外的 Orchestrator 层。

---

## 3. 组件设计

### 3.1 AsyncNotifier（状态 + 业务逻辑层）

#### 职责

- 管理状态
- 实现业务逻辑
- 调用 Pipeline 处理数据
- 提供统一的 UI 访问入口

#### ConversationMessages Notifier

```dart
/// 会话消息 Notifier - 数据 + 操作统一入口
@Riverpod(keepAlive: true)  // 缓存保持
class ConversationMessages extends _$ConversationMessages {
  late final MessagePipeline _pipeline;

  @override
  Stream<List<ImMessage>> build(String conversationId) {
    _pipeline = ref.watch(messagePipelineProvider);

    // 返回数据流，自动响应数据库变化
    return _pipeline.watchMessages(conversationId);
  }

  /// 发送消息
  Future<void> send(String content) async {
    // 1. 业务验证
    if (content.trim().isEmpty) {
      throw ValidationException('消息不能为空');
    }

    // 2. 创建消息
    final message = ImMessage.create(
      id: uuid.v4(),
      content: content,
      conversationId: arg,  // arg 是 build 参数
      status: MessageStatus.sending,
    );

    // 3. 调用 Pipeline
    await _pipeline.persistAndSend(message);
  }

  /// 撤回消息
  Future<void> recall(String messageId) async {
    // 1. 业务规则检查
    final message = await _pipeline.getMessage(messageId);
    if (message == null) {
      throw NotFoundException('消息不存在');
    }

    final elapsed = DateTime.now().difference(message.createdAt);
    if (elapsed.inMinutes > 2) {
      throw BusinessException('超过2分钟无法撤回');
    }

    // 2. 调用 Pipeline
    await _pipeline.recallMessage(messageId);
  }

  /// 标记已读
  Future<void> markAsRead() async {
    await _pipeline.markAllAsRead(arg);
    await _pipeline.sendReadReceipt(arg);
  }

  /// 重发失败消息
  Future<void> resend(String messageId) async {
    final message = await _pipeline.getMessage(messageId);
    if (message == null || message.status != MessageStatus.failed) {
      return;
    }

    await _pipeline.resendMessage(message);
  }
}
```

#### Conversations Notifier

```dart
/// 会话列表 Notifier
@Riverpod(keepAlive: true)  // 全局缓存
class Conversations extends _$Conversations {
  late final ConversationPipeline _pipeline;

  @override
  Stream<List<Conversation>> build() {
    _pipeline = ref.watch(conversationPipelineProvider);
    return _pipeline.watchConversationList();
  }

  /// 置顶会话
  Future<void> pin(String conversationId, bool isPinned) async {
    await _pipeline.updatePreference(conversationId, isPinned: isPinned);
  }

  /// 设置免打扰
  Future<void> mute(String conversationId, bool isMuted) async {
    await _pipeline.updatePreference(conversationId, isMuted: isMuted);
  }

  /// 删除会话
  Future<void> delete(String conversationId) async {
    await _pipeline.deleteConversation(conversationId);
  }

  /// 清空聊天记录
  Future<void> clearHistory(String conversationId) async {
    await _pipeline.deleteMessages(conversationId);
  }
}
```

#### ImTransientState Notifier

```dart
/// 瞬态状态 Notifier（输入指示、在线状态等）
@Riverpod(keepAlive: true)
class ImTransientState extends _$ImTransientState {
  @override
  ImTransientData build() => const ImTransientData();

  void setTyping(String jid, bool isTyping) {
    final newTyping = Map<String, bool>.from(state.typingIndicators);
    if (isTyping) {
      newTyping[jid] = true;
    } else {
      newTyping.remove(jid);
    }
    state = state.copyWith(typingIndicators: newTyping);
  }

  void setPresence(String jid, PresenceStatus status) {
    final newPresence = Map<String, PresenceStatus>.from(state.presenceStates);
    newPresence[jid] = status;
    state = state.copyWith(presenceStates: newPresence);
  }

  void setError(String? error) {
    state = state.copyWith(error: error);
  }

  void setSending(bool isSending) {
    state = state.copyWith(isSending: isSending);
  }
}

class ImTransientData {
  final Map<String, bool> typingIndicators;
  final Map<String, PresenceStatus> presenceStates;
  final String? error;
  final bool isSending;

  const ImTransientData({
    this.typingIndicators = const {},
    this.presenceStates = const {},
    this.error,
    this.isSending = false,
  });

  ImTransientData copyWith({...}) => ImTransientData(...);
}
```

### 3.2 Pipeline（数据网关层）

#### 职责

- 数据格式转换（Entity ↔ Model ↔ XMPP Stanza）
- 数据库读写
- XMPP 协议处理
- 不包含业务逻辑

#### MessagePipeline

```dart
/// 消息数据处理管道
class MessagePipeline {
  final XmppDataSource _xmppDataSource;
  final MessagesDao _messagesDao;
  final EventBus _eventBus;

  /// 发送消息（出站）
  Future<Result<ImMessage>> sendMessage(ImMessage message) async {
    // 1. 持久化（发送中状态）
    await _messagesDao.insert(message.toCompanion());

    // 2. 序列化为 XMPP stanza
    final stanza = MessageSerializer.toXml(message);

    // 3. 发送到服务器
    try {
      await _xmppDataSource.send(stanza);

      // 4. 更新状态为已发送
      await _messagesDao.updateStatus(message.id, MessageStatus.sent);

      return Result.success(message.copyWith(status: MessageStatus.sent));
    } catch (e) {
      // 5. 更新状态为失败
      await _messagesDao.updateStatus(message.id, MessageStatus.failed);
      return Result.failure(e);
    }
  }

  /// 处理入站消息
  void processInbound(XmlElement stanza) {
    // 1. 解析
    final message = MessageParser.parse(stanza);

    // 2. 持久化
    _messagesDao.insert(message.toCompanion());

    // 3. 分发事件（供 Orchestrator 处理）
    _eventBus.fire(MessageReceivedEvent(message));
  }

  /// 标记已读
  Future<void> markAsRead(String messageId) async {
    await _messagesDao.markAsRead(messageId);
  }

  /// 批量标记已读
  Future<void> markAllAsRead(String conversationId) async {
    await _messagesDao.markAllAsRead(conversationId);
  }

  /// 发送已读回执
  Future<void> sendReadReceipt(String conversationId) async {
    final stanza = ReceiptBuilder.buildRead(conversationId);
    await _xmppDataSource.send(stanza);
  }

  /// 撤回消息
  Future<Result<void>> recallMessage(String messageId) async {
    // 1. 发送撤回 stanza
    final stanza = MessageBuilder.buildRecall(messageId);
    await _xmppDataSource.send(stanza);

    // 2. 更新本地数据库
    await _messagesDao.markAsRecalled(messageId);

    return Result.success(null);
  }

  /// 获取消息
  Future<ImMessage?> getMessage(String messageId) async {
    final data = await _messagesDao.getById(messageId);
    return data?.toEntity();
  }
}
```

---

## 4. 缓存策略

### 4.1 状态独立于 Widget 的优势

```
场景: 用户打开会话 A → 返回 → 再次打开 A

传统方式:
├── 打开 A → 加载数据 → 渲染
├── 返回 → Widget 销毁 → 状态丢失
└── 再次打开 → 重新加载 😢

缓存方式:
├── 打开 A → 加载数据 → 渲染
├── 返回 → Widget 销毁 → 状态保留 (keepAlive)
└── 再次打开 → 立即渲染 🚀
```

### 4.2 缓存配置

```dart
// 全局缓存（不释放）
@Riverpod(keepAlive: true)
class Conversations extends _$Conversations { ... }

// 最近会话缓存（LRU 策略）
@Riverpod(keepAlive: true)
class ConversationMessages extends _$ConversationMessages { ... }

// 临时数据（自动释放）
@riverpod  // 默认 autoDispose
class SearchResults extends _$SearchResults { ... }
```

### 4.3 缓存策略表

| 数据类型 | 策略 | 原因 |
|----------|------|------|
| 会话列表 | `keepAlive: true` | 频繁访问，数据量小 |
| 最近 N 个会话消息 | `keepAlive` + LRU | 可能快速切换 |
| 联系人列表 | `keepAlive: true` | 多处使用 |
| 瞬态状态 | `keepAlive: true` | 全局共享 |
| 旧会话消息 | `autoDispose` | 不常访问 |
| 搜索结果 | `autoDispose` | 一次性使用 |

### 4.4 LRU 缓存管理

```dart
/// 缓存管理器
class ConversationCacheManager {
  final Ref _ref;
  final int _maxCached = 10;  // 最多缓存 10 个会话
  final List<String> _recentConvIds = [];

  /// 记录会话访问
  void onConversationOpened(String convId) {
    // 移到最前
    _recentConvIds.remove(convId);
    _recentConvIds.insert(0, convId);

    // 释放超出缓存的
    while (_recentConvIds.length > _maxCached) {
      final oldId = _recentConvIds.removeLast();
      _ref.invalidate(conversationMessagesProvider(oldId));
    }
  }
}

// Provider
final cacheManagerProvider = Provider((ref) => ConversationCacheManager(ref));

// 使用
void onConversationEnter(String convId) {
  ref.read(cacheManagerProvider).onConversationOpened(convId);
}
```

### 4.5 条件缓存

```dart
@riverpod
class ConversationMessages extends _$ConversationMessages {
  @override
  Stream<List<ImMessage>> build(String conversationId) {
    // 根据条件决定是否保持
    final isRecent = ref.watch(recentConversationIdsProvider)
        .contains(conversationId);

    if (isRecent) {
      ref.keepAlive();  // 保持缓存
    }

    return pipeline.watchMessages(conversationId);
  }
}
```

### 4.6 内存管理

```dart
// 监控缓存状态
@riverpod
class CacheStats extends _$CacheStats {
  @override
  CacheInfo build() {
    return CacheInfo(
      cachedConversations: _countCachedProviders(),
      estimatedMemory: _estimateMemoryUsage(),
    );
  }
}

// 内存警告时清理
void onMemoryWarning() {
  // 只保留最近 3 个会话
  ref.read(cacheManagerProvider).shrinkTo(3);
}
```

---

## 5. Provider 设计

### 5.1 依赖图

```dart
// 基础设施
final xmppDataSourceProvider = Provider(...);
final databaseProvider = Provider(...);
final eventBusProvider = Provider(...);

// DAO
final messagesDaoProvider = Provider((ref) {
  return MessagesDao(ref.watch(databaseProvider));
});

// Pipeline
final messagePipelineProvider = Provider((ref) {
  return MessagePipeline(
    ref.watch(xmppDataSourceProvider),
    ref.watch(messagesDaoProvider),
    ref.watch(eventBusProvider),
  );
});

// AsyncNotifier: 消息列表（数据 + 操作）
// 见 3.1 节 ConversationMessages Notifier

// AsyncNotifier: 会话列表
// 见 3.1 节 Conversations Notifier

// AsyncNotifier: 瞬态状态
// 见 3.1 节 ImTransientState Notifier
```

> **架构简化**: 直接通过 AsyncNotifier 管理状态和业务逻辑，无需 Orchestrator 中间层

### 5.2 UI 使用示例

```dart
class ChatPage extends ConsumerWidget {
  final String conversationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 订阅消息列表（AsyncNotifier + Stream）
    final messagesAsync = ref.watch(conversationMessagesProvider(conversationId));

    // 订阅瞬态状态
    final isSending = ref.watch(
      imTransientStateProvider.select((s) => s.isSending)
    );

    // 监听错误
    ref.listen(imTransientStateProvider.select((s) => s.error), (prev, next) {
      if (next != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(next)));
      }
    });

    return Column(
      children: [
        // 消息列表
        Expanded(
          child: messagesAsync.when(
            data: (messages) => MessageListView(messages: messages),
            loading: () => LoadingIndicator(),
            error: (e, _) => ErrorView(error: e),
          ),
        ),

        // 输入框
        MessageInputWidget(
          isSending: isSending,
          onSend: (content) {
            // 直接调用 Notifier 方法
            ref.read(conversationMessagesProvider(conversationId).notifier)
                .send(content);
          },
        ),
      ],
    );
  }
}
```

---

## 6. 事件机制

### 6.1 入站事件处理

> **注意**: 在 Database-driven 模式下，大部分事件通过 Drift watch 自动处理，
> 只有瞬态事件（输入指示、在线状态）需要通过 EventBus 分发。

```dart
/// 瞬态事件订阅（在 ImTransientStateNotifier 中设置）
void _subscribeToTransientEvents() {
  final eventBus = ref.read(eventBusProvider);

  // 输入指示事件
  eventBus.on<ChatStateChanged>().listen((event) {
    setTyping(event.jid, event.state == ChatState.composing);
  });

  // 在线状态事件
  eventBus.on<PresenceChanged>().listen((event) {
    setPresence(event.jid, event.status);
  });

  // 系统错误事件
  eventBus.on<SystemError>().listen((event) {
    setError(event.userMessage);
  });
}
```

---

## 7. 测试策略

### 7.1 Notifier 单元测试

```dart
void main() {
  group('ConversationMessages Notifier', () {
    late MockMessagePipeline mockPipeline;
    late ProviderContainer container;

    setUp(() {
      mockPipeline = MockMessagePipeline();
      container = ProviderContainer(
        overrides: [
          messagePipelineProvider.overrideWithValue(mockPipeline),
        ],
      );
    });

    test('send should call pipeline.persistAndSend', () async {
      // Arrange
      when(mockPipeline.persistAndSend(any))
          .thenAnswer((_) async => Result.success(message));

      // Act
      final notifier = container.read(
        conversationMessagesProvider('conv123').notifier
      );
      await notifier.send('Hello');

      // Assert
      verify(mockPipeline.persistAndSend(any)).called(1);
    });

    test('recall should fail if over 2 minutes', () async {
      // Arrange
      final oldMessage = message.copyWith(
        createdAt: DateTime.now().subtract(Duration(minutes: 3)),
      );
      when(mockPipeline.getMessage(any)).thenAnswer((_) async => oldMessage);

      // Act & Assert
      final notifier = container.read(
        conversationMessagesProvider('conv123').notifier
      );
      expect(
        () => notifier.recall('msg_id'),
        throwsA(isA<BusinessException>()),
      );
    });
  });
}
```

### 7.2 Pipeline 集成测试

```dart
void main() {
  group('MessagePipeline', () {
    late MessagePipeline pipeline;
    late AppDatabase db;

    setUp(() async {
      db = AppDatabase.memory();
      pipeline = MessagePipeline(MockXmppDataSource(), MessagesDao(db), EventBus());
    });

    test('sendMessage should persist and update status', () async {
      // Arrange
      final message = createTestMessage();

      // Act
      await pipeline.sendMessage(message);

      // Assert
      final saved = await pipeline.getMessage(message.id);
      expect(saved?.status, MessageStatus.sent);
    });
  });
}
```

---

## 8. 迁移计划

### 8.1 从 V1 迁移到 V2

| 阶段 | 任务 | 工时 |
|------|------|------|
| 1 | 创建 Pipeline 基础结构 | 4h |
| 2 | 创建 Orchestrator 基础结构 | 4h |
| 3 | 迁移发送消息流程 | 3h |
| 4 | 迁移接收消息流程 | 3h |
| 5 | 简化 ImNotifier | 4h |
| 6 | 编写测试 | 4h |
| 7 | 集成验证 | 2h |

**总计**: 24h

### 8.2 文件变更

**新增**:
- `domain/orchestrators/message_orchestrator.dart`
- `domain/orchestrators/conversation_orchestrator.dart`
- `data/pipeline/message_pipeline.dart`
- `data/pipeline/presence_pipeline.dart`

**修改**:
- `presentation/providers/im_notifier.dart` (大幅简化)
- `presentation/providers/im_providers.dart` (新增 Provider)

**删除**:
- 无（渐进式重构）

---

## 9. 与其他文档的关系

- **STABILITY_OPTIMIZATION_PLAN.md**: 本架构是稳定性优化的基础
- **IM_UI_ARCHITECTURE.md**: UI 层通过 Orchestrator 与底层交互
- **IM_DESIGN_AND_DECISION.md**: 本设计遵循已有的技术决策

---

## 10. 附录

### 10.1 为什么选择 AsyncNotifier？

| 传统方式 | AsyncNotifier 方式 |
|---------|-------------------|
| StateNotifier + 独立方法类 | 数据 + 操作合一 |
| 多个 Provider 入口 | 单一入口 |
| 需要手动管理生命周期 | 自动管理 |
| 代码分散 | 代码内聚 |

对于 IM 场景，AsyncNotifier 的优势：
- **统一入口**: UI 只需 watch 一个 Provider
- **自动缓存**: keepAlive + LRU 策略
- **Stream 支持**: 自动响应数据库变化
- **方法直调**: 无需中间层转发

### 10.2 与 BLoC 的对比

| BLoC | AsyncNotifier |
|------|---------------|
| Event → State | Method → State |
| 显式事件类 | 直接方法调用 |
| 单向数据流 | 单向数据流 |
| 学习曲线高 | 更直观 |

本方案保持了单向数据流，但 API 更直观，更符合 Riverpod 惯用法。

---

**文档版本**: 2.0
**创建时间**: 2025-11-19
**更新时间**: 2025-11-20
**作者**: Claude
**审核状态**: 架构讨论完成

**主要更新**:
- 简化架构：去掉 Orchestrator 层，业务逻辑移入 AsyncNotifier
- 新增缓存策略：状态独立于 Widget，支持 LRU 缓存
- Pipeline 作为统一数据网关
- 符合 Riverpod 惯用法
