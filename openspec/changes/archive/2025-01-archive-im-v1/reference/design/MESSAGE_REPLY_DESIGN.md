# 消息回复预览功能设计

> 创建时间: 2025-11-16
> 状态: 已实现
> 版本: 1.0.0

## 1. 功能概述

### 背景
用户在聊天时经常需要针对特定消息进行回复，以保持对话的上下文连贯性。

### 目标
- 支持引用回复任意消息
- 在回复消息中显示被引用消息的预览
- 点击预览可跳转到原消息
- 支持在输入框显示待回复预览

### 用户场景
1. 用户长按一条消息，选择"回复"
2. 输入框上方显示被回复消息的预览
3. 发送后，新消息包含被回复消息的引用
4. 其他用户看到回复消息时，显示引用预览
5. 点击预览可跳转到原消息位置

## 2. 技术方案

### 数据模型

```dart
// ImMessage 实体扩展
class ImMessage {
  // ... 其他字段
  final String? replyToId;           // 被回复消息的ID
  final String? replyToBody;         // 被回复消息的内容
  final String? replyToSenderName;   // 被回复消息的发送者
}

// 数据库表扩展
class Messages extends Table {
  // ... 其他列
  TextColumn get replyToId => text().nullable()();
  TextColumn get replyToBody => text().nullable()();
  TextColumn get replyToSenderName => text().nullable()();
}
```

### XMPP 协议（XEP-0461: Message Replies）

```xml
<!-- 发送回复消息 -->
<message to="friend@example.com" type="chat">
  <body>这是回复内容</body>
  <reply to="original-msg-id" xmlns="urn:xmpp:reply:0"/>
  <fallback xmlns="urn:xmpp:fallback:0">
    > 原消息内容
  </fallback>
</message>
```

### 架构分层

```
┌─────────────────────────┐
│  ReplyPreviewWidget     │ ← 消息气泡内预览
│  InputReplyPreviewWidget│ ← 输入框上方预览
└───────────┬─────────────┘
            │
┌───────────▼─────────────┐
│     MessageMapper       │ ← 数据映射
└───────────┬─────────────┘
            │
┌───────────▼─────────────┐
│      ImNotifier         │ ← 状态管理
│   replyToMessage()      │
└───────────┬─────────────┘
            │
┌───────────▼─────────────┐
│     ImRepository        │ ← 数据持久化
│   replyToMessage()      │
└───────────┬─────────────┘
            │
┌───────────▼─────────────┐
│    XmppDataSource       │ ← XMPP协议
│   replyToMessage()      │
└─────────────────────────┘
```

## 3. 核心组件

### 3.1 消息气泡内回复预览

```dart
class ReplyPreviewWidget extends StatelessWidget {
  final String senderName;
  final String messageBody;
  final VoidCallback? onTap;  // 点击跳转到原消息
  final int maxLines;
  final bool isDarkMode;

  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(color: accentColor, width: 3),
          ),
        ),
        child: Column(
          children: [
            Text(senderName, style: boldStyle),
            Text(_truncateMessage(messageBody)),
          ],
        ),
      ),
    );
  }

  String _truncateMessage(String message) {
    final sanitized = _sanitizeText(message);  // XSS防护
    final singleLine = sanitized.replaceAll('\n', ' ');
    if (singleLine.length > 150) {
      return '${singleLine.substring(0, 147)}...';
    }
    return singleLine;
  }

  String _sanitizeText(String text) {
    // 移除控制字符
    final clean = text.replaceAll(
      RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]'), ''
    );
    // HTML转义
    return _htmlEscape.convert(clean);
  }
}
```

### 3.2 输入框回复预览

```dart
class InputReplyPreviewWidget extends StatelessWidget {
  final String senderName;
  final String messageBody;
  final VoidCallback onCancel;  // 取消回复

  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.grey.withOpacity(0.1),
        border: Border(
          left: BorderSide(color: Colors.blue, width: 4),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              children: [
                Text('回复 $senderName'),
                Text(messageBody, maxLines: 2),
              ],
            ),
          ),
          IconButton(
            icon: Icon(Icons.close),
            onPressed: onCancel,
          ),
        ],
      ),
    );
  }
}
```

