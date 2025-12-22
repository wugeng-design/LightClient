# IM消息格式设计文档

> **设计目的**：定义一套类似Markdown的消息格式系统，用于处理@提及、链接等富文本  
> **设计原则**：用户输入和显示不同，但有明确的映射关系  
> **最后更新**：2025-11-11

---

## 📋 设计目标

### 核心需求
1. **解决@符号歧义**：区分普通@符号和@提及
2. **富文本支持**：支持@提及、链接、粗体等格式
3. **输入友好**：用户输入简单，系统自动转换
4. **显示友好**：显示时高亮、可点击
5. **向后兼容**：旧消息仍能正常显示

### 设计原则
- **存储格式**：消息body存储格式化的文本（带标记）
- **显示格式**：解析后显示为富文本（高亮、可点击等）
- **输入格式**：用户输入简单文本，系统自动转换为格式文本

---

## 🎨 格式定义

### 1. @提及格式

#### 格式语法
```
@[显示名](jid)
```

#### 示例
```
@[张三](zhangsan@example.com)
@[李四](lisi@example.com) 你好
```

#### 显示效果
- **显示文本**：`@张三`（高亮显示，可点击）
- **元数据**：`jid = zhangsan@example.com`

#### 输入方式
- 用户通过@提及按钮选择联系人
- 系统自动转换为格式文本：`@[显示名](jid)`
- 用户也可以手动输入，但需要遵循格式

#### 转义规则
- `\@` 表示普通@符号（不解析为提及）
- 例如：`\@example.com` 显示为 `@example.com`（普通文本）

---

### 2. 链接格式

#### 格式语法
```
[链接文本](url)
```

#### 示例
```
查看[官网](https://example.com)
```

#### 显示效果
- **显示文本**：`查看官网`（"官网"高亮，可点击跳转）
- **元数据**：`url = https://example.com`

---

### 3. 粗体格式

#### 格式语法
```
**粗体文本**
```

#### 示例
```
这是**重要**消息
```

#### 显示效果
- **显示文本**：`这是重要消息`（"重要"加粗显示）

---

### 4. 代码格式

#### 格式语法
```
`代码文本`
```

#### 示例
```
使用`print()`函数
```

#### 显示效果
- **显示文本**：`使用print()函数`（"print()"等宽字体显示）

---

### 5. 转义字符

#### 转义规则
- `\@` → 普通@符号
- `\[` → 普通[符号
- `\]` → 普通]符号
- `\*` → 普通*符号
- `` \` `` → 普通`符号
- `\\` → 普通\符号

---

## 🔧 技术实现

### 1. 格式解析器

#### 功能
- 解析格式文本，提取结构化数据
- 识别@提及、链接、粗体等格式
- 处理转义字符

#### 数据结构
```dart
class MessageFormatNode {
  final MessageFormatType type;
  final String text; // 显示文本
  final Map<String, String>? metadata; // 元数据（如jid、url等）
}

enum MessageFormatType {
  text,      // 普通文本
  mention,   // @提及
  link,      // 链接
  bold,      // 粗体
  code,      // 代码
}
```

#### 解析结果
```dart
class ParsedMessage {
  final String rawText; // 原始格式文本
  final List<MessageFormatNode> nodes; // 解析后的节点列表
  final List<MentionInfo> mentions; // @提及列表（用于快速查找）
}
```

---

### 2. 格式渲染器

#### 功能
- 将解析后的节点渲染为Flutter Widget
- 支持高亮、可点击等交互
- 支持自定义样式

