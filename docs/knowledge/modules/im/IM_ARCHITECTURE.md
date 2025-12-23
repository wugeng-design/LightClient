# IM 模块架构设计 v3.0

> 📖 本文档定义 IM 模块的完整架构设计，覆盖全生命周期、各层组件、各功能集和数据流。
>
> **核心原则**:
> 1. **增量改进** - 基于现有代码，不推倒重来
> 2. **纯 Dart Core** - 底层不依赖 Flutter/Riverpod
> 3. **防止依赖倒置** - 严格遵守依赖方向
> 4. **单一数据源** - 数据库为真相来源

---

## 📋 目录

1. [架构概览](#架构概览)
2. [生命周期](#生命周期)
3. [分层架构](#分层架构)
4. [功能模块](#功能模块)
5. [数据流设计](#数据流设计)
6. [组件清单](#组件清单)
7. [通信模式](#通信模式)
8. [安全设计](#安全设计)
9. [性能要求](#性能要求)
10. [待改进项](#待改进项)

---

## 🏗️ 架构概览

### 技术栈

| 层级 | 技术 | 说明 |
|------|------|------|
| **Protocol** | XMPP (whixp) | Native: TCP, Web: WebSocket |
| **Database** | Drift (SQLite) | 本地持久化，支持 SQLCipher 加密 |
| **State** | Riverpod | 状态管理，仅 Presentation 层 |
| **UI** | Flutter + flutter_chat_ui | 聊天界面 |

### 架构全景图

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                              PRESENTATION 层                                 │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐        │
│  │   Pages     │  │   Widgets   │  │  Providers  │  │   Mappers   │        │
│  │ 页面组件     │  │ UI 组件     │  │ 状态管理    │  │ UI 转换     │        │
│  └─────────────┘  └─────────────┘  └─────────────┘  └─────────────┘        │
└─────────────────────────────────────────────────────────────────────────────┘
                                      │
                                      │ 依赖
                                      ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│                                DOMAIN 层                                     │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐        │
│  │  Entities   │  │ Repositories│  │  UseCases   │  │   Events    │        │
│  │ 业务实体     │  │ 仓库接口    │  │ 业务逻辑    │  │ 领域事件    │        │
│  └─────────────┘  └─────────────┘  └─────────────┘  └─────────────┘        │
└─────────────────────────────────────────────────────────────────────────────┘
                                      │
                                      │ 依赖
                                      ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│                                 DATA 层                                      │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐        │
│  │Coordinators │  │ DataSources │  │  Database   │  │   Mappers   │        │
│  │ 流程协调    │  │ 数据源      │  │ Drift DAO   │  │ 数据转换    │        │
│  └─────────────┘  └─────────────┘  └─────────────┘  └─────────────┘        │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐                         │
│  │  Parsers    │  │ Processors  │  │ Serializers │                         │
│  │ 协议解析    │  │ 消息处理    │  │ 序列化      │                         │
│  └─────────────┘  └─────────────┘  └─────────────┘                         │
└─────────────────────────────────────────────────────────────────────────────┘
                                      │
                                      │ 依赖
                                      ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│                                 CORE 层                                      │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐        │
│  │  ImConfig   │  │  JidHelper  │  │  EventBus   │  │  ImError    │        │
│  │ 统一配置    │  │ JID 工具    │  │ 事件总线    │  │ 错误定义    │        │
│  └─────────────┘  └─────────────┘  └─────────────┘  └─────────────┘        │
└─────────────────────────────────────────────────────────────────────────────┘
                                      │
                                      │ 依赖
                                      ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│                              外部依赖                                        │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐                         │
│  │   whixp     │  │    Drift    │  │  Riverpod   │                         │
│  │ XMPP 库     │  │ 数据库 ORM  │  │ 状态管理    │                         │
│  └─────────────┘  └─────────────┘  └─────────────┘                         │
└─────────────────────────────────────────────────────────────────────────────┘
```

---

## 🔄 生命周期

### 完整生命周期阶段

```
┌──────────────────────────────────────────────────────────────────────────┐
│                           IM 完整生命周期                                  │
├──────────────────────────────────────────────────────────────────────────┤
│                                                                           │
│  ┌──────────┐   ┌──────────┐   ┌──────────┐   ┌──────────┐              │
│  │ Startup  │──▶│ Runtime  │──▶│Reconnect │──▶│ Shutdown │              │
│  │ 启动阶段  │   │ 正常运行  │   │ 断线重连  │   │ 关闭退出  │              │
│  └──────────┘   └──────────┘   └──────────┘   └──────────┘              │
│       │              │              │              │                      │
│  ┌────▼────┐    ┌────▼────┐   ┌────▼────┐   ┌────▼────┐                 │
│  │ 状态机   │    │ 事件驱动 │   │ 状态机   │   │ 清理流程 │                 │
│  │ 有序初始化│    │ 回调/监听│   │ 自动恢复 │   │ 资源释放 │                 │
│  └─────────┘    └─────────┘   └─────────┘   └─────────┘                 │
│                                                                           │
└──────────────────────────────────────────────────────────────────────────┘
```

### 各阶段详细流程

#### 1. Startup (启动阶段)

```
用户登录
    │
    ▼
┌─────────────────────────────────────────────────────────────┐
│ Phase 1: XMPP 连接                                           │
│ ┌─────────┐ ┌─────────┐ ┌─────────┐ ┌─────────┐ ┌─────────┐│
│ │  DNS    │→│  TCP    │→│  TLS    │→│  SASL   │→│  Bind   ││
│ │ 解析    │ │ 连接    │ │ 加密    │ │ 认证    │ │ 绑定    ││
│ └─────────┘ └─────────┘ └─────────┘ └─────────┘ └─────────┘│
└─────────────────────────────────────────────────────────────┘
    │
    ▼
┌─────────────────────────────────────────────────────────────┐
│ Phase 2: 数据库初始化                                         │
│ ┌─────────┐ ┌─────────┐ ┌─────────┐                         │
│ │ 打开DB  │→│ 迁移    │→│ 初始化  │                         │
│ │ (加密)  │ │ Schema  │ │ DAOs    │                         │
│ └─────────┘ └─────────┘ └─────────┘                         │
└─────────────────────────────────────────────────────────────┘
    │
    ▼
┌─────────────────────────────────────────────────────────────┐
│ Phase 3: 数据同步                                            │
│ ┌─────────┐ ┌─────────┐ ┌─────────┐                         │
│ │ Roster  │→│Bookmarks│→│  MAM    │                         │
│ │ 联系人  │ │ 群聊    │ │ 历史消息 │                         │
│ └─────────┘ └─────────┘ └─────────┘                         │
└─────────────────────────────────────────────────────────────┘
    │
    ▼
Ready (就绪，进入 Runtime)
```

#### 2. Runtime (正常运行)

```
┌─────────────────────────────────────────────────────────────┐
│                     正常运行时功能                            │
├─────────────────────────────────────────────────────────────┤
│                                                              │
│  消息收发          会话管理          联系人管理               │
│  ──────────       ──────────        ──────────               │
│  • 发送文本        • 列表展示        • 列表展示               │
│  • 接收消息        • 未读计数        • 在线状态               │
│  • 回执处理        • 置顶/删除       • 搜索                   │
│  • 撤回/编辑       • 草稿保存                                 │
│  • 回复引用                                                   │
│                                                              │
│  群聊管理          状态同步          后台保活                 │
│  ──────────       ──────────        ──────────               │
│  • 创建/加入       • 增量 MAM        • 心跳 Ping              │
│  • 发送/接收       • 消息状态        • Stream Mgmt            │
│  • @提及          • 在线状态                                  │
│  • 成员管理                                                   │
│                                                              │
└─────────────────────────────────────────────────────────────┘
```

#### 3. Reconnect (断线重连)

```
网络断开 / 服务器踢下线
    │
    ▼
┌─────────────────────────────────────────────────────────────┐
│ 重连策略 (指数退避)                                          │
│                                                              │
│  第 1 次: 立即重连                                           │
│  第 2 次: 等待 2 秒                                          │
│  第 3 次: 等待 4 秒                                          │
│  ...                                                         │
│  超过 2 次: 提示用户手动重连                                  │
│                                                              │
└─────────────────────────────────────────────────────────────┘
    │
    ▼
重连成功 → 增量同步 (MAM) → 恢复 Runtime
```

#### 4. Shutdown (关闭退出)

```
用户登出 / 应用退出
    │
    ▼
┌─────────────────────────────────────────────────────────────┐
│ 清理流程                                                     │
│                                                              │
│  1. 发送 presence unavailable                               │
│  2. 关闭 XMPP 连接                                          │
│  3. 取消所有 Stream 订阅                                     │
│  4. 关闭数据库连接                                           │
│  5. 清理内存缓存                                             │
│                                                              │
└─────────────────────────────────────────────────────────────┘
```

---

## 📦 分层架构

### CORE 层

**职责**: 纯工具函数、配置管理、无业务逻辑

| 组件 | 文件 | 职责 |
|------|------|------|
| `ImConfig` | `core/im_config.dart` | 统一配置（心跳、重连、同步参数） |
| `JidHelper` | `core/jid_helper.dart` | JID 解析/构建/比较 |
| `EventBus` | `core/event_bus.dart` | 组件间事件通信 |
| `ImError` | `core/im_error.dart` | 统一错误类型 🆕 |
| `ImErrorFilter` | `core/im_error_filter.dart` | 错误脱敏 🆕 |
| `MessageIdGenerator` | `core/message_id_generator.dart` | UUID 消息 ID 生成 |
| `TimestampHelper` | `core/timestamp_helper.dart` | 时间戳转换 |

**依赖规则**: 不依赖任何其他层

### DATA 层

**职责**: 数据访问、协议适配、持久化

#### DataSources (数据源)

| 组件 | 文件 | 职责 |
|------|------|------|
| `XmppConnection` | `datasources/xmpp_connection.dart` | XMPP 连接管理 |
| `XmppHeartbeatManager` | `datasources/xmpp_heartbeat_manager.dart` | XEP-0199 心跳 |
| `XmppReconnectManager` | `datasources/xmpp_reconnect_manager.dart` | 指数退避重连 |

#### Coordinators (协调器)

| 组件 | 文件 | 职责 |
|------|------|------|
| `SendCoordinator` | `coordinators/send_coordinator.dart` | 发送消息协调 |
| `ReceiveCoordinator` | `coordinators/receive_coordinator.dart` | 接收消息协调 |
| `DataSyncCoordinator` | `coordinators/data_sync_coordinator.dart` | Roster/Bookmarks/MAM 同步 |

#### Database (数据库)

| 组件 | 文件 | 职责 |
|------|------|------|
| `AppDatabase` | `database/app_database.dart` | 数据库主类 |
| `MessagesDao` | `database/daos/messages_dao.dart` | 消息 CRUD |
| `ConversationsDao` | `database/daos/conversations_dao.dart` | 会话 CRUD |
| `ContactsDao` | `database/daos/contacts_dao.dart` | 联系人 CRUD |
| `GroupsDao` | `database/daos/groups_dao.dart` | 群组 CRUD |

#### Parsers & Processors (解析/处理)

| 组件 | 文件 | 职责 |
|------|------|------|
| `ImMessageParser` | `parsers/im_message_parser.dart` | Message Stanza 解析 |
| `ImPresenceParser` | `parsers/im_presence_parser.dart` | Presence Stanza 解析 |
| `ImIqParser` | `parsers/im_iq_parser.dart` | IQ Stanza 解析 |
| `MessageProcessor` | `processors/message_processor.dart` | 消息业务处理 |
| `PresenceProcessor` | `processors/presence_processor.dart` | 在线状态处理 |

#### Repositories (仓库实现)

| 组件 | 文件 | 职责 |
|------|------|------|
| `MessagingRepositoryImpl` | `repositories/messaging_repository_impl.dart` | 消息发送实现 |
| `ConversationRepositoryImpl` | `repositories/conversation_repository_impl.dart` | 会话管理实现 |
| `ContactRepositoryImpl` | `repositories/contact_repository_impl.dart` | 联系人管理实现 |
| `GroupRepositoryImpl` | `repositories/group_repository_impl.dart` | 群组管理实现 |

**依赖规则**: 可依赖 Core 层，禁止依赖 Domain/Presentation 层

### DOMAIN 层

**职责**: 业务逻辑、数据契约

#### Entities (实体)

| 组件 | 文件 | 职责 |
|------|------|------|
| `ImMessage` | `entities/im_message.dart` | 消息实体 |
| `Conversation` | `entities/conversation.dart` | 会话实体 |
| `ContactInfo` | `entities/contact_info.dart` | 联系人信息 |
| `ImPresence` | `entities/im_presence.dart` | 在线状态 |
| `ImGroup` | `entities/group.dart` | 群组实体 |
| `ImGroupMember` | `entities/group_member.dart` | 群成员实体 |

#### UseCases (用例)

| 组件 | 文件 | 职责 |
|------|------|------|
| `SendMessageUseCase` | `usecases/send_message_usecase.dart` | 发送消息 |
| `ConnectUseCase` | `usecases/connect_usecase.dart` | 连接管理 |
| `MarkMessageAsReadUseCase` | `usecases/mark_message_as_read_usecase.dart` | 标记已读 |
| `RetractMessageUseCase` | `usecases/retract_message_usecase.dart` | 撤回消息 |
| `EditMessageUseCase` | `usecases/edit_message_usecase.dart` | 编辑消息 |
| `SearchMessagesUseCase` | `usecases/search_messages_usecase.dart` | 消息搜索 |
| `CreateGroupUseCase` | `usecases/create_group_usecase.dart` | 创建群聊 |
| `GetContactInfoUseCase` | `usecases/get_contact_info_usecase.dart` | 获取联系人信息 |

**依赖规则**: 可依赖 Core 层，禁止依赖 Data/Presentation 层

### PRESENTATION 层

**职责**: UI 展示、状态管理

#### Providers (状态管理)

| 组件 | 文件 | 职责 |
|------|------|------|
| `conversationProvider` | `providers/conversation_provider.dart` | 会话列表 |
| `messagesProvider` | `providers/messages_provider.dart` | 消息列表 |
| `connectionProvider` | `providers/connection_provider.dart` | 连接状态 |
| `imPermissionsProvider` | `providers/im_permission_provider.dart` | 权限控制 |
| `imSessionStateProvider` | `providers/im_session_state_provider.dart` | 状态聚合 🆕 |

#### Pages (页面)

| 组件 | 文件 | 职责 |
|------|------|------|
| `ConversationListPage` | `pages/conversation_list_page.dart` | 会话列表页 |
| `ChatDetailPage` | `pages/chat_detail_page.dart` | 聊天详情页 |
| `ContactListPage` | `pages/contact_list_page.dart` | 联系人列表页 |
| `GroupDetailPage` | `pages/group_detail_page.dart` | 群详情页 |
| `CreateGroupPage` | `pages/create_group_page.dart` | 创建群页 |
| `MessageSearchPage` | `pages/message_search_page.dart` | 消息搜索页 |

**依赖规则**: 可依赖所有下层

---

## 🎯 功能模块

### 功能矩阵

| 功能模块 | 核心能力 | 实现状态 |
|---------|---------|---------|
| **连接管理** | 连接、断开、重连、心跳 | ✅ |
| **单聊** | 发送、接收、状态、回执 | ✅ |
| **群聊** | 创建、加入、退出、消息 | ✅ |
| **消息增强** | 撤回、编辑、回复 | ✅ |
| **会话管理** | 列表、未读、置顶、删除 | ✅ |
| **联系人** | 列表、搜索、在线状态 | ✅ |
| **消息搜索** | 全文搜索、跳转 | ✅ |
| **权限控制** | 角色权限、发起限制 | ✅ |
| **数据同步** | Roster、Bookmarks、MAM | 🔴 Phase 17 |
| **媒体消息** | 图片发送、显示 | 🔴 Phase 19 |

### 功能边界定义

#### 1. 连接管理模块

```
输入: 用户凭证 (JID + Password)
输出: 连接状态 Stream

能力:
├── connect()      → 建立 XMPP 连接
├── disconnect()   → 断开连接
├── reconnect()    → 重新连接
└── heartbeat()    → 保持连接活跃

状态:
├── disconnected   → 未连接
├── connecting     → 连接中
├── connected      → 已连接
├── reconnecting   → 重连中
└── error          → 错误
```

#### 2. 消息模块

```
输入: 消息内容 + 目标 JID
输出: 消息状态 Stream

能力:
├── sendText()     → 发送文本消息
├── sendReply()    → 发送回复消息
├── retract()      → 撤回消息
├── edit()         → 编辑消息
└── markAsRead()   → 标记已读

消息状态:
├── sending        → 发送中
├── sent           → 已发送
├── delivered      → 已送达
├── read           → 已读
└── failed         → 失败
```

#### 3. 会话模块

```
输入: 无
输出: 会话列表 Stream

能力:
├── watchAll()     → 监听会话列表
├── pin()          → 置顶会话
├── delete()       → 删除会话
├── markAsRead()   → 标记会话已读
└── getOrCreate()  → 获取或创建会话

排序规则:
1. 置顶会话优先
2. 按最后消息时间倒序
```

#### 4. 群聊模块

```
输入: 群 JID / 成员列表
输出: 群信息 / 成员列表 Stream

能力:
├── create()       → 创建群聊
├── join()         → 加入群聊
├── leave()        → 退出群聊
├── invite()       → 邀请成员
├── kick()         → 移除成员
└── disband()      → 解散群聊 (群主)

权限:
├── owner          → 群主 (全部权限)
├── admin          → 管理员 (邀请/移除)
└── member         → 普通成员 (发消息)
```

---

## 📊 数据流设计

### 1. 发送消息数据流

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                            发送消息数据流                                     │
└─────────────────────────────────────────────────────────────────────────────┘

用户点击发送
      │
      ▼
┌─────────────┐
│ MessageInput│  Presentation 层
│   Widget    │
└──────┬──────┘
       │ 调用
       ▼
┌─────────────┐
│ messageActions│
│  Provider   │
└──────┬──────┘
       │ 调用
       ▼
┌─────────────┐
│SendMessage  │  Domain 层
│  UseCase    │
└──────┬──────┘
       │ 1. 创建 ImMessage (status=sending)
       │ 2. 乐观写入 DB
       │ 3. 调用 Repository
       ▼
┌─────────────┐
│ Messaging   │  Data 层
│ Repository  │
└──────┬──────┘
       │ 调用
       ▼
┌─────────────┐
│   Send      │
│ Coordinator │
└──────┬──────┘
       │ 1. 序列化消息
       │ 2. 发送到 XMPP
       ▼
┌─────────────┐
│   Xmpp      │
│ Connection  │
└──────┬──────┘
       │ TCP/WebSocket
       ▼
   XMPP 服务器
       │
       │ 回执
       ▼
┌─────────────┐
│  Receive    │
│ Coordinator │
└──────┬──────┘
       │ 更新状态
       ▼
┌─────────────┐
│ MessagesDao │  → 更新 status = sent
└─────────────┘
       │
       │ Drift watch
       ▼
   UI 自动更新
```

### 2. 接收消息数据流

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                            接收消息数据流                                     │
└─────────────────────────────────────────────────────────────────────────────┘

XMPP 服务器
      │
      │ Message Stanza
      ▼
┌─────────────┐
│   Xmpp      │
│ Connection  │
└──────┬──────┘
       │ onMessage 回调
       ▼
┌─────────────┐
│  Receive    │  Data 层
│ Coordinator │
└──────┬──────┘
       │ 1. 解析 Stanza
       ▼
┌─────────────┐
│  Message    │
│  Parser     │
└──────┬──────┘
       │ 返回 ParsedMessage
       ▼
┌─────────────┐
│  Message    │
│ Processor   │
└──────┬──────┘
       │ 1. 转换为 ImMessage
       │ 2. 处理特殊消息 (撤回/编辑)
       ▼
┌─────────────┐
│ MessagesDao │  → INSERT 消息
└──────┬──────┘
       │
       ▼
┌─────────────┐
│Conversations│  → 更新 lastMessage, unreadCount
│    Dao      │
└─────────────┘
       │
       │ Drift watch
       ▼
┌─────────────┐
│ conversation│  Presentation 层
│  Provider   │
└──────┬──────┘
       │ 状态更新
       ▼
   UI 自动刷新
```

### 3. 数据同步数据流 (启动时)

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                            数据同步数据流                                     │
└─────────────────────────────────────────────────────────────────────────────┘

连接成功
      │
      ▼
┌─────────────┐
│ DataSync    │
│ Coordinator │
└──────┬──────┘
       │
       ├─────────────────────────────────────────────┐
       │                                              │
       ▼                                              ▼
┌─────────────┐                              ┌─────────────┐
│   Roster    │  并行                         │  Bookmarks  │
│   同步      │                              │    同步      │
└──────┬──────┘                              └──────┬──────┘
       │                                              │
       │ IQ 请求/响应                                  │
       ▼                                              ▼
┌─────────────┐                              ┌─────────────┐
│ ContactsDao │                              │  GroupsDao  │
│   upsert    │                              │   upsert    │
└─────────────┘                              └─────────────┘
       │                                              │
       └─────────────────────┬────────────────────────┘
                             │
                             ▼
                    ┌─────────────┐
                    │    MAM      │  逐会话拉取
                    │    同步     │
                    └──────┬──────┘
                           │
                           │ 批量
                           ▼
                    ┌─────────────┐
                    │ MessagesDao │
                    │ batchInsert │
                    └─────────────┘
                           │
                           │ Drift watch
                           ▼
                       UI 更新
```

---

## 🔌 通信模式

### 层间通信规则

```
┌────────────────────────────────────────────────────────────────┐
│                     通信模式决策树                              │
├────────────────────────────────────────────────────────────────┤
│                                                                 │
│  问题: 组件 A 需要通知组件 B                                    │
│                                                                 │
│  1. A 和 B 在同一层?                                            │
│     ├─ YES: 使用 EventBus                                       │
│     └─ NO: 继续判断                                             │
│                                                                 │
│  2. A 在下层，B 在上层? (向上通知)                               │
│     ├─ YES: 使用 回调 (Callback) 或 Stream                      │
│     └─ NO: 继续判断                                             │
│                                                                 │
│  3. A 在上层，B 在下层? (向下调用)                               │
│     └─ YES: 直接方法调用                                        │
│                                                                 │
│  4. A 和 B 无直接关系?                                          │
│     └─ 通过 EventBus 解耦                                       │
│                                                                 │
└────────────────────────────────────────────────────────────────┘
```

### 通信模式总结

| 场景 | 模式 | 实现 |
|------|------|------|
| 全局状态变化 | Stream | `Stream<ImSessionState>` |
| 连接→同步触发 | 回调 | `onConnected` callback |
| 收到新消息 | Stream | `Drift watchAll()` |
| 发送消息结果 | Future | `Future<SendResult>` |
| 在线状态变化 | EventBus | `PresenceEvent` |
| UI 状态管理 | Riverpod | `StateProvider` |

---

## 🔐 安全设计

### 数据库加密

```dart
// SQLCipher 加密
final db = AppDatabase.encrypted(
  path: dbPath,
  password: await EncryptedDatabaseConfig.getDatabaseKey(),
);
```

### 错误脱敏

```dart
// 敏感信息过滤
class ImErrorFilter {
  static final _sensitivePatterns = [
    RegExp(r'\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Z|a-z]{2,}\b'),  // JID
    RegExp(r'\b\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3}\b'),              // IP
    RegExp(r'password[=:]\s*\S+', caseSensitive: false),             // 密码
  ];
}
```

### 权限控制

| 角色 | 发起单聊 | 发起群聊 | 回复消息 |
|------|---------|---------|---------|
| 学生 | ❌ | ❌ | ✅ (已有会话) |
| 教师 | 仅管理员 | ❌ | ✅ |
| 管理员 | ✅ 所有人 | ✅ | ✅ |

---

## ⚡ 性能要求

| 指标 | 目标 | 说明 |
|------|------|------|
| 连接时间 | < 3s | 从点击到 ready |
| 消息发送 | < 500ms | 乐观更新后实际确认 |
| 消息列表 | < 100ms | 20 条消息加载 |
| 会话列表 | < 50ms | 列表渲染 |
| 搜索响应 | < 200ms | 本地搜索 |
| 内存占用 | < 100MB | 正常使用 |

---

## 🔧 待改进项

### P0 (必须)

| 项目 | 描述 | 状态 |
|------|------|------|
| ImError | 统一错误类型 | 🔴 待实现 |
| ImErrorFilter | 错误脱敏 | 🔴 待实现 |
| SQLCipher | 数据库加密 | 🔴 待实现 |
| 数据同步 | Roster/Bookmarks/MAM | 🔴 Phase 17 |

### P1 (重要)

| 项目 | 描述 | 状态 |
|------|------|------|
| ImSessionState | 状态聚合 Provider | 🔴 待实现 |
| 群成员邀请 | 创建群时添加成员 | 🔴 Phase 18 |
| 解散群聊 | 群主解散功能 | 🔴 Phase 18 |

### P2 (优化)

| 项目 | 描述 | 状态 |
|------|------|------|
| 图片消息 | 发送和显示 | 🔴 Phase 19 |
| 消息转发 | 转发到其他会话 | 🔴 待规划 |
| 本地通知 | 新消息通知 | 🔴 待规划 |

---

## 📚 参考文档

- [CLASS_HIERARCHY.md](./CLASS_HIERARCHY.md) - 类层级详细说明
- [IM_DEVELOPMENT_GUIDE.md](../../journey/im-v2/IM_DEVELOPMENT_GUIDE.md) - 开发指南
- [ARCHITECTURE.md](../../architecture/ARCHITECTURE.md) - 项目总架构

---

**版本历史**

| 版本 | 日期 | 变更 |
|------|------|------|
| v1.0 | 2025-11-30 | 初版，Riverpod 驱动方案 |
| v2.0 | 2025-11-30 | 纯 Dart Core + Flutter Presentation 分层 |
| v2.1 | 2025-11-30 | 专家评审更新，添加安全/性能设计 |
| v2.2 | 2025-11-30 | 增量改进重构，精简迁移计划 |
| v3.0 | 2025-12-01 | **全面重构**：覆盖全生命周期、各层组件、数据流设计 |

---

**最后更新**: 2025-12-01
**维护者**: AriseEdx 开发组
