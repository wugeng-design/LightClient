# Design: refactor-im-messaging

## 1. 设计哲学

### 1.1 Conversations 核心模式

Conversations 采用 **Manager 模式** + **Pipeline 架构**：

```
┌─────────────────────────────────────────────────────────────────┐
│ Conversations Architecture                                       │
│                                                                   │
│  UI Layer ──→ XmppConnectionService ──→ Managers (36个)          │
│                       │                                          │
│                       ├── MessageGenerator (构建出站消息)         │
│                       ├── MessageParser (解析入站消息)            │
│                       └── DatabaseBackend (持久化)               │
│                                                                   │
│  关键特点:                                                        │
│  ✓ Manager 之间通过 getManager() 直接调用，无广播                  │
│  ✓ 顺序执行启动流程，无并行竞态                                    │
│  ✓ 类型安全的 Manager 注册表                                      │
└─────────────────────────────────────────────────────────────────┘
```

### 1.2 arise_edx 当前问题

**EventBus 广播问题**：
- 11 个有状态订阅者 + 37 个 UI 消费者
- 每个事件广播给所有订阅者，每个订阅者用 `where()` 过滤
- 调试困难，事件流向不清晰

**启动流程竞态**：
- `Future.wait()` 导致 MAM 请求和群聊加入并行执行
- 会话缓存在 Bookmarks 同步后失效
- 可能导致 MAM 403 Forbidden 错误

### 1.3 改造策略

采用**渐进式改造**，分两阶段：
1. **Phase A**: 修复紧急问题（消息操作、启动竞态）
2. **Phase B**: 架构优化（可选，引入 Manager 模式）

### 1.4 架构决策：会话聚合 vs 全局服务

#### 问题背景

一个常见的架构问题：**事件和状态应该聚合到会话内部，还是由全局服务按 ID 操作？**

#### 两种模式对比

**模式 A：会话聚合根（DDD 风格）**
```dart
class ConversationContext {
  final String jid;

  // 聚合的状态
  final List<ImMessage> messages;
  final Map<String, ChatState> memberChatStates;
  final Map<String, PresenceStatus> memberPresences;
  final UnreadCounter unreadCounter;

  // 聚合的操作
  void sendMessage(String body);
  void markAsRead();
  void onMemberTyping(String memberJid);

  // 生命周期和会话一致
  void dispose() { /* 清理所有状态 */ }
}
```

**模式 B：全局服务按 ID 操作（当前采用）**
```dart
// 各个服务独立，通过 ID 操作
class MessageRepository {
  Future<List<ImMessage>> getByConversationId(String id);
}

class ChatStateManager {
  final Map<String, ChatState> _states;  // 全局状态池
  ChatState? getForJid(String jid);
}
```

#### 设计决策：采用模式 B

**理由**：

| 考虑因素 | 聚合根模式 | 全局服务模式（选择） |
|---------|-----------|---------------------|
| XMPP 消息到达 | 需先找 ConversationContext | 直接按 JID 处理 |
| 跨会话操作 | 复杂（如全局搜索） | 简单（Repository 直接查） |
| 内存占用 | 每个会话一套状态 | 按需加载 |
| 生命周期管理 | 需手动创建/销毁 | 无状态，不用管 |
| 在线状态共享 | 需跨会话同步 | 天然共享 |

**Conversations (Android) 验证**：
```java
// Conversation 类是"视图"，不是聚合根
public class Conversation {
    // 方法只是代理到全局服务
    public List<Message> getMessages() {
        return account.getXmppConnection()
            .getMessageArchiveService()
            .query(this);  // 按 ID 查询
    }
}
```

#### 分层隔离原则

```
┌─────────────────────────────────────────────────────────────┐
│ UI Layer: 按会话隔离（用户感知）                              │
│                                                              │
│   ChatDetailPage(jid1)        ChatDetailPage(jid2)          │
│         ↓                            ↓                       │
│   watch(messages(jid1))       watch(messages(jid2))         │
│   watch(typingState(jid1))    watch(typingState(jid2))      │
│                                                              │
│   ✓ 每个页面只关心自己的会话                                  │
│   ✓ Provider 按 JID 参数化                                   │
└─────────────────────────────────────────────────────────────┘
                          ↓
┌─────────────────────────────────────────────────────────────┐
│ Data Layer: 全局服务，按 ID 过滤                              │
│                                                              │
│   MessageRepository.getByConversationId(jid)                │
│   ChatStateManager.getForJid(jid)                           │
│   PresenceManager.getForJid(jid)                            │
│                                                              │
│   ✓ 无状态服务，按需查询                                      │
│   ✓ 跨会话操作简单                                           │
│   ✓ 生命周期独立于会话                                        │
└─────────────────────────────────────────────────────────────┘
```

#### 关键结论

1. **生命周期不和会话绑定**：消息持久化在数据库，会话关闭后仍存在
2. **状态属于全局池**：打字状态、在线状态由全局 Manager 管理，按 JID 查询
3. **UI 层按会话隔离**：通过 Provider 参数化实现用户感知的隔离
4. **跨会话状态共享**：同一用户的在线状态在多个会话中共享

---

## 2. Phase A: 紧急修复

### 2.1 消息操作管理器

```dart
/// 统一消息操作入口
class MessageOperationManager {
  final MessageRepository _messageRepo;
  final ConversationRepository _conversationRepo;
  final XmppOperationSender _operationSender;

  // 统一入口
  Future<Result<void>> edit(String messageId, String newBody);
  Future<Result<void>> retract(String messageId);
  Future<Result<String>> forward(ImMessage message, String targetJid);
  Future<Result<void>> delete(String messageId);

  // 内部统一的 lastMessage 更新
  Future<void> _syncConversationLastMessage(String conversationId);
}
```

### 2.2 修复启动流程竞态

**当前流程**（有竞态）：
```dart
await Future.wait([
    _syncRosterQuick(),
    _syncBookmarksQuick(),           // 加入群聊
    _fetchRemainingHistoricalMam(),  // MAM 请求 ← 竞态!
]);
```