#### 渲染逻辑
```dart
Widget buildMessageText(ParsedMessage parsed) {
  return RichText(
    text: TextSpan(
      children: parsed.nodes.map((node) {
        switch (node.type) {
          case MessageFormatType.mention:
            return TextSpan(
              text: node.text,
              style: TextStyle(
                color: Colors.blue,
                fontWeight: FontWeight.bold,
              ),
              recognizer: TapGestureRecognizer()
                ..onTap = () => _handleMentionTap(node.metadata!['jid']!),
            );
          case MessageFormatType.link:
            return TextSpan(
              text: node.text,
              style: TextStyle(
                color: Colors.blue,
                decoration: TextDecoration.underline,
              ),
              recognizer: TapGestureRecognizer()
                ..onTap = () => _handleLinkTap(node.metadata!['url']!),
            );
          // ... 其他格式
        }
      }).toList(),
    ),
  );
}
```

#### flutter_chat_ui 集成方法 ⭐

**关键**：使用 `textMessageBuilder` 自定义文本消息渲染

```dart
import 'package:flutter_chat_core/flutter_chat_core.dart' show Builders;

Chat(
  chatController: _chatController,
  currentUserId: currentUserId,
  resolveUser: resolveUser,
  builders: Builders(
    // 自定义文本消息渲染
    textMessageBuilder: (context, message, index, {required isSentByMe, groupStatus}) {
      // 1. 解析消息格式
      final parsed = MessageFormatParser.parse(message.text);

      // 2. 渲染为富文本
      return MessageTextRenderer.build(
        context,
        parsed,
        onMentionTap: (jid) => _navigateToContact(jid),
        onLinkTap: (url) => _openUrl(url),
      );
    },
  ),
)
```

**优势**：
- ✅ 使用官方API，无需Fork flutter_chat_ui
- ✅ 完全控制文本渲染逻辑
- ✅ 支持@提及、链接、粗体等所有格式
- ✅ 支持点击交互

---

### 3. 输入转换器

#### 功能
- 用户输入简单文本，系统自动转换为格式文本
- 处理@提及按钮选择
- 处理链接自动识别（可选）

#### 转换逻辑
```dart
String convertMentionToFormat(String displayName, String jid) {
  return '@[$displayName]($jid)';
}

String convertLinkToFormat(String url) {
  return '[$url]($url)';
}
```

---

## 📝 使用示例

### 示例1：@提及

#### 用户操作
1. 用户点击@提及按钮
2. 选择联系人"张三"（jid: zhangsan@example.com）
3. 系统自动插入：`@[张三](zhangsan@example.com)`
4. 用户继续输入：`@[张三](zhangsan@example.com) 你好`

#### 存储格式
```
@[张三](zhangsan@example.com) 你好
```

#### 显示效果
- **显示文本**：`@张三 你好`
- **交互**：点击"@张三"可以跳转到联系人详情

---

### 示例2：混合格式

#### 用户输入
```
@[张三](zhangsan@example.com) 请查看[文档](https://example.com/doc)，这是**重要**信息
```

#### 存储格式
```
@[张三](zhangsan@example.com) 请查看[文档](https://example.com/doc)，这是**重要**信息
```

#### 显示效果
- **显示文本**：`@张三 请查看文档，这是重要信息`
- **格式**：
  - `@张三` - 蓝色粗体，可点击
  - `文档` - 蓝色下划线，可点击跳转
  - `重要` - 粗体显示

---

### 示例3：转义字符

#### 用户输入
```
邮箱地址：\@example.com
```

#### 存储格式
```
邮箱地址：\@example.com
```

#### 显示效果
- **显示文本**：`邮箱地址：@example.com`（普通文本，不解析为提及）

---

## 🔄 数据流

### 发送消息流程
1. **用户输入**：`@张三 你好`
2. **系统转换**：`@[张三](zhangsan@example.com) 你好`
3. **存储到body**：格式文本存储到`ImMessage.body`
4. **发送到服务器**：格式文本作为普通文本发送（XMPP协议）

### 接收消息流程
1. **接收body**：`@[张三](zhangsan@example.com) 你好`
2. **解析格式**：解析为`ParsedMessage`对象
3. **渲染显示**：渲染为富文本Widget
4. **交互处理**：点击@提及跳转到联系人详情

