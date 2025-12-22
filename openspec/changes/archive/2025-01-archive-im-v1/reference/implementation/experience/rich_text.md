# 富文本消息流程文档

> **目的**：记录从用户输入@提及到消息显示的完整流程  
> **最后更新**：2025-11-11  
> **状态**：✅ 已实现

---

## 📋 完整流程概览

```
用户输入 → 格式转换 → 消息发送 → 服务器传输 → 消息接收 → 格式解析 → 富文本渲染
```

---

## 1️⃣ 用户输入阶段

### 1.1 通过@提及按钮输入

**位置**：`widgets/message/message_input_widget.dart`（已提取）⭐

**流程**：
1. 用户点击@提及按钮
2. 显示 `MentionContactPicker.show()` 选择联系人
3. 调用 `MessageFormatParser.formatMention(displayName, jid)`
4. 生成格式文本：`@[显示名](jid)` + 空格
5. 插入到 `_textController` 的光标位置

**关键代码**：
```dart
final mentionText = MessageFormatParser.formatMention(displayName, selectedContact.jid) + ' ';
```

### 1.2 手动输入@符号

**位置**：`widgets/message/message_input_widget.dart`（已提取）⭐

**流程**：
1. `_textController.addListener(_handleTextChange)` 监听输入变化
2. 检测到光标前是 `@` 符号（非转义、非已格式化）
3. 调用 `_showMentionPickerAtPosition(cursorPosition - 1)`
4. 如果用户选择联系人：替换 `@` 为 `@[显示名](jid)`
5. 如果用户取消：保留普通 `@` 符号

---

## 2️⃣ 消息发送阶段

### 2.1 用户点击发送

**位置**：`widgets/message/message_input_widget.dart`（已提取）⭐

**流程**：
1. 获取 `_textController.text.trim()`
2. 调用 `ref.read(imProvider.notifier).sendMessage(widget.contact.jid, text)`
3. **重要**：`text` 包含格式文本（如 `@[张三](zhangsan@example.com) 你好`）
4. 清空输入框

### 2.2 ImProvider 处理发送

**位置**：`im_provider.dart:199-235`

**流程**：
1. 创建 `ImMessage` 对象，`body` = 格式文本
2. 立即添加到 `conversations`（乐观更新）
3. 调用 `SendMessageUseCase.execute(to, body, type)`
4. **重要**：`body` 直接传递给 `repository.sendMessage()`

### 2.3 XmppDataSource 发送到服务器

**位置**：`xmpp_datasource_native.dart:870-920`

**流程**：
1. 接收 `body` 参数（格式文本）
2. 调用 `_whixp!.sendMessage(JabberID(to), body: body, type: messageType)`
3. **重要**：XMPP协议中，`body` 作为纯文本发送
4. 格式文本（如 `@[张三](zhangsan@example.com)`）作为普通文本传输

---

## 3️⃣ 消息接收阶段

### 3.1 XmppDataSource 接收消息

**位置**：`xmpp_datasource_native.dart:950-1000`

**流程**：
1. `_whixp!.addEventHandler<Message>('message', ...)` 监听消息
2. 从 `message.body` 获取消息内容
3. **重要**：`body` 保持格式文本（如果发送方也使用相同格式）
4. 创建 `ImMessage` 对象，`body` = 接收到的格式文本
5. 通过 `_messageController.add(imMessage)` 发送到流

### 3.2 ImProvider 处理新消息

**位置**：`im_provider.dart:520-560`

**流程**：
1. 从消息流接收 `ImMessage`
2. 检查消息去重（基于 `message.id`）
3. 添加到 `conversations` 对应会话
4. **重要**：`body` 保持格式文本，不做任何转换

---

## 4️⃣ 消息显示阶段

### 4.1 MessageMapper 转换消息

**位置**：`message_mapper.dart:35-46`

**流程**：
1. 将 `ImMessage` 转换为 `flutter_chat_core.Message`
2. **重要**：`text: imMessage.body` 直接传递格式文本
3. 不进行任何格式转换

### 4.2 textMessageBuilder 渲染

**位置**：`domain/utils/message_format_parser.dart`（已移到Domain层）⭐

**流程**：
1. `flutter_chat_ui` 调用 `textMessageBuilder`
2. 传入 `message.text`（格式文本）
3. 检测是否包含格式文本
4. 如果有格式文本，使用 `RichTextMessage` 组件

### 4.3 MessageTextRenderer 解析和渲染

**位置**：`message_text_renderer.dart:27-140`

**流程**：
1. 调用 `MessageFormatParser.parse(text)` 解析格式文本
2. 生成 `ParsedMessage`（包含节点列表）
3. 遍历节点，构建 `TextSpan` 列表：
   - `text` 节点：普通文本样式
   - `mention` 节点：蓝色粗体 + 点击跳转
   - `link` 节点：蓝色下划线 + 点击打开URL
   - `bold` 节点：粗体样式
   - `code` 节点：等宽字体
4. 返回 `RichText` Widget

---

## 🔍 关键检查点

### 格式文本完整性

- ✅ 输入阶段：格式文本正确生成
- ✅ 发送阶段：格式文本完整保存到 `ImMessage.body`
- ✅ 传输阶段：格式文本作为纯文本传输（XMPP协议要求）
- ✅ 接收阶段：格式文本完整保存
- ✅ 显示阶段：格式文本正确解析和渲染

### 向后兼容性

- ✅ 如果接收方不支持格式，显示原始格式文本
- ✅ 如果解析失败，显示原始文本（降级处理）

---

## 📊 支持的格式

| 格式 | 语法 | 显示效果 |
|------|------|----------|
| @提及 | `@[显示名](jid)` | 蓝色粗体，可点击跳转 |
| 链接 | `[文本](url)` | 蓝色下划线，可点击打开 |
| 粗体 | `**文本**` | 粗体样式 |
| 代码 | `` `代码` `` | 等宽字体 |

---

## 🎯 测试建议

### 测试用例1：@提及完整流程
1. 点击@提及按钮，选择联系人"张三"
2. 输入框显示：`@[张三](zhangsan@example.com) `
3. 输入"你好"，发送
4. 消息显示：`@张三 你好`（"@张三"蓝色粗体）
5. 点击"@张三"，跳转到联系人详情页

### 测试用例2：手动输入@
1. 手动输入 `@`
2. 弹出联系人选择器
3. 选择联系人"李四"
4. `@` 替换为 `@[李四](lisi@example.com) `
5. 发送后正确显示

### 测试用例3：混合格式
1. 输入：`@[张三](zhangsan@example.com) 请查看[文档](https://example.com/doc)，这是**重要**信息`
2. 发送
3. 验证所有格式正确显示

---

## 📚 相关文档

- [消息格式设计](../../design/MESSAGE_FORMAT_DESIGN.md) - 富文本格式定义和语法规范
- [聊天详情实现经验](./chat_detail.md) - 富文本渲染实现细节

---

**最后更新**：2025-11-11  
**状态**：✅ 流程完整，所有关键点已验证