### 3.3 Provider 层实现

```dart
class ImNotifier extends StateNotifier<ImState> {
  /// 回复消息
  Future<void> replyToMessage({
    required String conversationJid,
    required String replyToMessageId,
    required String body,
    bool isGroupChat = false,
  }) async {
    try {
      // 1. 获取原消息信息
      final originalMessage = _findMessageById(replyToMessageId);
      if (originalMessage == null) {
        throw Exception('找不到原消息');
      }

      // 2. 发送回复到服务器
      await _repository.replyToMessage(
        replyToId: replyToMessageId,
        body: body,
        toJid: conversationJid,
        type: isGroupChat ? 'groupchat' : 'chat',
      );

      // 3. 创建本地消息对象
      final currentJid = _repository.getCurrentUserJid();
      if (currentJid == null || currentJid.isEmpty) {
        throw Exception('用户未登录');
      }

      final replyMessage = ImMessage(
        id: '${DateTime.now().millisecondsSinceEpoch}',
        fromJid: currentJid,
        toJid: conversationJid,
        body: body,
        timestamp: DateTime.now(),
        isSentByMe: true,
        status: MessageStatus.sending,
        replyToId: replyToMessageId,
        replyToBody: originalMessage.body,
        replyToSenderName: originalMessage.senderDisplayName,
      );

      // 4. 保存到本地数据库
      await _repository.saveMessageToLocal(replyMessage);

      // 5. 更新 UI 状态
      _handleNewMessage(replyMessage);
    } catch (e) {
      Logger.error('回复消息失败: $e');
      rethrow;
    }
  }
}
```

### 3.4 消息映射器

```dart
class MessageMapper {
  static MessageUiModel toUiModel(ImMessage message) {
    return MessageUiModel(
      id: message.id,
      body: message.body,
      // ... 其他字段

      // 回复相关
      replyToId: message.replyToId,
      replyToBody: message.replyToBody,
      replyToSenderName: message.replyToSenderName,
      hasReply: message.replyToId != null,
    );
  }
}
```

## 4. UI 集成

### 4.1 消息操作菜单

```dart
class MessageActionMenu extends StatelessWidget {
  Widget build(BuildContext context) {
    return PopupMenuButton(
      itemBuilder: (context) => [
        PopupMenuItem(
          child: ListTile(
            leading: Icon(Icons.reply),
            title: Text('回复'),
          ),
          onTap: () => _onReply(message),
        ),
        // ... 其他操作
      ],
    );
  }

  void _onReply(ImMessage message) {
    // 设置回复状态
    setState(() {
      _replyToMessage = message;
    });
  }
}
```

### 4.2 消息输入框集成

```dart
class MessageInputWidget extends StatefulWidget {
  ImMessage? replyToMessage;

  Widget build(BuildContext context) {
    return Column(
      children: [
        // 回复预览（如果有）
        if (replyToMessage != null)
          InputReplyPreviewWidget(
            senderName: replyToMessage!.senderDisplayName,
            messageBody: replyToMessage!.body,
            onCancel: () => setState(() => replyToMessage = null),
          ),

        // 输入框
        TextField(
          onSubmitted: (text) {
            if (replyToMessage != null) {
              _sendReply(text);
            } else {
              _sendMessage(text);
            }
          },
        ),
      ],
    );
  }

  void _sendReply(String text) {
    ref.read(imProvider.notifier).replyToMessage(
      conversationJid: widget.jid,
      replyToMessageId: replyToMessage!.id,
      body: text,
    );
    setState(() => replyToMessage = null);
  }
}
```

### 4.3 消息气泡显示

