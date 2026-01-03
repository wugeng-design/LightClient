# Spec: forward-message-navigation

## Overview

转发消息成功后，点击"查看"按钮能够跳转到目标会话并定位到转发的消息。

## ADDED Requirements

### Requirement: 转发成功后传递消息 ID

转发成功后，SnackBar 的"查看"按钮 MUST 携带转发消息的 ID。

#### Scenario: 单条消息转发后查看

```gherkin
Given 用户选中一条消息
When 转发到目标会话成功
And 显示 "已转发 1 条消息" SnackBar
And 用户点击"查看"按钮
Then 跳转到目标会话
And 页面滚动到转发的消息位置
```

#### Scenario: 多条消息转发后查看

```gherkin
Given 用户选中 3 条消息
When 转发到目标会话成功
And 显示 "已转发 3 条消息" SnackBar
And 用户点击"查看"按钮
Then 跳转到目标会话
And 页面滚动到最后一条转发的消息位置
```

## MODIFIED Requirements

### Requirement: 转发流程返回消息 ID

转发流程 MUST 记录并返回转发成功的消息 ID。

#### Scenario: 记录转发消息 ID

```gherkin
Given 用户发起转发操作
When 每条消息转发成功
Then 记录该消息的新 ID
And 转发完成后返回最后一条消息的 ID
```

## Technical Notes

### 修改 forwardSelectedMessages

```dart
Future<void> forwardSelectedMessages() async {
  String? lastForwardedMessageId;

  for (final message in messages) {
    final result = await messageOperationManager.forwardMessage(
      message: message,
      targetConversationId: targetJid,
    );

    if (result.isSuccess) {
      lastForwardedMessageId = result.data;  // 记录 ID
      successCount++;
    }
  }

  if (successCount > 0) {
    _showForwardSuccessSnackBar(
      messenger,
      successCount,
      targetJid,
      scrollToMessageId: lastForwardedMessageId,  // 传递
    );
  }
}
```

### 修改导航方法

```dart
Future<void> _navigateToTargetConversation(
  String targetJid, {
  String? scrollToMessageId,
}) async {
  final conversation = await conversationRepo.getByJid(targetJid);
  if (conversation != null && mounted) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => ChatDetailPage(
          conversation: conversation,
          scrollToMessageId: scrollToMessageId,  // 传递到页面
        ),
      ),
    );
  }
}
```
