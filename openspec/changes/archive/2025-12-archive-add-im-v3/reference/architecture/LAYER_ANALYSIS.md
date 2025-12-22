# IM V2 层次结构分析

> 回答：Pipeline 和 Domain 层的重合度、XMPP 解析/发送所在层、完整数据流

---

## ✅ 实施状态更新 (2025-11-25)

| 任务 | 状态 | 说明 |
|------|------|------|
| UseCase层 | ✅ 已完成 | 4个核心UseCase已实现 |
| Repository层 | ✅ 已完成 | 接口+实现完整 |
| Processor移到Data层 | ✅ 已完成 | 在 `data/processors/` |
| ParsedMessage移到Data层 | ✅ 已完成 | 在 `data/stanzas/` |
| Provider集成UseCase | ✅ 已完成 | 6个Provider |

---

## 📌 架构讨论与最终决策 (2025-11-20)

### 讨论背景

在完成Phase 0-10后，对当前架构的分层设计产生了讨论：
1. **Processor应该在哪一层？** Domain还是Data？
2. **ParsedMessage的定位是什么？** 领域实体还是DTO？
3. **是否需要UseCase层？** 当前Provider直接调用DataSource

### 关键发现

#### 1. **需要引入UseCase层** ✅

**原因**：
- Auth模块的role会参与进来，控制权限（例如：学生非工作时间禁止发消息）
- 跨模块业务逻辑需要协调（auth + im + 其他模块）
- 需要隔离UI和IM系统（UI不应知道XMPP存在）

**决策**：**必须引入UseCase层**

#### 2. **Processor应该在Data层** ✅ ⭐ 架构修正

**最初判断**（错误）：
> "Processor包含了IM的一些隐式的业务逻辑，会将指令分解为IM的事件和消息"
>
> 因此应该在Domain层

**修正后的判断**（正确）：
> "Processor更倾向于XMPP的协议有关性，感觉和DTO应该一起放Data那一层"

**重新分析Processor的本质**：

```dart
class MessageProcessor {
  List<ImEvent> process(ParsedMessage stanza) {
    // ⚠️ 检查XEP-0184（XMPP特定的Receipt扩展）
    if (stanza.isReceipt) {
      return [MessageDelivered(...)];
    }

    // ⚠️ 检查XEP-0333（XMPP特定的Chat Markers）
    if (stanza.isDisplayed) {
      return [MessageRead(...)];
    }

    // ⚠️ 检查XEP-0424（XMPP特定的Message Retraction）
    if (stanza.isRetract) {
      return [MessageRetracted(...)];
    }
  }
}
```

**关键发现**：
- Processor理解的是**XMPP协议的语义**（XEP-0184、XEP-0333等）
- 如果切换到Matrix协议，Processor需要**完全重写**（Matrix用`m.receipt`、`m.read`等）
- Processor的本质是**协议适配器**：XMPP Stanza → 通用IM Event

**Processor = 协议适配器**，不是领域逻辑：

```
Parser (Data):     XML → ParsedMessage（结构解析）
                    ↓
Processor (Data):  ParsedMessage → ImEvent（协议适配）⚠️
                    ↓
UseCase (Domain):  ImEvent → 业务逻辑（权限检查、规则处理）
```

**正确理由**：
1. Processor包含XMPP协议特定的知识（XEP扩展）
2. 协议切换时需要完全替换Processor
3. Domain层应该100%协议无关
4. Processor是Data层向Domain层的适配器

#### 3. **ParsedMessage应该移到Data层** ✅

**理由**：
> "只是为了简化XML的成本，是一种数据表达，不涉及什么操作"

- ParsedMessage是**Parser的输出DTO**
- 只是XML的简化表达，不包含业务逻辑
- 应该在`data/dto/`而非`domain/stanzas/`

**重构决策**：
- 移动到`data/dto/message_dto.dart`（重命名）
- Domain层的Processor可以依赖Data层的DTO（Clean Architecture允许）

### 最终架构方案（修正版）

