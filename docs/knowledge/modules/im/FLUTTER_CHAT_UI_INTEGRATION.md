# flutter_chat_ui 集成指南

> Phase 12: 聊天核心功能 - 架构设计文档
> 创建时间: 2025-11-26

---

## 1. 包概览

### 1.1 flutter_chat_ui 设计理念

```
flutter_chat_ui 定位: 轻量级、高度可定制的聊天 UI 框架
├─ 核心价值: 提供消息列表展示、基础输入框、主题系统
├─ 设计原则: 不做过多假设，让开发者自定义一切
└─ 扩展方式: 通过 Builders 模式提供 16+ 个自定义点
```

### 1.2 包结构

| 包 | 职责 | 主要组件 |
|----|------|---------|
| **flutter_chat_core** | 数据模型、控制器、主题 | Message, ChatController, ChatTheme, Builders |
| **flutter_chat_ui** | UI 组件 | Chat, Composer, ChatAnimatedList, Avatar |

---

## 2. 消息类型支持

### 2.1 flutter_chat_core 内置消息类型

| 类型 | 类名 | 必需字段 | 用途 |
|------|------|---------|------|
| 文本 | `TextMessage` | id, authorId, text | 普通文本消息 |
| 流式文本 | `TextStreamMessage` | id, authorId, streamId | AI 流式响应 |
| 图片 | `ImageMessage` | id, authorId, source | 图片消息 |
| 视频 | `VideoMessage` | id, authorId, source | 视频消息 |
| 音频 | `AudioMessage` | id, authorId, source, duration | 语音消息 |
| 文件 | `FileMessage` | id, authorId, source, name | 文件消息 |
| 系统 | `SystemMessage` | id, authorId, text | 系统通知 |
| 自定义 | `CustomMessage` | id, authorId, metadata | 扩展类型 |
| 不支持 | `UnsupportedMessage` | id, authorId | 兜底类型 |

### 2.2 消息状态

```dart
enum MessageStatus {
  sending,   // 发送中
  sent,      // 已发送
  delivered, // 已送达
  seen,      // 已读
  error,     // 发送失败
}
```

---

## 3. 我们的集成策略

### 3.1 为什么不使用默认 Composer?

| 默认 Composer | 我们的 MessageInputArea |
|--------------|------------------------|
| 无 Emoji 面板 | ✅ 有 Emoji 面板 + 键盘切换 |
| 无草稿保存 | ✅ 自动草稿保存/恢复 |
| 无输入状态同步 | ✅ XEP-0085 输入状态 |
| 简单附件按钮 | ✅ 可扩展工具栏 |
| 无光标控制 | ✅ InputController 精确控制 |

### 3.2 自定义架构

```
┌─────────────────────────────────────────────────────────────┐
│                         Chat Widget                         │
│  (flutter_chat_ui 提供，我们通过 Builders 定制)              │
├─────────────────────────────────────────────────────────────┤
│                                                             │
│  ┌─────────────────────────────────────────────────────┐   │
│  │              ChatAnimatedList                        │   │
│  │  (消息列表，使用默认 + onEndReached 分页)             │   │
│  │                                                      │   │
│  │  ┌─────────────────────────────────────────────┐    │   │
│  │  │ Message Widgets (可选自定义)                  │    │   │
│  │  │ - TextMessage → 默认 / 自定义                │    │   │
│  │  │ - ImageMessage → 默认 / 自定义               │    │   │
│  │  │ - AudioMessage → 自定义 (语音条)             │    │   │
│  │  │ - VideoMessage → 自定义 (视频预览)           │    │   │
│  │  │ - FileMessage → 自定义 (文件卡片)            │    │   │
│  │  └─────────────────────────────────────────────┘    │   │
│  └─────────────────────────────────────────────────────┘   │
│                                                             │
│  ┌─────────────────────────────────────────────────────┐   │
│  │              MessageInputArea (自定义)               │   │
│  │  composerBuilder: (context) => MessageInputArea()   │   │
│  │                                                      │   │
│  │  ┌─────────────┐ ┌─────────────┐ ┌─────────────┐   │   │
│  │  │ InputController│ │ EmojiPanel │ │KeyboardManager│  │   │
│  │  └─────────────┘ └─────────────┘ └─────────────┘   │   │
│  └─────────────────────────────────────────────────────┘   │
│                                                             │
└─────────────────────────────────────────────────────────────┘
```