**修复后**（顺序执行）：
```dart
// 阶段 2a: 加入群聊必须先完成
await _syncBookmarksQuick();  // 等待所有群聊加入完成

// 阶段 2b: 然后才能安全地发送 MAM 请求
await Future.wait([
    _syncRosterQuick(),
    _fetchRemainingHistoricalMam(),  // 现在安全了
]);
```

### 2.3 修复缓存失效

```dart
// 选项 A: 在发现新会话后清除缓存
final newJids = await _syncBookmarksQuick();
if (newJids.isNotEmpty) {
    _clearConversationsCache();  // 强制下次重新查询
}

// 选项 B: 直接使用新发现的 JID，无需依赖缓存
await _fetchMamForConversations(newJids, priority: false);
```

---

## 3. Phase B: 架构优化（可选）

### 3.1 从 EventBus 迁移到直接调用

**当前模式**（EventBus 广播）：
```dart
// 发送方
_eventBus.emit(MessageReceived(message));

// 接收方 (11 个订阅者)
_eventBus.on<MessageReceived>().listen((e) { ... });
```

**目标模式**（直接调用）：
```dart
// 定义 Manager 接口
abstract class MessageHandler {
  void onMessageReceived(ImMessage message);
}

// 注册表
class ManagerRegistry {
  final Map<Type, Object> _managers = {};

  T get<T>() => _managers[T] as T;
  void register<T>(T manager) => _managers[T] = manager;
}

// 使用
class ReceiveCoordinator {
  void _processMessage(ParsedMessage parsed) {
    // 直接调用，无广播
    _registry.get<ChatStateManager>().onMessageReceived(parsed);
    _registry.get<ReceiptHandler>().onMessageReceived(parsed);
    // ...
  }
}
```

### 3.2 分离高频事件 Stream

如果保留 EventBus，可以分离高频事件：

```dart
class EventBus {
  // 高频事件使用专用 Stream
  final _messageStream = StreamController<MessageReceived>.broadcast();
  final _presenceStream = StreamController<PresenceChanged>.broadcast();

  // 低频事件使用通用 Stream
  final _otherStream = StreamController<IMEventBase>.broadcast();

  void emit(IMEventBase event) {
    if (event is MessageReceived) {
      _messageStream.add(event);  // 只有消息订阅者收到
    } else if (event is PresenceChanged) {
      _presenceStream.add(event);  // 只有 Presence 订阅者收到
    } else {
      _otherStream.add(event);
    }
  }
}
```

---

## 4. 消息流完整设计

### 4.1 发送流程（保持现有）

```
用户操作
    ↓
MessageActionsProvider.send()
    ↓
SendCoordinator.sendMessage()
    ├─ 1. 乐观更新（先写库）
    ├─ 2. 序列化并发送
    └─ 3. 等待 SM 确认
```

### 4.2 接收流程（当前）

```
whixp.onMessage
    ↓
XmppStreamBridge
    ↓
ReceiveCoordinator.ingestMessage()
    ↓
_processStanza()
    ├─ 1. 解析 (Parser)
    ├─ 2. 处理 (Processor)
    ├─ 3. 持久化 (PersistenceQueue)
    └─ 4. 广播事件 (EventBus) ← 问题所在
    ↓
11 个订阅者过滤处理
    ↓
UI 通过 Drift Stream 更新
```

### 4.3 接收流程（改进后）

```
whixp.onMessage
    ↓
XmppStreamBridge
    ↓
ReceiveCoordinator.ingestMessage()
    ↓
_processStanza()
    ├─ 1. 解析 (Parser)
    ├─ 2. 处理 (Processor)
    ├─ 3. 持久化 (PersistenceQueue)
    └─ 4. 直接调用 Handler ← 改进点
           ├─ _chatStateHandler.onMessage()
           ├─ _receiptHandler.onMessage()
           └─ _mamSyncManager.onMessage()
    ↓
UI 通过 Drift Stream 更新
```

### 4.4 操作流程（新增）

```
用户长按消息 → MessageContextMenu
    ↓
根据权限显示菜单
    ↓
选择操作 (edit/retract/forward/delete)
    ↓
MessageOperationManager.xxx()
    ├─ 1. 权限校验
    ├─ 2. 发送 XMPP stanza
    ├─ 3. 更新本地数据库
    └─ 4. 同步 lastMessage ← 统一处理
    ↓
Drift Stream 通知 UI 更新
```

---

## 5. 启动流程编排

### 5.1 当前流程问题

```
ImLifecycleCoordinator._onConnected()
    ↓
initializeStreamBridge()     ← 同步，OK
    ↓
triggerDataSync()            ← 立即返回，后台执行
    │
    └─→ DataSyncCoordinator._runBackgroundSync()
        │
        ├─ 阶段 1: 首屏 MAM (顺序)
        │
        ├─ 阶段 2: Future.wait([    ← 问题!
        │     Roster,
        │     Bookmarks + 加入群聊,  ← 加入中
        │     剩余 MAM               ← 同时发送!
        │  ])
        │
        └─ 阶段 3: 新会话 MAM (依赖失效缓存)
```

### 5.2 修复后流程

```
ImLifecycleCoordinator._onConnected()
    ↓
initializeStreamBridge()
    ↓
triggerDataSync()
    │
    └─→ DataSyncCoordinator._runBackgroundSync()
        │
        ├─ 阶段 1: 首屏 MAM (顺序)
        │
        ├─ 阶段 2a: Bookmarks + 加入群聊 (顺序等待) ← 修复
        │
        ├─ 阶段 2b: Future.wait([   ← 加入完成后
        │     Roster,
        │     剩余 MAM              ← 现在安全
        │  ])
        │
        ├─ 阶段 3: 清除缓存 + 重新获取 ← 修复
        │
        └─ 阶段 4: 新会话 MAM
```

### 5.3 Conversations 启动对比