```
┌─────────────────────────────────────────────────────────────┐
│                  Presentation Layer                          │
│  Provider → UseCase (权限控制 + 跨模块协调)                  │
└──────────────────────────┬──────────────────────────────────┘
                           ▼
┌─────────────────────────────────────────────────────────────┐
│                   Domain Layer                               │
│  ✅ 100% 协议无关                                            │
│                                                             │
│  • UseCase (权限 + 审核 + 业务编排)                         │
│  • Repository Interface                                      │
│  • Entity (ImMessage, ImPresence)                            │
│  • Event (IMEvent - 通用事件定义)                           │
│  • Action (PersistenceAction)                                │
└──────────────────────────┬──────────────────────────────────┘
                           ▲
                           │ 通用Event（协议无关）
                           │
┌──────────────────────────┴──────────────────────────────────┐
│                    Data Layer                                │
│  ⚠️ XMPP协议相关                                             │
│                                                             │
│  • Repository Implementation                                 │
│  • Pipeline (流程编排)                                       │
│  • Processor (协议适配：DTO → Event) ⭐ 移到这里             │
│  • Parser (结构转换：XML → DTO)                             │
│  • DTO (ParsedMessage, ParsedPresence, ParsedIQ)            │
│  • DataSource (XMPP连接)                                     │
│  • DAO (数据库访问)                                          │
└─────────────────────────────────────────────────────────────┘
```

**关键依赖关系（修正）**：
- ✅ Presentation → Domain (UseCase)
- ✅ Domain (UseCase) → Domain (Repository Interface)
- ✅ Domain **完全不依赖** Data ← **100%协议无关**
- ✅ Data (Processor) → Domain (Event接口) ← **依赖抽象**
- ✅ Data (Repository Impl) → Domain (Repository Interface) ← 依赖倒置
- ❌ Domain 不依赖 Data 的任何实现

**架构优势**：
1. **Domain层100%协议无关** - 切换协议时Domain层无需修改
2. **Data层作为适配器** - Processor适配XMPP到通用Event
3. **符合依赖倒置原则** - 低层模块依赖高层抽象
4. **协议切换成本降低** - 只需替换Data层（20-30小时）

---

## 1. 当前实际层次结构

### 1.1 文件位置清单

| 组件 | 文件路径 | 当前所在层 | 应该在哪层？ |
|------|---------|-----------|------------|
| **连接管理** |
| XmppConnection | `data/datasources/xmpp_connection.dart` | Data ✅ | Data |
| **Pipeline 编排** |
| InboundPipeline | `data/pipeline/inbound_pipeline.dart` | Data ✅ | Data |
| OutboundPipeline | `data/pipeline/outbound_pipeline.dart` | Data ✅ | Data |
| **解析/序列化** |
| MessageParser | `data/parsers/message_parser.dart` | Data ✅ | Data |
| PresenceParser | `data/parsers/presence_parser.dart` | Data ✅ | Data |
| IQParser | `data/parsers/iq_parser.dart` | Data ✅ | Data |
| MessageSerializer | `data/outbound/message_serializer.dart` | Data ✅ | Data |
| **协议适配（Processor）** |
| MessageProcessor | `domain/processors/message_processor.dart` | Domain ❌ | **Data** ⭐ |
| PresenceProcessor | `domain/processors/presence_processor.dart` | Domain ❌ | **Data** ⭐ |
| ProcessorRegistry | `domain/processors/processor_registry.dart` | Domain ❌ | **Data** ⭐ |
| **持久化** |
| PersistenceQueue | `data/persistence/persistence_queue.dart` | Data ✅ | Data |
| **实体和事件** |
| ImMessage | `domain/entities/im_message.dart` | Domain ✅ | Domain |
| IMEvent | `domain/events/im_event.dart` | Domain ✅ | Domain |
| PersistenceAction | `domain/actions/persistence_action.dart` | Domain ✅ | Domain |
| **中间对象** |
| ParsedMessage | `domain/stanzas/parsed_xmpp_stanza.dart` | Domain ❌ | **应该在 Data!** |
| **缺失层** |
| UseCase | ❌ 不存在 | - | **应该有！** |
| Repository 接口 | ❌ 不存在 | - | **应该有！** |

### 1.2 架构问题总结（已修正）

