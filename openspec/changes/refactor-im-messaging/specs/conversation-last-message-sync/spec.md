# Spec: conversation-last-message-sync

## Overview

确保会话的 lastMessage 在各种消息操作后保持同步更新。

## ADDED Requirements

### Requirement: 强制更新 lastMessage 内容

系统 MUST 新增 ConversationsDao.updateLastMessageContent() 方法，用于编辑/撤回场景下强制更新内容，忽略时间戳检查。

#### Scenario: 编辑消息时间戳不变

```gherkin
Given 会话 lastMessage 时间戳为 T
And lastMessage 内容为 "Hello"
When 编辑消息为 "Hello World"
Then lastMessage 内容更新为 "Hello World"
And lastMessage 时间戳仍为 T
And 会话在列表中位置不变
```

### Requirement: 清除 lastMessage

系统 MUST 新增 ConversationsDao.clearLastMessage() 方法，用于会话无消息时清空。

#### Scenario: 删除会话唯一消息

```gherkin
Given 会话只有一条消息
When 删除该消息
Then lastMessage body 为空
And lastMessage timestamp 为 0
```

## MODIFIED Requirements

### Requirement: updateLastMessage 时间戳比较

现有的 updateLastMessage() MUST 保持 `>` 比较逻辑，确保 MAM 历史消息不会覆盖新消息。

#### Scenario: MAM 历史消息不覆盖

```gherkin
Given 会话 lastMessage 时间戳为 T2
When MAM 同步返回时间戳 T1 的消息 (T1 < T2)
Then lastMessage 不更新
And 保持时间戳 T2
```

## Technical Notes

```dart
// 新增方法
Future<void> updateLastMessageContent({
  required String conversationId,
  required String content,
}) async {
  await (update(conversations)
    ..where((c) => c.id.equals(conversationId)))
    .write(ConversationsCompanion(
      lastMessageBody: Value(content),
      // 不更新时间戳
    ));
  db.notifyUpdates({TableUpdate.onTable(conversations)});
}

Future<void> clearLastMessage(String conversationId) async {
  await (update(conversations)
    ..where((c) => c.id.equals(conversationId)))
    .write(const ConversationsCompanion(
      lastMessageBody: Value(''),
      lastMessageTimestamp: Value(0),
    ));
  db.notifyUpdates({TableUpdate.onTable(conversations)});
}
```
