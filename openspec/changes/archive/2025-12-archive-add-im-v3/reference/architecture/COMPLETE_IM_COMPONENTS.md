# IM 模块完整组件规划

> 创建时间: 2025-11-26
> 关联文档: [REPOSITORY_ARCHITECTURE.md](./REPOSITORY_ARCHITECTURE.md)
> 状态: 规划中

---

## 1. 组件总览

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                         IM 模块组件数量统计                                   │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                             │
│  Domain 层                                                                   │
│  ├─ Entities:      6 个                                                     │
│  ├─ Repositories:  6 个 (接口)                                              │
│  ├─ UseCases:     18 个                                                     │
│  └─ Events:        8 个                                                     │
│                                                                             │
│  Data 层                                                                     │
│  ├─ Repositories:  6 个 (实现)                                              │
│  ├─ Coordinators:  2 个                                                     │
│  ├─ DAOs:          5 个                                                     │
│  ├─ Parsers:       3 个                                                     │
│  ├─ Processors:    6 个                                                     │
│  └─ DataSources:   2 个                                                     │
│                                                                             │
│  Presentation 层                                                             │
│  ├─ Pages:        10 个                                                     │
│  ├─ Widgets:      15+ 个                                                    │
│  └─ Providers:    12 个                                                     │
│                                                                             │
└─────────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Domain 层

### 2.1 Entities (6 个)

| Entity | 状态 | 描述 |
|--------|------|------|
| `ImMessage` | ✅ 已有 | 消息实体 |
| `ImConversation` | ✅ 已有 | 会话实体 |
| `ImContact` | ✅ 已有 | 联系人实体 |
| `ImGroup` | ⏳ 待建 | 群组实体 |
| `ImGroupMember` | ⏳ 待建 | 群成员实体 |
| `ImPresence` | ✅ 已有 | 在线状态实体 |

### 2.2 Repository 接口 (6 个)

| Repository | 状态 | 职责 |
|------------|------|------|
| `MessageRepository` | ⏳ 待建 | 消息发送/查询/搜索 |
| `ConversationRepository` | ✅ 已有 | 会话管理 |
| `ContactRepository` | ✅ 已有 | 联系人管理 |
| `GroupRepository` | ⏳ 待建 | 群组管理 |
| `ConnectionRepository` | ⏳ 待建 | 连接管理 |
| `PresenceRepository` | ⏳ 待建 | 在线状态 |

### 2.3 UseCases (18 个)

#### 消息相关 (6 个)

| UseCase | 状态 | 职责 | 依赖 Repository |
|---------|------|------|-----------------|
| `SendMessageUseCase` | ✅ 已有 | 发送消息 | MessageRepository |
| `ResendMessageUseCase` | ⏳ 待建 | 重发失败消息 | MessageRepository |
| `RetractMessageUseCase` | ⏳ 待建 | 撤回消息 (2分钟内) | MessageRepository |
| `EditMessageUseCase` | ⏳ 待建 | 编辑消息 | MessageRepository |
| `MarkMessageAsReadUseCase` | ✅ 已有 | 标记已读 | MessageRepository |
| `SearchMessagesUseCase` | ⏳ 待建 | 搜索消息 | MessageRepository |

#### 会话相关 (4 个)

| UseCase | 状态 | 职责 | 依赖 Repository |
|---------|------|------|-----------------|
| `GetConversationsUseCase` | ⏳ 待建 | 获取会话列表 | ConversationRepository |
| `PinConversationUseCase` | ⏳ 待建 | 置顶会话 | ConversationRepository |
| `MuteConversationUseCase` | ⏳ 待建 | 静音会话 | ConversationRepository |
| `DeleteConversationUseCase` | ⏳ 待建 | 删除会话 | ConversationRepository |

#### 联系人相关 (3 个)

| UseCase | 状态 | 职责 | 依赖 Repository |
|---------|------|------|-----------------|
| `GetContactsUseCase` | ⏳ 待建 | 获取联系人列表 | ContactRepository |
| `AddContactUseCase` | ⏳ 待建 | 添加好友 | ContactRepository |
| `HandleFriendRequestUseCase` | ⏳ 待建 | 处理好友请求 | ContactRepository |

