# IM (Instant Messaging) Capability

> 即时通讯模块，基于 XMPP 协议实现的消息收发功能

## Overview

AriseEdx 即时通讯系统，支持单聊和群聊功能，遵循 Clean Architecture 架构。

**技术栈:**
- Native: whixp (Dart XMPP)
- Web: Strophe.js (JS interop)
- Database: Drift (SQLite)
- State: Riverpod

---

## Requirements

### Requirement: XMPP Connection Management

系统 SHALL 提供 XMPP 服务器连接管理功能，包括连接、断开和自动重连。

#### Scenario: Successful connection
- **WHEN** 用户登录应用且网络可用
- **THEN** 系统自动建立 XMPP 连接
- **AND** 连接状态变为 `connected`

#### Scenario: Connection lost with auto-reconnect
- **WHEN** 网络中断导致连接断开
- **THEN** 系统使用指数退避策略尝试重连（最多 2 次）
- **AND** 重连失败后提示用户手动重连

---

### Requirement: Single Chat Messaging

系统 SHALL 支持一对一聊天消息的发送和接收。

#### Scenario: Send text message
- **WHEN** 用户在聊天详情页输入文本并点击发送
- **THEN** 消息立即显示在会话中（状态: sending）
- **AND** 消息发送成功后状态变为 `sent`
- **AND** 对方收到后状态变为 `delivered`
- **AND** 对方阅读后状态变为 `read`

#### Scenario: Receive text message
- **WHEN** 收到对方发送的消息
- **THEN** 消息存入本地数据库
- **AND** 会话列表更新显示最新消息
- **AND** 未读计数增加

---

### Requirement: Group Chat

系统 SHALL 支持群组聊天功能 (XEP-0045 MUC)。

#### Scenario: Create group
- **WHEN** 管理员创建群组
- **THEN** 系统创建 MUC 房间
- **AND** 创建者成为群主

#### Scenario: Send group message
- **WHEN** 用户在群聊中发送消息
- **THEN** 消息广播给所有群成员
- **AND** 消息存入本地数据库

#### Scenario: Receive group message
- **WHEN** 群内有新消息
- **THEN** 所有在线成员收到消息
- **AND** 群会话更新最后消息

---

### Requirement: Conversation List

系统 SHALL 展示用户的会话列表，按最后消息时间排序。

#### Scenario: Display conversation list
- **WHEN** 用户进入消息页面
- **THEN** 显示所有会话，按最后消息时间倒序排列
- **AND** 每个会话显示：头像、名称、最后消息摘要、时间、未读数

#### Scenario: Conversation with unread messages
- **WHEN** 会话有未读消息
- **THEN** 显示未读角标（数字或红点）

---

### Requirement: Message Persistence

系统 SHALL 将消息持久化到本地数据库，支持离线查看。

#### Scenario: Store received message
- **WHEN** 收到新消息
- **THEN** 消息存入 Drift 数据库
- **AND** 包含字段：id, conversationJid, fromJid, body, timestamp, status

#### Scenario: Load message history
- **WHEN** 用户打开聊天详情页
- **THEN** 从数据库加载历史消息（分页，默认 20 条）
- **AND** 支持下拉加载更多

---

### Requirement: Read Receipts

系统 SHALL 支持消息已读回执 (XEP-0184, XEP-0333)。

#### Scenario: Send read marker
- **WHEN** 用户查看会话中的消息
- **THEN** 发送已读回执给对方
- **AND** 更新本地消息状态

#### Scenario: Receive read marker
- **WHEN** 收到对方的已读回执
- **THEN** 更新对应消息状态为 `read`

---

### Requirement: Typing Indicator

系统 SHALL 支持正在输入状态显示 (XEP-0085)。

#### Scenario: Send typing status
- **WHEN** 用户在输入框输入内容
- **THEN** 发送 `composing` 状态给对方
- **WHEN** 用户停止输入 3 秒
- **THEN** 发送 `paused` 状态

#### Scenario: Display typing indicator
- **WHEN** 收到对方 `composing` 状态
- **THEN** 在聊天详情页显示"对方正在输入..."

---

### Requirement: Message Retraction

系统 SHALL 支持消息撤回 (XEP-0424)。

#### Scenario: Retract own message
- **WHEN** 用户撤回自己发送的消息（2分钟内）
- **THEN** 向对方发送撤回通知
- **AND** 本地消息标记为已撤回
- **AND** 显示"消息已撤回"占位符

#### Scenario: Receive retraction
- **WHEN** 收到消息撤回通知
- **THEN** 本地对应消息标记为已撤回
- **AND** UI 更新显示撤回占位符

