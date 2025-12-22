# 消息格式规范

> 从 im-v1 MESSAGE_FORMAT_DESIGN.md 提取 (2025-11-25)

---

## 格式语法速查

| 格式 | 语法 | 示例 | 显示效果 |
|------|------|------|----------|
| @提及 | `@[显示名](jid)` | `@[张三](zhangsan@example.com)` | @张三 (蓝色可点击) |
| 链接 | `[文本](url)` | `[官网](https://example.com)` | 官网 (蓝色下划线) |
| 粗体 | `**文本**` | `**重要**` | **重要** |
| 代码 | `` `代码` `` | `` `print()` `` | `print()` (等宽) |
| 转义 | `\@` | `\@example.com` | @example.com (普通) |

---

## 数据结构

### MessageFormatNode

```dart
class MessageFormatNode {
  final MessageFormatType type;
  final String text;                    // 显示文本
  final Map<String, String>? metadata;  // 元数据
}

enum MessageFormatType {
  text,      // 普通文本
  mention,   // @提及
  link,      // 链接
  bold,      // 粗体
  code,      // 代码
}
```

### ParsedMessage

```dart
class ParsedMessage {
  final String rawText;                  // 原始格式文本
  final List<MessageFormatNode> nodes;   // 解析后节点
  final List<MentionInfo> mentions;      // @提及列表
}
```

---

## 解析优先级

```
@提及 > 链接 > 粗体 > 代码
```

**嵌套规则**:
- ✅ 允许并列: `**粗体** @提及`
- ❌ 禁止嵌套: `**粗体[链接](url)**`

---

## 转义规则

| 输入 | 显示 |
|------|------|
| `\@` | @ |
| `\[` | [ |
| `\]` | ] |
| `\*` | * |
| `` \` `` | ` |
| `\\` | \ |

---

## 使用示例

### 示例1: @提及

**用户操作**:
1. 点击@按钮选择"张三"
2. 系统插入: `@[张三](zhangsan@example.com)`
3. 用户继续输入

**存储**: `@[张三](zhangsan@example.com) 你好`

**显示**: @张三 你好 (张三可点击)

### 示例2: 混合格式

**存储**:
```
@[张三](zhangsan@example.com) 请查看[文档](https://example.com)，这是**重要**信息
```

**显示**: @张三 请查看文档，这是重要信息

---

## 渲染实现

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

---

## flutter_chat_ui 集成

```dart
Chat(
  builders: Builders(
    textMessageBuilder: (context, message, index, {required isSentByMe, groupStatus}) {
      final parsed = MessageFormatParser.parse(message.text);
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

---

## 边界情况

| 输入 | 处理 |
|------|------|
| `[[文本]]` | 显示为 `[[文本]]` |
| `@[](jid)` | 用jid作为显示名 |
| `[文本]()` | 按普通文本显示 |

---

## 性能优化

```dart
class ImMessage {
  final String body;
  ParsedMessage? _parsedCache;

  ParsedMessage get parsed {
    return _parsedCache ??= MessageFormatParser.parse(body);
  }
}
```