#### 群组相关 (3 个)

| UseCase | 状态 | 职责 | 依赖 Repository |
|---------|------|------|-----------------|
| `CreateGroupUseCase` | ⏳ 待建 | 创建群 (权限检查) | GroupRepository |
| `ManageGroupMemberUseCase` | ⏳ 待建 | 邀请/移除成员 | GroupRepository |
| `LeaveGroupUseCase` | ⏳ 待建 | 退出群 | GroupRepository |

#### 连接相关 (2 个)

| UseCase | 状态 | 职责 | 依赖 Repository |
|---------|------|------|-----------------|
| `ConnectUseCase` | ✅ 已有 | 连接服务器 | ConnectionRepository |
| `SetPresenceUseCase` | ⏳ 待建 | 设置在线状态 | PresenceRepository |

### 2.4 Events (8 个)

| Event | 状态 | 触发场景 |
|-------|------|----------|
| `MessageReceived` | ✅ 已有 | 收到新消息 |
| `MessageStatusChanged` | ✅ 已有 | 消息状态变更 |
| `MessageRetracted` | ⏳ 待建 | 消息被撤回 |
| `ConversationUpdated` | ✅ 已有 | 会话更新 |
| `PresenceChanged` | ✅ 已有 | 在线状态变更 |
| `ConnectionStateChanged` | ✅ 已有 | 连接状态变更 |
| `TypingStateChanged` | ⏳ 待建 | 输入状态变更 |
| `GroupMemberChanged` | ⏳ 待建 | 群成员变更 |

---

## 3. Data 层

### 3.1 Repository 实现 (6 个)

| 实现 | 状态 | 依赖组件 |
|------|------|----------|
| `MessageRepositoryImpl` | ⏳ 待建 | SendCoordinator, MessagesDao |
| `ConversationRepositoryImpl` | ✅ 已有 | ConversationsDao, ContactRepository |
| `ContactRepositoryImpl` | ✅ 已有 | ContactsDao, BusinessApiClient |
| `GroupRepositoryImpl` | ⏳ 待建 | GroupsDao, SendCoordinator |
| `ConnectionRepositoryImpl` | ⏳ 待建 | XmppConnection |
| `PresenceRepositoryImpl` | ⏳ 待建 | SendCoordinator, PresenceCache |

### 3.2 Coordinators (2 个)

| Coordinator | 状态 | 职责 |
|-------------|------|------|
| `SendCoordinator` | ✅ 已有 (需重命名) | 协调发送：持久化 + 序列化 + 发送 |
| `ReceiveCoordinator` | ✅ 已有 (需重命名) | 协调接收：解析 + 处理 + 持久化 + 事件 |

### 3.3 DAOs (5 个)

| DAO | 状态 | 表 |
|-----|------|-----|
| `MessagesDao` | ✅ 已有 | messages |
| `ConversationsDao` | ✅ 已有 | conversations |
| `ContactsDao` | ✅ 已有 | contacts |
| `GroupsDao` | ✅ 已有 | groups |
| `GroupMembersDao` | ⏳ 待建 | group_members |

### 3.4 Parsers (3 个)

| Parser | 状态 | 职责 |
|--------|------|------|
| `MessageParser` | ✅ 已有 | XML → ParsedMessage |
| `PresenceParser` | ✅ 已有 | XML → ParsedPresence |
| `IQParser` | ✅ 已有 | XML → ParsedIQ |

### 3.5 Processors (6 个)

| Processor | 状态 | 职责 |
|-----------|------|------|
| `MessageProcessor` | ✅ 已有 | 处理消息 stanza |
| `PresenceProcessor` | ✅ 已有 | 处理在线状态 |
| `IQProcessor` | ✅ 已有 | 处理 IQ 请求 |
| `ChatStateProcessor` | ⏳ 待建 | 处理输入状态 |
| `ReceiptProcessor` | ✅ 已有 | 处理回执 |
| `RetractProcessor` | ⏳ 待建 | 处理撤回 |

### 3.6 DataSources (2 个)