| 步骤 | Conversations | arise_edx (当前) | arise_edx (修复后) |
|------|---------------|-----------------|-------------------|
| 功能检测 | hasFeature() | 无 | 可选添加 |
| Carbons 启用 | 显式调用 | 无 | 可选添加 |
| 群聊加入 | 由 MUC Manager 处理 | Bookmarks 同步时 | 同步等待完成 |
| MAM 同步 | catchup() 顺序执行 | 并行执行 | 等加入完成后 |
| 竞态保护 | 顺序执行无竞态 | 有竞态 | 顺序保护 |

---

## 6. 数据库交互

### 6.1 lastMessage 更新方案

**新增方法**：
```dart
/// 强制更新内容（编辑/撤回场景）
Future<void> updateLastMessageContent({
  required String conversationId,
  required String content,
});

/// 清除 lastMessage（删除唯一消息时）
Future<void> clearLastMessage(String conversationId);
```

**使用场景**：
```dart
// 编辑消息
await _conversationRepo.updateLastMessageContent(
  conversationId: message.conversationId,
  content: newBody,
);

// 撤回消息
await _conversationRepo.updateLastMessageContent(
  conversationId: message.conversationId,
  content: '[消息已撤回]',
);

// 删除最后一条消息
final lastMessage = await _messageRepo.getLastForConversation(conversationId);
if (lastMessage != null) {
  await _conversationRepo.updateLastMessage(...);
} else {
  await _conversationRepo.clearLastMessage(conversationId);
}
```

---

## 7. UI 交互修复

### 7.1 引用消息跳转

```dart
// ChatBuildersFactory
chat_core.Builders build(
  ImColorScheme colors, {
  void Function(String replyToId)? onReplyTap,  // 新增
}) {
  return chat_core.Builders(
    textMessageBuilder: (context, message, ...) {
      return _bubbleBuilders.buildTextMessage(
        ...,
        onReplyTap,  // 传递
      );
    },
  );
}

// ChatDetailPage
void _handleReplyTap(String replyToId) {
  chatController.scrollToMessage(replyToId);
}
```

### 7.2 断开重连保持显示

```dart
Widget _buildMessageList() {
  final messagesAsync = ref.watch(messagesProvider);

  return messagesAsync.when(
    data: (messages) => _buildList(messages),

    loading: () {
      final cached = messagesAsync.valueOrNull;
      if (cached != null) {
        return Stack(children: [
          _buildList(cached),
          _ConnectionBanner(status: 'loading'),
        ]);
      }
      return LoadingIndicator();
    },

    error: (e, s) {
      final cached = messagesAsync.valueOrNull;
      if (cached != null) {
        return Stack(children: [
          _buildList(cached),          // 继续显示缓存 ← 关键
          _ConnectionBanner(status: 'error'),
        ]);
      }
      return ErrorWidget(error: e);
    },
  );
}
```

---

## 8. 测试策略

### 8.1 竞态条件测试

```dart
test('MAM 请求在群聊加入完成后发送', () async {
  // Arrange
  final joinCompleter = Completer<void>();
  when(mucManager.join(any)).thenAnswer((_) => joinCompleter.future);

  // Act
  coordinator.startSync();

  // Assert: MAM 请求不应在加入完成前发送
  await Future.delayed(Duration(milliseconds: 100));
  verifyNever(mamManager.query(any));

  // Complete join
  joinCompleter.complete();
  await Future.delayed(Duration(milliseconds: 100));

  // Now MAM should be called
  verify(mamManager.query(any)).called(greaterThan(0));
});
```

### 8.2 lastMessage 同步测试

```dart
test('编辑消息更新 lastMessage', () async {
  // Arrange
  final message = createMessage(body: 'old');
  await messageRepo.insert(message);

  // Act
  await manager.editMessage(
    messageId: message.id,
    newBody: 'new',
  );

  // Assert
  final conversation = await conversationRepo.getById(message.conversationId);
  expect(conversation.lastMessageBody, 'new');
});
```

---

## 9. 迁移计划

### Phase A (必须，4.5 天)

| 任务 | 工作量 | 优先级 |
|------|--------|--------|
| 创建 MessageOperationManager | 1 天 | P0 |
| 修复启动流程竞态 | 0.5 天 | P0 |
| 修复缓存失效 | 0.5 天 | P0 |
| UI 交互修复 | 1 天 | P0 |
| 测试验证 | 1.5 天 | P0 |

### Phase B (可选，3-5 天)

| 任务 | 工作量 | 优先级 |
|------|--------|--------|
| 分离高频事件 Stream | 1 天 | P2 |
| 引入 Manager 注册表 | 2 天 | P2 |
| 迁移订阅者到直接调用 | 2 天 | P2 |

---

## 10. 生命周期管理

### 10.1 当前架构评估

**总体评分：7.5/10** - 良好的生命周期管理，但关键路径仍有改进空间

| 维度 | 评分 | 评语 |
|------|------|------|
| 生命周期协调 | 8/10 | 事件驱动 + Provider onDispose，架构清晰 |
| 异步操作管理 | 7/10 | 有 `_isDisposed` 检查，但无 CancellationToken |
| 释放后保护 | 6/10 | 大部分有保护，ReceiveCoordinator 缺乏检查 |
| 竞态条件控制 | 7/10 | 用户切换完整，但缺乏测试覆盖 |
| 数据安全性 | 8/10 | 自动重试 + 事务保护 |

### 10.2 高风险问题

#### 问题 1：ReceiveCoordinator 无 dispose 保护

**现状**：
```dart
class ReceiveCoordinator {
  // ❌ 无 _isDisposed 标志
  void ingestMessage(Message message) {
    _stanzaController.add(...);  // dispose 后抛异常！
  }

  void dispose() {
    _subscription?.cancel();
    _stanzaController.close();  // 关闭后 add() 会抛异常
  }
}
```

