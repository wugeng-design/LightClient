# Spec: reply-message-navigation

## Overview

实现点击引用消息跳转到原消息的功能。

## ADDED Requirements

### Requirement: 引用消息点击跳转

点击引用消息区域时，页面 MUST 滚动到被引用的原消息位置。

#### Scenario: 跳转到可见范围内的消息

```gherkin
Given 聊天页显示消息列表
And 存在一条引用消息，引用 ID 为 "msg-123"
And "msg-123" 在当前加载范围内
When 用户点击引用区域
Then 页面滚动到 "msg-123" 位置
And "msg-123" 短暂高亮显示
```

#### Scenario: 跳转到需要加载的消息

```gherkin
Given 聊天页显示消息列表
And 存在一条引用消息，引用 ID 为 "msg-50"
And "msg-50" 不在当前加载范围内
When 用户点击引用区域
Then 切换到 jumpMode
And 加载 "msg-50" 附近的消息
And 页面定位到 "msg-50"
```

#### Scenario: 原消息已删除

```gherkin
Given 存在一条引用消息
And 被引用的原消息已删除
When 用户点击引用区域
Then 显示 Toast "原消息已删除"
And 页面不滚动
```

## Technical Notes

### 传递 onReplyTap 回调

```dart
// ChatBuildersFactory.build()
chat_core.Builders build(
  ImColorScheme colors, {
  // ...existing params...
  void Function(String replyToId)? onReplyTap,  // 新增
}) {
  return chat_core.Builders(
    textMessageBuilder: (context, message, ...) {
      return _bubbleBuilders.buildTextMessage(
        // ...existing params...
        onReplyTap,  // 传递
      );
    },
  );
}
```

### 跳转实现

```dart
// ChatDetailPage
void _handleReplyTap(String replyToId) async {
  // 1. 检查消息是否在当前列表
  final index = _findMessageIndex(replyToId);

  if (index != null) {
    // 2a. 在当前列表，直接滚动
    chatController.scrollToMessage(replyToId);
    _highlightMessage(replyToId);
  } else {
    // 2b. 不在列表，检查是否存在
    final exists = await _messageExists(replyToId);
    if (exists) {
      _switchToJumpMode(replyToId);
    } else {
      _showToast('原消息已删除');
    }
  }
}
```
