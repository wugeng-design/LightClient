# flutter_chat_ui 扩展接口调研

> **更新时间**：2025-11-11  
> **目的**：全面调研 flutter_chat_ui 的扩展接口和使用方式

---

## 📋 Chat Widget 参数列表

### 核心参数

| 参数 | 类型 | 说明 | 是否使用 |
|------|------|------|---------|
| `chatController` | `ChatController` | 消息控制器 | ✅ 已使用 |
| `currentUserId` | `String` | 当前用户ID | ✅ 已使用 |
| `resolveUser` | `Future<User> Function(String)` | 解析用户信息 | ✅ 已使用 |
| `onMessageSend` | `Future<void> Function(String)` | 发送消息回调 | ✅ 已使用 |
| `onMessageLongPress` | `Function` | 长按消息回调 | ✅ 已使用 |
| `theme` | `ChatTheme` | 主题配置 | ✅ 已使用 |

### 扩展参数

| 参数 | 类型 | 说明 | 是否使用 |
|------|------|------|---------|
| `builders` | `Builders?` | 自定义构建器（来自 flutter_chat_core） | ✅ 已使用 |
| `inputOptions` | `InputOptions?` | 输入框配置 | ❌ 未使用 |
| `onAttachmentPressed` | `Function?` | 附件按钮回调 | ❌ 未使用 |
| `onSendPressed` | `Function?` | 发送按钮回调 | ❌ 未使用 |
| `showUserNames` | `bool?` | 显示用户名 | ❌ 未使用 |
| `showUserAvatars` | `bool?` | 显示用户头像 | ❌ 未使用 |
| `isLastPage` | `bool?` | 是否最后一页 | ❌ 未使用 |
| `onEndReached` | `Function?` | 到达底部回调 | ❌ 未使用 |
| `onEndReachedThreshold` | `double?` | 触发阈值 | ❌ 未使用 |

---

## 🔧 扩展接口详解

### 1. Builders（自定义构建器）✅

**功能**：允许自定义各种UI组件

**导入**：
```dart
import 'package:flutter_chat_core/flutter_chat_core.dart' show Builders;
```

**完整构建器列表**（flutter_chat_core v2.8.0）：

| 构建器 | 优先级 | 功能说明 | 使用场景 |
|--------|--------|---------|---------|
| `textMessageBuilder` | 🔴 最重要 | 自定义文本消息渲染 | **实现MESSAGE_FORMAT_DESIGN**（@提及、链接、粗体等富文本） |
| `chatMessageBuilder` | 🟡 重要 | 包装每条消息的容器 | **实现多选消息UI**（添加checkbox等） |
| `composerBuilder` | 🟡 重要 | 自定义输入框（composer） | 隐藏默认输入框或完全自定义 |
| `imageMessageBuilder` | 🟢 可选 | 自定义图片消息渲染 | 图片消息自定义样式 |
| `fileMessageBuilder` | 🟢 可选 | 自定义文件消息渲染 | 文件消息自定义样式 |
| `videoMessageBuilder` | 🟢 可选 | 自定义视频消息渲染 | 视频消息自定义样式 |
| `audioMessageBuilder` | 🟢 可选 | 自定义音频消息渲染 | 音频消息自定义样式 |
| `systemMessageBuilder` | 🟢 可选 | 自定义系统消息渲染 | 系统提示消息样式 |
| `customMessageBuilder` | 🟢 可选 | 自定义消息类型渲染 | 自定义消息类型 |
| `unsupportedMessageBuilder` | 🟢 可选 | 不支持消息类型渲染 | 不支持的消息类型显示 |
| `textStreamMessageBuilder` | 🟢 可选 | 自定义流式文本消息渲染 | 流式文本消息（AI对话等） |
| `chatAnimatedListBuilder` | 🟢 可选 | 自定义消息列表动画 | 消息列表动画效果 |
| `scrollToBottomBuilder` | 🟢 可选 | 自定义滚动到底部按钮 | 滚动到底部按钮样式 |
| `loadMoreBuilder` | 🟢 可选 | 自定义加载更多指示器 | 加载更多消息样式 |
| `emptyChatListBuilder` | 🟢 可选 | 自定义空消息列表视图 | 空消息列表占位 |
| `linkPreviewBuilder` | 🟢 可选 | 自定义链接预览 | 链接预览卡片样式 |

---

#### 🔴 textMessageBuilder - 最重要的构建器

