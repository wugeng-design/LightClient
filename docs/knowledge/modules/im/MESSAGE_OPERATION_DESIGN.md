# 消息操作设计文档

> 创建时间: 2026-01-11
> 适用范围: IM v2 模块所有消息操作相关代码

---

## 1. 设计概述

### 1.1 核心问题

消息操作（发送、编辑、撤回、删除、转发）完成后，需要同步更新会话的 `lastMessage`。
如果各操作分散处理，容易遗漏，导致会话列表显示不一致。

### 1.2 设计目标

- **统一处理**：所有消息操作后的会话同步收口到 `ConversationSyncHandler`
- **不遗漏**：通过类型系统确保每种操作都被正确处理
- **可维护**：新增操作类型时，编译器会提示处理

### 1.3 架构图

```
┌─────────────────────────────────────────────────────────────┐
│                     消息操作执行流程                          │
├─────────────────────────────────────────────────────────────┤
│                                                              │
│  1. VALIDATE (操作验证)                                      │
│     └─ 权限检查、内容校验、时间限制等                          │
│                                                              │
│  2. EXECUTE (执行操作)                                       │
│     ├─ Send: 保存消息 → 上传媒体(可选) → XMPP发送             │
│     ├─ Edit: 更新消息内容 → XMPP发送                         │
│     ├─ Retract: 标记撤回 → XMPP发送                          │
│     ├─ Delete: 删除消息记录                                  │
│     └─ Forward: 创建新消息 → 发送到目标会话                   │
│                                                              │
│  3. POST_PROCESS (统一后处理) ⭐ 关键                         │
│     └─ ConversationSyncHandler.syncAfterOperation()          │
│         ├─ 判断是否影响 lastMessage                          │
│         ├─ 如果影响，刷新会话 lastMessage                     │
│         └─ 触发 UI 更新事件                                  │
│                                                              │
└─────────────────────────────────────────────────────────────┘
```

---

## 2. 操作类型定义

### 2.1 MessageOperation sealed class

**文件位置**: `lib/features/im_v2/domain/operations/message_operation.dart`

```dart
/// 消息操作基类
///
/// 使用 sealed class 确保所有操作类型都被处理
sealed class MessageOperation {
  const MessageOperation();

  /// 操作涉及的会话 JID
  String get conversationBareJid;

  /// 是否可能影响会话的 lastMessage
  bool get affectsLastMessage;
}

/// 发送消息操作
class SendOperation extends MessageOperation {
  final ImMessage message;
  // affectsLastMessage = true（新消息总是影响 lastMessage）
}

/// 编辑消息操作
class EditOperation extends MessageOperation {
  final String messageId;
  final String newBody;
  // affectsLastMessage = true（可能编辑的是 lastMessage）
}

/// 撤回消息操作
class RetractOperation extends MessageOperation {
  final String messageId;
  // affectsLastMessage = true（可能撤回的是 lastMessage）
}

/// 删除消息操作
class DeleteOperation extends MessageOperation {
  final String messageId;
  // affectsLastMessage = true（可能删除的是 lastMessage）
}

/// 转发消息操作
class ForwardOperation extends MessageOperation {
  final ImMessage message;
  final String targetBareJid;
  // affectsLastMessage = true（目标会话的 lastMessage 会更新）
}
```

### 2.2 设计优势

使用 `sealed class` 的好处：

```dart
// switch 必须穷尽所有类型，新增类型时编译器会报错
switch (operation) {
  case SendOperation(:final message):
    // 处理发送
  case EditOperation(:final messageId, :final newBody):
    // 处理编辑
  case RetractOperation(:final messageId):
    // 处理撤回
  case DeleteOperation(:final messageId):
    // 处理删除
  case ForwardOperation(:final message, :final targetBareJid):
    // 处理转发
  // 如果新增 ReactionOperation，不处理会编译报错
}
```

---

## 3. ConversationSyncHandler

### 3.1 职责

统一处理消息操作后的会话 `lastMessage` 同步。

**文件位置**: `lib/features/im_v2/domain/services/conversation_sync_handler.dart`

### 3.2 核心方法

