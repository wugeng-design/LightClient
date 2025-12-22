# IM V2 Phase 11 完整实施方案

> **文档状态**: ✅ 设计完成
> **创建时间**: 2025-11-20
> **目标**: 引入UseCase + Repository层，完成UI集成
> **相关文档**: LAYER_ANALYSIS.md, UI_PRESENTATION_DESIGN.md

---

## 📋 目录

1. [概述](#概述)
2. [架构决策](#架构决策)
3. [组件清单](#组件清单)
4. [UML图表](#uml图表)
5. [实施步骤](#实施步骤)
6. [测试策略](#测试策略)
7. [验收标准](#验收标准)

---

## 1. 概述

### 1.1 背景

Phase 0-10已完成IM核心架构：
- ✅ Parser层：XML → DTO
- ✅ Processor层：DTO → Event + Action
- ✅ Pipeline层：流程编排
- ✅ Provider层：状态管理（基础版）

**Phase 11的目标**：
- 引入UseCase层（处理权限、审核、跨模块协调）
- 引入Repository层（抽象数据访问）
- 完成UI层集成
- 移动ParsedMessage到Data层（可选）

### 1.2 关键需求

1. **权限控制**：Auth模块的role参与消息发送控制
   - 学生非工作时间禁止发消息
   - 游客只能查看，不能发送
   - 教师可以@全体成员

2. **跨模块协调**：
   - Auth模块提供用户信息和权限
   - IM模块处理消息逻辑
   - Notification模块处理推送

3. **UI隔离**：
   - UI不知道XMPP存在
   - UI只调用UseCase
   - 技术实现细节封装在Data层

### 1.3 工作量预估

| 任务 | 预计工时 | 优先级 |
|------|---------|--------|
| 11.1 创建Repository层 | 1-2h | 高 |
| 11.2 创建UseCase层 | 2-3h | 高 |
| 11.3 Provider适配 | 1-2h | 高 |
| 11.4 UI页面适配 | 2-3h | 高 |
| 11.5 移动ParsedMessage | 1h | 中 |
| 11.6 单元测试 | 2-3h | 高 |
| **总计** | **9-14h** | - |

---

## 2. 架构决策

### 2.1 最终架构

```
┌─────────────────────────────────────────────────────────────┐
│                  Presentation Layer                          │
│  ┌──────────────────────────────────────────────────────┐   │
│  │ UI Pages                                              │   │
│  │  • ChatDetailPage                                     │   │
│  │  • ConversationListPage                               │   │
│  │  • ContactListPage                                    │   │
│  └───────────────────┬──────────────────────────────────┘   │
│                      │ ref.read(useCase)                     │
│  ┌───────────────────▼──────────────────────────────────┐   │
│  │ Providers (Riverpod)                                  │   │
│  │  • MessagesNotifier                                   │   │
│  │  • ConversationsNotifier                              │   │
│  │  • ConnectionNotifier                                 │   │
│  │  • TransientStateNotifier                             │   │
│  └───────────────────┬──────────────────────────────────┘   │
└────────────────────────┼──────────────────────────────────────┘
                         │ execute()
┌────────────────────────▼──────────────────────────────────────┐
│                    Domain Layer                               │
│  ┌─────────────────────────────────────────────────────┐     │
│  │ UseCases (业务编排 + 权限控制)                      │     │
│  │  • SendMessageUseCase                                │     │
│  │  • MarkMessageAsReadUseCase                          │     │
│  │  • RetractMessageUseCase                             │     │
│  │  • ConnectUseCase                                    │     │
│  │  • DisconnectUseCase                                 │     │
│  └──────────────────┬──────────────────────────────────┘     │
│                     │ 依赖                                    │
│  ┌──────────────────▼──────────────────────────────────┐     │
│  │ Repository Interfaces                                │     │
│  │  • ImRepository                                      │     │
│  │  • AuthRepository (跨模块)                          │     │
│  └──────────────────┬──────────────────────────────────┘     │
│                     │                                         │
│  ┌──────────────────▼──────────────────────────────────┐     │
│  │ Processors (IM领域逻辑)                             │     │
│  │  • MessageProcessor                                  │     │
│  │  • PresenceProcessor                                 │     │
│  │  • IQProcessor                                       │     │
│  └─────────────────────────────────────────────────────┘     │
│                                                               │
│  ┌─────────────────────────────────────────────────────┐     │
│  │ Entities & Events                                    │     │
│  │  • ImMessage, ImPresence                             │     │
│  │  • IMEvent (35种事件)                                │     │
│  │  • PersistenceAction (23种操作)                      │     │
│  └─────────────────────────────────────────────────────┘     │
└───────────────────────────┬───────────────────────────────────┘
                            │ 依赖倒置
┌───────────────────────────▼───────────────────────────────────┐
│                     Data Layer                                │
│  ┌─────────────────────────────────────────────────────┐     │
│  │ Repository Implementations                           │     │
│  │  • ImRepositoryImpl                                  │     │
│  └──────────────────┬──────────────────────────────────┘     │
│                     │ 使用                                    │
│  ┌──────────────────▼──────────────────────────────────┐     │
│  │ Pipelines (流程编排)                                │     │
│  │  • InboundPipeline                                   │     │
│  │  • OutboundPipeline                                  │     │
│  └──────────────────┬──────────────────────────────────┘     │
│                     │ 使用                                    │
│  ┌──────────────────▼──────────────────────────────────┐     │
│  │ Parsers + DTOs                                       │     │
│  │  • MessageParser → MessageDTO                        │     │
│  │  • PresenceParser → PresenceDTO                      │     │
│  │  • IQParser → IQDTO                                  │     │
│  └──────────────────┬──────────────────────────────────┘     │
│                     │                                         │
│  ┌──────────────────▼──────────────────────────────────┐     │
│  │ DataSources & DAOs                                   │     │
│  │  • XmppConnection (whixp封装)                       │     │
│  │  • MessagesDao, ConversationsDao                     │     │
│  │  • PersistenceQueue                                  │     │
│  └─────────────────────────────────────────────────────┘     │
└───────────────────────────────────────────────────────────────┘
```

### 2.2 关键设计原则

| 原则 | 说明 | 示例 |
|------|------|------|
| **依赖倒置** | Domain定义接口，Data实现 | ImRepository接口在Domain，ImRepositoryImpl在Data |
| **单一职责** | 每层只做一件事 | Parser只做转换，Processor只做解释，UseCase做编排 |
| **跨模块隔离** | 通过Repository接口协调 | SendMessageUseCase依赖ImRepository和AuthRepository |
| **DTO在Data层** | ParsedMessage是技术细节 | 移到data/dto/，Domain可以依赖它 |
| **UI不知道XMPP** | 所有XMPP细节在Data层 | Provider调用UseCase，UseCase调用Repository |

### 2.3 关键决策记录

| 决策 | 原因 | 影响 |
|------|------|------|
| Processor在Domain层 | 包含IM领域逻辑，做语义解释 | Processor可以依赖Data层的DTO |
| ParsedMessage移到Data层 | 只是XML的简化表达，是技术细节 | 需要移动文件并更新导入 |
| 引入UseCase层 | 需要权限控制和跨模块协调 | Provider不直接调用Repository |
| Repository返回Result | 统一错误处理 | UI可以区分成功/失败并显示错误 |

---

## 3. 组件清单

### 3.1 UI页面和Widget

#### 主要页面（需要适配）

| 页面 | 文件路径 | 主要Provider | 状态 |
|------|---------|-------------|------|
| **ChatDetailPage** | `presentation/pages/chat_detail_page.dart` | MessagesNotifier | 🔄 待适配 |
| **ConversationListPage** | `presentation/pages/conversation_list_page.dart` | ConversationsNotifier | 🔄 待适配 |
| **ContactListPage** | `presentation/pages/contact_list_page.dart` | ContactsNotifier | 🔄 待适配 |
| **ConnectionIndicator** | `presentation/widgets/connection_indicator.dart` | ConnectionNotifier | 🔄 待适配 |

#### 核心Widget（需要创建）

| Widget | 用途 | 依赖Provider | 优先级 |
|--------|------|-------------|--------|
| **MessageBubble** | 消息气泡 | MessagesNotifier | 高 |
| **TypingIndicator** | "正在输入..."提示 | TransientStateNotifier | 中 |
| **PresenceBadge** | 在线状态标记 | TransientStateNotifier | 中 |
| **MessageInput** | 消息输入框 | MessagesNotifier | 高 |
| **ConversationListItem** | 会话列表项 | ConversationsNotifier | 高 |

#### 辅助Widget（可选）

| Widget | 用途 | 优先级 |
|--------|------|--------|
| **MessageStatusIcon** | 消息状态图标（✓/✓✓） | 中 |
| **UnreadBadge** | 未读数红点 | 中 |
| **AvatarWidget** | 头像显示 | 低 |
| **TimeStampWidget** | 时间戳显示 | 低 |

### 3.2 UseCase清单

#### 核心UseCases（高优先级）

| UseCase | 职责 | 依赖Repository | 代码行数估算 |
|---------|------|---------------|-------------|
| **SendMessageUseCase** | 发送消息（权限检查+审核） | ImRepository, AuthRepository | ~80行 |
| **MarkMessageAsReadUseCase** | 标记消息已读 | ImRepository | ~40行 |
| **ConnectUseCase** | 连接XMPP（认证+初始化） | ImRepository, AuthRepository | ~60行 |
| **DisconnectUseCase** | 断开连接 | ImRepository | ~30行 |

#### 扩展UseCases（中优先级）

| UseCase | 职责 | 依赖Repository | 代码行数估算 |
|---------|------|---------------|-------------|
| **RetractMessageUseCase** | 撤回消息（时间限制） | ImRepository | ~50行 |
| **EditMessageUseCase** | 编辑消息（时间限制） | ImRepository | ~50行 |
| **LoadHistoryUseCase** | 加载历史消息（MAM） | ImRepository | ~40行 |
| **SendFileUseCase** | 发送文件（大小限制） | ImRepository, FileRepository | ~70行 |

#### 群聊UseCases（低优先级）

| UseCase | 职责 | 依赖Repository | 代码行数估算 |
|---------|------|---------------|-------------|
| **JoinGroupUseCase** | 加入群聊 | ImRepository | ~50行 |
| **LeaveGroupUseCase** | 退出群聊 | ImRepository | ~40行 |
| **InviteToGroupUseCase** | 邀请成员（权限检查） | ImRepository, AuthRepository | ~60行 |

### 3.3 Repository清单

#### ImRepository接口（Domain层）

```dart
// domain/repositories/im_repository.dart
abstract class ImRepository {
  // ========== 连接管理 ==========
  Future<Result<void>> connect({
    required String jid,
    required String password,
    required String websocketUrl,
  });
  Future<void> disconnect();
  Stream<ConnectionState> watchConnectionState();

  // ========== 消息操作 ==========
  Future<Result<ImMessage>> sendMessage({
    required String to,
    required String body,
    String? replyToId,
    Map<String, dynamic>? metadata,
  });
  Future<Result<void>> retractMessage(String messageId);
  Future<Result<void>> editMessage(String messageId, String newBody);
  Future<void> markAsRead(String messageId);

  // ========== 消息查询 ==========
  Stream<List<ImMessage>> watchConversationMessages(String conversationJid);
  Stream<List<ImConversation>> watchConversations();
  Future<List<ImMessage>> loadHistoryMessages({
    required String conversationJid,
    DateTime? before,
    int limit = 50,
  });

  // ========== 在线状态 ==========
  Future<void> sendPresence({String? show, String? status});
  Stream<Map<String, String>> watchPresences();

  // ========== 聊天状态 ==========
  Future<void> sendChatState(String to, ChatState state);
  Stream<Map<String, ChatState>> watchChatStates();

  // ========== 联系人管理 ==========
  Future<List<ImContact>> getRosterContacts();
  Future<void> addContact(String jid, {String? name});
  Future<void> removeContact(String jid);

  // ========== 群聊操作 ==========
  Future<Result<void>> joinGroup(String groupJid, {String? nickname});
  Future<void> leaveGroup(String groupJid);
  Future<void> inviteToGroup(String groupJid, String inviteeJid);
}
```

**预计代码量**：~150行（接口定义）

#### ImRepositoryImpl实现（Data层）

```dart
// data/repositories/im_repository_impl.dart
class ImRepositoryImpl implements ImRepository {
  final XmppConnection _connection;
  final OutboundPipeline _outboundPipeline;
  final MessagesDao _messagesDao;
  final ConversationsDao _conversationsDao;
  final ContactsDao _contactsDao;
  final EventBus _eventBus;

  // 实现所有接口方法...
}
```

**预计代码量**：~500行

#### AuthRepository接口（跨模块依赖）

```dart
// 在Auth模块中定义
abstract class AuthRepository {
  Future<User> getCurrentUser();
  Future<bool> hasPermission(String permission);
  Stream<User> watchCurrentUser();
}
```

### 3.4 Provider清单

| Provider | 类型 | 职责 | 文件路径 | 状态 |
|----------|------|------|---------|------|
| **imRepositoryProvider** | Singleton | ImRepository实例 | - | 🆕 待创建 |
| **sendMessageUseCaseProvider** | Singleton | SendMessageUseCase | - | 🆕 待创建 |
| **markAsReadUseCaseProvider** | Singleton | MarkAsReadUseCase | - | 🆕 待创建 |
| **connectUseCaseProvider** | Singleton | ConnectUseCase | - | 🆕 待创建 |
| **messagesNotifierProvider** | Family | 消息列表 | `providers/messages_provider.dart` | 🔄 待更新 |
| **conversationsNotifierProvider** | AutoDispose | 会话列表 | `providers/conversations_provider.dart` | 🔄 待更新 |
| **connectionNotifierProvider** | AutoDispose | 连接状态 | `providers/connection_provider.dart` | 🔄 待更新 |
| **transientStateNotifierProvider** | AutoDispose | 瞬时状态 | `providers/transient_state_provider.dart` | 🔄 待更新 |

### 3.5 文件迁移清单

#### ParsedMessage迁移（可选）

| 原路径 | 新路径 | 重命名 | 影响文件 |
|--------|--------|--------|---------|
| `domain/stanzas/parsed_xmpp_stanza.dart` | `data/dto/xmpp_stanza_dto.dart` | ✅ | ~10个文件 |
| `domain/stanzas/parsed_message.dart` | `data/dto/message_dto.dart` | ✅ | ~15个文件 |
| `domain/stanzas/parsed_presence.dart` | `data/dto/presence_dto.dart` | ✅ | ~8个文件 |
| `domain/stanzas/parsed_iq.dart` | `data/dto/iq_dto.dart` | ✅ | ~6个文件 |

**影响范围**：约40个文件需要更新import语句

---

## 4. UML图表

### 4.1 层级架构图（Deployment Diagram）

```
┌─────────────────────────────────────────────────────────────────────┐
│                        Presentation Layer                            │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐              │
│  │ UI Pages     │  │ Widgets      │  │ Providers    │              │
│  │ (Flutter)    │──│ (Reusable)   │──│ (Riverpod)   │              │
│  └──────────────┘  └──────────────┘  └────────┬─────┘              │
└────────────────────────────────────────────────┼──────────────────────┘
                                                 │ execute()
┌────────────────────────────────────────────────▼──────────────────────┐
│                         Domain Layer                                  │
│  ┌─────────────────────────────────────────────────────────┐         │
│  │ UseCases (Application Business Rules)                   │         │
│  │  • 权限检查  • 业务编排  • 错误处理                     │         │
│  └──────────────────────┬──────────────────────────────────┘         │
│                         │                                             │
│  ┌──────────────────────▼──────────────────────────────────┐         │
│  │ Repository Interfaces (Abstract)                        │         │
│  │  • ImRepository  • AuthRepository                       │         │
│  └──────────────────────┬──────────────────────────────────┘         │
│                         │                                             │
│  ┌──────────────────────▼──────────────────────────────────┐         │
│  │ Processors (Enterprise Business Rules)                  │         │
│  │  • IM领域逻辑  • 语义解释  • Event生成                  │         │
│  └──────────────────────┬──────────────────────────────────┘         │
│                         │                                             │
│  ┌──────────────────────▼──────────────────────────────────┐         │
│  │ Entities & Value Objects                                │         │
│  │  • ImMessage  • ImPresence  • IMEvent                   │         │
│  └─────────────────────────────────────────────────────────┘         │
└───────────────────────────────┬───────────────────────────────────────┘
                                │ implements (依赖倒置)
┌───────────────────────────────▼───────────────────────────────────────┐
│                          Data Layer                                   │
│  ┌─────────────────────────────────────────────────────────┐         │
│  │ Repository Implementations (Concrete)                   │         │
│  │  • ImRepositoryImpl                                     │         │
│  └──────────────────────┬──────────────────────────────────┘         │
│                         │                                             │
│  ┌──────────────────────▼──────────────────────────────────┐         │
│  │ Pipelines (Orchestration)                               │         │
│  │  • InboundPipeline  • OutboundPipeline                  │         │
│  └──────────────────────┬──────────────────────────────────┘         │
│                         │                                             │
│  ┌──────────────────────▼──────────────────────────────────┐         │
│  │ Parsers & DTOs (Data Transfer)                          │         │
│  │  • MessageParser → MessageDTO                           │         │
│  └──────────────────────┬──────────────────────────────────┘         │
│                         │                                             │
│  ┌──────────────────────▼──────────────────────────────────┐         │
│  │ DataSources & Frameworks                                │         │
│  │  • XmppConnection (whixp)  • Drift DB  • EventBus       │         │
│  └─────────────────────────────────────────────────────────┘         │
└───────────────────────────────────────────────────────────────────────┘
```

### 4.2 核心类图（Class Diagram）

#### SendMessageUseCase类图

```
┌────────────────────────────────────┐
│   <<interface>>                    │
│   ImRepository                     │
├────────────────────────────────────┤
│ + sendMessage(...)                 │
│ + watchMessages(...)               │
└────────────────────────────────────┘
             △
             │ implements
             │
┌────────────┴───────────────────────┐
│   ImRepositoryImpl                 │
├────────────────────────────────────┤
│ - _connection: XmppConnection      │
│ - _outboundPipeline: OutboundPipe  │
│ - _messagesDao: MessagesDao        │
├────────────────────────────────────┤
│ + sendMessage(...): Result<Msg>    │
│ + watchMessages(...): Stream<List> │
└────────────────────────────────────┘


┌────────────────────────────────────┐
│   <<interface>>                    │
│   AuthRepository                   │
├────────────────────────────────────┤
│ + getCurrentUser(): Future<User>   │
│ + hasPermission(p): Future<bool>   │
└────────────────────────────────────┘
             △
             │ depends on
             │
┌────────────┴───────────────────────┐
│   SendMessageUseCase               │
├────────────────────────────────────┤
│ - _imRepo: ImRepository            │
│ - _authRepo: AuthRepository        │
├────────────────────────────────────┤
│ + execute(to, body, ...): Result   │
│ - _checkPermission(): bool         │
│ - _isWorkingHours(): bool          │
│ - _validateContent(body): bool     │
└────────────────────────────────────┘
             △
             │ uses
             │
┌────────────┴───────────────────────┐
│   MessagesNotifier                 │
│   (Riverpod StateNotifier)         │
├────────────────────────────────────┤
│ - _sendMessageUC: SendMessageUC    │
├────────────────────────────────────┤
│ + sendMessage(body): Future<void>  │
│ + build(jid): Stream<List<Msg>>    │
└────────────────────────────────────┘
```

#### Repository依赖关系图

```
┌──────────────────────────────────────────────────────────┐
│                    Domain Layer                          │
│  ┌────────────────┐         ┌────────────────┐          │
│  │ <<interface>>  │         │ <<interface>>  │          │
│  │ ImRepository   │         │ AuthRepository │          │
│  └───────△────────┘         └───────△────────┘          │
└──────────┼──────────────────────────┼────────────────────┘
           │ implements               │ implements
           │                          │
┌──────────┼──────────────────────────┼────────────────────┐
│          │       Data Layer         │                    │
│  ┌───────┴────────┐         ┌───────┴────────┐          │
│  │ ImRepositoryImpl│        │AuthRepositoryImpl         │
│  ├────────────────┤         ├────────────────┤          │
│  │ - _pipeline    │         │ - _authService │          │
│  │ - _dao         │         │ - _tokenStore  │          │
│  │ - _connection  │         └────────────────┘          │
│  └───────┬────────┘                                      │
│          │ uses                                          │
│  ┌───────▼────────┐         ┌────────────────┐          │
│  │OutboundPipeline│         │  MessagesDao   │          │
│  └────────────────┘         └────────────────┘          │
└───────────────────────────────────────────────────────────┘
```

### 4.3 序列图（Sequence Diagram）

#### 发送消息完整流程

```
User         ChatDetailPage    MessagesNotifier   SendMessageUC   ImRepository   OutboundPipeline   XmppConnection   EventBus   Drift DB
 │                │                  │                  │               │                │                │             │         │
 │ 1.点击发送     │                  │                  │               │                │                │             │         │
 ├───────────────>│                  │                  │               │                │                │             │         │
 │                │ 2.调用sendMessage│                  │               │                │                │             │         │
 │                ├─────────────────>│                  │               │                │                │             │         │
 │                │                  │ 3.execute()      │               │                │                │             │         │
 │                │                  ├─────────────────>│               │                │                │             │         │
 │                │                  │                  │ 4.检查权限    │                │                │             │         │
 │                │                  │                  ├──────┐        │                │                │             │         │
 │                │                  │                  │      │        │                │                │             │         │
 │                │                  │                  │<─────┘        │                │                │             │         │
 │                │                  │                  │ 5.检查时间    │                │                │             │         │
 │                │                  │                  ├──────┐        │                │                │             │         │
 │                │                  │                  │      │        │                │                │             │         │
 │                │                  │                  │<─────┘        │                │                │             │         │
 │                │                  │                  │ 6.sendMessage()│                │                │             │         │
 │                │                  │                  ├───────────────>│                │                │             │         │
 │                │                  │                  │                │ 7.乐观更新DB   │                │             │         │
 │                │                  │                  │                ├────────────────────────────────────────────────────>│
 │                │                  │                  │                │                │                │             │         │
 │                │                  │                  │                │ 8.sendMessage()│                │             │         │
 │                │                  │                  │                ├───────────────>│                │             │         │
 │                │                  │                  │                │                │ 9.发送XML      │             │         │
 │                │                  │                  │                │                ├───────────────>│             │         │
 │                │                  │                  │                │                │                │ 10.TCP发送  │         │
 │                │                  │                  │                │                │                ├────────────>│         │
 │                │                  │                  │                │                │                │             XMPP     │
 │                │                  │                  │                │                │                │            Server    │
 │                │ 11.返回Result<Ok>│                  │                │                │                │             │         │
 │                │<─────────────────┤                  │                │                │                │             │         │
 │                │                  │                  │                │                │                │             │         │
 │                │ 12.UI显示"发送中"│                  │                │                │                │             │         │
 │<───────────────┤ (Drift watch)    │                  │                │                │                │             │         │
 │                │                  │                  │                │                │                │             │         │
 │                │                  │                  │                │                │ 13.收到Carbons │             │         │
 │                │                  │                  │                │                │<───────────────┤             │         │
 │                │                  │                  │                │                │                │             │         │
 │                │                  │                  │                │ 14.InboundPipeline处理          │             │         │
 │                │                  │                  │                │                │                │             │         │
 │                │                  │                  │                │ 15.更新状态    │                │             │         │
 │                │                  │                  │                │                │                │             │    ┌────┴────┐
 │                │                  │                  │                │                │                │             │    │ UPDATE  │
 │                │                  │                  │                │                │                │             │    │ status= │
 │                │                  │                  │                │                │                │             │    │  'sent' │
 │                │                  │                  │                │                │                │             │    └────┬────┘
 │                │                  │                  │                │                │                │             │         │
 │                │                  │                  │                │                │ 16.emit事件    │             │         │
 │                │                  │                  │                │                ├───────────────>│             │         │
 │                │ 17.UI显示"已发送"│                  │                │                │                │             │         │
 │<───────────────┤ (✓✓)             │                  │                │                │                │             │         │
 │                │                  │                  │                │                │                │             │         │
```

#### 接收消息完整流程

```
XMPP Server   XmppConnection   InboundPipeline   MessageParser   MessageProcessor   PersistenceQueue   EventBus   MessagesNotifier   UI
     │               │                │                │                │                  │              │             │            │
     │ 1.新消息到达  │                │                │                │                  │              │             │            │
     ├──────────────>│                │                │                │                  │              │             │            │
     │               │ 2.onMessage    │                │                │                  │              │             │            │
     │               ├───────────────>│                │                │                  │              │             │            │
     │               │                │ 3.parse()      │                │                  │              │             │            │
     │               │                ├───────────────>│                │                  │              │             │            │
     │               │                │                │ 4.MessageDTO   │                  │              │             │            │
     │               │                │<───────────────┤                │                  │              │             │            │
     │               │                │ 5.process()    │                │                  │              │             │            │
     │               │                ├────────────────────────────────>│                  │              │             │            │
     │               │                │                │                │ 6.生成Event+Action│             │             │            │
     │               │                │                │                ├──────┐           │              │             │            │
     │               │                │                │                │      │           │              │             │            │
     │               │                │                │                │<─────┘           │              │             │            │
     │               │                │                │                │ 7.enqueue(Action)│              │             │            │
     │               │                │                │                ├─────────────────>│              │             │            │
     │               │                │                │                │                  │ 8.写入DB     │             │            │
     │               │                │                │                │                  ├──────────────┐             │            │
     │               │                │                │                │                  │              │             │            │
     │               │                │                │                │                  │<─────────────┘             │            │
     │               │                │                │                │ 9.emit(Event)    │              │             │            │
     │               │                │                │                ├──────────────────────────────>│             │            │
     │               │                │                │                │                  │              │ 10.Drift   │            │
     │               │                │                │                │                  │              │    watch   │            │
     │               │                │                │                │                  │              │    推送    │            │
     │               │                │                │                │                  │              ├───────────>│            │
     │               │                │                │                │                  │              │             │ 11.UI更新  │
     │               │                │                │                │                  │              │             ├───────────>│
     │               │                │                │                │                  │              │             │            │
```

### 4.4 状态图（State Diagram）

#### 消息状态转换图

```
                    ┌─────────────┐
                    │   Initial   │
                    └──────┬──────┘
                           │ sendMessage()
                           ▼
                    ┌─────────────┐
                ┌───│   Sending   │
                │   └──────┬──────┘
                │          │ ack received
                │          ▼
                │   ┌─────────────┐
  send failed   │   │    Sent     │
  (timeout/     │   └──────┬──────┘
   error)       │          │ receipt received
                │          ▼
                │   ┌─────────────┐
                │   │  Delivered  │
                │   └──────┬──────┘
                │          │ marker received
                │          ▼
                │   ┌─────────────┐
                │   │    Read     │───────────┐
                │   └─────────────┘           │ retract
                │                             ▼
                │                      ┌─────────────┐
                └─────────────────────>│   Failed    │
                                       └─────────────┘
                                              │ retry
                                              └───────────┐
                                                          │
                       ┌─────────────┐                    │
                       │  Retracted  │<───────────────────┘
                       └─────────────┘
```

#### 连接状态转换图

```
              ┌──────────────┐
              │ Disconnected │<─────────────────┐
              └──────┬───────┘                  │
                     │ connect()                │ disconnect()
                     ▼                          │
              ┌──────────────┐                  │
         ┌────│ Connecting   │                  │
         │    └──────┬───────┘                  │
         │           │ authenticated            │
         │           ▼                          │
         │    ┌──────────────┐                  │
         │    │  Connected   │──────────────────┘
         │    └──────┬───────┘
         │           │ connection lost
         │           ▼
         │    ┌──────────────┐
         │    │ Reconnecting │
         │    └──────┬───────┘
         │           │ max retry reached
         │           ▼
         │    ┌──────────────┐
         └───>│    Error     │
              └──────────────┘
                     │ retry
                     └────────────┐
                                  │
                           (back to Connecting)
```

---

## 5. 实施步骤

### Phase 11.1: 创建Repository层（1-2h）

#### 步骤1.1: 创建Repository接口（Domain层）

```bash
# 创建目录
mkdir -p arise_edx/lib/features/im_v2/domain/repositories

# 创建文件
touch arise_edx/lib/features/im_v2/domain/repositories/im_repository.dart
```

**任务清单**：
- [ ] 定义ImRepository接口
- [ ] 添加连接管理方法（connect, disconnect）
- [ ] 添加消息操作方法（sendMessage, retractMessage, markAsRead）
- [ ] 添加消息查询方法（watchMessages, loadHistory）
- [ ] 添加在线状态方法（sendPresence, watchPresences）
- [ ] 添加联系人方法（getRoster, addContact）
- [ ] 添加群聊方法（joinGroup, leaveGroup）

#### 步骤1.2: 创建Repository实现（Data层）

```bash
# 创建目录
mkdir -p arise_edx/lib/features/im_v2/data/repositories

# 创建文件
touch arise_edx/lib/features/im_v2/data/repositories/im_repository_impl.dart
```

**任务清单**：
- [ ] 实现ImRepository接口
- [ ] 注入依赖（XmppConnection, Pipeline, DAO）
- [ ] 实现sendMessage（调用OutboundPipeline）
- [ ] 实现watchMessages（调用MessagesDao.watch）
- [ ] 实现connect/disconnect（调用XmppConnection）
- [ ] 实现其他方法
- [ ] 添加错误处理（返回Result类型）

#### 步骤1.3: 创建Provider

```dart
// presentation/providers/repositories_provider.dart
@Riverpod(keepAlive: true)
ImRepository imRepository(ImRepositoryRef ref) {
  return ImRepositoryImpl(
    connection: ref.watch(xmppConnectionProvider),
    outboundPipeline: ref.watch(outboundPipelineProvider),
    messagesDao: ref.watch(imDatabaseProvider).messagesDao,
    conversationsDao: ref.watch(imDatabaseProvider).conversationsDao,
  );
}
```

### Phase 11.2: 创建UseCase层（2-3h）

#### 步骤2.1: 创建SendMessageUseCase

```bash
# 创建目录
mkdir -p arise_edx/lib/features/im_v2/domain/usecases

# 创建文件
touch arise_edx/lib/features/im_v2/domain/usecases/send_message_usecase.dart
```

**实现要点**：
```dart
class SendMessageUseCase {
  final ImRepository _imRepository;
  final AuthRepository _authRepository;

  Future<Result<ImMessage>> execute({
    required String to,
    required String body,
    String? replyToId,
  }) async {
    // 1. 获取当前用户
    final user = await _authRepository.getCurrentUser();

    // 2. 权限检查
    if (!user.canSendMessage) {
      return Result.failure('没有发送消息权限');
    }

    // 3. 角色限制
    if (user.role == UserRole.student) {
      final now = DateTime.now();
      if (now.hour < 8 || now.hour >= 22) {
        return Result.failure('当前时间段（22:00-08:00）不允许发送消息');
      }
    }

    // 4. 内容审核
    if (_containsSensitiveWords(body)) {
      return Result.failure('消息包含敏感词，请修改后重试');
    }

    // 5. 调用Repository
    return await _imRepository.sendMessage(
      to: to,
      body: body,
      replyToId: replyToId,
    );
  }

  bool _containsSensitiveWords(String body) {
    // TODO: 实现敏感词检查
    return false;
  }
}
```

#### 步骤2.2: 创建其他UseCases

**任务清单**：
- [ ] `SendMessageUseCase` - 发送消息（权限+审核）
- [ ] `MarkMessageAsReadUseCase` - 标记已读
- [ ] `ConnectUseCase` - 连接（认证+初始化）
- [ ] `DisconnectUseCase` - 断开连接
- [ ] `RetractMessageUseCase` - 撤回消息（时间限制）

#### 步骤2.3: 创建UseCase Providers

```dart
// presentation/providers/usecases_provider.dart
@riverpod
SendMessageUseCase sendMessageUseCase(SendMessageUseCaseRef ref) {
  return SendMessageUseCase(
    ref.watch(imRepositoryProvider),
    ref.watch(authRepositoryProvider),
  );
}

@riverpod
MarkMessageAsReadUseCase markAsReadUseCase(MarkAsReadUseCaseRef ref) {
  return MarkMessageAsReadUseCase(
    ref.watch(imRepositoryProvider),
  );
}
```

### Phase 11.3: 更新Provider层（1-2h）

#### 步骤3.1: 更新MessagesNotifier

```dart
// presentation/providers/messages_provider.dart
@riverpod
class MessagesNotifier extends _$MessagesNotifier {
  @override
  Stream<List<ImMessage>> build(String conversationJid) {
    // 数据源：Repository的watch方法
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

    // 处理结果
    result.when(
      success: (_) {
        // 成功：Drift watch会自动更新UI
      },
      failure: (error) {
        // 失败：显示错误提示
        // TODO: 使用SnackBar或其他方式显示错误
        debugPrint('发送消息失败: $error');
      },
    );
  }

  Future<void> markAsRead(String messageId) async {
    final useCase = ref.read(markAsReadUseCaseProvider);
    await useCase.execute(messageId);
  }
}
```

#### 步骤3.2: 更新其他Providers

**任务清单**：
- [ ] 更新ConversationsNotifier
- [ ] 更新ConnectionNotifier
- [ ] 更新TransientStateNotifier
- [ ] 移除对DataSource的直接依赖

### Phase 11.4: UI页面适配（2-3h）

#### 步骤4.1: ChatDetailPage适配

```dart
// presentation/pages/chat_detail_page.dart
class ChatDetailPage extends ConsumerWidget {
  final String conversationJid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 监听消息列表
    final messagesAsync = ref.watch(
      messagesNotifierProvider(conversationJid),
    );

    return Scaffold(
      appBar: AppBar(title: Text(conversationJid)),
      body: Column(
        children: [
          // 消息列表
          Expanded(
            child: messagesAsync.when(
              data: (messages) => ListView.builder(
                reverse: true,
                itemCount: messages.length,
                itemBuilder: (context, index) {
                  return MessageBubble(message: messages[index]);
                },
              ),
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stack) => ErrorWidget(error),
            ),
          ),

          // 输入框
          MessageInput(
            onSend: (text) {
              ref.read(messagesNotifierProvider(conversationJid).notifier)
                .sendMessage(text);
            },
          ),
        ],
      ),
    );
  }
}
```

#### 步骤4.2: 创建MessageBubble Widget

```dart
// presentation/widgets/message_bubble.dart
class MessageBubble extends StatelessWidget {
  final ImMessage message;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: message.isSentByMe
          ? Alignment.centerRight
          : Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.all(12),
        margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
        decoration: BoxDecoration(
          color: message.isSentByMe ? Colors.blue : Colors.grey[300],
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              message.body,
              style: TextStyle(
                color: message.isSentByMe ? Colors.white : Colors.black,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _formatTime(message.timestamp),
                  style: TextStyle(
                    fontSize: 10,
                    color: message.isSentByMe
                        ? Colors.white70
                        : Colors.black54,
                  ),
                ),
                if (message.isSentByMe) ...[
                  const SizedBox(width: 4),
                  MessageStatusIcon(status: message.status),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _formatTime(DateTime timestamp) {
    return '${timestamp.hour}:${timestamp.minute.toString().padLeft(2, '0')}';
  }
}
```

### Phase 11.5: 移动ParsedMessage（可选，1h）

```bash
# 创建DTO目录
mkdir -p arise_edx/lib/features/im_v2/data/dto

# 移动文件
git mv arise_edx/lib/features/im_v2/domain/stanzas/parsed_xmpp_stanza.dart \
        arise_edx/lib/features/im_v2/data/dto/xmpp_stanza_dto.dart

git mv arise_edx/lib/features/im_v2/domain/stanzas/parsed_message.dart \
        arise_edx/lib/features/im_v2/data/dto/message_dto.dart

git mv arise_edx/lib/features/im_v2/domain/stanzas/parsed_presence.dart \
        arise_edx/lib/features/im_v2/data/dto/presence_dto.dart

git mv arise_edx/lib/features/im_v2/domain/stanzas/parsed_iq.dart \
        arise_edx/lib/features/im_v2/data/dto/iq_dto.dart

# 批量更新import语句
find arise_edx/lib/features/im_v2 -name "*.dart" -exec sed -i '' \
  's/domain\/stanzas\/parsed_/data\/dto\//g' {} \;

# 重命名类名
# ParsedMessage → MessageDTO
# ParsedPresence → PresenceDTO
# ParsedIQ → IQDTO
```

**注意**：这一步会影响约40个文件，需要谨慎操作，建议：
1. 先提交当前所有改动
2. 创建新分支进行重构
3. 运行所有测试确保没有破坏

### Phase 11.6: 单元测试（2-3h）

#### 步骤6.1: Repository测试

```dart
// test/features/im_v2/data/repositories/im_repository_impl_test.dart
void main() {
  late ImRepositoryImpl repository;
  late MockXmppConnection mockConnection;
  late MockOutboundPipeline mockPipeline;
  late MockMessagesDao mockDao;

  setUp(() {
    mockConnection = MockXmppConnection();
    mockPipeline = MockOutboundPipeline();
    mockDao = MockMessagesDao();

    repository = ImRepositoryImpl(
      connection: mockConnection,
      outboundPipeline: mockPipeline,
      messagesDao: mockDao,
    );
  });

  group('sendMessage', () {
    test('should send message via pipeline and insert to DB', () async {
      // Arrange
      final message = ImMessage(
        id: 'msg-1',
        fromJid: 'alice@server',
        toJid: 'bob@server',
        body: 'Hello',
        timestamp: DateTime.now(),
        type: 'chat',
        isSentByMe: true,
        status: MessageStatus.sending,
      );

      when(() => mockPipeline.sendMessage(any()))
          .thenAnswer((_) async => message);

      // Act
      final result = await repository.sendMessage(
        to: 'bob@server',
        body: 'Hello',
      );

      // Assert
      expect(result.isSuccess, true);
      expect(result.value, message);
      verify(() => mockPipeline.sendMessage(any())).called(1);
      verify(() => mockDao.insertMessage(message)).called(1);
    });
  });
}
```

#### 步骤6.2: UseCase测试

```dart
// test/features/im_v2/domain/usecases/send_message_usecase_test.dart
void main() {
  late SendMessageUseCase useCase;
  late MockImRepository mockImRepo;
  late MockAuthRepository mockAuthRepo;

  setUp(() {
    mockImRepo = MockImRepository();
    mockAuthRepo = MockAuthRepository();

    useCase = SendMessageUseCase(mockImRepo, mockAuthRepo);
  });

  group('execute', () {
    test('should reject when user has no permission', () async {
      // Arrange
      final user = User(id: '1', canSendMessage: false);
      when(() => mockAuthRepo.getCurrentUser())
          .thenAnswer((_) async => user);

      // Act
      final result = await useCase.execute(
        to: 'bob@server',
        body: 'Hello',
      );

      // Assert
      expect(result.isFailure, true);
      expect(result.error, contains('没有发送消息权限'));
      verifyNever(() => mockImRepo.sendMessage(any()));
    });

    test('should reject student sending message at night', () async {
      // Arrange
      final user = User(id: '1', role: UserRole.student, canSendMessage: true);
      when(() => mockAuthRepo.getCurrentUser())
          .thenAnswer((_) async => user);

      // Mock time to 23:00
      // (需要使用Clock或其他方式mock时间)

      // Act
      final result = await useCase.execute(
        to: 'bob@server',
        body: 'Hello',
      );

      // Assert
      expect(result.isFailure, true);
      expect(result.error, contains('当前时间段'));
    });

    test('should send message when all checks pass', () async {
      // Arrange
      final user = User(id: '1', role: UserRole.teacher, canSendMessage: true);
      final message = ImMessage(/* ... */);

      when(() => mockAuthRepo.getCurrentUser())
          .thenAnswer((_) async => user);
      when(() => mockImRepo.sendMessage(any()))
          .thenAnswer((_) async => Result.success(message));

      // Act
      final result = await useCase.execute(
        to: 'bob@server',
        body: 'Hello',
      );

      // Assert
      expect(result.isSuccess, true);
      verify(() => mockImRepo.sendMessage(any())).called(1);
    });
  });
}
```

---

## 6. 测试策略

### 6.1 单元测试覆盖

| 层级 | 测试类型 | 目标覆盖率 | 重点 |
|------|---------|----------|------|
| **UseCase** | 单元测试 | 100% | 权限检查、业务规则 |
| **Repository** | 单元测试 | 90% | 接口实现、错误处理 |
| **Processor** | 单元测试 | 100% | 已完成（Phase 4） |
| **Parser** | 单元测试 | 100% | 已完成（Phase 3） |
| **Provider** | 集成测试 | 80% | UseCase调用、状态更新 |

### 6.2 集成测试

```dart
// test/features/im_v2/integration/send_message_flow_test.dart
void main() {
  testWidgets('complete send message flow', (tester) async {
    // 1. 初始化
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(mockAuthRepo),
        imRepositoryProvider.overrideWithValue(mockImRepo),
      ],
    );

    // 2. 构建UI
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: ChatDetailPage(conversationJid: 'alice@server'),
        ),
      ),
    );

    // 3. 输入消息
    await tester.enterText(find.byType(TextField), 'Hello');

    // 4. 点击发送
    await tester.tap(find.byIcon(Icons.send));
    await tester.pump();

    // 5. 验证
    verify(() => mockImRepo.sendMessage(
      to: 'alice@server',
      body: 'Hello',
    )).called(1);

    // 6. 等待UI更新
    await tester.pumpAndSettle();

    // 7. 验证消息显示
    expect(find.text('Hello'), findsOneWidget);
  });
}
```

### 6.3 端到端测试（可选）

使用真实的XMPP服务器进行测试：
1. 启动本地ejabberd服务器
2. 创建测试账号
3. 执行完整的连接→发送→接收流程
4. 验证数据库、EventBus、UI状态

---

## 7. 验收标准

### 7.1 功能验收

- [ ] **连接功能**
  - [ ] 可以成功连接到XMPP服务器
  - [ ] 连接失败时显示错误提示
  - [ ] 断开连接后状态正确更新

- [ ] **发送消息**
  - [ ] 学生在工作时间可以发送消息
  - [ ] 学生在非工作时间发送消息被拒绝
  - [ ] 游客发送消息被拒绝
  - [ ] 发送成功后消息显示"发送中"→"已发送"

- [ ] **接收消息**
  - [ ] 收到新消息后UI自动更新
  - [ ] 消息按时间排序
  - [ ] 未读消息有红点标记

- [ ] **已读回执**
  - [ ] 打开会话后自动标记已读
  - [ ] 发送已读回执到服务器
  - [ ] 收到对方已读回执后显示"已读"

### 7.2 非功能验收

- [ ] **性能**
  - [ ] 消息列表滚动流畅（60fps）
  - [ ] 发送消息响应时间<100ms
  - [ ] 接收消息到显示时延<200ms

- [ ] **测试覆盖**
  - [ ] UseCase测试覆盖率100%
  - [ ] Repository测试覆盖率>90%
  - [ ] 所有测试通过

- [ ] **代码质量**
  - [ ] 无编译警告
  - [ ] 所有公共API有文档注释
  - [ ] 代码符合Dart风格指南

### 7.3 文档验收

- [ ] **设计文档**
  - [ ] LAYER_ANALYSIS.md已更新（记录讨论和决策）
  - [ ] PHASE_11_IMPLEMENTATION_PLAN.md已创建
  - [ ] UML图表完整

- [ ] **开发文档**
  - [ ] DEVLOG.md已更新
  - [ ] TECH_DEBT.md已更新
  - [ ] README.md包含Phase 11的说明

---

## 8. 风险与缓解

### 8.1 技术风险

| 风险 | 影响 | 概率 | 缓解措施 |
|------|------|------|---------|
| 移动ParsedMessage破坏现有代码 | 高 | 中 | 1. 先提交现有代码<br>2. 创建新分支<br>3. 运行所有测试 |
| UseCase权限检查逻辑复杂 | 中 | 高 | 1. 从简单规则开始<br>2. 逐步增加复杂度<br>3. 充分测试 |
| Provider层改动影响UI | 高 | 低 | 1. 先适配一个页面<br>2. 验证后再推广 |
| 跨模块依赖导致循环依赖 | 高 | 低 | 1. 使用接口隔离<br>2. 依赖倒置原则 |

### 8.2 进度风险

| 风险 | 影响 | 缓解措施 |
|------|------|---------|
| 工作量预估不足 | 延期 | 1. 优先完成核心功能<br>2. 可选功能后续迭代 |
| 测试编写耗时 | 延期 | 1. 使用TDD<br>2. 利用已有测试代码模板 |

---

## 9. 下一步计划（Phase 12）

Phase 11完成后，Phase 12的重点：

1. **集成测试** (3-4h)
   - 端到端测试
   - 压力测试
   - 内存泄漏检查

2. **UI优化** (2-3h)
   - 添加动画效果
   - 优化滚动性能
   - 添加手势操作

3. **高级功能** (4-6h)
   - MAM历史同步
   - 文件发送
   - 群聊功能

---

**最后更新**: 2025-11-20
**预计完成时间**: Phase 11 完成后约2周内完成整个IM v2