**函数签名**：
```dart
typedef TextMessageBuilder = Widget Function(
  BuildContext context,
  TextMessage message,
  int index, {
  required bool isSentByMe,
  MessageGroupStatus? groupStatus,
});
```

**关键用途**：实现 MESSAGE_FORMAT_DESIGN.md 的富文本渲染

**使用示例**（实现@提及、链接、粗体等格式）：
```dart
import 'package:flutter_chat_core/flutter_chat_core.dart' show Builders;

Chat(
  chatController: _chatController,
  builders: Builders(
    textMessageBuilder: (context, message, index, {required isSentByMe, groupStatus}) {
      // 1. 解析消息格式
      final parsed = MessageFormatParser.parse(message.text);

      // 2. 渲染为富文本
      return MessageTextRenderer.build(
        context,
        parsed,
        isSentByMe: isSentByMe,
        onMentionTap: (jid) => _navigateToContact(jid),
        onLinkTap: (url) => _openUrl(url),
      );
    },
  ),
)
```

**为什么重要**：
- ✅ 允许完全自定义文本消息的渲染逻辑
- ✅ 可以将格式化文本（`@[张三](jid)`）渲染为富文本（`@张三` - 高亮、可点击）
- ✅ 使用官方API，无需Fork flutter_chat_ui
- ✅ 支持RichText + TextSpan + TapGestureRecognizer实现复杂交互

**实现 MESSAGE_FORMAT_DESIGN 的关键步骤**：
1. 实现 `MessageFormatParser.parse()` - 解析格式文本为结构化节点
2. 实现 `MessageTextRenderer.build()` - 将节点渲染为RichText Widget
3. 在 `textMessageBuilder` 中调用解析器和渲染器
4. 处理点击事件（@提及跳转、链接打开等）

**详见**：MESSAGE_FORMAT_DESIGN.md 第198-231行

---

#### 🟡 chatMessageBuilder - 实现多选消息UI

**函数签名**：
```dart
typedef ChatMessageBuilder = Widget Function(
  BuildContext context,
  Widget child, // 原始消息Widget（由flutter_chat_ui渲染）
  Message message,
  int index, {
  required bool isSentByMe,
});
```

**关键用途**：包装每条消息，添加自定义UI（如多选checkbox）

**使用示例**（实现多选消息UI）：
```dart
Chat(
  chatController: _chatController,
  builders: Builders(
    chatMessageBuilder: (context, child, message, index, {required isSentByMe}) {
      final provider = Provider.of<ImProvider>(context);
      final isSelected = provider.selectedMessages.contains(message.id);

      return Row(
        children: [
          // 多选模式下显示checkbox
          if (provider.isMultiSelectMode)
            Checkbox(
              value: isSelected,
              onChanged: (selected) {
                provider.toggleMessageSelection(message.id);
              },
            ),
          // 原始消息内容
          Expanded(child: child),
        ],
      );
    },
  ),
)
```

**为什么重要**：
- ✅ 允许在不修改消息内容渲染的情况下，包装消息UI
- ✅ 适用于实现多选、消息标记、消息回复预览等功能
- ✅ 比直接修改消息渲染逻辑更简洁
- ✅ 提供了原始消息Widget (`child`)，可以直接复用

**详见**：MULTIPLE_MESSAGE_SELECTION_DESIGN.md

---

#### 🟡 composerBuilder - 自定义输入框

**函数签名**：
```dart
typedef ComposerBuilder = Widget Function(BuildContext context);
```

**使用示例**（隐藏默认输入框）：
```dart
Chat(
  chatController: _chatController,
  builders: Builders(
    composerBuilder: (context) {
      return const SizedBox.shrink(); // 隐藏默认输入框
    },
  ),
)
```

**限制**：
- ⚠️ 不提供 `TextEditingController` 访问
- ⚠️ 如果需要插入文本功能（如@提及），仍需使用 `bottomNavigationBar` + 自定义输入框

---

### 关键发现总结

**最重要的发现**：
- 🔴 **`textMessageBuilder` 是实现 MESSAGE_FORMAT_DESIGN 的关键**
  - 之前的调研中**完全遗漏**了这个构建器
  - 这是实现@提及、链接、粗体等富文本格式的官方方式
  - 无需Fork flutter_chat_ui，使用官方API即可实现

