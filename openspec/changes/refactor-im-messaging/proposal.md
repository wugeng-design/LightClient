# Proposal: refactor-im-messaging

## Summary

重构 IM 消息处理架构，采用 Conversations 风格的 Manager 模式，统一消息流（发送/接收/编辑/撤回/转发），修复已知问题，建立清晰的数据流边界。

## Motivation

### 用户反馈的问题

1. **编辑消息后 lastMessage 不更新** - 会话列表显示过时内容
2. **引用消息点击不跳转** - 核心交互失效
3. **转发后"查看"按钮无法定位** - 用户困惑
4. **删除消息后 lastMessage 不更新** - 显示已删除消息摘要
5. **可编辑他人消息** - 权限校验缺失
6. **断开重连时页面闪烁** - 体验差

### 架构层面问题

1. **God Class** - DataSyncCoordinator (1678行)、MAMSyncManager (1350行)
2. **层级越权** - Presentation 层直接创建 Data 层对象
3. **职责混乱** - 消息操作散落在 UseCase、Provider、Coordinator 各处
4. **whixp 未充分利用** - Carbons 检测、Disco 缓存、Blocking 等未实现

### 参考标杆

Conversations (Android XMPP 客户端) 采用 Manager 模式：
- 36 个 Manager，每个专注一个功能域
- 类型安全的注册表
- 清晰的消息流水线（Generator → Parser → Handler）
- 三级消息去重（stanzaId / originId / 时间窗口）

## Scope

### In Scope

1. **消息操作管理器** - 统一 edit/retract/forward/reply 操作
2. **消息流重构** - 清晰的 send/receive pipeline
3. **会话状态同步** - lastMessage 实时更新
4. **UI 交互修复** - 引用跳转、转发定位、权限校验
5. **连接弹性** - 断开重连时保持 UI 状态

### Out of Scope

- OMEMO 加密支持
- 消息反应 (XEP-0444)
- 黑名单 (XEP-0191)
- 全文搜索 (FTS)

## Problem Analysis

### P0: 消息操作后 lastMessage 不更新

**根因分析**:

```
当前流程 (broken):
editMessage() → UpdateMessageContent → _messagesDao.update() → END
                                                              ↓
                                           ❌ 未调用 updateLastMessage()
```

**代码位置**: `persistence_queue.dart:200-220`

```dart
case UpdateMessageContent:
  await _messagesDao.updateMessageContent(...);
  // ❌ 缺少: await _updateConversationLastMessageIfNeeded(action.messageId);
```

**同时**: `conversations_dao.dart:110-114` 使用 `>=` 比较时间戳：
```dart
if (existing.lastMessageTimestamp >= lastMessageTimestamp) {
  return;  // 编辑不改变时间戳，被跳过
}
```

### P0: 引用消息点击不跳转

**根因**: 构建链路未传递 `onReplyTap` 回调

**代码位置**: `message_bubble_builders.dart:241-247`

```dart
return ReplyMessageBubble(
  message: message,
  isSentByMe: isSentByMe,
  onRetry: retryCallback,
  // ❌ onReplyTap 未传入
);
```

### P1: 转发后"查看"无法定位

**根因**: 跳转时未传递 `scrollToMessageId`

**代码位置**: `chat_multi_select_mixin.dart:296-300`

```dart
ChatDetailPage(
  conversation: conversation,
  // ❌ 缺少: scrollToMessageId
)
```

### P1: 可编辑他人消息

**根因**: 菜单显示未检查 `isSentByMe`

**代码位置**: `message_context_menu.dart`

### P1: 断开重连页面闪烁

**根因**: `AsyncValue.error` 未保留 previousData

**代码位置**: `chat_message_list_mixin.dart`

```dart
messagesAsync.when(
  error: (e, s) => ChatErrorState(...),  // ❌ 直接显示错误页
)
```

### 架构问题: 消息操作散落

当前消息操作分布：

| 操作 | 位置 | 问题 |
|------|------|------|
| 发送 | SendCoordinator | 较清晰 |
| 编辑 | EditMessageUseCase | 缺少 lastMessage 更新 |
| 撤回 | RetractMessageUseCase | 同上 |
| 转发 | MessagesProvider.forwardMessage() | 在 Presentation 层! |
| 删除 | DeleteMessageUseCase | 缺少 lastMessage 更新 |
| 引用 | 分散在多处 | 无统一处理 |

**Conversations 对比**:

```java
// Conversations: 统一的 MessageGenerator + MessageParser
MessageGenerator.generateChat(message)  // 构建
MessageParser.accept(message)           // 解析
// 所有消息操作通过同一套管道
```

## Proposed Solution

### 核心设计: MessageOperationManager

参考 Conversations 的 Manager 模式，创建统一的消息操作管理器：