| DataSource | 状态 | 职责 |
|------------|------|------|
| `XmppConnection` | ✅ 已有 | XMPP 连接 (whixp) |
| `BusinessApiClient` | ⏳ 待建 | 业务 API (用户信息) |

---

## 4. Presentation 层

### 4.1 Pages (10 个)

| Page | 状态 | Phase | 功能 |
|------|------|-------|------|
| `ConversationListPage` | ✅ 已有 | 11 | 会话列表 |
| `ChatDetailPage` | ✅ 已有 | 12 | 聊天详情 |
| `ContactListPage` | ⏳ 待建 | 16 | 联系人列表 |
| `ContactDetailPage` | ⏳ 待建 | 16 | 联系人详情 |
| `GroupDetailPage` | ⏳ 待建 | 13 | 群组详情 |
| `CreateGroupPage` | ⏳ 待建 | 13 | 创建群组 |
| `GroupMembersPage` | ⏳ 待建 | 13 | 群成员管理 |
| `SearchPage` | ⏳ 待建 | 16 | 搜索页面 |
| `MessageForwardPage` | ⏳ 待建 | 14 | 消息转发 |
| `ImSettingsPage` | ⏳ 待建 | 16 | IM 设置 |

### 4.2 Widgets (15+ 个)

#### 基础组件

| Widget | 状态 | 用途 |
|--------|------|------|
| `ImAvatar` | ✅ 已有 | 头像显示 |
| `ImBadge` | ✅ 已有 | 未读角标 |
| `ImTimeLabel` | ✅ 已有 | 时间显示 |
| `ImDesignTokens` | ✅ 已有 | 设计令牌 |

#### 会话组件

| Widget | 状态 | 用途 |
|--------|------|------|
| `ConversationTile` | ✅ 已有 | 会话列表项 |
| `ConversationActions` | ✅ 已有 | 滑动操作 |

#### 消息组件

| Widget | 状态 | 用途 |
|--------|------|------|
| `MessageBubble` | ✅ 已有 | 消息气泡 |
| `MessageInputArea` | ✅ 已有 | 输入区域 |
| `MessageLongPressMenu` | ✅ 已有 | 长按菜单 |
| `MessageStatusIcon` | ✅ 已有 | 状态图标 |
| `ReplyPreview` | ⏳ 待建 | 回复预览 |
| `EmojiPicker` | ⏳ 待建 | 表情选择 |
| `TypingIndicator` | ⏳ 待建 | 输入中提示 |

#### 群组组件

| Widget | 状态 | 用途 |
|--------|------|------|
| `GroupAvatar` | ⏳ 待建 | 群头像 (多头像组合) |
| `MemberSelector` | ⏳ 待建 | 成员选择器 |
| `MentionList` | ⏳ 待建 | @提及列表 |

### 4.3 Providers (12 个)

| Provider | 状态 | 职责 |
|----------|------|------|
| `connectionProvider` | ✅ 已有 | 连接状态管理 |
| `conversationsProvider` | ✅ 已有 | 会话列表状态 |
| `messagesProvider` | ✅ 已有 | 消息列表状态 |
| `messageActionsProvider` | ✅ 已有 | 消息操作 (发送等) |
| `contactsProvider` | ⏳ 待建 | 联系人状态 |
| `presenceProvider` | ⏳ 待建 | 在线状态 |
| `groupProvider` | ⏳ 待建 | 群组状态 |
| `typingStateProvider` | ⏳ 待建 | 输入状态 |
| `searchProvider` | ⏳ 待建 | 搜索状态 |
| `draftProvider` | ⏳ 待建 | 草稿管理 |
| `unreadCountProvider` | ⏳ 待建 | 未读总数 |
| `currentUserJidProvider` | ✅ 已有 | 当前用户 JID |

---

## 5. 完整架构图