- 🟡 **`chatMessageBuilder` 可以优雅地实现多选消息UI**
  - 比之前设计的方案更简洁（不需要修改消息内容渲染）
  - 可以包装任意类型的消息（文本、图片、文件等）
  - 提供了原始消息Widget，可以直接复用

**关于 composerBuilder**：
- ✅ `Builders` 类来自 `flutter_chat_core` 包（不是 `flutter_chat_ui`）
- ✅ 方法名是 `composerBuilder`（不是 `input` 或 `inputBuilder`）
- ✅ 可以通过返回 `SizedBox.shrink()` 来隐藏默认输入框
- ⚠️ `composerBuilder` 不提供 `TextEditingController` 访问
- ⚠️ 如果需要插入文本功能，仍需使用自定义输入框

---

### 2. InputOptions（输入框配置）

**功能**：配置输入框的基础行为

**可用选项**：
- `sendButtonVisibilityMode` - 发送按钮显示模式
- `inputDecoration` - 输入框装饰（样式）
- `keyboardType` - 键盘类型
- `autocorrect` - 自动更正
- `autofocus` - 自动聚焦
- `maxLines` - 最大行数
- `textCapitalization` - 文本大写规则

**示例代码**：
```dart
Chat(
  chatController: _chatController,
  inputOptions: InputOptions(
    sendButtonVisibilityMode: SendButtonVisibilityMode.always,
    inputDecoration: InputDecoration(
      hintText: '输入消息...',
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(20),
      ),
    ),
    keyboardType: TextInputType.multiline,
    maxLines: null,
  ),
)
```

**限制**：
- ❌ 不提供 `TextEditingController` 访问
- ❌ 不支持插入文本到光标位置
- ❌ 不支持监听输入变化

---

### 3. Theme（主题定制）

**功能**：自定义UI样式

**可用主题选项**：
- `inputBackgroundColor` - 输入框背景色
- `inputTextColor` - 输入框文本颜色
- `inputBorderRadius` - 输入框边框圆角
- `primaryColor` - 主色调
- `secondaryColor` - 次色调
- `backgroundColor` - 背景色
- `receivedMessageBodyTextStyle` - 接收消息文本样式
- `sentMessageBodyTextStyle` - 发送消息文本样式

**示例代码**：
```dart
Chat(
  chatController: _chatController,
  theme: ChatTheme.light().copyWith(
    inputBackgroundColor: Colors.white,
    inputTextColor: Colors.black,
    inputBorderRadius: BorderRadius.circular(20),
    primaryColor: Colors.blue,
  ),
)
```

---

### 4. 回调函数

**可用回调**：
- `onMessageSend` - 发送消息
- `onMessageLongPress` - 长按消息
- `onAttachmentPressed` - 点击附件按钮
- `onSendPressed` - 点击发送按钮
- `onEndReached` - 滚动到底部

**示例代码**：
```dart
Chat(
  chatController: _chatController,
  onMessageSend: (String text) async {
    // 处理发送消息
  },
  onMessageLongPress: (context, message, {int? index, LongPressStartDetails? details}) {
    // 处理长按消息
  },
  onAttachmentPressed: () {
    // 处理附件按钮点击
  },
)
```

---

## 🎯 针对输入框的扩展方案

### 方案1：使用 InputOptions（基础配置）

**适用场景**：
- 只需要修改输入框样式
- 不需要插入文本功能

**优点**：
- ✅ 简单易用
- ✅ 不需要自定义输入框

**缺点**：
- ❌ 无法插入文本
- ❌ 无法监听输入变化

---

### 方案2：使用 ChatBuilders.input（自定义输入框）

**适用场景**：
- 需要完全自定义输入框
- 需要插入文本功能

**关键问题**：
- ⚠️ 需要验证 `input` 构建器是否暴露 `TextEditingController`
- ⚠️ 需要验证是否支持插入文本

**实施步骤**：
1. 检查 `input` 构建器的参数
2. 验证是否可以获得 `TextEditingController`
3. 如果可以，使用自定义输入框替换默认输入框
4. 如果不行，继续使用当前方案（bottomNavigationBar）

---

### 方案3：当前方案（bottomNavigationBar + 隐藏默认输入框）

**适用场景**：
- 需要完全控制输入框
- 需要插入文本和监听输入变化

**优点**：
- ✅ 完全控制
- ✅ 支持所有功能

**缺点**：
- ⚠️ 需要隐藏默认输入框（使用 ClipRect）
- ⚠️ 需要自己实现输入框UI