```dart
/// 操作完成后同步会话状态
Future<void> syncAfterOperation(MessageOperation operation) async {
  if (!operation.affectsLastMessage) return;

  switch (operation) {
    case SendOperation(:final message):
      // 用新消息更新 lastMessage
      await _updateLastMessage(conversationJid, message);

    case EditOperation(:final messageId, :final newBody):
      // 如果编辑的是 lastMessage，更新预览
      if (await _isLastMessage(conversationJid, messageId)) {
        await _updateLastMessagePreview(conversationJid, newBody);
      }

    case RetractOperation(:final messageId):
      // 如果撤回的是 lastMessage，刷新为次新消息
      if (await _isLastMessage(conversationJid, messageId)) {
        await _refreshLastMessage(conversationJid);
      }

    case DeleteOperation(:final messageId):
      // 删除后刷新 lastMessage
      await _refreshLastMessage(conversationJid);

    case ForwardOperation(:final message, :final targetBareJid):
      // 更新目标会话的 lastMessage
      await _updateLastMessage(targetBareJid, message);
  }
}
```

### 3.3 消息预览生成

```dart
String getMessagePreview(ImMessage message) {
  // 撤回消息
  if (message.isRetracted) {
    return message.isSentByMe ? '你撤回了一条消息' : '对方撤回了一条消息';
  }

  // 媒体消息类型
  switch (message.contentType) {
    case MessageContentType.image: return '[图片]';
    case MessageContentType.file:  return '[文件]';
    case MessageContentType.audio: return '[语音]';
    case MessageContentType.video: return '[视频]';
    case MessageContentType.system: return '[系统消息]';
    case MessageContentType.text:
      // 截断长文本
      final body = message.body;
      return body.length > 100 ? '${body.substring(0, 100)}...' : body;
  }
}
```

### 3.4 Provider 配置

**文件位置**: `lib/features/im_v2/presentation/providers/conversation/conversation_usecase_providers.dart`

```dart
final conversationSyncHandlerProvider = Provider<ConversationSyncHandler>((ref) {
  return ConversationSyncHandler(
    conversationRepository: ref.watch(conversationRepositoryProvider),
    messageRepository: ref.watch(messageRepositoryProvider),
  );
});
```

---

## 4. 各操作的实现

### 4.1 发送消息

#### 4.1.1 文本消息

**文件**: `lib/features/im_v2/domain/usecases/message/send_message_usecase.dart`

```dart
// 发送后更新会话
await _conversationRepository.updateLastMessage(
  conversationBareJid: request.toJid,
  lastMessageBody: message.body.length > 100
    ? '${message.body.substring(0, 100)}...'
    : message.body,
  lastMessageTimestamp: message.timestamp.millisecondsSinceEpoch,
);
```

#### 4.1.2 媒体消息（图片/视频/文件）

**文件**: `lib/features/im_v2/data/features/messaging/senders/media_message_sender.dart`

```dart
// 媒体发送完成后
await _queue.enqueue([
  UpdateConversationMetadata(
    conversationBareJid: toJid,
    lastMessagePreview: _getMediaPreview(contentType),
    lastMessageTime: message.timestamp,
  ),
]);

String _getMediaPreview(MessageContentType type) {
  switch (type) {
    case MessageContentType.image: return '[图片]';
    case MessageContentType.video: return '[视频]';
    case MessageContentType.file:  return '[文件]';
    default: return '';
  }
}
```

#### 4.1.3 音频消息

**文件**: `lib/features/im_v2/data/features/messaging/senders/audio_message_sender.dart`

```dart
// 音频发送完成后
await _queue.enqueue([
  UpdateConversationMetadata(
    conversationBareJid: toJid,
    lastMessagePreview: '[语音]',
    lastMessageTime: message.timestamp,
  ),
]);
```

### 4.2 编辑消息

**文件**: `lib/features/im_v2/domain/usecases/message/edit_message_usecase.dart`

```dart
// 编辑完成后，使用 ConversationSyncHandler
await _syncHandler.syncAfterOperation(
  EditOperation(
    messageId: request.messageId,
    conversationBareJid: conversationBareJid,
    newBody: request.newBody,
  ),
);
```

**XMPP 协议**: XEP-0308 (Last Message Correction)

### 4.3 撤回消息

**文件**: `lib/features/im_v2/domain/usecases/message/retract_message_usecase.dart`