### 3.3 Builders 使用策略

```dart
Chat(
  chatController: chatController,
  currentUserId: currentUserJid,
  builders: Builders(
    // ═══════════════════════════════════════════════════════
    // 必须自定义 - 核心功能
    // ═══════════════════════════════════════════════════════

    // 输入框: 完全自定义 (Emoji, 草稿, 输入状态)
    composerBuilder: (context) => const SizedBox.shrink(),
    // 注: 我们在 Chat 外部放置 MessageInputArea

    // 消息列表: 添加分页功能
    chatAnimatedListBuilder: (context, itemBuilder) {
      return ChatAnimatedList(
        itemBuilder: itemBuilder,
        onEndReached: loadMoreHistory,  // 历史消息分页
      );
    },

    // ═══════════════════════════════════════════════════════
    // 可选自定义 - 增强体验
    // ═══════════════════════════════════════════════════════

    // 滚动到底部按钮: 自定义样式
    scrollToBottomBuilder: (context, animation, onPressed) {
      return ScrollToBottomButton(...);
    },

    // 语音消息: 自定义波形 UI
    audioMessageBuilder: (context, msg, index, {required isSentByMe, groupStatus}) {
      return ImAudioMessageWidget(message: msg, isSentByMe: isSentByMe);
    },

    // 视频消息: 自定义预览和播放
    videoMessageBuilder: (context, msg, index, {required isSentByMe, groupStatus}) {
      return ImVideoMessageWidget(message: msg, isSentByMe: isSentByMe);
    },

    // 文件消息: 自定义文件卡片
    fileMessageBuilder: (context, msg, index, {required isSentByMe, groupStatus}) {
      return ImFileMessageWidget(message: msg, isSentByMe: isSentByMe);
    },

    // ═══════════════════════════════════════════════════════
    // 使用默认 - 够用不改
    // ═══════════════════════════════════════════════════════

    // textMessageBuilder: null,  // 默认足够好
    // imageMessageBuilder: null, // 默认支持缩放预览
    // systemMessageBuilder: null, // 默认居中样式
  ),
)
```

---

## 4. 消息发送架构

### 4.1 发送流程

```
用户操作                    我们的组件                 flutter_chat_ui
─────────────────────────────────────────────────────────────────────
输入文字        →   MessageInputArea
                   ├─ InputController (光标管理)
                   └─ onTypingStateChanged (XEP-0085)

点击 Emoji 按钮 →   KeyboardManager.togglePanel()
                   └─ EmojiPanel
                        └─ InputController.insertEmoji()

点击发送按钮    →   MessageInputArea._onSend()
                   ├─ ChatDraftMixin.clearDraft()
                   └─ messageActionsProvider.sendMessage()
                        ├─ 乐观更新: 立即添加到列表
                        ├─ 调用 XMPP 发送
                        └─ 更新消息状态 (sent/failed)

消息状态更新    →   conversationMessagesProvider (watch)
                   └─ MessageMapper.toChatCoreMessages()
                        └─ ChatController 自动更新 UI
```

### 4.2 发送组件占位类

```
widgets/message_senders/
├─ message_sender_base.dart       # 发送器基类
├─ text_message_sender.dart       # 文本消息发送 (已实现)
├─ image_message_sender.dart      # 图片消息发送 (占位)
├─ video_message_sender.dart      # 视频消息发送 (占位)
├─ audio_message_sender.dart      # 语音消息发送 (占位)
├─ file_message_sender.dart       # 文件消息发送 (占位)
└─ message_senders.dart           # 导出文件
```

---

## 5. 消息渲染架构

### 5.1 渲染流程