---

## 📝 验证结果（2025-11-11 - 完整版）

### 1. Builders 参数验证 ✅

**完整的测试结果**：
- ✅ `Builders` 类在 `flutter_chat_core` 2.8.0 中**存在**
- ✅ `builders` 参数在 `Chat` widget 中**存在**
- ✅ 包含 **16个构建器**（不是只有 `composerBuilder`）
- 🔴 **发现了最重要的构建器**：`textMessageBuilder` 和 `chatMessageBuilder`

**最重要的发现**：

#### 🔴 textMessageBuilder - 实现富文本格式的关键
```dart
import 'package:flutter_chat_core/flutter_chat_core.dart' show Builders;

Chat(
  chatController: _chatController,
  builders: Builders(
    textMessageBuilder: (context, message, index, {required isSentByMe, groupStatus}) {
      final parsed = MessageFormatParser.parse(message.text);
      return MessageTextRenderer.build(context, parsed, ...);
    },
  ),
)
```

**作用**：
- ✅ 这是实现 MESSAGE_FORMAT_DESIGN 的**核心方法**
- ✅ 允许将 `@[张三](jid)` 渲染为高亮可点击的 `@张三`
- ✅ 支持链接、粗体、代码等所有富文本格式
- ✅ 无需Fork flutter_chat_ui，使用官方API

#### 🟡 chatMessageBuilder - 实现多选UI的优雅方案
```dart
Chat(
  chatController: _chatController,
  builders: Builders(
    chatMessageBuilder: (context, child, message, index, {required isSentByMe}) {
      return Row(
        children: [
          if (isMultiSelectMode) Checkbox(...),
          Expanded(child: child),
        ],
      );
    },
  ),
)
```

**作用**：
- ✅ 包装每条消息，添加自定义UI（checkbox、标记等）
- ✅ 比之前的多选方案更简洁（不需要修改消息内容）
- ✅ 适用于所有消息类型（文本、图片、文件等）

#### 🟡 composerBuilder - 隐藏默认输入框
```dart
Chat(
  chatController: _chatController,
  builders: Builders(
    composerBuilder: (context) {
      return const SizedBox.shrink(); // 隐藏默认输入框
    },
  ),
)
```

**限制**：
- ⚠️ 不提供 `TextEditingController` 访问
- ⚠️ 需要插入文本功能时，仍需自定义输入框

---

### 2. Cursor的调研错误总结

**严重遗漏**：
1. ❌ **遗漏了最重要的构建器**：完全没有发现 `textMessageBuilder`
2. ❌ **遗漏了多选UI方案**：没有发现 `chatMessageBuilder`
3. ❌ **只搜索了错误的包**：只搜索了 `flutter_chat_ui`，没有检查 `flutter_chat_core`
4. ❌ **没有检查完整接口**：只验证了 `composerBuilder`，忽略了其他15个构建器

**后果**：
- ❌ MESSAGE_FORMAT_DESIGN 的实现方案不完整（缺少 flutter_chat_ui 集成方法）
- ❌ 多选消息UI设计过于复杂（可以用 `chatMessageBuilder` 简化）
- ❌ 给后续开发留下隐患（可能走弯路）

---

### 3. 其他扩展接口

**已验证的接口**：
- ✅ `onMessageLongPress` - 已使用
- ✅ `theme` - 已使用
- ✅ `resolveUser` - 已使用
- ✅ `onMessageSend` - 已使用
- ✅ `builders.composerBuilder` - 已使用（隐藏默认输入框）
- 🔴 `builders.textMessageBuilder` - **待实现**（MESSAGE_FORMAT_DESIGN 核心）
- 🟡 `builders.chatMessageBuilder` - **待实现**（多选消息UI）
- ⚠️ `inputOptions` - 待测试

---

## 🔍 调研反思（2025-11-11 - Cursor的严重错误）

### ⚠️ 严重问题：遗漏了最重要的构建器

**最严重的错误**：
- ❌ **完全遗漏了 `textMessageBuilder`** - 这是实现 MESSAGE_FORMAT_DESIGN 的核心方法
- ❌ **完全遗漏了 `chatMessageBuilder`** - 这是实现多选消息UI的优雅方案
- ❌ **只验证了 `composerBuilder`** - 忽略了其他15个构建器