```dart
// 撤回完成后，使用 ConversationSyncHandler
await _syncHandler.syncAfterOperation(
  RetractOperation(
    messageId: request.messageId,
    conversationBareJid: conversationBareJid,
  ),
);
```

**XMPP 协议**: XEP-0424 (Message Retraction)

**撤回时限**: 2 分钟（由 `ImConfig.retractTimeout` 配置）

### 4.4 转发消息

**文件**: `lib/features/im_v2/presentation/providers/message/messages_provider.dart`

```dart
// 转发完成后更新目标会话
await _conversationRepository.updateLastMessage(
  conversationBareJid: targetJid,
  lastMessageBody: _getMessagePreview(forwardedMessage),
  lastMessageTimestamp: forwardedMessage.timestamp.millisecondsSinceEpoch,
);
```

### 4.5 删除消息

删除消息需要调用方在删除前判断是否是 `lastMessage`，如果是，则调用 `ConversationSyncHandler`。

```dart
// 删除前检查
final isLast = await _isLastMessage(conversationJid, messageId);

// 执行删除
await _messageRepository.deleteMessage(messageId);

// 如果是 lastMessage，刷新会话
if (isLast) {
  await _syncHandler.syncAfterOperation(
    DeleteOperation(
      messageId: messageId,
      conversationBareJid: conversationJid,
    ),
  );
}
```

---

## 5. 接收消息处理

### 5.1 实时消息

**文件**: `lib/features/im_v2/data/features/messaging/handlers/message_receive_handler.dart`

```dart
// 接收消息后更新会话
await _queue.enqueue([
  SaveMessageWithUnread(message: message, isNewMessage: true),
  UpdateConversationMetadata(
    conversationBareJid: conversationJid,
    lastMessagePreview: _getPreview(message),
    lastMessageTime: message.timestamp,
  ),
]);
```

### 5.2 MAM 历史消息

**文件**: `lib/features/im_v2/data/features/sync/services/mam_fetch_service.dart`

MAM 消息使用 `stanzaId` 去重，并原子检查 `isNewMessage`：

```dart
// 保存时原子检查是否为新消息
await _queue.enqueue([
  SaveMessageWithUnread(
    message: message,
    isNewMessage: true,  // 由 DAO 层原子判断
  ),
]);
```

### 5.3 接收编辑

**文件**: `lib/features/im_v2/data/features/messaging/handlers/message_correction_handler.dart`

```dart
// 只有当编辑的是 lastMessage 时才更新会话
await _updateConversationLastMessageIfNeeded(
  conversationJid: conversationJid,
  messageId: correctedMessageId,
  newBody: newBody,
);
```

### 5.4 接收撤回

**文件**: `lib/features/im_v2/data/features/messaging/handlers/message_retract_handler.dart`

```dart
// 只有当撤回的是 lastMessage 时才刷新会话
await _updateConversationLastMessageAfterDelete(
  conversationJid: conversationJid,
  deletedMessageId: retractedMessageId,
);
```

---

## 6. 数据流与存储

### 6.1 PersistenceQueue

所有数据库操作通过 `PersistenceQueue` 串行执行，确保顺序一致：

```dart
await _queue.enqueue([
  SaveMessage(message: message),
  UpdateConversationMetadata(
    conversationBareJid: jid,
    lastMessagePreview: preview,
    lastMessageTime: timestamp,
  ),
]);
```

### 6.2 PersistenceAction 类型

```dart
/// 保存消息
class SaveMessage extends PersistenceAction { ... }

/// 保存消息并更新未读数
class SaveMessageWithUnread extends PersistenceAction { ... }

/// 更新会话元数据
class UpdateConversationMetadata extends PersistenceAction {
  final String conversationBareJid;
  final String lastMessagePreview;
  final DateTime lastMessageTime;
}

/// 标记消息已读
class MarkMessagesRead extends PersistenceAction { ... }
```

---

## 7. 操作审核清单

### 7.1 发送操作