```
┌─────────────────────────────────────────────────────────────────────────────────────────────┐
│                                    PRESENTATION 层                                          │
├─────────────────────────────────────────────────────────────────────────────────────────────┤
│                                                                                             │
│  ┌───────────────────────────────────────────────────────────────────────────────────────┐ │
│  │                                     Pages (10)                                         │ │
│  │                                                                                        │ │
│  │  ConversationList │ ChatDetail │ ContactList │ ContactDetail │ GroupDetail            │ │
│  │  CreateGroup │ GroupMembers │ Search │ MessageForward │ ImSettings                    │ │
│  │                                                                                        │ │
│  └───────────────────────────────────────────────────────────────────────────────────────┘ │
│                                           │                                                 │
│  ┌───────────────────────────────────────────────────────────────────────────────────────┐ │
│  │                                    Widgets (15+)                                       │ │
│  │                                                                                        │ │
│  │  基础: ImAvatar │ ImBadge │ ImTimeLabel │ ImDesignTokens                              │ │
│  │  会话: ConversationTile │ ConversationActions                                         │ │
│  │  消息: MessageBubble │ MessageInputArea │ MessageLongPressMenu │ ReplyPreview        │ │
│  │  群组: GroupAvatar │ MemberSelector │ MentionList                                     │ │
│  │                                                                                        │ │
│  └───────────────────────────────────────────────────────────────────────────────────────┘ │
│                                           │                                                 │
│  ┌───────────────────────────────────────────────────────────────────────────────────────┐ │
│  │                                   Providers (12)                                       │ │
│  │                                                                                        │ │
│  │  connection │ conversations │ messages │ messageActions │ contacts │ presence         │ │
│  │  group │ typingState │ search │ draft │ unreadCount │ currentUserJid                  │ │
│  │                                                                                        │ │
│  └───────────────────────────────────────────────────────────────────────────────────────┘ │
│                                           │                                                 │
└───────────────────────────────────────────┼─────────────────────────────────────────────────┘
                                            │ ref.watch(useCaseProvider)
                                            ▼
┌─────────────────────────────────────────────────────────────────────────────────────────────┐
│                                      DOMAIN 层                                              │
├─────────────────────────────────────────────────────────────────────────────────────────────┤
│                                                                                             │
│  ┌───────────────────────────────────────────────────────────────────────────────────────┐ │
│  │                                    UseCases (18)                                       │ │
│  │                                                                                        │ │
│  │  消息: SendMessage │ ResendMessage │ RetractMessage │ EditMessage │ MarkAsRead │ Search│ │
│  │  会话: GetConversations │ PinConversation │ MuteConversation │ DeleteConversation     │ │
│  │  联系人: GetContacts │ AddContact │ HandleFriendRequest                                │ │
│  │  群组: CreateGroup │ ManageGroupMember │ LeaveGroup                                    │ │
│  │  连接: Connect │ SetPresence                                                           │ │
│  │                                                                                        │ │
│  └───────────────────────────────────────────────────────────────────────────────────────┘ │
│                                           │                                                 │
│  ┌───────────────────────────────────────────────────────────────────────────────────────┐ │
│  │                              Repository 接口 (6)                                       │ │
│  │                                                                                        │ │
│  │  MessageRepository │ ConversationRepository │ ContactRepository                        │ │
│  │  GroupRepository │ ConnectionRepository │ PresenceRepository                           │ │
│  │                                                                                        │ │
│  └───────────────────────────────────────────────────────────────────────────────────────┘ │
│                                           │                                                 │
│  ┌───────────────────────────────────────────────────────────────────────────────────────┐ │
│  │                                   Entities (6)                                         │ │
│  │                                                                                        │ │
│  │  ImMessage │ ImConversation │ ImContact │ ImGroup │ ImGroupMember │ ImPresence        │ │
│  │                                                                                        │ │
│  └───────────────────────────────────────────────────────────────────────────────────────┘ │
│                                           │                                                 │
│  ┌───────────────────────────────────────────────────────────────────────────────────────┐ │
│  │                                    Events (8)                                          │ │
│  │                                                                                        │ │
│  │  MessageReceived │ MessageStatusChanged │ MessageRetracted │ ConversationUpdated      │ │
│  │  PresenceChanged │ ConnectionStateChanged │ TypingStateChanged │ GroupMemberChanged   │ │
│  │                                                                                        │ │
│  └───────────────────────────────────────────────────────────────────────────────────────┘ │
│                                                                                             │
└─────────────────────────────────────────────────────────────────────────────────────────────┘
                                            ▲
                                            │ implements
                                            │
┌─────────────────────────────────────────────────────────────────────────────────────────────┐
│                                       DATA 层                                               │
├─────────────────────────────────────────────────────────────────────────────────────────────┤
│                                                                                             │
│  ┌───────────────────────────────────────────────────────────────────────────────────────┐ │
│  │                              Repository 实现 (6)                                       │ │
│  │                                                                                        │ │
│  │  MessageRepositoryImpl │ ConversationRepositoryImpl │ ContactRepositoryImpl            │ │
│  │  GroupRepositoryImpl │ ConnectionRepositoryImpl │ PresenceRepositoryImpl               │ │
│  │                                                                                        │ │
│  └───────────────────────────────────────────────────────────────────────────────────────┘ │
│                                           │                                                 │
│  ┌───────────────────────────────────────────────────────────────────────────────────────┐ │
│  │                                 Coordinators (2)                                       │ │
│  │                                                                                        │ │
│  │  SendCoordinator (发送协调)           │    ReceiveCoordinator (接收协调)               │ │
│  │  • 持久化到数据库                      │    • 解析 XML                                  │ │
│  │  • 序列化为 XML                        │    • 处理业务逻辑                              │ │
│  │  • 发送到服务器                        │    • 持久化到数据库                            │ │
│  │  • 处理失败重试                        │    • 发送事件通知                              │ │
│  │                                                                                        │ │
│  └───────────────────────────────────────────────────────────────────────────────────────┘ │
│                                           │                                                 │
│  ┌────────────────────────┐  ┌────────────────────────┐  ┌────────────────────────┐       │
│  │      DAOs (5)          │  │    Parsers (3)         │  │   Processors (6)       │       │
│  │                        │  │                        │  │                        │       │
│  │  Messages              │  │  MessageParser         │  │  MessageProcessor      │       │
│  │  Conversations         │  │  PresenceParser        │  │  PresenceProcessor     │       │
│  │  Contacts              │  │  IQParser              │  │  IQProcessor           │       │
│  │  Groups                │  │                        │  │  ChatStateProcessor    │       │
│  │  GroupMembers          │  │                        │  │  ReceiptProcessor      │       │
│  │                        │  │                        │  │  RetractProcessor      │       │
│  └────────────────────────┘  └────────────────────────┘  └────────────────────────┘       │
│                                           │                                                 │
│  ┌───────────────────────────────────────────────────────────────────────────────────────┐ │
│  │                                 DataSources (2)                                        │ │
│  │                                                                                        │ │
│  │  XmppConnection (whixp)                     │    BusinessApiClient (用户信息 API)      │ │
│  │  • connect / disconnect                     │    • getUserInfo                         │ │
│  │  • sendXml                                  │    • getUsersByJids                      │ │
│  │  • onMessage / onPresence / onIQ streams    │                                          │ │
│  │                                                                                        │ │
│  └───────────────────────────────────────────────────────────────────────────────────────┘ │
│                                                                                             │
└─────────────────────────────────────────────────────────────────────────────────────────────┘
```