**修复**：
```dart
class ReceiveCoordinator {
  bool _isDisposed = false;

  void ingestMessage(Message message) {
    if (_isDisposed) {
      imLogWarn('已 dispose，忽略消息', tag: 'ReceiveCoordinator');
      return;
    }
    _stanzaController.add(...);
  }

  void dispose() {
    _isDisposed = true;
    _subscription?.cancel();
    _stanzaController.close();
  }
}
```

#### 问题 2：MAM 同步无取消机制

**现状**：
```dart
// 长时间任务会执行到完成
Future<void> _syncConversationMam() async {
  for (final conv in conversations) {
    if (_isDisposed) return;  // 只在循环间检查
    await _fetchMam(conv);    // 单次可能耗时数秒
  }
}
```

**修复**：
```dart
class MamSyncManager {
  CancellationToken? _syncToken;

  Future<void> startSync() async {
    _syncToken = CancellationToken();
    await _syncConversationMam(_syncToken!);
  }

  void dispose() {
    _syncToken?.cancel();  // 立即取消
    _isDisposed = true;
  }

  Future<void> _fetchMam(conv, CancellationToken token) async {
    token.throwIfCancelled();  // 在关键点检查
    await _mamManager.query(...);
  }
}
```

#### 问题 3：快速断连重连竞态

**时序问题**：
```
t0: disconnect() 开始
t1: stopSync() → _isDisposed = true
t2: 后台任务仍在执行（检查点之间）
t3: connect() 调用 → 新任务启动
t4: 旧任务和新任务并行执行！
```

**修复**：
```dart
class DataSyncCoordinator {
  Future<void>? _backgroundSyncFuture;

  Future<void> stopSync() async {
    _isDisposed = true;
    // ✅ 等待后台任务完成
    if (_backgroundSyncFuture != null) {
      await _backgroundSyncFuture!.timeout(
        const Duration(seconds: 5),
        onTimeout: () => imLogWarn('后台任务超时', tag: 'DataSync'),
      );
    }
  }
}
```

### 10.3 生命周期标志规范

**每个有状态组件 MUST 遵循**：

```dart
class LifecycleComponent {
  bool _isInitialized = false;
  bool _isDisposed = false;

  void initialize() {
    if (_isDisposed) return;
    _isInitialized = true;
    // 初始化逻辑
  }

  Future<void> doAsyncWork() async {
    if (_isDisposed) {
      imLogWarn('已 dispose，忽略操作', tag: 'Component');
      return;
    }

    // ✅ 长时间操作中定期检查
    for (final item in items) {
      if (_isDisposed) return;
      await processItem(item);
    }
  }

  void dispose() {
    if (_isDisposed) return;  // 幂等性
    _isDisposed = true;
    _isInitialized = false;
    // 清理资源
  }
}
```

### 10.4 Provider 清理顺序

```
推荐顺序（后进先出）：
1. ImLifecycleCoordinator → 停止事件监听
2. DataSyncCoordinator → 停止后台任务
3. MamSyncManager → 取消 Gap Detection
4. XmppStreamBridge → 断开事件订阅
5. ReceiveCoordinator → 关闭处理流
6. PersistenceQueue → 最后关闭，确保数据持久化
```

### 10.5 断连时数据安全

**未发送消息处理流程**：

```
断连发生
    ↓
消息状态保持 failed/pendingSend（已持久化）
    ↓
重连成功
    ↓
ImLifecycleCoordinator 启动 Timer（2秒延迟）
    ↓
_retryFailedMessages()
    ├─ 检查 isConnected（而非 _isInitialized）
    ├─ 获取 pendingSend 消息（最多50条）
    ├─ 逐条重试，间隔200ms
    └─ 获取 failed 消息（最多50条，24小时内，重试<3次）
```

### 10.6 生命周期管理框架设计

#### 设计哲学

参考业界成熟模式，采用**分层混合架构**：

| 层级 | 模式 | 职责 |
|------|------|------|
| 应用层 | Lifecycle Owner | 管理整个 IM 模块生命周期 |
| 功能层 | Supervised Scope | 隔离独立任务，一个失败不影响其他 |
| 操作层 | Cancellation Token | 支持单个操作的取消 |
| 流层 | takeUntil | 声明式管理 Stream 订阅 |

#### 架构图

```
┌─────────────────────────────────────────────────────────────┐
│                    ImLifecycleManager                        │
│  状态机: connecting → connected → disconnecting → destroyed │
│  观察者: DataSync, MessageSender, MamSync, ...              │
└──────────────────────────┬──────────────────────────────────┘
                           │ 状态变化通知
           ┌───────────────┼───────────────┐
           ↓               ↓               ↓
┌──────────────────┐ ┌──────────────┐ ┌──────────────────┐
│ MessageSendScope │ │ UploadScope  │ │ MamSyncScope     │
│ (Supervised)     │ │ (Supervised) │ │ (Supervised)     │
│                  │ │              │ │                  │
│ ┌──────────────┐ │ │ ┌──────────┐ │ │ ┌──────────────┐ │
│ │ msg1 (独立) │ │ │ │ file1    │ │ │ │ conv1 MAM    │ │
│ │ msg2 (独立) │ │ │ │ file2    │ │ │ │ conv2 MAM    │ │
│ │ msg3 (失败) │←┘ │ │ (失败)   │←┘ │ │ (失败)       │←┘
│ └──────────────┘   │ └──────────┘   │ └──────────────┘   │
│   ↑ 不影响其他     │   ↑ 不影响     │   ↑ 不影响         │
└──────────────────┘ └──────────────┘ └──────────────────┘
```

#### 核心组件实现

**1. ImLifecycleManager - 状态机 + 观察者模式**