#### ✅ 修正 1: Processor 移到 Data 层

**之前的错误**：
```
MessageProcessor (Domain) ← 错误位置
    ↓ 依赖
ParsedMessage (Domain，实际是DTO)
    ↑ 产出自
MessageParser (Data)
```

**问题**：Domain层不应该依赖Data层的输出类型。

**修正后的架构**：
```
MessageParser (Data)
    ↓ 产出
ParsedMessage (Data DTO)
    ↓ 输入
MessageProcessor (Data) ← ⭐ 正确位置（协议适配器）
    ↓ 产出
ImEvent (Domain) ← 通用事件（协议无关）
    ↓ 消费
UseCase (Domain)
```

**修正理由**：
- Processor是XMPP协议适配器，不是领域逻辑
- Processor理解XEP扩展（XMPP特定）
- 协议切换时需要完全替换Processor
- Domain层现在100%协议无关

#### ❌ 问题 2: 缺少 UseCase 层

当前流程：
```
UI → Provider → Pipeline → Processor → Database
```

应该是：
```
UI → Provider → UseCase → Repository → Pipeline → Database
```

#### ❌ 问题 3: ParsedMessage 位置错误

`ParsedMessage` 是 Parser 的输出，应该是 Data 层的 DTO（数据传输对象），而不是 Domain 实体。

---

## 2. Pipeline 和 Domain 的重合度分析

### 2.1 职责划分

| 组件 | 层次 | 职责 | 包含业务逻辑？ |
|------|------|------|--------------|
| **Pipeline** | Data | 编排流程（Parser → Processor → Queue → EventBus） | ❌ 不包含 |
| **Processor** | Domain | 判断消息类型、生成事件、生成持久化操作 | ✅ 包含 |
| **Parser** | Data | XML → ParsedMessage（纯转换，无业务逻辑） | ❌ 不包含 |
| **Serializer** | Data | ImMessage → XML（纯转换，无业务逻辑） | ❌ 不包含 |

### 2.2 重合度评估

**结论：Pipeline 和 Domain 基本不重合，但存在依赖倒置问题**

- Pipeline 是**编排器**，不包含业务逻辑 ✅
- Processor 是**业务逻辑处理器**，包含业务规则 ✅
- 但 Processor 依赖 Parser 的输出类型（ParsedMessage），违反了依赖倒置原则 ❌

---

## 3. XMPP 解析和发送所在层

### 3.1 入站流程（XMPP → 应用）

```
XMPP Server (外部)
    ↓
whixp.onMessage (库层)
    ↓
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
XmppConnection.onMessage (Data 层)
    ↓ XmlElement
InboundPipeline.ingestMessage (Data 层)
    ↓
MessageParser.parse (Data 层)
    ↓ ParsedMessage (应该是 Data DTO)
MessageProcessor.process (Domain 层) ⚠️ 依赖倒置问题
    ↓ ProcessResult { events, actions }
InboundPipeline 分发：
    ├─ Actions → PersistenceQueue (Data 层) → Database
    └─ Events → EventBus (Core 层) → Provider 监听
                                         ↓
                            ┌────────────┴──────────────┐
                            ↓                           ↓
                    TransientStateProvider      ConnectionProvider
                    (聊天状态/在线状态/错误)      (连接状态)
                            ↓                           ↓
                          UI                           UI

同时：
Database (Data 层)
    ↓ Drift watch
Provider (Presentation 层)
    ↓ 持久化数据
UI (Presentation 层)
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
```

**层次归属**：
- **XMPP 解析**：`MessageParser` 在 **Data 层** ✅
- **业务处理**：`MessageProcessor` 在 **Domain 层** ⚠️（但依赖 Data 输出）

**Events 的消费者**：
- `TransientStateProvider` 监听：
  - `ChatStateChanged` - 聊天状态（正在输入...）
  - `PresenceChanged` - 在线状态（在线/离线/忙碌）
  - `SystemError` - 系统错误（显示 toast）
- `ConnectionProvider` 监听：
  - `ConnectionStateChanged` - 连接状态（连接中/已连接/断开）