---

## 🎯 实现计划

### Phase 1: 核心格式支持 ⭐
- [ ] 实现`MessageFormatParser.parse()`解析器
  - 正则表达式模式定义
  - 状态机解析逻辑
  - 转义字符处理
- [ ] 实现`MessageTextRenderer.build()`渲染器
  - RichText + TextSpan构建
  - 点击事件处理（TapGestureRecognizer）
  - 样式定义
- [ ] 集成到flutter_chat_ui
  - 使用`textMessageBuilder`
  - 测试@提及高亮和点击
- [ ] 修改@提及按钮逻辑
  - 插入格式文本`@[显示名](jid)`
  - 光标位置处理

### Phase 2: 扩展格式支持
- [ ] 实现链接格式解析和渲染
- [ ] 实现粗体格式
- [ ] 实现代码格式
- [ ] 添加格式单元测试

### Phase 3: 性能优化
- [ ] 实现解析结果缓存
- [ ] 性能测试（大量消息场景）
- [ ] 优化正则表达式性能

### Phase 4: 编辑器增强（可选）
- [ ] 输入时实时预览
- [ ] 自动识别链接
- [ ] 格式工具栏

---

## 📚 参考

### 类似系统
- **Markdown**：轻量级标记语言
- **Telegram**：使用类似格式处理@提及
- **Slack**：使用`<@userid>`格式

### 技术选型
- **解析器**：正则表达式 + 状态机
- **渲染器**：Flutter `RichText` + `TextSpan`
- **存储**：纯文本格式（兼容XMPP协议）

---

## ⚠️ 注意事项

### 兼容性
- **旧消息**：没有格式标记的消息，按普通文本显示
- **其他客户端**：格式文本作为普通文本发送，其他客户端可能显示原始格式

### 性能
- **解析性能**：使用正则表达式，性能足够
- **渲染性能**：Flutter RichText性能良好
- **缓存策略**：建议缓存解析结果到Message对象

```dart
class ImMessage {
  final String body;  // 原始格式文本
  ParsedMessage? _parsedCache;  // 缓存解析结果

  ParsedMessage get parsed {
    return _parsedCache ??= MessageFormatParser.parse(body);
  }
}
```

### 安全性
- **XSS防护**：格式文本不执行脚本，仅显示
- **链接验证**：点击链接前验证URL格式

### 格式冲突处理
- **解析优先级**：@提及 > 链接 > 粗体 > 代码
- **嵌套格式规则**：
  - ✅ 允许：并列格式（如`**粗体** @提及`）
  - ❌ 禁止：嵌套格式（如`**粗体中的[链接](url)**`）
  - 实现：使用状态机解析，确保格式不重叠

### 边界情况
- `[[文本]]` - 显示为普通文本`[[文本]]`
- `@[](jid)` - 空显示名，使用jid作为显示文本
- `[文本]()` - 空URL，按普通文本显示

---

## 📝 格式规范总结

| 格式类型 | 语法 | 示例 | 显示效果 |
|---------|------|------|---------|
| @提及 | `@[显示名](jid)` | `@[张三](zhangsan@example.com)` | `@张三`（蓝色粗体，可点击） |
| 链接 | `[文本](url)` | `[官网](https://example.com)` | `官网`（蓝色下划线，可点击） |
| 粗体 | `**文本**` | `**重要**` | `重要`（粗体） |
| 代码 | `` `代码` `` | `` `print()` `` | `print()`（等宽字体） |
| 转义 | `\@` | `\@example.com` | `@example.com`（普通文本） |

---

---

## 📚 相关文档

- [富文本消息流程](../implementation/experience/rich_text.md) - 从用户输入到消息显示的完整流程
- [聊天详情实现经验](../implementation/experience/chat_detail.md) - 富文本渲染实现细节

---

**设计完成时间**：2025-11-11  
**设计者**：AI Assistant  
**状态**：✅ 已实现