```dart
/// IM 生命周期状态
enum ImLifecycleState {
  initialized,    // IM 模块已初始化
  connecting,     // 正在连接 XMPP
  connected,      // 已连接，可以收发消息
  disconnecting,  // 正在断开（优雅关闭）
  disconnected,   // 已断开
  destroyed,      // 已销毁（不可恢复）
}

/// 观察者接口
abstract class ImLifecycleObserver {
  void onStateChanged(ImLifecycleState state);
  void onEvent(ImLifecycleEvent event);
}

/// 生命周期管理器
class ImLifecycleManager {
  ImLifecycleState _state = ImLifecycleState.initialized;
  final _observers = <ImLifecycleObserver>[];
  final _childScopes = <LifecycleScope>[];

  ImLifecycleState get state => _state;

  /// 注册观察者
  void addObserver(ImLifecycleObserver observer) {
    _observers.add(observer);
    observer.onStateChanged(_state);  // 立即通知当前状态
  }

  /// 创建子作用域（自动随生命周期销毁）
  LifecycleScope createScope(String name) {
    final scope = LifecycleScope(name);
    _childScopes.add(scope);
    return scope;
  }

  /// 状态转换
  Future<void> _transition(ImLifecycleState newState) async {
    if (_state == newState) return;
    _state = newState;
    for (final observer in _observers) {
      observer.onStateChanged(newState);
    }
  }

  /// 优雅关闭
  Future<void> shutdown() async {
    await _transition(ImLifecycleState.disconnecting);

    // 1. 通知所有观察者准备关闭
    for (final observer in _observers) {
      observer.onEvent(ImLifecycleEvent.onShutdownStart);
    }

    // 2. 销毁所有子作用域（有超时）
    await Future.wait(
      _childScopes.map((s) => s.dispose()),
    ).timeout(
      const Duration(seconds: 5),
      onTimeout: () {
        imLogWarn('子作用域关闭超时', tag: 'ImLifecycle');
      },
    );

    // 3. 清理
    _observers.clear();
    _childScopes.clear();

    await _transition(ImLifecycleState.destroyed);
  }
}
```

**2. LifecycleScope - 作用域管理**

```dart
/// 生命周期作用域（类似 Kotlin CoroutineScope）
class LifecycleScope {
  final String name;
  bool _isDisposed = false;

  final _subscriptions = <StreamSubscription>[];
  final _timers = <Timer>[];
  final _operations = <String, CancelableOperation>{};
  final _childScopes = <LifecycleScope>[];

  bool get isDisposed => _isDisposed;

  /// 在作用域内监听 Stream
  StreamSubscription<T> listen<T>(
    Stream<T> stream,
    void Function(T) onData,
  ) {
    _ensureNotDisposed();
    final sub = stream.listen((data) {
      if (!_isDisposed) onData(data);
    });
    _subscriptions.add(sub);
    return sub;
  }

  /// 在作用域内启动异步任务
  Future<T> launch<T>(
    String operationId,
    Future<T> Function() task, {
    Duration? timeout,
  }) async {
    _ensureNotDisposed();

    final operation = CancelableOperation.fromFuture(
      timeout != null ? task().timeout(timeout) : task(),
    );
    _operations[operationId] = operation;

    try {
      return await operation.value;
    } finally {
      _operations.remove(operationId);
    }
  }

  /// 创建子作用域
  LifecycleScope createChild(String childName) {
    _ensureNotDisposed();
    final child = LifecycleScope('$name/$childName');
    _childScopes.add(child);
    return child;
  }

  /// 销毁作用域
  Future<void> dispose() async {
    if (_isDisposed) return;
    _isDisposed = true;

    // 1. 取消所有操作
    for (final op in _operations.values) {
      op.cancel();
    }

    // 2. 销毁子作用域
    for (final child in _childScopes) {
      await child.dispose();
    }

    // 3. 取消订阅
    for (final sub in _subscriptions) {
      await sub.cancel();
    }

    // 4. 取消定时器
    for (final timer in _timers) {
      timer.cancel();
    }

    _operations.clear();
    _childScopes.clear();
    _subscriptions.clear();
    _timers.clear();
  }

  void _ensureNotDisposed() {
    if (_isDisposed) {
      throw StateError('Scope "$name" has been disposed');
    }
  }
}
```

**3. SupervisedScope - 隔离失败**

```dart
/// 监督作用域（一个任务失败不影响其他）
class SupervisedScope extends LifecycleScope {
  SupervisedScope(super.name);

  /// 启动受监督的任务（失败隔离）
  Future<T?> launchSupervised<T>(
    String operationId,
    Future<T> Function() task, {
    void Function(Object error)? onError,
  }) async {
    try {
      return await launch(operationId, task);
    } catch (e, stack) {
      // 错误隔离：记录但不传播
      imLogError(
        '监督任务失败: $operationId',
        tag: 'SupervisedScope',
        error: e,
        stackTrace: stack,
      );
      onError?.call(e);
      return null;  // 返回 null 而非抛出
    }
  }

  /// 批量启动（并行，互不影响）
  Future<List<T?>> launchAll<T>(
    Map<String, Future<T> Function()> tasks,
  ) async {
    return Future.wait(
      tasks.entries.map((e) => launchSupervised(e.key, e.value)),
    );
  }
}
```

**4. 流生命周期控制**

```dart
/// 流生命周期控制（takeUntil 模式）
class StreamLifecycleController {
  final _cancelController = StreamController<void>.broadcast();
  bool _isCancelled = false;

  /// 应用生命周期控制到 Stream
  Stream<T> bind<T>(Stream<T> stream) {
    return stream.takeWhile((_) => !_isCancelled);
  }

  /// 取消所有绑定的流
  void cancel() {
    _isCancelled = true;
    _cancelController.add(null);
  }

  Future<void> dispose() async {
    cancel();
    await _cancelController.close();
  }
}
```

#### Provider 集成

