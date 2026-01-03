# Spec: message-operation-manager

## Overview

统一的消息操作管理器，处理编辑、撤回、转发、删除等操作。

## ADDED Requirements

### Requirement: MessageOperationManager 统一入口

所有消息操作（编辑、撤回、转发、删除）MUST 通过 MessageOperationManager 统一处理。

#### Scenario: 编辑消息成功

```gherkin
Given 用户已发送一条消息 "Hello"
And 消息发送时间在 10 分钟内
When 用户编辑消息为 "Hello World"
Then 消息内容更新为 "Hello World"
And 会话 lastMessage 更新为 "Hello World"
And 发出 MessageEdited 事件
```

#### Scenario: 编辑他人消息失败

```gherkin
Given 存在一条他人发送的消息
When 用户尝试编辑该消息
Then 返回 NotAuthorized 错误
And 消息内容不变
```

#### Scenario: 超时编辑失败

```gherkin
Given 用户发送了一条消息
And 消息发送时间超过 10 分钟
When 用户尝试编辑该消息
Then 返回 NotAuthorized 错误
And 消息内容不变
```

### Requirement: 撤回消息更新 lastMessage

撤回消息后，会话的 lastMessage MUST 显示 "[消息已撤回]"。

#### Scenario: 撤回最后一条消息

```gherkin
Given 会话最后一条消息是用户发送的 "Hello"
When 用户撤回该消息
Then 消息标记为已撤回
And 会话 lastMessage 更新为 "[消息已撤回]"
```

### Requirement: 删除消息回退 lastMessage

删除会话最后一条消息后，lastMessage MUST 回退到上一条消息。

#### Scenario: 删除最后一条消息

```gherkin
Given 会话有两条消息: "First", "Second"
And lastMessage 显示 "Second"
When 用户删除 "Second"
Then "Second" 消息被删除
And lastMessage 回退为 "First"
```

#### Scenario: 删除唯一消息

```gherkin
Given 会话只有一条消息 "Hello"
When 用户删除该消息
Then 消息被删除
And lastMessage 清空
```

### Requirement: 转发消息返回 ID

转发消息成功后，MUST 返回新消息的 ID，用于后续定位。

#### Scenario: 转发文本消息

```gherkin
Given 存在一条文本消息 "Hello"
When 用户转发到目标会话
Then 目标会话收到新消息 "Hello"
And 返回新消息的 ID
And 目标会话 lastMessage 更新
```

## Technical Notes

- MessageOperationManager 放在 Domain 层
- 内部调用 Repository 和 XmppOperationSender
- 通过 EventBus 发送操作事件
