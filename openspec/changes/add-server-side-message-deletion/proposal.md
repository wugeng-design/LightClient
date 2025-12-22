# Server-Side Message Deletion (XEP-0424)

## Status
- **Stage**: proposed
- **Created**: 2025-12-03
- **Priority**: medium

## Why

### Problem Statement
当前消息删除功能仅在本地生效（方案A：软删除 + 清空内容字段）。用户在设备A删除消息后：
- 在设备B登录时，MAM（消息归档管理）会重新拉取历史消息
- 因为服务器端消息仍存在，被删除的消息会再次出现
- 用户隐私无法真正保护

### Current Behavior
- 本地软删除：`isDeleted = true`，内容字段清空
- 消息ID保留用于MAM去重（防止重复入库）
- 跨设备同步时：服务器返回完整消息，本地根据ID判断已删除则不显示

### Desired Behavior
- 删除操作通知服务器（XEP-0424 Message Retraction 或自定义协议）
- 服务器端标记消息为已删除或物理删除
- 其他设备同步时不再收到该消息
- 支持"仅本地删除"和"所有设备删除"两种选项

## What Changes

### 1. XMPP Protocol Support
- 实现 XEP-0424 Message Retraction（如服务器支持）
- 或使用自定义 IQ stanza 通知服务器删除

### 2. UI Changes
- 删除确认对话框增加选项：
  - "仅从此设备删除"（当前行为）
  - "从所有设备删除"（新功能）

### 3. Backend Integration
- 与后端团队协调服务器端删除API
- 可能需要 ejabberd 模块开发或配置

## Impact Analysis

### Affected Components
- `MessageActionsProvider` - 增加服务器端删除逻辑
- `MessagesDao` - 无需修改（本地删除逻辑已完成）
- `XmppConnection` - 新增删除消息的 stanza 发送
- 删除确认对话框 UI

### Dependencies
- 需要后端支持（ejabberd 配置或自定义模块）
- 需要确认服务器是否支持 XEP-0424

### Risks
- 服务器不支持 XEP-0424 时需要自定义实现
- 网络断开时删除操作需要队列重试

## Tasks

See [tasks.md](./tasks.md)

## References
- XEP-0424: Message Retraction - https://xmpp.org/extensions/xep-0424.html
- 当前本地删除实现: `messages_dao.dart:deleteMessage()`
- 相关 PR: （待补充）