```dart
/// lib/features/im_v2/presentation/providers/lifecycle_providers.dart

/// IM 生命周期管理器
final imLifecycleManagerProvider = Provider<ImLifecycleManager>((ref) {
  final manager = ImLifecycleManager();
  ref.onDispose(() => manager.shutdown());
  return manager;
});

/// 消息发送作用域（独立失败隔离）
final messageSendScopeProvider = Provider<SupervisedScope>((ref) {
  final lifecycle = ref.watch(imLifecycleManagerProvider);
  final scope = lifecycle.createScope('message_send') as SupervisedScope;
  return scope;
});

/// 文件上传作用域
final fileUploadScopeProvider = Provider<SupervisedScope>((ref) {
  final lifecycle = ref.watch(imLifecycleManagerProvider);
  return lifecycle.createScope('file_upload') as SupervisedScope;
});

/// MAM 同步作用域
final mamSyncScopeProvider = Provider<SupervisedScope>((ref) {
  final lifecycle = ref.watch(imLifecycleManagerProvider);
  return lifecycle.createScope('mam_sync') as SupervisedScope;
});
```

#### 使用示例

```dart
// 消息发送（失败隔离）
class SendCoordinator implements ImLifecycleObserver {
  final SupervisedScope _scope;
  final ImLifecycleManager _lifecycle;

  SendCoordinator(this._scope, this._lifecycle) {
    _lifecycle.addObserver(this);
  }

  @override
  void onStateChanged(ImLifecycleState state) {
    if (state == ImLifecycleState.disconnecting) {
      // 优雅关闭：等待当前发送完成
      imLog('等待消息发送完成...', tag: 'SendCoordinator');
    }
  }

  Future<void> sendMessage(ImMessage message) async {
    await _scope.launchSupervised(
      'send_${message.id}',
      () => _doSend(message),
      onError: (e) {
        // 单条失败不影响其他
        _markAsFailed(message, e);
      },
    );
  }
}
```

#### 收益

| 问题 | 解决方案 |
|------|---------|
| dispose 后调用 | LifecycleScope._ensureNotDisposed() |
| 长任务无法取消 | CancelableOperation + 超时 |
| 一个失败全部失败 | SupervisedScope 隔离 |
| 快速断连重连 | ImLifecycleManager 状态机 |
| Stream 泄漏 | StreamLifecycleController.bind() |

---

## 11. 数据库层架构设计

### 11.1 当前架构评估

**总体评分：7.5/10**

| 维度 | 评分 | 评语 |
|------|------|------|
| 类型安全 | 9/10 | Drift ORM 编译期检查 |
| 多用户隔离 | 9/10 | 独立 DB 文件，比 UUID 关联更彻底 |
| 响应式查询 | 8/10 | watch() 自动更新，但链路过长 |
| 事务完整性 | 6/10 | 消息批量插入缺事务 |
| 生命周期管理 | 6/10 | 多账户切换时序问题 |

### 11.2 高风险问题修复

#### 问题 1：消息批量插入无事务

**现状**：
```dart
// MAM 同步 200 条消息，第 150 条失败
// 前 149 条已写入，数据不完整
for (final message in messageList) {
  await into(messages).insert(message);  // ❌ 无事务
}
```

**修复**：
```dart
Future<void> insertMessages(List<MessagesCompanion> messageList) async {
  await transaction(() async {  // ✅ 事务保护
    for (final message in messageList) {
      await into(messages).insert(message, mode: InsertMode.insertOrIgnore);
    }
  });
}
```

#### 问题 2：回显消息匹配不严谨

**现状**：
```dart
// 只检查消息 ID，可能跨会话误匹配
final existingById = await getById(messageId);
```

**修复**：
```dart
// 添加会话过滤
final existingById = await (select(messages)
  ..where((m) => m.id.equals(messageId)
                 & m.toJid.equals(conversationBareJid)))  // ✅ 会话过滤
  .getSingleOrNull();
```

#### 问题 3：customStatement 需手动通知

**现状**：
```dart
await customStatement('INSERT INTO ... ON CONFLICT ...');
db.notifyUpdates({...});  // 易遗漏
```

**修复**：
```dart
// 改用 Drift 原生操作（自动通知）
await into(conversations).insert(
  ConversationsCompanion(bareJid: Value(bareJid), unreadCount: Value(delta)),
  onConflict: DoUpdate((old) => ConversationsCompanion(
    unreadCount: Value(old.unreadCount + delta),
  )),
);
// 无需手动 notifyUpdates
```

### 11.3 混合数据源架构（XMPP + API）

#### 业务背景

```
未来架构：
├─ 社群（Community）
│   ├─ 公告群 → API 管理
│   ├─ 群发现 → API
│   └─ 成员管理 → API
├─ 普通群聊 → XMPP（保留）
└─ 单聊 → XMPP
```

#### 数据源协调策略

```
┌─────────────────────────────────────────────────────────────┐
│                    DataSourceCoordinator                     │
│                                                              │
│  职责：协调 XMPP 和 API 两个数据源                           │
│  原则：API 优先（业务数据），XMPP 补充（实时状态）            │
└──────────────────────────┬──────────────────────────────────┘
                           │
           ┌───────────────┼───────────────┐
           ↓               ↓               ↓
┌──────────────────┐ ┌──────────────┐ ┌──────────────────┐
│ API DataSource   │ │ Drift DB     │ │ XMPP DataSource  │
│                  │ │              │ │                  │
│ • 群信息         │ │ 统一存储层   │ │ • 实时消息       │
│ • 成员列表       │ │              │ │ • 在线状态       │
│ • 权限配置       │ │              │ │ • 打字状态       │
└──────────────────┘ └──────────────┘ └──────────────────┘
```

#### 数据源字段追踪

```dart
// 建议：为混合数据源添加来源追踪
class GroupMembers extends Table {
  // 现有字段...

  // 新增：数据来源追踪
  TextColumn get dataSource => text()
      .withDefault(const Constant('xmpp'))();  // 'xmpp' | 'api'

  IntColumn get lastApiSyncTime => integer().nullable()();
  IntColumn get lastXmppUpdateTime => integer().nullable()();
}

// 冲突解决策略
enum ConflictResolution {
  apiWins,      // API 数据优先（业务数据）
  xmppWins,     // XMPP 数据优先（实时状态）
  newerWins,    // 时间戳更新的优先
  mergeFields,  // 按字段合并
}
```

#### Repository 层适配