---

## 6. Phase 与组件对应关系

### Phase 12: 聊天核心 (当前)

| 组件类型 | 新增/修改 |
|----------|-----------|
| UseCase | SendMessage ✅, ResendMessage, MarkAsRead ✅ |
| Page | ChatDetailPage ✅ |
| Widget | MessageBubble ✅, MessageInputArea ✅, MessageLongPressMenu ✅ |
| Provider | messagesProvider ✅, messageActionsProvider ✅ |

### Phase 13: 群聊功能

| 组件类型 | 新增/修改 |
|----------|-----------|
| Entity | ImGroup, ImGroupMember |
| Repository | GroupRepository |
| UseCase | CreateGroup, ManageGroupMember, LeaveGroup |
| Page | GroupDetailPage, CreateGroupPage, GroupMembersPage |
| Widget | GroupAvatar, MemberSelector, MentionList |
| Provider | groupProvider |
| DAO | GroupMembersDao |

### Phase 14: 消息增强

| 组件类型 | 新增/修改 |
|----------|-----------|
| UseCase | RetractMessage, EditMessage |
| Widget | ReplyPreview |
| Event | MessageRetracted |
| Processor | RetractProcessor |

### Phase 15: 系统集成

| 组件类型 | 新增/修改 |
|----------|-----------|
| DataSource | BusinessApiClient |
| Repository | ContactRepository (修改) |

