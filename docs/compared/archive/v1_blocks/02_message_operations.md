# Block 02: 消息操作 (编辑/撤回/引用/转发)

> 整体分析 arise_edx 的消息操作实现状态

---

## 1. 功能清单

| 功能 | XEP | 状态 | 主要问题 |
|------|-----|------|----------|
| 消息编辑 | XEP-0308 | ⚠️ 基本可用 | 细节待验证 |
| 消息撤回 | XEP-0424 | ⚠️ 基本可用 | 细节待验证 |
| 消息引用 | XEP-0461 | ❌ 跳转不工作 | `onReplyTap` 未传递 |
| 消息转发 | XEP-0297 | ❌ 未实现 | 无 UI 和后端逻辑 |

---

## 2. 代码流程概览

### 2.1 消息编辑流程

```
用户触发编辑 → UI 层
        ↓
EditMessageUseCase.execute()
        ↓
  - 验证消息所有权
  - 验证未撤回
  - 验证内容变化
        ↓
MessageRepository.editMessage()
        ↓
SendCoordinator._messageSender.edit()
        ↓
  ┌─────────────────────────────────┐
  │ 1. 更新本地 DB (UpdateMessageContent) │
  │ 2. 序列化 (serializeMessage + isEdited) │
  │ 3. 发送 XMPP stanza │
  └─────────────────────────────────┘
```

**涉及文件**：
- `domain/usecases/edit_message_usecase.dart` - 业务验证 ✅
- `data/repositories/message_repository_impl.dart` - 调用 coordinator ✅
- `data/coordinators/senders/message_sender.dart:217-275` - 编辑逻辑 ✅
- `data/outbound/message_serializer.dart:103-105` - 序列化 correction ✅

**接收处理**：
- `data/parsers/message_parser.dart:413-418` - 解析 correction ✅
- `data/processors/message_processor.dart:218-236` - 处理编辑 ✅

### 2.2 消息撤回流程

```
用户触发撤回 → UI 层
        ↓
RetractMessageUseCase.execute()
        ↓
  - 验证消息所有权
  - 验证时间限制 (120秒)
  - 验证未撤回
        ↓
MessageRepository.retractMessage()
        ↓
SendCoordinator._messageSender.retract()
        ↓
  ┌─────────────────────────────────┐
  │ 1. 取消上传任务 (如有)           │
  │ 2. 更新本地 DB (RetractMessage)  │
  │ 3. 序列化 retraction stanza     │
  │ 4. 发送 XMPP                    │
  └─────────────────────────────────┘
```

**涉及文件**：
- `domain/usecases/retract_message_usecase.dart` - 业务验证 ✅
- `data/coordinators/senders/message_sender.dart:278-325` - 撤回逻辑 ✅
- `data/outbound/message_serializer.dart:135-143` - 序列化 retraction ✅

**接收处理**：
- `data/parsers/message_parser.dart:437-441` - 解析 retraction ✅
- `data/processors/message_processor.dart:150-158` - 处理撤回 ✅

### 2.3 消息引用流程

```
用户长按消息 → 选择"引用"
        ↓
设置 InputPreviewBar (显示引用预览)
        ↓
用户输入新内容 → 发送
        ↓
ImMessage.reply = MessageReplyInfo(replyToId: xxx)
        ↓
序列化时添加 <reply/> 元素
        ↓
接收方解析 → 显示引用气泡
        ↓
点击引用 → ❌ 无响应 (问题所在)
```

**发送端**：
- `data/outbound/message_serializer.dart:94-100` - 序列化 reply ✅

**接收端**：
- `data/parsers/message_parser.dart:421-425` - 解析 reply ✅
- `data/processors/message_processor_helpers.dart:161-171` - 提取 replyInfo ✅

**UI 层 (问题)**：
- `presentation/widgets/business/message_bubbles/reply_message_bubble.dart:23-34` - 定义 `onReplyTap`
- `presentation/pages/mixins/message_bubble_builders.dart:242-246` - **未传递 `onReplyTap`** ❌

---

## 3. 问题详细分析

### 3.1 P1-3: 消息引用跳转不工作

**根因**：
```dart
// message_bubble_builders.dart:242-246
if (isReply) {
  return ReplyMessageBubble(
    message: message,
    isSentByMe: isSentByMe,
    onRetry: retryCallback,
    // ❌ 缺少: onReplyTap: () => scrollToMessage(replyToId),
  );
}
```