```dart
/// 混合数据源 Repository
abstract class GroupRepository {
  // 查询（优先本地，按需远程）
  Future<Group?> getGroup(String groupId);
  Stream<Group?> watchGroup(String groupId);

  // 同步（API → DB）
  Future<void> syncGroupFromApi(String groupId);

  // 更新（走 API，然后同步 DB）
  Future<void> updateGroupSettings(String groupId, GroupSettings settings);
}

/// 实现
class GroupRepositoryImpl implements GroupRepository {
  final GroupsDao _dao;
  final GroupApiClient _apiClient;
  final XmppMucManager _mucManager;

  @override
  Future<Group?> getGroup(String groupId) async {
    // 1. 先查本地
    final local = await _dao.getGroup(groupId);

    // 2. 检查是否需要刷新
    if (local != null && !_isStale(local)) {
      return local;
    }

    // 3. 从 API 刷新
    try {
      final remote = await _apiClient.getGroup(groupId);
      await _dao.upsertGroup(remote, dataSource: 'api');
      return remote;
    } catch (e) {
      // 降级返回本地数据
      return local;
    }
  }

  bool _isStale(Group group) {
    final staleDuration = const Duration(hours: 1);
    return DateTime.now().difference(group.lastApiSyncTime) > staleDuration;
  }
}
```

### 11.4 数据库生命周期改进

#### 当前问题

```dart
// 问题：异步 close() 与同步 Provider 状态不匹配
bool _isClosingDatabase = false;  // 同步标志

Future<void> closeDatabaseCache() async {
  _isClosingDatabase = true;
  await db.close();  // 异步操作
  _isClosingDatabase = false;
}
```

#### 改进方案：StateNotifier 管理

```dart
/// 数据库状态
enum DatabaseState {
  closed,
  opening,
  ready,
  closing,
}

/// 数据库生命周期管理器
class DatabaseLifecycleNotifier extends StateNotifier<DatabaseState> {
  AppDatabase? _currentDb;
  String? _currentUserJid;

  DatabaseLifecycleNotifier() : super(DatabaseState.closed);

  AppDatabase? get database => _currentDb;

  /// 切换账户
  Future<void> switchAccount(String newUserBareJid) async {
    if (_currentUserJid == newUserBareJid && _currentDb != null) {
      return;  // 同一用户，无需切换
    }

    // 1. 标记关闭中
    state = DatabaseState.closing;
    final oldDb = _currentDb;

    // 2. 立即创建新数据库（快速路径）
    state = DatabaseState.opening;
    _currentDb = AppDatabase(userBareJid: newUserBareJid);
    _currentUserJid = newUserBareJid;
    state = DatabaseState.ready;

    // 3. 后台清理旧数据库
    if (oldDb != null) {
      Future.delayed(const Duration(milliseconds: 100), () async {
        await oldDb.close();
      });
    }
  }

  /// 关闭所有
  Future<void> closeAll() async {
    state = DatabaseState.closing;
    await _currentDb?.close();
    _currentDb = null;
    _currentUserJid = null;
    state = DatabaseState.closed;
  }
}

/// Provider
final databaseLifecycleProvider =
    StateNotifierProvider<DatabaseLifecycleNotifier, DatabaseState>((ref) {
  final notifier = DatabaseLifecycleNotifier();
  ref.onDispose(() => notifier.closeAll());
  return notifier;
});

/// 数据库 Provider（依赖生命周期）
final appDatabaseProvider = Provider<AppDatabase?>((ref) {
  final state = ref.watch(databaseLifecycleProvider);
  if (state != DatabaseState.ready) {
    return null;  // 未就绪
  }
  return ref.watch(databaseLifecycleProvider.notifier).database;
});
```

### 11.5 Stream 订阅链优化

#### 当前问题

```
4 层 Stream 转换：
DAO.watch() → Repository.map() → Provider → UI

问题：Provider 依赖变化 → 整个链重建 → UI 闪烁
```

#### 改进方案：缓存和稳定化

```dart
/// 使用 keepAlive 稳定 Provider
final conversationMessagesProvider =
    StreamProvider.family<List<ImMessage>, String>((ref, conversationBareJid) {
  // 保持活跃，避免频繁重建
  ref.keepAlive();

  final repository = ref.watch(messageRepositoryProvider);
  return repository.watchMessages(conversationBareJid);
});

/// Repository 层缓存
class MessageRepositoryImpl implements MessageRepository {
  final _streamCache = <String, Stream<List<ImMessage>>>{};

  @override
  Stream<List<ImMessage>> watchMessages(String conversationBareJid) {
    // 缓存 Stream，避免重复创建
    return _streamCache.putIfAbsent(
      conversationBareJid,
      () => _messagesDao
          .watchMessages(conversationBareJid)
          .map((dbMessages) => dbMessages.map(toDomain).toList())
          .asBroadcastStream(),  // 支持多订阅
    );
  }
}
```

### 11.6 保留旧逻辑 + 新业务定制

#### 策略：适配器模式

```dart
/// 数据源适配器接口
abstract class GroupDataSource {
  Future<Group?> getGroup(String groupId);
  Future<List<GroupMember>> getMembers(String groupId);
  Stream<Group?> watchGroup(String groupId);
}

/// XMPP 实现（保留现有逻辑）
class XmppGroupDataSource implements GroupDataSource {
  final XmppMucManager _mucManager;
  final GroupsDao _dao;

  @override
  Future<Group?> getGroup(String groupId) async {
    // 现有 XMPP 逻辑
    return _dao.getGroup(groupId);
  }
}

/// API 实现（新业务）
class ApiGroupDataSource implements GroupDataSource {
  final GroupApiClient _apiClient;
  final GroupsDao _dao;

  @override
  Future<Group?> getGroup(String groupId) async {
    // API 优先
    final remote = await _apiClient.getGroup(groupId);
    await _dao.upsertGroup(remote, dataSource: 'api');
    return remote;
  }
}

/// 组合数据源（策略模式）
class CompositeGroupDataSource implements GroupDataSource {
  final XmppGroupDataSource _xmppSource;
  final ApiGroupDataSource _apiSource;

  @override
  Future<Group?> getGroup(String groupId) async {
    final group = await _dao.getGroup(groupId);

    // 根据群类型选择数据源
    if (group?.type == GroupType.community) {
      return _apiSource.getGroup(groupId);  // 社群走 API
    } else {
      return _xmppSource.getGroup(groupId); // 普通群走 XMPP
    }
  }
}
```