**Actions 的消费者**：
- `PersistenceQueue` 执行数据库操作：
  - `SaveMessage` - 保存新消息
  - `UpdateMessageStatus` - 更新消息状态（已发送/已送达/已读）
  - `MarkMessageAsRead` - 标记消息为已读
  - `RetractMessage` - 撤回消息
  - `IncrementUnreadCount` - 增加未读数
  - 等等...

### 3.2 出站流程（应用 → XMPP）

```
UI (Presentation 层)
    ↓ 调用 Provider 方法
Provider (Presentation 层)
    ↓ ❌ 当前直接调用 Pipeline（跳过 UseCase）
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
OutboundPipeline.sendMessage (Data 层)
    ↓
PersistenceQueue (Data 层) - 保存 status=sending
    ↓
MessageSerializer.serializeMessage (Data 层)
    ↓ XmlElement
XmppConnection.sendXml (Data 层)
    ↓
whixp.sendMessage (库层)
    ↓
XMPP Server (外部)
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
```

**层次归属**：
- **XMPP 发送**：`MessageSerializer` + `XmppConnection` 在 **Data 层** ✅

---

## 4. 完整数据流（UI 显示和事件）

### 4.1 场景：显示会话列表

**数据源**：Database (Drift watch)

```
Database (Data 层)
    ↓ watch conversationsDao.watchAllConversations()
ConversationListProvider (Presentation 层)
    ↓ AsyncValue<List<Conversation>>
ConversationListPage (Presentation 层)
    ↓ UI 渲染
用户看到会话列表
```

**特点**：
- 数据库是唯一真相源 ✅
- 自动响应式更新（Drift watch） ✅
- 不依赖 EventBus ✅

### 4.2 场景：显示某个会话的消息列表

**数据源**：Database (Drift watch)

```
Database (Data 层)
    ↓ watch messagesDao.watchMessagesInConversation(conversationId)
MessageListProvider (Presentation 层)
    ↓ AsyncValue<List<ImMessage>>
ChatDetailPage (Presentation 层)
    ↓ UI 渲染
用户看到消息列表
```

### 4.3 场景：监听瞬态事件（输入状态、在线状态）

**数据源**：EventBus

```
XMPP Server 发送 <message><composing/></message>
    ↓
InboundPipeline (Data 层)
    ↓ MessageProcessor 生成 ChatStateChanged 事件
EventBus.emit(ChatStateChanged) (Core 层)
    ↓
TransientStateProvider (Presentation 层)
    ↓ 监听 EventBus.on<ChatStateChanged>()
    ↓ 更新 state.chatStates[jid] = ChatState.composing
UI (Presentation 层)
    ↓ watch transientStateProvider
    ↓ 显示 "正在输入..."
```

**特点**：
- 不持久化到数据库 ✅
- 实时性高 ✅
- 适用于瞬态状态 ✅
- 自动 LRU 淘汰（避免内存泄漏）✅

**实际代码**：
```dart
// presentation/providers/transient_state_provider.dart
class TransientStateNotifier extends StateNotifier<ImTransientState> {
  TransientStateNotifier(EventBus eventBus) {
    // 订阅瞬态事件
    eventBus.on<ChatStateChanged>().listen(_handleChatStateChanged);
    eventBus.on<PresenceChanged>().listen(_handlePresenceChanged);
    eventBus.on<SystemError>().listen(_handleSystemError);
  }

  void _handleChatStateChanged(ChatStateChanged event) {
    // 更新状态供 UI 使用
    state = state.copyWith(
      chatStates: {...state.chatStates, event.jid: event.state}
    );
  }
}

// UI 使用
final isTyping = ref.watch(isUserTypingProvider(targetJid));
if (isTyping) {
  Text('正在输入...');
}
```

### 4.4 场景：用户发送消息

**当前流程（有问题）**：

```
UI 点击发送按钮
    ↓
Provider.sendMessage()
    ↓ ❌ 直接调用 Pipeline（跳过 UseCase）
OutboundPipeline.sendMessage()
    ↓
1. 保存到 Database (status=sending)
2. 序列化为 XML
3. 发送到 XMPP Server
```