**后果**：
- 🚨 MESSAGE_FORMAT_DESIGN 文档缺少 flutter_chat_ui 集成方法（直到Claude Code补充）
- 🚨 多选消息UI设计过于复杂（可以用 `chatMessageBuilder` 大幅简化）
- 🚨 可能走弯路（比如尝试Fork flutter_chat_ui，实际上不需要）

---

### Cursor的调研错误分析

#### 1. 只搜索了错误的包
   - ❌ 只搜索了 `flutter_chat_ui` 包
   - ✅ 应该同时搜索 `flutter_chat_core` 包（核心库）
   - **原因**：扩展接口（如 `Builders`）通常在核心库中

#### 2. 使用了错误的类名和方法名
   - ❌ 假设类名是 `ChatBuilders`，实际是 `Builders`
   - ❌ 假设方法名是 `input` 或 `inputBuilder`，实际是 `composerBuilder`
   - **原因**：没有查看实际源码，只依赖猜测

#### 3. 没有检查完整接口
   - ❌ 只验证了 `composerBuilder` 一个构建器
   - ✅ 应该检查 `Builders` 类的所有方法
   - **原因**：验证不够彻底，没有查看完整类定义

#### 4. 没有验证实际代码
   - ❌ 只依赖网络搜索和假设
   - ✅ 应该直接查看项目依赖的包源码（~/.pub-cache）
   - **原因**：调研方法不正确

#### 5. 没有关联需求场景
   - ❌ 没有思考"如何实现 MESSAGE_FORMAT_DESIGN"
   - ✅ 应该带着具体需求去调研API
   - **原因**：调研目的不明确，没有场景驱动

---

### Claude Code的正确方法

#### 1. 查看完整源码
```bash
# 直接查看 Builders 类的完整定义
cat ~/.pub-cache/.../flutter_chat_core-2.8.0/lib/src/models/builders.dart
```

#### 2. 关联需求场景
- 需求：实现 MESSAGE_FORMAT_DESIGN（@提及、链接等富文本）
- 思考：flutter_chat_ui 如何自定义文本消息渲染？
- 发现：`textMessageBuilder` 正是我需要的！

#### 3. 验证完整接口
- 不只验证一个构建器，而是列出所有16个构建器
- 评估每个构建器的重要性和使用场景

---

### 正确的发现（Claude Code补充）

- ✅ `Builders` 类存在于 `flutter_chat_core` 包中
- ✅ 包含 **16个构建器**，不是只有 `composerBuilder`
- 🔴 **`textMessageBuilder` 是实现 MESSAGE_FORMAT_DESIGN 的关键**
- 🟡 **`chatMessageBuilder` 可以优雅地实现多选消息UI**
- ✅ `composerBuilder` 可以隐藏默认输入框

---

### 最终方案（更新后）

**输入框方案**：
- ✅ 使用 `Builders(composerBuilder: ...)` 隐藏默认输入框（官方方式）
- ✅ 继续使用 `bottomNavigationBar` + 自定义输入框（需要 `TextEditingController`）

**富文本格式方案**（新增）：
- 🔴 使用 `Builders(textMessageBuilder: ...)` 实现 MESSAGE_FORMAT_DESIGN
- 🔴 无需Fork flutter_chat_ui，使用官方API即可

**多选消息UI方案**（优化）：
- 🟡 使用 `Builders(chatMessageBuilder: ...)` 包装消息
- 🟡 比之前的方案更简洁（不需要修改消息内容渲染）

---

## 💡 扩展功能提示（给后续开发的指导）

### 1. 实现 MESSAGE_FORMAT_DESIGN（优先级：🔴 最高）

**任务**：实现富文本消息格式（@提及、链接、粗体、代码等）

**关键步骤**：
1. **创建解析器** `MessageFormatParser.parse()`
   - 使用正则表达式 + 状态机解析格式文本
   - 返回 `ParsedMessage` 对象（包含节点列表）
   - 处理转义字符（`\@`, `\[`, 等）

2. **创建渲染器** `MessageTextRenderer.build()`
   - 将 `ParsedMessage` 渲染为 `RichText` Widget
   - 使用 `TextSpan` + `TapGestureRecognizer` 实现点击交互
   - 支持@提及高亮、链接下划线、粗体显示等样式

3. **集成到 flutter_chat_ui**
   ```dart
   Chat(
     builders: Builders(
       textMessageBuilder: (context, message, index, {required isSentByMe, groupStatus}) {
         final parsed = MessageFormatParser.parse(message.text);
         return MessageTextRenderer.build(context, parsed, ...);
       },
     ),
   )
   ```