#### 配置驱动

```dart
/// 数据源配置
class DataSourceConfig {
  /// 群类型 → 数据源映射
  static DataSourceType getSourceForGroupType(GroupType type) {
    switch (type) {
      case GroupType.community:
      case GroupType.announcement:
        return DataSourceType.api;  // 社群和公告群走 API
      case GroupType.normal:
      case GroupType.private:
        return DataSourceType.xmpp; // 普通群走 XMPP
    }
  }

  /// 操作类型 → 数据源映射
  static DataSourceType getSourceForOperation(GroupOperation op) {
    switch (op) {
      case GroupOperation.discovery:
      case GroupOperation.memberManagement:
      case GroupOperation.settingsUpdate:
        return DataSourceType.api;  // 管理操作走 API
      case GroupOperation.sendMessage:
      case GroupOperation.receiveMessage:
      case GroupOperation.presence:
        return DataSourceType.xmpp; // 消息和状态走 XMPP
    }
  }
}
```

### 11.7 数据存储策略

#### 设计原则：DB 为源，内存为镜

```
┌───────────────────────────────────────────────────────────────────────┐
│ 数据存储策略：减少网络请求，保证数据可靠                               │
│                                                                        │
│  API/XMPP → 写入 DB → 触发 Stream → UI 更新                           │
│                ↓                                                       │
│           内存缓存（高频读，按需加载）                                 │
└───────────────────────────────────────────────────────────────────────┘
```

#### 存储分类

| 数据类型 | 存储位置 | 刷新时机 | 理由 |
|---------|---------|---------|------|
| **必须持久化** |
| 消息 | DB | MAM 同步 | 核心数据，必须持久 |
| 会话列表 | DB | 启动 + 增量更新 | 核心数据 |
| MAM 同步状态 | DB | 同步完成时 | 断点续传 |
| **业务数据入库** |
| 用户信息 | DB + 内存缓存 | 首次遇到 / 主动刷新 | 高频显示，跨会话共享 |
| 群信息 | DB + 内存缓存 | 进入群详情时 | 高频显示，低频变化 |
| 群成员 | DB + 内存缓存 | 进入成员列表时 | 数量可能多，懒加载 |
| 群列表 | DB + API 增量 | 启动 + 定期 | 减少 API 调用 |
| **仅内存** |
| Presence | 仅内存 | 实时推送 | 瞬态，无需持久 |
| ChatState | 仅内存 | 实时推送 | 打字指示器，瞬态 |
| 临时 UI 状态 | 仅内存 | 页面生命周期 | 无需持久 |

#### 数据流模式

```dart
/// 模式 1：DB 优先，API 惰性刷新（用户/群信息）
Future<UserInfo?> getUserInfo(String bareJid) async {
  // 1. 先查 DB
  final cached = await _dao.getUser(bareJid);
  if (cached != null && !_isStale(cached)) {
    return cached;  // 命中缓存
  }

  // 2. 缓存过期或不存在，从 API 拉取
  try {
    final remote = await _apiClient.getUserInfo(bareJid);
    await _dao.upsertUser(remote);  // 更新 DB
    return remote;
  } catch (e) {
    return cached;  // 降级返回旧数据
  }
}

/// 模式 2：API 推送 → DB → UI（群成员变更）
void _onMemberChanged(GroupMemberEvent event) {
  // 直接写 DB，Stream 自动通知 UI
  _dao.updateMember(event.groupId, event.member);
}

/// 模式 3：纯内存（Presence/ChatState）
class TransientStateNotifier {
  final _presences = <String, PresenceStatus>{};
  final _chatStates = <String, ChatState>{};

  // 不入库，内存直接处理
  void onPresenceReceived(PresenceEvent event) {
    _presences[event.bareJid] = event.status;
    _notifyListeners();
  }
}
```

#### 刷新策略

```dart
/// 数据刷新时机配置
class DataRefreshPolicy {
  // 用户信息：1 小时过期
  static const userInfoTTL = Duration(hours: 1);

  // 群信息：进入详情页时刷新
  static const groupInfoRefreshOn = [
    RefreshTrigger.enterGroupDetail,
    RefreshTrigger.pullToRefresh,
  ];

  // 群成员：进入成员列表时刷新
  static const groupMembersRefreshOn = [
    RefreshTrigger.enterMemberList,
    RefreshTrigger.memberCountMismatch,  // 本地和服务端数量不一致
  ];

  // 群列表：启动时 + 每 30 分钟
  static const groupListRefreshInterval = Duration(minutes: 30);
}
```

#### 收益

| 问题 | 解决方案 |
|------|---------|
| 每次打开都请求 API | DB 缓存 + TTL 判断 |
| 离线时无数据显示 | DB 持久化 |
| 数据量过大 | 按需加载 + 懒刷新 |
| 实时状态不准确 | Presence/ChatState 内存处理 |

---

## 12. 附录：当前 EventBus 订阅者

| 订阅者 | 监听事件 | 改造方案 |
|--------|---------|----------|
| TransientStateNotifier | ChatState, Presence, Error | 改为直接调用 |
| ConnectionProvider | ConnectionStateChanged | 保留（低频） |
| DataSyncCoordinator | RosterSync, GroupEvent | 改为 Completer |
| MamSyncManager | MamPage, MamMetadata | 改为直接调用 |
| ReceiptHandler | ReceiptRequested | 改为直接调用 |
| SubscriptionHandler | PresenceChanged | 改为直接调用 |
| MucRejoinHandler | GroupEventReceived | 改为直接调用 |