### Phase 16: 完善

| 组件类型 | 新增/修改 |
|----------|-----------|
| UseCase | SearchMessages, GetContacts |
| Page | ContactListPage, ContactDetailPage, SearchPage, ImSettingsPage |
| Provider | contactsProvider, searchProvider |

---

## 7. 完成度统计

### 按组件类型

| 类型 | 已完成 | 待建 | 完成度 |
|------|--------|------|--------|
| Entity | 4 | 2 | 67% |
| Repository 接口 | 2 | 4 | 33% |
| Repository 实现 | 2 | 4 | 33% |
| UseCase | 4 | 14 | 22% |
| Page | 2 | 8 | 20% |
| Widget | 10 | 5+ | 67% |
| Provider | 5 | 7 | 42% |
| DAO | 4 | 1 | 80% |
| Parser | 3 | 0 | 100% |
| Processor | 4 | 2 | 67% |
| Coordinator | 2 | 0 | 100% |
| DataSource | 1 | 1 | 50% |

### 按 Phase

| Phase | 状态 | 完成度 |
|-------|------|--------|
| Phase 11 (UI基础) | ✅ 完成 | 100% |
| Phase 12 (聊天核心) | 🔄 进行中 | 70% |
| Phase 13 (群聊) | ⏳ 待开始 | 0% |
| Phase 14 (消息增强) | ⏳ 待开始 | 0% |
| Phase 15 (系统集成) | ⏳ 待开始 | 0% |
| Phase 16 (完善) | ⏳ 待开始 | 0% |

---

## 8. 文件结构规划