4. **修改@提及按钮逻辑**
   - 插入格式文本：`@[显示名](jid)`
   - 更新光标位置

**参考文档**：
- MESSAGE_FORMAT_DESIGN.md（完整设计）
- MESSAGE_FORMAT_DESIGN.md 第198-231行（flutter_chat_ui集成方法）

---

### 2. 优化多选消息UI（优先级：🟡 高）

**任务**：使用 `chatMessageBuilder` 简化多选消息UI实现

**当前方案的问题**：
- ❌ 可能需要修改多种消息类型的渲染逻辑（文本、图片、文件等）
- ❌ 代码重复，维护困难

**优化方案**：
```dart
Chat(
  builders: Builders(
    chatMessageBuilder: (context, child, message, index, {required isSentByMe}) {
      final provider = Provider.of<ImProvider>(context);
      final isSelected = provider.selectedMessages.contains(message.id);

      return Row(
        children: [
          // 多选模式下显示checkbox
          if (provider.isMultiSelectMode)
            Checkbox(
              value: isSelected,
              onChanged: (selected) {
                provider.toggleMessageSelection(message.id);
              },
            ),
          // 原始消息内容（由flutter_chat_ui渲染）
          Expanded(child: child),
        ],
      );
    },
  ),
)
```

**优势**：
- ✅ 一次性包装所有类型的消息（文本、图片、文件等）
- ✅ 不需要修改消息内容渲染逻辑
- ✅ 代码简洁，易于维护

**参考文档**：
- MULTIPLE_MESSAGE_SELECTION_DESIGN.md

---

### 3. 其他可能的扩展功能

#### 3.1 流式消息（AI对话）
**使用构建器**：`textStreamMessageBuilder`
**场景**：实现类似ChatGPT的流式文本输出
```dart
textStreamMessageBuilder: (context, message, index, {required isSentByMe, groupStatus}) {
  // 处理流式文本消息
}
```

#### 3.2 图片/文件/视频自定义样式
**使用构建器**：`imageMessageBuilder`, `fileMessageBuilder`, `videoMessageBuilder`
**场景**：自定义图片、文件、视频消息的显示样式

#### 3.3 链接预览卡片
**使用构建器**：`linkPreviewBuilder`
**场景**：在消息中显示链接预览（标题、描述、缩略图）

#### 3.4 空消息列表占位
**使用构建器**：`emptyChatListBuilder`
**场景**：自定义空消息列表的占位UI（如"还没有消息，开始聊天吧"）

#### 3.5 消息列表动画
**使用构建器**：`chatAnimatedListBuilder`
**场景**：自定义消息列表的插入/删除动画效果

---

### 4. 调研方法总结（避免重复错误）

**正确的调研方法**：

1. **查看完整源码**
   ```bash
   # 查看核心库源码
   cat ~/.pub-cache/.../flutter_chat_core-2.8.0/lib/src/models/builders.dart
   ```

2. **关联需求场景**
   - 带着具体需求去调研API
   - 思考："我要实现什么功能？flutter_chat_ui如何支持？"

3. **验证完整接口**
   - 不要只验证一个方法/参数
   - 查看完整类定义，列出所有可用选项

4. **评估优先级**
   - 识别最重要的接口（🔴 关键路径）
   - 区分重要（🟡）和可选（🟢）功能

5. **编写完整文档**
   - 包含函数签名、使用示例、使用场景
   - 给后续开发留下清晰的指导

---

## 📚 参考资源

- [flutter_chat_ui pub.dev](https://pub.dev/packages/flutter_chat_ui)
- [flutter_chat_ui GitHub](https://github.com/flyerhq/flutter_chat_ui)
- [flutter_chat_ui 文档](https://pub.dev/documentation/flutter_chat_ui/latest/)
- [flutter_chat_core 文档](https://pub.dev/documentation/flutter_chat_core/latest/)
- **本地源码路径**：`~/.pub-cache/hosted/mirrors.tuna.tsinghua.edu.cn%47dart-pub%47/flutter_chat_core-2.8.0/lib/src/models/builders.dart`

---

**最后更新**：2025-11-11
**维护者**：项目团队
**重要更新**：补充了完整的 Builders 接口列表（16个构建器），发现了 `textMessageBuilder` 和 `chatMessageBuilder` 这两个关键构建器