**应该是的流程（Clean Architecture）**：

```
UI 点击发送按钮
    ↓
Provider 调用 UseCase
    ↓
SendMessageUseCase.execute()
    ↓
Repository.sendMessage() (接口在 Domain，实现在 Data)
    ↓
RepositoryImpl 内部调用 OutboundPipeline
    ↓
OutboundPipeline.sendMessage()
    ↓
1. 保存到 Database (status=sending)
2. 序列化为 XML
3. 发送到 XMPP Server
```

---

## 5. 为什么之前的文档没有讲清楚？

### 5.1 现有文档覆盖情况

| 文档 | 是否讲了层次结构？ | 是否讲了完整数据流？ |
|------|-----------------|------------------|
| `MESSAGE_FLOW_ARCHITECTURE.md` | ✅ 部分讲了 | ❌ 只讲了 Pipeline 内部 |
| `DATABASE_AND_CACHE_DESIGN.md` | ❌ 没讲 | ❌ 只讲了数据库设计 |
| `UI_PRESENTATION_DESIGN.md` | ✅ 讲了 UI-Provider | ❌ 没讲完整入站流程 |
| `STATE_DATA_ARCHITECTURE.md` | ✅ 讲了数据源 | ❌ 没讲层次划分 |
| `PIPELINE_REFACTORING_2025_01.md` | ❌ 没讲 | ❌ 只讲了重构过程 |

### 5.2 缺失的内容

1. **没有明确的层次划分图**
   - 哪些组件在 Data 层？
   - 哪些组件在 Domain 层？
   - Processor 为什么在 Domain 层？

2. **没有端到端的数据流图**
   - XMPP Server → UI 的完整路径
   - UI → XMPP Server 的完整路径
   - 每一步在哪一层？

3. **没有解释 ParsedMessage 的定位**
   - 它是 DTO 还是 Entity？
   - 为什么在 Domain 层？
   - 是否违反架构原则？

4. **没有解释为什么没有 UseCase**
   - 当前是 Provider 直接调用 Pipeline
   - 这违反了 Clean Architecture
   - 但文档没有说明为什么这样做

---

## 6. 架构改进建议

### 6.1 短期改进（已废弃）

**~~决策 A：接受 Processor 在 Domain 层~~** ❌ 已废弃

<details>
<summary>查看废弃理由</summary>

最初考虑：
- Processor 确实包含业务逻辑（判断消息类型、生成事件等）
- 将 ParsedMessage 视为 **Data 层的 DTO**，但允许 Domain 层依赖它
- 这是一种务实的折中方案

缺点：
- 违反严格的 Clean Architecture ❌
- Domain 依赖 Data 的类型 ❌
- **Processor实际是协议适配器，不是领域逻辑** ❌

**架构修正**：经过深入分析，确认Processor应该在Data层（见最终架构方案）

</details>

### 6.2 最终方案（已确认）⭐

**决策 B：引入 UseCase + Repository 层 + Processor移到Data层**

架构调整：
```
Presentation
    ↓
Domain (UseCase → Repository 接口)
    ↓
Data (Repository 实现 → Pipeline → Database)
```

**具体改动**：

1. **创建 Repository 接口**（Domain 层）:
```dart
// domain/repositories/im_repository.dart
abstract class ImRepository {
  Future<void> sendMessage(ImMessage message);
  Future<void> sendReadReceipt(String messageId, String to);
  Stream<List<ImMessage>> watchConversationMessages(String conversationId);
}
```

2. **创建 Repository 实现**（Data 层）:
```dart
// data/repositories/im_repository_impl.dart
class ImRepositoryImpl implements ImRepository {
  final OutboundPipeline _outbound;
  final InboundPipeline _inbound;
  final MessagesDao _messagesDao;

  @override
  Future<void> sendMessage(ImMessage message) async {
    await _outbound.sendMessage(message);
  }

  @override
  Stream<List<ImMessage>> watchConversationMessages(String conversationId) {
    return _messagesDao.watchMessagesInConversation(conversationId);
  }
}
```