```dart
/// 消息操作管理器 - 统一处理编辑/撤回/转发/删除
class MessageOperationManager {
  final MessageRepository _messageRepo;
  final ConversationRepository _conversationRepo;
  final XmppConnection _connection;
  final EventBus _eventBus;

  // 统一入口
  Future<Result<void>> edit(String messageId, String newBody);
  Future<Result<void>> retract(String messageId);
  Future<Result<String>> forward(ImMessage message, String targetJid);
  Future<Result<void>> delete(String messageId);

  // 内部统一的 lastMessage 更新
  Future<void> _syncConversationLastMessage(String conversationId);
}
```

### 数据流设计

```
┌─────────────────────────────────────────────────────────────────┐
│                    PRESENTATION LAYER                            │
│                                                                   │
│  ChatDetailPage ──→ MessageActionsProvider ──→ UI Updates        │
│       │                    │                                      │
│       │ onEdit/onRetract   │                                      │
│       ↓                    ↓                                      │
└───────┼────────────────────┼──────────────────────────────────────┘
        │                    │
┌───────┼────────────────────┼──────────────────────────────────────┐
│       │    DOMAIN LAYER    │                                      │
│       ↓                    ↓                                      │
│  ┌─────────────────────────────────────────────┐                  │
│  │ MessageOperationManager (NEW - 统一入口)     │                  │
│  │ ├── edit() → EditFlow                       │                  │
│  │ ├── retract() → RetractFlow                 │                  │
│  │ ├── forward() → ForwardFlow                 │                  │
│  │ ├── delete() → DeleteFlow                   │                  │
│  │ └── _syncConversationLastMessage() ←────────┼─ 统一更新         │
│  └─────────────────────────────────────────────┘                  │
│       │                                                           │
└───────┼───────────────────────────────────────────────────────────┘
        │
┌───────┼───────────────────────────────────────────────────────────┐
│       ↓    DATA LAYER                                             │
│  ┌──────────────────────────────────────┐                         │
│  │ MessageRepository                     │                         │
│  │ ├── updateMessage()                   │                         │
│  │ └── getLastMessageForConversation()   │                         │
│  └──────────────────────────────────────┘                         │
│       │                                                           │
│  ┌──────────────────────────────────────┐                         │
│  │ ConversationRepository               │                         │
│  │ ├── updateLastMessage()              │                         │
│  │ └── updateLastMessageContent()  (NEW)│                         │
│  └──────────────────────────────────────┘                         │
│       │                                                           │
│  ┌──────────────────────────────────────┐                         │
│  │ XmppOperationSender                   │                         │
│  │ ├── sendEdit()                        │                         │
│  │ ├── sendRetract()                     │                         │
│  │ └── sendForward()                     │                         │
│  └──────────────────────────────────────┘                         │
└───────────────────────────────────────────────────────────────────┘
```

### 关键变更

1. **新增 MessageOperationManager** - 统一消息操作入口
2. **新增 ConversationsDao.updateLastMessageContent()** - 强制更新（忽略时间戳）
3. **修改 ChatBuildersFactory** - 传递 onReplyTap 回调
4. **修改 chat_multi_select_mixin** - 转发后传递 scrollToMessageId
5. **修改 AsyncValue 处理** - 保留 previousData 避免闪烁

## Affected Components

```
lib/features/im_v2/
├── domain/
│   ├── managers/
│   │   └── message_operation_manager.dart  (NEW)
│   └── usecases/
│       ├── edit_message_usecase.dart       (DEPRECATE → use Manager)
│       ├── retract_message_usecase.dart    (DEPRECATE → use Manager)
│       └── delete_message_usecase.dart     (DEPRECATE → use Manager)
├── data/
│   ├── database/daos/
│   │   └── conversations_dao.dart          (MODIFY - add updateLastMessageContent)
│   └── repositories/
│       └── conversation_repository_impl.dart (MODIFY)
└── presentation/
    ├── providers/
    │   └── message_actions_provider.dart   (MODIFY - use Manager)
    ├── pages/mixins/
    │   ├── chat_multi_select_mixin.dart    (MODIFY - scrollToMessageId)
    │   ├── message_bubble_builders.dart    (MODIFY - onReplyTap)
    │   └── chat_message_list_mixin.dart    (MODIFY - AsyncValue handling)
    └── widgets/business/
        └── message_context_menu.dart       (MODIFY - permission check)
```

## Success Criteria

- [ ] 编辑消息后，会话列表 lastMessage 立即更新
- [ ] 撤回消息后，会话列表 lastMessage 立即更新
- [ ] 删除最后一条消息后，lastMessage 回退到上一条
- [ ] 点击引用消息可跳转到原消息位置
- [ ] 转发成功后点击"查看"可定位到消息
- [ ] 无法编辑他人消息
- [ ] 断开重连时保持消息列表显示
- [ ] 所有 IM 相关测试通过
- [ ] 无新增 lint 警告

## Risks & Mitigations

| 风险 | 影响 | 缓解措施 |
|------|------|----------|
| UseCase 废弃导致调用方报错 | 中 | 保留原 UseCase 作为 facade，内部调用 Manager |
| lastMessage 强制更新影响 MAM | 低 | 仅在编辑/撤回/删除场景使用 |
| Manager 引入增加复杂度 | 低 | 统一入口反而简化调用方 |