```
数据库 (Drift)        →  Provider              →  Mapper            →  flutter_chat_ui
─────────────────────────────────────────────────────────────────────────────────────
DriftMessage           conversationMessages     MessageMapper        Chat Widget
  ↓ watch                Provider                 ↓                    ↓
ImMessage             →  List<ImMessage>      →  List<Message>     →  ChatAnimatedList
                                                  ↓                    ↓
                                               TextMessage          SimpleTextMessage
                                               ImageMessage         (默认或自定义)
                                               AudioMessage
                                               ...
```

### 5.2 消息渲染组件占位类

```
widgets/message_widgets/
├─ im_text_message_widget.dart    # 文本消息 (可选自定义)
├─ im_image_message_widget.dart   # 图片消息 (可选自定义)
├─ im_video_message_widget.dart   # 视频消息 (需要自定义)
├─ im_audio_message_widget.dart   # 语音消息 (需要自定义)
├─ im_file_message_widget.dart    # 文件消息 (需要自定义)
└─ message_widgets.dart           # 导出文件
```

---

## 6. 为什么这样设计?

### 6.1 使用 flutter_chat_ui 的原因

| 自己实现 | 使用 flutter_chat_ui |
|---------|---------------------|
| 消息列表动画需要自己写 | ✅ ChatAnimatedList 开箱即用 |
| 消息分组逻辑需要自己写 | ✅ 自动处理时间分组 |
| 滚动到底部需要自己写 | ✅ 内置滚动控制 |
| 消息状态图标需要自己写 | ✅ 内置状态显示 |
| 主题系统需要自己写 | ✅ ChatTheme 完整支持 |

### 6.2 自定义而非使用默认的原因

| 组件 | 自定义原因 |
|-----|-----------|
| **Composer** | 需要 Emoji 面板、草稿、输入状态等功能 |
| **AudioMessage** | 默认无波形显示，需要自定义语音条 |
| **VideoMessage** | 需要视频预览图和播放控制 |
| **FileMessage** | 需要文件类型图标和下载进度 |
| **ScrollToBottom** | 需要匹配我们的设计系统 |

### 6.3 使用默认的原因

| 组件 | 使用默认原因 |
|-----|-------------|
| **TextMessage** | 默认支持链接预览、Emoji 大图，够用 |
| **ImageMessage** | 默认支持缩放预览、加载占位，够用 |
| **SystemMessage** | 默认居中样式，够用 |
| **ChatAnimatedList** | 动画流畅，只需添加分页回调 |

---

## 7. 实现清单

### 7.1 已实现 ✅

- [x] MessageInputArea (完整输入组件)
- [x] InputController (输入控制器)
- [x] EmojiPanel (Emoji 面板)
- [x] KeyboardManager (键盘管理器)
- [x] MessageMapper (消息类型转换)
- [x] ChatPaginationMixin (历史分页)
- [x] ChatTypingStateMixin (输入状态)
- [x] ChatDraftMixin (草稿保存)
- [x] ScrollToBottomButton (滚动按钮)

### 7.2 待实现 (占位类)

- [ ] ImAudioMessageWidget (语音消息渲染)
- [ ] ImVideoMessageWidget (视频消息渲染)
- [ ] ImFileMessageWidget (文件消息渲染)
- [ ] ImageMessageSender (图片发送)
- [ ] VideoMessageSender (视频发送)
- [ ] AudioMessageSender (语音发送)
- [ ] FileMessageSender (文件发送)

---

## 8. 附录: flutter_chat_core 工具函数

### 8.1 Emoji 检测

```dart
import 'package:flutter_chat_core/flutter_chat_core.dart';

// 检测是否只包含 Emoji (用于大 Emoji 显示)
if (isOnlyEmoji(text)) {
  // 显示大号 Emoji
}
```

### 8.2 消息状态图标

```dart
import 'package:flutter_chat_core/flutter_chat_core.dart';

// 获取消息状态对应的图标
final icon = getIconForStatus(message.resolvedStatus);
```

---

**文档版本**: 1.0
**最后更新**: 2025-11-26
**维护者**: IM 开发团队