3. **创建 UseCase**（Domain 层）:
```dart
// domain/usecases/send_message_usecase.dart
class SendMessageUseCase {
  final ImRepository _repository;

  SendMessageUseCase(this._repository);

  Future<void> execute(ImMessage message) async {
    // 可以添加额外的业务规则验证
    if (message.body.isEmpty) {
      throw ArgumentError('消息内容不能为空');
    }

    await _repository.sendMessage(message);
  }
}
```

4. **Provider 调用 UseCase**:
```dart
// presentation/providers/message_actions_provider.dart
@riverpod
class MessageActions extends _$MessageActions {
  @override
  void build() {}

  Future<void> sendMessage(ImMessage message) async {
    final useCase = ref.read(sendMessageUseCaseProvider);
    await useCase.execute(message);
  }
}
```

**优点**：
- 完全符合 Clean Architecture ✅
- 易于测试（可以 mock Repository） ✅
- 业务逻辑集中在 UseCase ✅
- 依赖方向正确（Domain 不依赖 Data） ✅

**缺点**：
- 需要大规模重构 ❌
- 增加代码层次（可能过度设计） ❌
- 当前项目规模可能不需要这么复杂 ❌

---

## 7. 最终方案（2025-11-20更新）⭐

### 采用 **决策 B**（引入UseCase + Repository层 + Processor移到Data层）

**决策原因**（基于实际需求讨论 + 架构修正）：

**1. 引入UseCase + Repository层**：
- **权限控制需求**：Auth模块的role需要参与进来
- **跨模块协调**：需要协调 auth + im + 其他模块的业务逻辑
- **UI和IM隔离**：UI不应该知道XMPP的存在，需要清晰的抽象层
- **可扩展性**：未来可能有更复杂的业务规则（审核、限流、埋点等）

**2. Processor移到Data层** ⭐ 架构修正：
- **Processor本质是协议适配器**：理解XMPP特定语义（XEP扩展），将XMPP Stanza适配为通用IM Event
- **Domain层应该100%协议无关**：不应该包含任何XMPP特定知识
- **协议切换时只需替换Data层**：Processor和DTO一起替换，Domain层无需修改
- **符合依赖倒置原则**：Data层的Processor依赖Domain层的Event接口

**最终目录结构**：
```
arise_edx/lib/features/im_v2/
├── domain/                    # 100% 协议无关 ✅
│   ├── entities/             # 领域实体
│   ├── events/               # 通用事件（ImEvent）
│   ├── repositories/         # Repository接口
│   └── usecases/             # 业务逻辑
│
├── data/                      # XMPP 协议层 ⚠️
│   ├── dto/                  # XMPP DTO
│   ├── parsers/              # XML → DTO
│   ├── processors/           # ⭐ DTO → Event（协议适配）
│   ├── pipeline/             # 流程编排
│   ├── repositories/         # Repository实现
│   └── datasources/          # XMPP连接
```

### Phase 11的具体任务：

#### 11.1 创建Repository层（预计1-2h）

1. **Domain层**：创建Repository接口
```dart
// domain/repositories/im_repository.dart
abstract class ImRepository {
  Future<Result<ImMessage>> sendMessage({
    required String to,
    required String body,
    String? replyToId,
  });
  Stream<List<ImMessage>> watchConversationMessages(String conversationJid);
  Future<void> markAsRead(String messageId);
  Future<void> connect({required String jid, required String password});
  Future<void> disconnect();
}
```

2. **Data层**：创建Repository实现
```dart
// data/repositories/im_repository_impl.dart
class ImRepositoryImpl implements ImRepository {
  final XmppConnection _connection;
  final OutboundPipeline _outboundPipeline;
  final MessagesDao _messagesDao;

  // 实现接口方法...
}
```

#### 11.2 创建UseCase层（预计2-3h）

```dart
// domain/usecases/send_message_usecase.dart
class SendMessageUseCase {
  final ImRepository _imRepository;
  final AuthRepository _authRepository; // 跨模块依赖

  Future<Result<ImMessage>> execute({
    required String to,
    required String body,
    String? replyToId,
  }) async {
    // 1. 权限检查
    final user = await _authRepository.getCurrentUser();
    if (!user.canSendMessage) {
      return Result.failure('没有发送消息权限');
    }

    // 2. 角色限制
    if (user.role == UserRole.student && !_isWorkingHours()) {
      return Result.failure('当前时间段不允许发送消息');
    }

    // 3. 调用Repository
    return await _imRepository.sendMessage(to: to, body: body, replyToId: replyToId);
  }
}
```

