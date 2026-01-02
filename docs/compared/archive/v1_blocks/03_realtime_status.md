# Block 03: 实时状态 (输入/已读/在线)

> 分析 arise_edx 的实时状态同步实现

---

## 1. 功能清单

| 功能 | XEP | 状态 | 备注 |
|------|-----|------|------|
| 输入状态显示 | XEP-0085 | ✅ 已实现 | 发送和接收均正常 |
| 已读回执发送 | XEP-0333 | ✅ 已实现 | 滚动时自动发送 |
| 已读状态显示 | XEP-0333 | ⚠️ 部分 | 需验证是否实时更新 |
| Presence 状态 | - | ⚠️ 部分 | 存储但 UI 未充分利用 |

---

## 2. 架构概览

```
Pipeline (接收) → EventBus → TransientStateProvider → UI
                      │
                      ├── ChatStateChanged → chatStates 状态
                      ├── PresenceChanged → presences 状态
                      └── SystemError → 错误提示

SendCoordinator (发送) ← UI
        ↓
  ┌─────────────────┐
  │ sendChatState() │  → XEP-0085
  │ sendPresence()  │  → 在线状态
  │ sendReadReceipt()│ → XEP-0333
  └─────────────────┘
```

---

## 3. 输入状态 (XEP-0085)

### 3.1 发送端

**文件**：`presentation/pages/mixins/chat_typing_state_mixin.dart`

```dart
void onTypingStateChanged(bool isTyping) {
  final sendCoordinator = ref.read(sendCoordinatorProvider);
  final chatState = isTyping ? ChatState.composing : ChatState.paused;
  sendCoordinator.sendChatState(conversationId, chatState, type: type);
}
```

**触发时机**：MessageInputArea 检测到用户输入变化

### 3.2 接收端

**解析**：`data/parsers/message_parser.dart` → `chatState` 字段
**处理**：`data/processors/message_processor.dart:161-172`

```dart
ProcessResult _processChatState(ParsedMessage stanza) {
  final conversationBareJid = JidHelper.toBareJid(stanza.from);
  final event = ChatStateChanged(conversationBareJid, stanza.chatState!);
  return ProcessResult.single(event: event);
}
```

**状态更新**：`presentation/providers/transient_state_provider.dart`

### 3.3 UI 显示

**文件**：`presentation/pages/chat_detail_page.dart:191-213`

```dart
final isRemoteTyping = ref.watch(isUserTypingProvider(conversationId));
// ...
ChatAppBar(
  isTyping: isRemoteTyping,  // ✅ 正确传递
  // ...
)
```

**显示效果**：ChatAppBar 在标题下方显示 "正在输入..."

### 3.4 状态评估：✅ 完整

- [x] 发送本地输入状态
- [x] 接收对方输入状态
- [x] UI 显示输入指示器
- [x] LRU 缓存防止内存溢出

---

## 4. 已读回执 (XEP-0333)

### 4.1 发送端

**文件**：`data/coordinators/send_coordinator.dart:131-132`

```dart
Future<void> sendReadReceipt(String messageId, String to, {String type = 'chat'}) =>
    _syncSender.sendReadReceipt(messageId, to, type: type);
```

**触发时机**：消息滚动到可视区域时

### 4.2 接收端

**解析**：`data/parsers/message_parser.dart:427-434` → `marker` 字段
**处理**：`data/processors/message_processor.dart:131-147`

```dart
ProcessResult _processChatMarker(ParsedMessage stanza) {
  if (stanza.markerType == 'displayed') {
    action = UpdateMessageStatus(
      messageId: stanza.markerId!,
      newStatus: MessageStatus.read,
    );
  }
  return ProcessResult.single(event: event, action: action);
}
```

### 4.3 状态评估：⚠️ 需验证

- [x] 发送已读回执
- [x] 接收已读回执
- [x] 更新消息状态
- [ ] 验证 UI 实时更新显示

---

## 5. Presence 状态

### 5.1 接收端

**解析**：`data/parsers/presence_parser.dart`
**处理**：`data/processors/presence_processor.dart`

### 5.2 状态存储

**文件**：`presentation/providers/transient_state_provider.dart`

```dart
final userPresenceProvider = Provider.family<ImPresence?, String>((ref, bareJid) {
  final transientState = ref.watch(transientStateProvider);
  return transientState.getPresence(bareJid);
});
```

### 5.3 状态评估：⚠️ 部分实现

- [x] 接收 Presence 更新
- [x] 存储到 TransientState
- [ ] 会话列表显示在线状态
- [ ] 聊天页显示在线/离线

**建议**：在 `ConversationTile` 和 `ChatAppBar` 中使用 `userPresenceProvider` 显示状态指示器

---

## 6. 相关文件索引

### 发送相关

| 文件 | 职责 |
|------|------|
| `chat_typing_state_mixin.dart` | 输入状态发送 |
| `send_coordinator.dart` | 统一发送入口 |
| `sync_sender.dart` | 同步信号发送 |
| `message_serializer.dart` | 序列化 |

### 接收相关

| 文件 | 职责 |
|------|------|
| `message_parser.dart` | 解析 chatState/marker |
| `message_processor.dart` | 处理瞬态事件 |
| `presence_parser.dart` | 解析 Presence |
| `presence_processor.dart` | 处理 Presence |

### 状态管理

| 文件 | 职责 |
|------|------|
| `transient_state_provider.dart` | 瞬态状态存储 |
| `connection_provider.dart` | EventBus 提供 |

### UI 展示

| 文件 | 职责 |
|------|------|
| `chat_app_bar.dart` | 显示输入状态 |
| `conversation_tile.dart` | 会话列表项 |

---

## 7. 改进建议

### 7.1 Presence 指示器 (P2)

在 `ConversationTile` 添加在线状态点：

```dart
// conversation_tile.dart
final presence = ref.watch(userPresenceProvider(conversation.id));
// 在头像右下角显示绿点/灰点
```

### 7.2 最后在线时间 (P3)

在 `ChatAppBar` 显示 "最后上线于 xx:xx"：

```dart
if (!isTyping && presence != null && !presence.isOnline) {
  Text('最后在线 ${formatLastSeen(presence.lastSeen)}')
}
```

---

## 8. 总结

| 功能 | 发送 | 接收 | UI | 总评 |
|------|------|------|-----|------|
| 输入状态 | ✅ | ✅ | ✅ | 完整 |
| 已读回执 | ✅ | ✅ | ⚠️ | 需验证 |
| Presence | N/A | ✅ | ⚠️ | 需 UI 集成 |

**核心问题**：功能基础设施完整，但 Presence 的 UI 展示未充分利用。

---

**最后更新**: 2026-01-01