**修复方案**：

```dart
// message_bubble_builders.dart
if (isReply) {
  final replyToId = message.metadata?['replyToId'] as String?;
  return ReplyMessageBubble(
    message: message,
    isSentByMe: isSentByMe,
    onRetry: retryCallback,
    onReplyTap: replyToId != null
        ? () => scrollToMessage(replyToId)  // 需要实现 scrollToMessage
        : null,
  );
}
```

**需要额外实现**：
1. `scrollToMessage(String messageId)` 方法 - 滚动到指定消息
2. 消息高亮效果 - 滚动到后闪烁高亮

**参考 Conversations**：
```java
// ConversationFragment.java
private void scrollToMessage(String messageId) {
    int position = messageAdapter.findPositionForId(messageId);
    if (position != -1) {
        binding.messagesRecycler.scrollToPosition(position);
        messageAdapter.highlightMessage(messageId);
    }
}
```

### 3.2 P1-4: 消息转发功能缺失

**当前状态**：
- UI: `forward_message_sheet.dart` 存在，但功能不完整
- 后端: 无转发序列化逻辑

**需要实现**：
1. 转发消息的 UI 流程
2. 序列化转发消息 (XEP-0297 Stanza Forwarding)
3. 可选：转发时添加评论

---

## 4. whixp 支持状态

| 功能 | whixp stanza | 状态 |
|------|--------------|------|
| 编辑 | `CorrectionStanza` | ✅ 可用 |
| 撤回 | `RetractionStanza` | ✅ 可用 |
| 引用 | `ReplyStanza` | ✅ 可用 |
| 转发 | - | ❌ 未实现 |

whixp 已提供足够的 stanza 支持，问题主要在 arise_edx 的业务层和 UI 层。

---

## 5. 修复优先级

| 任务 | 优先级 | 工作量 | 依赖 |
|------|--------|--------|------|
| 修复引用跳转 | P1 | 2h | 无 |
| 验证编辑流程 | P1 | 1h | 无 |
| 验证撤回流程 | P1 | 1h | 无 |
| 实现消息转发 | P2 | 4h | whixp 扩展 |

---

## 6. 修复清单

### 6.1 引用跳转修复 (P1)

**文件修改**：
1. `message_bubble_builders.dart` - 传递 `onReplyTap`
2. `chat_detail_base.dart` 或相关 mixin - 实现 `scrollToMessage()`
3. 可选：添加消息高亮动画

**测试场景**：
- [ ] 点击引用区域 → 滚动到原消息
- [ ] 原消息不在当前视图 → 加载更多后滚动
- [ ] 原消息已删除 → 显示"消息已删除"提示

### 6.2 编辑/撤回验证 (P1)

**测试场景**：
- [ ] 编辑自己的消息 → 对方看到更新
- [ ] 编辑后本地显示"已编辑"标识
- [ ] 撤回消息 → 双方都显示"消息已撤回"
- [ ] 超过 2 分钟 → 无法撤回
- [ ] 撤回他人消息 → 拒绝

### 6.3 消息转发 (P2)

**需要实现**：
1. whixp 添加 `ForwardedStanza` 定义
2. `message_serializer.dart` 添加 `serializeForward()`
3. UI 完善 `forward_message_sheet.dart`
4. 处理转发消息的接收和显示

---

## 7. 文件索引

| 层 | 文件 | 职责 |
|----|------|------|
| **UseCase** | `edit_message_usecase.dart` | 编辑业务验证 |
| **UseCase** | `retract_message_usecase.dart` | 撤回业务验证 |
| **Repository** | `message_repository_impl.dart` | 调用 coordinator |
| **Coordinator** | `message_sender.dart` | 编辑/撤回执行 |
| **Serializer** | `message_serializer.dart` | stanza 序列化 |
| **Parser** | `message_parser.dart` | stanza 解析 |
| **Processor** | `message_processor.dart` | 消息处理 |
| **UI** | `reply_message_bubble.dart` | 引用气泡 |
| **UI** | `message_bubble_builders.dart` | 气泡构建 |
| **UI** | `forward_message_sheet.dart` | 转发选择器 |

---

**最后更新**: 2026-01-01