需要创建的UseCases：
- `SendMessageUseCase` - 发送消息（包含权限检查）
- `MarkMessageAsReadUseCase` - 标记已读
- `ConnectUseCase` - 连接XMPP（包含认证）
- `DisconnectUseCase` - 断开连接
- `RetractMessageUseCase` - 撤回消息（包含时间限制检查）

#### 11.3 移动ParsedMessage到Data层（预计1h）

```bash
# 创建DTO目录
mkdir -p arise_edx/lib/features/im_v2/data/dto

# 移动并重命名
mv arise_edx/lib/features/im_v2/domain/stanzas/parsed_message.dart \
   arise_edx/lib/features/im_v2/data/dto/message_dto.dart

mv arise_edx/lib/features/im_v2/domain/stanzas/parsed_presence.dart \
   arise_edx/lib/features/im_v2/data/dto/presence_dto.dart

mv arise_edx/lib/features/im_v2/domain/stanzas/parsed_iq.dart \
   arise_edx/lib/features/im_v2/data/dto/iq_dto.dart
```

#### 11.4 更新Provider调用UseCase（预计1h）

```dart
// presentation/providers/messages_provider.dart
@riverpod
class MessagesNotifier extends _$MessagesNotifier {
  @override
  Stream<List<ImMessage>> build(String conversationJid) {
    final repository = ref.watch(imRepositoryProvider);
    return repository.watchConversationMessages(conversationJid);
  }

  Future<void> sendMessage(String body, {String? replyToId}) async {
    // 调用UseCase而非直接调用Repository
    final useCase = ref.read(sendMessageUseCaseProvider);

    final result = await useCase.execute(
      to: conversationJid,
      body: body,
      replyToId: replyToId,
    );

    result.when(
      success: (_) => {/* Drift watch会自动更新UI */},
      failure: (error) => ref.read(snackbarProvider).showError(error),
    );
  }
}
```

### 实施优先级

**高优先级（Phase 11）** ✅ 已完成：
- [x] Processor移到Data层
- [x] 创建Repository接口和实现
- [x] 创建核心UseCases（SendMessage, MarkAsRead, Connect, GetConversationMessages）
- [x] Provider调用UseCase

**中优先级（Phase 11）** ✅ 已完成：
- [x] ParsedMessage移到data/stanzas
- [x] Provider集成完成

**待完成（Phase 12+）**：
- [ ] 补充UseCases（Retract, Edit, CreateGroup等）
- [ ] 添加UseCase单元测试
- [ ] 完善权限检查逻辑（CheckCanStartConversationUseCase）
- [ ] 添加审核、限流等高级功能

---

## 8. 总结

### 回答你的问题：

1. **Pipeline 和 Domain 层重合了多少？**
   - 基本不重合 ✅
   - Pipeline 是编排器（Data 层）
   - Processor 是业务处理器（Domain 层）
   - 但 Processor 依赖 Parser 的输出（架构折中）

2. **XMPP 解析和发送在哪一层？**
   - **解析**：`MessageParser` 在 Data 层 ✅
   - **发送**：`MessageSerializer` + `XmppConnection` 在 Data 层 ✅
   - **业务处理**：`MessageProcessor` 在 Domain 层 ⚠️

3. **UI 显示和事件的完整流程？**
   - **持久化数据**：Database (Drift watch) → Provider → UI ✅
   - **瞬态事件**：EventBus → Provider → UI ✅
   - **发送消息**：UI → Provider → (应该调用 UseCase) → Pipeline → XMPP ⚠️

4. **为什么之前文档没讲清楚？**
   - 缺少端到端的层次划分图
   - 缺少完整的数据流图
   - 没有解释架构折中的原因
   - **本文档补充了这些内容** ✅

---

**最后更新**: 2025-11-20