```dart
class MessageBubble extends StatelessWidget {
  Widget build(BuildContext context) {
    return Column(
      children: [
        // 回复预览（如果是回复消息）
        if (message.replyToId != null)
          ReplyPreviewWidget(
            senderName: message.replyToSenderName ?? '未知',
            messageBody: message.replyToBody ?? '',
            onTap: () => _scrollToMessage(message.replyToId!),
          ),

        // 消息内容
        Text(message.body),
      ],
    );
  }

  void _scrollToMessage(String messageId) {
    // 滚动到原消息位置
    final index = _messages.indexWhere((m) => m.id == messageId);
    if (index != -1) {
      _scrollController.animateTo(
        _calculateOffset(index),
        duration: Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
      // 高亮原消息
      _highlightMessage(messageId);
    }
  }
}
```

## 5. 安全考虑

### XSS 防护

```dart
String _sanitizeText(String text) {
  // 1. 移除控制字符
  final withoutControlChars = text.replaceAll(
    RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]'), ''
  );

  // 2. HTML 转义
  const htmlEscape = HtmlEscape();
  return htmlEscape.convert(withoutControlChars);
}
```

### 防止无限引用

```dart
// 限制回复链深度
const int maxReplyDepth = 10;

bool _canReply(ImMessage message) {
  int depth = 0;
  String? currentReplyId = message.replyToId;

  while (currentReplyId != null && depth < maxReplyDepth) {
    final parent = _findMessageById(currentReplyId);
    if (parent == null) break;
    currentReplyId = parent.replyToId;
    depth++;
  }

  return depth < maxReplyDepth;
}
```

## 6. 性能优化

### 懒加载回复预览

```dart
// 只在消息可见时渲染预览
Widget build(BuildContext context) {
  return VisibilityDetector(
    key: Key(message.id),
    onVisibilityChanged: (info) {
      if (info.visibleFraction > 0.5) {
        _loadReplyPreview();
      }
    },
    child: _buildMessageBubble(),
  );
}
```

### 缓存原消息信息

```dart
// 在发送回复时就保存原消息信息
// 避免后续查询
final replyMessage = ImMessage(
  replyToId: originalMessage.id,
  replyToBody: originalMessage.body.substring(0, min(500, body.length)),
  replyToSenderName: originalMessage.senderDisplayName,
);
```

## 7. 测试

### 单元测试

```dart
test('should create reply message with correct fields', () {
  final original = ImMessage(
    id: 'msg-1',
    body: '原始消息',
    fromJid: 'sender@example.com',
  );

  final reply = ImMessage(
    id: 'msg-2',
    body: '回复内容',
    replyToId: original.id,
    replyToBody: original.body,
    replyToSenderName: 'Sender',
  );

  expect(reply.replyToId, 'msg-1');
  expect(reply.replyToBody, '原始消息');
});
```

### Widget 测试

```dart
testWidgets('should display reply preview', (tester) async {
  await tester.pumpWidget(
    ReplyPreviewWidget(
      senderName: 'Alice',
      messageBody: '这是原消息',
      onTap: () {},
    ),
  );

  expect(find.text('Alice'), findsOneWidget);
  expect(find.text('这是原消息'), findsOneWidget);
});

testWidgets('should truncate long messages', (tester) async {
  final longMessage = 'A' * 200;

  await tester.pumpWidget(
    ReplyPreviewWidget(
      senderName: 'Bob',
      messageBody: longMessage,
      onTap: () {},
    ),
  );

  expect(find.textContaining('...'), findsOneWidget);
});
```

## 8. 已知限制

1. **离线回复** - 需要原消息在本地数据库中
2. **跨会话回复** - 暂不支持回复其他会话的消息
3. **媒体消息回复** - 预览只显示文本，不显示缩略图
4. **删除原消息** - 原消息被删除后预览仍显示（快照）

## 9. 未来改进

- [ ] 支持回复媒体消息（显示缩略图）
- [ ] 添加回复线程视图
- [ ] 支持跨会话引用
- [ ] 实现回复通知（@提醒）
- [ ] 添加回复统计
- [ ] 支持多层级回复展开