```
lib/features/im_v2/
├── core/
│   ├── event_bus.dart              ✅
│   ├── im_config.dart              ✅
│   ├── jid_helper.dart             ✅
│   └── message_id_generator.dart   ✅
│
├── domain/
│   ├── entities/
│   │   ├── im_message.dart         ✅
│   │   ├── im_conversation.dart    ✅
│   │   ├── im_contact.dart         ✅
│   │   ├── im_group.dart           ⏳ Phase 13
│   │   ├── im_group_member.dart    ⏳ Phase 13
│   │   └── im_presence.dart        ✅
│   │
│   ├── repositories/
│   │   ├── message_repository.dart      ⏳ Phase R
│   │   ├── conversation_repository.dart ✅
│   │   ├── contact_repository.dart      ✅
│   │   ├── group_repository.dart        ⏳ Phase 13
│   │   ├── connection_repository.dart   ⏳ Phase R
│   │   └── presence_repository.dart     ⏳ Phase R
│   │
│   ├── usecases/
│   │   ├── send_message_usecase.dart           ✅
│   │   ├── resend_message_usecase.dart         ⏳ Phase 12
│   │   ├── retract_message_usecase.dart        ⏳ Phase 14
│   │   ├── edit_message_usecase.dart           ⏳ Phase 14
│   │   ├── mark_message_as_read_usecase.dart   ✅
│   │   ├── search_messages_usecase.dart        ⏳ Phase 16
│   │   ├── get_conversations_usecase.dart      ⏳
│   │   ├── pin_conversation_usecase.dart       ⏳
│   │   ├── mute_conversation_usecase.dart      ⏳
│   │   ├── delete_conversation_usecase.dart    ⏳
│   │   ├── get_contacts_usecase.dart           ⏳ Phase 16
│   │   ├── add_contact_usecase.dart            ⏳
│   │   ├── handle_friend_request_usecase.dart  ⏳
│   │   ├── create_group_usecase.dart           ⏳ Phase 13
│   │   ├── manage_group_member_usecase.dart    ⏳ Phase 13
│   │   ├── leave_group_usecase.dart            ⏳ Phase 13
│   │   ├── connect_usecase.dart                ✅
│   │   └── set_presence_usecase.dart           ⏳
│   │
│   └── events/
│       └── im_event.dart           ✅ (需扩展)
│
├── data/
│   ├── repositories/
│   │   ├── message_repository_impl.dart      ⏳ Phase R
│   │   ├── conversation_repository_impl.dart ✅
│   │   ├── contact_repository_impl.dart      ✅ (需调整)
│   │   ├── group_repository_impl.dart        ⏳ Phase 13
│   │   ├── connection_repository_impl.dart   ⏳ Phase R
│   │   └── presence_repository_impl.dart     ⏳ Phase R
│   │
│   ├── coordinators/               ⏳ 重命名自 pipeline/
│   │   ├── send_coordinator.dart   ⏳ 重命名
│   │   └── receive_coordinator.dart ⏳ 重命名
│   │
│   ├── database/
│   │   └── daos/
│   │       ├── messages_dao.dart       ✅
│   │       ├── conversations_dao.dart  ✅
│   │       ├── contacts_dao.dart       ✅
│   │       ├── groups_dao.dart         ✅
│   │       └── group_members_dao.dart  ⏳ Phase 13
│   │
│   ├── datasources/
│   │   ├── xmpp_connection.dart      ✅
│   │   └── business_api_client.dart  ⏳ Phase 15
│   │
│   ├── parsers/
│   │   ├── message_parser.dart   ✅
│   │   ├── presence_parser.dart  ✅
│   │   └── iq_parser.dart        ✅
│   │
│   ├── processors/
│   │   ├── message_processor.dart     ✅
│   │   ├── presence_processor.dart    ✅
│   │   ├── iq_processor.dart          ✅
│   │   ├── receipt_processor.dart     ✅
│   │   ├── chat_state_processor.dart  ⏳
│   │   └── retract_processor.dart     ⏳ Phase 14
│   │
│   └── persistence/
│       └── persistence_queue.dart  ✅
│
└── presentation/
    ├── providers/
    │   ├── connection_provider.dart      ✅
    │   ├── conversation_provider.dart    ✅
    │   ├── messages_provider.dart        ✅
    │   ├── usecase_providers.dart        ✅ (需调整)
    │   ├── pipeline_providers.dart       ✅ (需重命名)
    │   ├── contacts_provider.dart        ⏳ Phase 16
    │   ├── presence_provider.dart        ⏳
    │   ├── group_provider.dart           ⏳ Phase 13
    │   ├── typing_state_provider.dart    ⏳
    │   ├── search_provider.dart          ⏳ Phase 16
    │   ├── draft_provider.dart           ⏳
    │   └── unread_count_provider.dart    ⏳
    │
    ├── pages/
    │   ├── conversation_list_page.dart   ✅
    │   ├── chat_detail_page.dart         ✅
    │   ├── contact_list_page.dart        ⏳ Phase 16
    │   ├── contact_detail_page.dart      ⏳ Phase 16
    │   ├── group_detail_page.dart        ⏳ Phase 13
    │   ├── create_group_page.dart        ⏳ Phase 13
    │   ├── group_members_page.dart       ⏳ Phase 13
    │   ├── search_page.dart              ⏳ Phase 16
    │   ├── message_forward_page.dart     ⏳ Phase 14
    │   └── im_settings_page.dart         ⏳ Phase 16
    │
    ├── widgets/
    │   ├── base/
    │   │   ├── im_avatar.dart            ✅
    │   │   ├── im_badge.dart             ✅
    │   │   └── im_time_label.dart        ✅
    │   ├── conversation/
    │   │   ├── conversation_tile.dart    ✅
    │   │   └── conversation_actions.dart ✅
    │   ├── message/
    │   │   ├── message_bubble.dart       ✅
    │   │   ├── message_input_area.dart   ✅
    │   │   ├── message_long_press_menu.dart ✅
    │   │   ├── message_status_icon.dart  ✅
    │   │   ├── reply_preview.dart        ⏳ Phase 14
    │   │   ├── emoji_picker.dart         ⏳ Phase 12
    │   │   └── typing_indicator.dart     ⏳
    │   └── group/
    │       ├── group_avatar.dart         ⏳ Phase 13
    │       ├── member_selector.dart      ⏳ Phase 13
    │       └── mention_list.dart         ⏳ Phase 13
    │
    └── theme/
        └── im_design_tokens.dart         ✅
```