| 操作 | 会话更新 | 位置 | 状态 |
|------|---------|------|------|
| 文本消息 | ✅ | `send_message_usecase.dart:168` | 正常 |
| 图片消息 | ✅ | `media_message_sender.dart:687` | 正常 |
| 视频消息 | ✅ | `media_message_sender.dart:687` | 正常 |
| 文件消息 | ✅ | `media_message_sender.dart:687` | 正常 |
| 音频消息 | ✅ | `audio_message_sender.dart:168` | 正常 |
| 转发消息 | ✅ | `messages_provider.dart:236` | 正常 |

### 7.2 修改操作

| 操作 | 会话更新 | 位置 | 状态 |
|------|---------|------|------|
| 编辑消息 | ✅ | `edit_message_usecase.dart` → ConversationSyncHandler | 正常 |
| 撤回消息 | ✅ | `retract_message_usecase.dart` → ConversationSyncHandler | 正常 |
| 删除消息 | ⚠️ | 需调用方触发 ConversationSyncHandler | 设计如此 |
| 标记已读 | ✅ | 不更新 lastMessage（正确） | 正常 |

### 7.3 接收操作

| 场景 | 会话更新 | 未读更新 | 去重 | 状态 |
|------|---------|---------|------|------|
| 实时消息 | ✅ | ✅ | stanzaId | 正常 |
| MAM 历史 | ✅ | ✅ | stanzaId | 正常 |
| 接收编辑 | ✅ | N/A | N/A | 正常 |
| 接收撤回 | ✅ | N/A | N/A | 正常 |

---

## 8. 测试场景

### 8.1 手动测试

1. **发送文本** → 会话显示文本预览
2. **发送图片** → 会话显示 [图片]
3. **发送音频** → 会话显示 [语音]
4. **撤回 lastMessage** → 会话显示次新消息
5. **编辑 lastMessage** → 会话显示新内容
6. **删除 lastMessage** → 会话显示次新消息
7. **转发消息** → 目标会话显示转发内容

### 8.2 单元测试示例

```dart
test('撤回 lastMessage 后会话预览更新为次新消息', () async {
  // 1. 发送两条消息
  await sendMessage('消息1');
  await sendMessage('消息2');

  // 2. 撤回第二条（lastMessage）
  await retractMessage(message2.id);

  // 3. 验证会话 lastMessage 变为第一条
  final conversation = await getConversation(jid);
  expect(conversation.lastMessageBody, equals('消息1'));
});

test('编辑 lastMessage 后会话预览更新', () async {
  // 1. 发送消息
  await sendMessage('原始内容');

  // 2. 编辑消息内容
  await editMessage(message.id, '编辑后的内容');

  // 3. 验证会话 lastMessage 显示新内容
  final conversation = await getConversation(jid);
  expect(conversation.lastMessageBody, equals('编辑后的内容'));
});
```

---

## 9. 最佳实践

### 9.1 新增消息操作时

1. 在 `MessageOperation` 中新增操作类型
2. 在 `ConversationSyncHandler.syncAfterOperation()` 中添加处理逻辑
3. 在 UseCase/Sender 中调用 `syncAfterOperation()`
4. 更新本文档的审核清单

### 9.2 注意事项

- **不要直接更新会话**：通过 `ConversationSyncHandler` 或 `PersistenceQueue`
- **不要遗漏媒体消息**：所有媒体类型都需要设置正确的预览文本
- **不要忽略编辑/撤回**：这些操作可能影响 lastMessage
- **使用 `force: true`**：编辑/撤回/删除时，timestamp 可能不变，需要强制更新

---

## 10. 相关文件

| 文件 | 说明 |
|-----|------|
| `domain/operations/message_operation.dart` | 操作类型定义 |
| `domain/services/conversation_sync_handler.dart` | 会话同步处理器 |
| `domain/usecases/message/send_message_usecase.dart` | 发送消息 UseCase |
| `domain/usecases/message/edit_message_usecase.dart` | 编辑消息 UseCase |
| `domain/usecases/message/retract_message_usecase.dart` | 撤回消息 UseCase |
| `data/features/messaging/senders/media_message_sender.dart` | 媒体消息发送器 |
| `data/features/messaging/senders/audio_message_sender.dart` | 音频消息发送器 |
| `data/features/messaging/handlers/message_receive_handler.dart` | 消息接收处理器 |
| `data/infrastructure/storage/persistence_queue.dart` | 持久化队列 |

---

**最后更新**: 2026-01-11