---

### Requirement: Message Edit

系统 SHALL 支持消息编辑 (XEP-0308)。

#### Scenario: Edit own message
- **WHEN** 用户编辑自己发送的消息
- **THEN** 向对方发送编辑后的消息
- **AND** 本地消息内容更新
- **AND** 显示"已编辑"标记

---

### Requirement: Message Reply

系统 SHALL 支持消息回复（引用）。

#### Scenario: Reply to message
- **WHEN** 用户选择一条消息并点击回复
- **THEN** 输入框显示引用预览
- **AND** 发送的消息包含引用信息
- **AND** 对方收到带引用的消息

---

### Requirement: Contact Management

系统 SHALL 支持联系人管理 (Roster)。

#### Scenario: Display contact list
- **WHEN** 用户进入联系人页面
- **THEN** 显示所有联系人列表
- **AND** 显示联系人在线状态

#### Scenario: View contact info
- **WHEN** 用户点击联系人
- **THEN** 显示联系人详情
- **AND** 可以发起聊天

---

### Requirement: Message Search

系统 SHALL 支持消息搜索（本地+服务器 MAM）。

#### Scenario: Search local messages
- **WHEN** 用户输入搜索关键词
- **THEN** 从本地数据库搜索匹配的消息
- **AND** 显示搜索结果列表

#### Scenario: Search server messages
- **WHEN** 本地结果不足且启用服务器搜索
- **THEN** 通过 MAM 查询服务器历史
- **AND** 合并显示搜索结果

---

### Requirement: Multi-User Isolation

系统 SHALL 支持多用户数据隔离。

#### Scenario: Switch user
- **WHEN** 用户切换账号
- **THEN** 加载该用户专属的数据库
- **AND** 不同用户的数据完全隔离

---

### Requirement: Permission Control

系统 SHALL 支持基于角色的权限控制。

#### Scenario: Student permissions
- **WHEN** 学生用户使用 IM
- **THEN** 只能回复管理员发起的会话
- **AND** 不能主动发起聊天
- **AND** 不能创建群组

#### Scenario: Teacher permissions
- **WHEN** 教师用户使用 IM
- **THEN** 只能和管理员聊天
- **AND** 不能创建群组

#### Scenario: Admin permissions
- **WHEN** 管理员用户使用 IM
- **THEN** 可以和任何人聊天
- **AND** 可以创建和管理群组

---

## Current Implementation Status

| 功能 | 状态 | 文件位置 |
|------|------|----------|
| 连接管理 | ✅ | `ConnectUseCase` |
| 发送消息 | ✅ | `SendMessageUseCase` |
| 接收消息 | ✅ | `InboundPipeline` |
| 会话列表 | ✅ | `ConversationListPage` |
| 消息持久化 | ✅ | `MessagesDao` |
| 已读回执 | ✅ | `MarkMessageAsReadUseCase` |
| 输入状态 | ✅ | `ChatStateProcessor` |
| 聊天详情页 | ✅ | `ChatDetailPage` |
| 群聊 | ✅ | `GroupRepositoryImpl`, `GroupDetailPage` |
| 消息撤回 | ✅ | `RetractMessageUseCase` |
| 消息编辑 | ✅ | `EditMessageUseCase` |
| 消息回复 | ✅ | `SendMessageUseCase` + `MessageReplyInfo` |
| 联系人列表 | ✅ | `ContactListPage` |
| 消息搜索 | ✅ | `SearchMessagesUseCase` |
| 多用户隔离 | ✅ | `appDatabaseProvider` |
| 权限控制 | ✅ | `imPermissionsProvider` |
| 数据同步 | 🚧 | Phase 17 待实现 |
| 群成员邀请 | 🚧 | Phase 18 待实现 |
| 图片消息 | 🚧 | Phase 19 待实现 |

---

## References

### 长期知识
- 架构设计: `docs/knowledge/modules/im/IM_ARCHITECTURE.md`
- 类层级: `docs/knowledge/modules/im/CLASS_HIERARCHY.md`
- 服务器集成: `docs/knowledge/modules/im/integration/`

### 历史存档
- IM v1: `docs/journey/im-v1/` (OpenSpec archive: `2025-01-archive-im-v1`)
- IM v2: `docs/journey/im-v2/` (OpenSpec archive: `2025-11-archive-im-v2`)

### 进行中变更
- IM v3 增强: `openspec/changes/add-im-v3/`
- 缺口修复: `openspec/changes/fix-im-v3-gaps/`