---

---

## 9. 跨模块依赖：业务 API

### 9.1 用户信息 API

IM 模块通过 Shared 模块获取用户信息：

```
调用链路:
IM.ContactRepository
    → IM.GetContactInfoUseCase
    → Shared.UserRepository
    → Shared.UserRemoteDatasource
    → GET /api/users/batch?uids=1,2,3
```

| 项目 | 详情 |
|------|------|
| **接口** | `GET /api/users/batch` |
| **参数** | `uids` - 逗号分隔的用户 ID (最多 50 个) |
| **返回** | `{ code, message, data: { users: [...] } }` |

**UserDto 字段**:
```dart
{
  "id": 123,              // UID
  "email": "...",         // 邮箱
  "nickname": "张三",      // 昵称
  "avatar": "https://...", // 头像 URL
  "gender": "male",       // 性别: male/female/unknown
  "roles": ["student"],   // 角色列表
  "active": true,         // 是否激活
  "createdAt": 1700000000, // 创建时间戳
  "updatedAt": 1700000000  // 更新时间戳
}
```

**JID ↔ UID 映射**:
- JID 格式: `{uid}@{xmpp_domain}`
- 示例: `123@xmpp.server.com` → UID=123

### 9.2 当前 API 满足度分析

| IM 功能 | 需要数据 | API 支持 | 备注 |
|---------|----------|----------|------|
| 会话列表显示名称 | nickname, avatar | ✅ 有 | - |
| 聊天详情头像 | avatar | ✅ 有 | - |
| 联系人详情 | nickname, avatar, email | ✅ 有 | - |
| 群成员列表 | nickname, avatar | ✅ 有 | - |
| 按班级筛选成员 | classId | ❌ 无 | 需要新接口 |
| 按部门筛选成员 | departmentId | ❌ 无 | 需要新接口 |
| 在线状态 | isOnline | ❌ 无 | 来自 XMPP Presence |

### 9.3 延后到 v2 的功能

以下功能需要额外 API，延后到 IM v2 实现：

| 功能 | 需要的 API | 状态 |
|------|-----------|------|
| 按班级邀请成员 | `GET /api/classes/{classId}/members` | 🔮 v2 |
| 按部门邀请成员 | `GET /api/departments/{deptId}/members` | 🔮 v2 |
| 用户搜索 | `GET /api/users/search?keyword=xxx` | 🔮 v2 (可选) |

**v1 群聊功能范围**:
- ✅ 手动选择成员创建群
- ✅ 群内聊天、@提及
- ✅ 邀请/移除成员 (通过 UID)
- ❌ 按班级/部门批量邀请 (v2)

### 9.4 代码位置

| 组件 | 路径 |
|------|------|
| Shared UserRepository 接口 | `shared/domain/repositories/user_repository.dart` |
| Shared UserRepository 实现 | `shared/data/repositories/user_repository_impl.dart` |
| Shared UserRemoteDatasource | `shared/data/datasources/impl/user_remote_datasource_impl.dart` |
| IM GetContactInfoUseCase | `im_v2/domain/usecases/get_contact_info_usecase.dart` |
| IM ContactRepository | `im_v2/domain/repositories/contact_repository.dart` |

### 9.5 待清理

```
⚠️ IM 模块内部有冗余的 UserInfoRepository:

需要删除的文件:
- im_v2/domain/repositories/user_info_repository.dart
- im_v2/data/repositories/user_info_repository_impl.dart
- im_v2/data/datasources/user_info_remote_datasource.dart
- im_v2/data/models/user_info_model.dart

原因: 已通过 GetContactInfoUseCase → Shared.UserRepository 获取用户信息
```

---

**文档版本**: v1.1
**最后更新**: 2025-11-26
