# IM v2 模块架构概览

> 创建时间: 2026-01-11
> 适用范围: IM v2 模块整体架构理解
> 目标读者: 所有参与 IM 开发的工程师

---

## 1. 模块概述

### 1.1 规模统计

```
lib/features/im_v2/
├── core/           29 个文件   # 核心基础设施
├── data/          195 个文件   # 数据层实现
├── domain/         78 个文件   # 领域层
└── presentation/  168 个文件   # 表示层
────────────────────────────────
总计              470 个文件
```

### 1.2 技术栈

| 层级 | 技术选型 |
|-----|---------|
| 状态管理 | Flutter Riverpod |
| 数据库 | Drift (SQLite) |
| 网络协议 | XMPP (whixp 库) |
| 传输层 | TCP / WebSocket |
| 依赖注入 | Riverpod Provider |

### 1.3 设计原则

- **Clean Architecture**: 分层架构，依赖方向从外向内
- **Single Source of Truth**: 本地数据库作为唯一数据源
- **Offline First**: 离线优先，支持断网使用
- **Event Driven**: 事件驱动的状态更新

---

## 2. 分层架构

```
┌─────────────────────────────────────────────────────────────────┐
│                      PRESENTATION LAYER                          │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────────────────┐  │
│  │   Pages     │  │   Widgets   │  │   Providers (Riverpod)  │  │
│  └─────────────┘  └─────────────┘  └─────────────────────────┘  │
├─────────────────────────────────────────────────────────────────┤
│                        DOMAIN LAYER                              │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────────────────┐  │
│  │  Entities   │  │  UseCases   │  │  Repository Interfaces  │  │
│  └─────────────┘  └─────────────┘  └─────────────────────────┘  │
├─────────────────────────────────────────────────────────────────┤
│                         DATA LAYER                               │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────────────────┐  │
│  │ Repositories│  │  Services   │  │   Protocol (XMPP)       │  │
│  └─────────────┘  └─────────────┘  └─────────────────────────┘  │
│  ┌─────────────────────────────────────────────────────────────┐│
│  │                    INFRASTRUCTURE                            ││
│  │  ┌──────────┐  ┌──────────┐  ┌──────────┐  ┌─────────────┐  ││
│  │  │ Database │  │   XMPP   │  │ Storage  │  │  Platform   │  ││
│  │  │  (Drift) │  │ (whixp)  │  │  Queue   │  │  Services   │  ││
│  │  └──────────┘  └──────────┘  └──────────┘  └─────────────┘  ││
│  └─────────────────────────────────────────────────────────────┘│
├─────────────────────────────────────────────────────────────────┤
│                         CORE LAYER                               │
│  ┌──────────┐  ┌──────────┐  ┌──────────┐  ┌─────────────────┐  │
│  │  Config  │  │  Events  │  │ Logging  │  │   Monitoring    │  │
│  └──────────┘  └──────────┘  └──────────┘  └─────────────────┘  │
└─────────────────────────────────────────────────────────────────┘
```

### 2.1 依赖规则

```
Presentation → Domain → (nothing)
     ↓            ↑
    Data ─────────┘
     ↓
Infrastructure
     ↓
   Core
```

- **Domain 层不依赖任何其他层**（纯业务逻辑）
- **Presentation 依赖 Domain**（通过 UseCase 调用业务逻辑）
- **Data 实现 Domain 的接口**（Repository 模式）
- **Core 被所有层依赖**（配置、工具、事件）

---

## 3. 各层详解

### 3.1 Core 层（核心基础设施）

```
core/
├── config/           # 配置管理
│   └── im_config.dart      # 所有可配置参数
├── events/           # 事件系统
│   └── event_bus.dart      # 发布-订阅事件总线
├── logging/          # 日志系统
│   ├── im_logger.dart      # 日志工具函数
│   └── im_debug_settings.dart  # 调试开关
├── monitoring/       # 监控系统
│   ├── message_journey.dart    # 消息链路追踪
│   └── im_metrics.dart         # 性能指标
├── state/            # 状态管理基础
└── utils/            # 工具类
    └── jid_helper.dart     # JID 处理工具
```

**关键组件**:

| 组件 | 职责 |
|-----|------|
| `ImConfig` | 统一管理所有可配置参数（超时、重试、限流等） |
| `EventBus` | 跨层事件通信（消息到达、状态变化等） |
| `imLog()` | 统一日志输出（支持 tag、level） |
| `MessageJourney` | 消息端到端链路追踪 |
| `JidHelper` | JID 格式化、比较、解析 |

### 3.2 Data 层（数据层）

```
data/
├── module/           # 模块编排
│   ├── im_module_manager.dart  # 模块生命周期管理
│   └── send_coordinator.dart   # 发送协调器
├── repositories/     # 仓库实现
├── features/         # 功能模块
│   ├── messaging/    # 消息收发
│   │   ├── senders/        # 发送器
│   │   └── handlers/       # 接收处理器
│   ├── sync/         # 数据同步
│   │   ├── mam/            # MAM 历史同步
│   │   ├── services/       # 同步服务
│   │   └── retry/          # 重试机制
│   ├── groups/       # 群组功能
│   ├── contacts/     # 联系人
│   ├── conversations/# 会话管理
│   ├── users/        # 用户信息
│   └── media/        # 媒体处理
├── protocol/         # XMPP 协议层
│   ├── parsers/      # Stanza 解析
│   ├── processors/   # Stanza 处理
│   ├── serializers/  # Stanza 序列化
│   └── receivers/    # Stanza 接收
├── infrastructure/   # 基础设施
│   ├── database/     # Drift 数据库
│   ├── xmpp/         # XMPP 连接管理
│   └── storage/      # 持久化队列
└── mappers/          # 数据映射
```

**关键组件**:

| 组件 | 职责 |
|-----|------|
| `ImModuleManager` | IM 模块初始化、连接、清理 |
| `SendCoordinator` | 消息发送流程协调 |
| `DataSyncOrchestrator` | 同步流程编排 |
| `MamManager` | MAM 历史消息同步 |
| `PersistenceQueue` | 异步持久化队列 |

### 3.3 Domain 层（领域层）

```
domain/
├── entities/         # 核心实体
│   ├── conversation.dart   # 会话
│   ├── im_message.dart     # 消息
│   ├── group.dart          # 群组
│   ├── group_member.dart   # 群成员
│   └── contact_info.dart   # 联系人
├── repositories/     # 仓库接口（抽象）
│   ├── conversation_repository.dart
│   ├── message_repository.dart
│   ├── group_repository.dart
│   └── connection_repository.dart
├── usecases/         # 业务用例
│   ├── message/      # 消息相关
│   ├── conversation/ # 会话相关
│   ├── group/        # 群组相关
│   └── connection/   # 连接相关
├── operations/       # 操作类型定义
│   └── message_operation.dart
└── services/         # 领域服务
    └── conversation_sync_handler.dart
```

> **📌 Domain 服务 vs Data 服务的区别**
>
> | 层级 | 位置 | 特点 | 示例 |
> |------|------|------|------|
> | **Domain 服务** | `domain/services/` | 纯业务规则，无外部依赖（不访问 DB/网络），可单元测试 | `ConversationSyncHandler` - 根据操作类型决定是否更新会话 |
> | **Data 服务** | `data/features/*/services/` | 包含实现细节，有外部依赖（DB/网络/文件），需要 mock 测试 | `RetryManager` - 管理重试队列、访问数据库 |
>
> **判断标准**：如果一个服务只依赖 Domain 层的接口（Repository 抽象），放 Domain 层；如果需要具体实现（Drift、HTTP），放 Data 层。

**核心实体关系**:

```
┌─────────────────────────────────────────────────────────────┐
│                        Conversation                          │
│  - id (bareJid)                                              │
│  - name, avatarUrl                                           │
│  - lastMessage, lastMessageTime                              │
│  - unreadCount, isPinned, isMuted                            │
│  - isGroup                                                   │
└─────────────────────┬───────────────────────────────────────┘
                      │ 1:N
                      ▼
┌─────────────────────────────────────────────────────────────┐
│                        ImMessage                             │
│  - id, stanzaId                                              │
│  - fromJid, toJid                                            │
│  - body, contentType                                         │
│  - timestamp, status                                         │
│  - isEdited, isRetracted                                     │
│  - media (MessageMediaInfo)                                  │
│  - reply (MessageReplyInfo)                                  │
└─────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────┐
│                          Group                               │
│  - bareJid (room@conference.server)                          │
│  - name, description                                         │
│  - avatarUrl, memberCount                                    │
│  - ownerJid, createdAt                                       │
└─────────────────────┬───────────────────────────────────────┘
                      │ 1:N
                      ▼
┌─────────────────────────────────────────────────────────────┐
│                      GroupMember                             │
│  - userBareJid                                               │
│  - nickname, avatarUrl                                       │
│  - role (owner/admin/member)                                 │
│  - affiliation                                               │
└─────────────────────────────────────────────────────────────┘
```

### 3.4 Presentation 层（表示层）

```
presentation/
├── providers/        # Riverpod Providers
│   ├── connection/   # 连接状态
│   ├── conversation/ # 会话列表
│   ├── message/      # 消息列表
│   ├── group/        # 群组管理
│   └── infrastructure/ # 基础设施 Provider
├── pages/            # 页面
│   ├── conversation_list_page.dart
│   ├── chat_page.dart
│   ├── group_info_page.dart
│   └── ...
├── widgets/          # 组件
│   ├── base/         # 基础组件
│   ├── business/     # 业务组件
│   └── input/        # 输入组件
├── theme/            # 主题
│   └── im_design_tokens.dart
└── utils/            # 工具
```

---

## 4. XMPP 核心概念

### 4.1 JID (Jabber ID)

XMPP 中的用户/群组标识符，类似于 email 地址格式：

```
┌─────────────────────────────────────────────────────────┐
│                      Full JID                            │
│                                                          │
│      user@domain/resource                                │
│      ─────────────────────                               │
│        │    │      │                                     │
│        │    │      └── resource: 设备标识（可选）         │
│        │    └────────── domain: 服务器域名               │
│        └─────────────── local: 用户/房间标识             │
│                                                          │
│  示例:                                                   │
│  - 用户: 12345@xmpp.example.com/mobile                   │
│  - 群聊: room123@conference.example.com                  │
│  - Bare JID: 12345@xmpp.example.com（无 resource）       │
└─────────────────────────────────────────────────────────┘
```

**重要规则**（详见 `JID_CONVENTION.md`）:
- 所有 JID 存储前必须**小写化**
- 禁止直接使用 `==` 比较，使用 `JidHelper.equals()`
- 变量命名必须明确类型：`bareJid` / `fullJid` / `conversationBareJid`

### 4.2 Stanza 三大类型

XMPP 通过三种 Stanza（节）进行通信：

```
┌──────────────────────────────────────────────────────────┐
│                      MESSAGE                              │
│  用途: 即时消息传递                                        │
│  类型: chat（单聊）、groupchat（群聊）、normal、headline    │
│                                                          │
│  <message type="chat" to="user@server" from="me@server"> │
│    <body>Hello!</body>                                   │
│  </message>                                              │
└──────────────────────────────────────────────────────────┘

┌──────────────────────────────────────────────────────────┐
│                         IQ                                │
│  用途: 请求-响应模式（Info/Query）                         │
│  类型: get、set、result、error                            │
│  场景: Roster 获取、MAM 查询、VCard 获取                   │
│                                                          │
│  <iq type="get" id="123">                                │
│    <query xmlns="jabber:iq:roster"/>                     │
│  </iq>                                                   │
└──────────────────────────────────────────────────────────┘

┌──────────────────────────────────────────────────────────┐
│                      PRESENCE                             │
│  用途: 在线状态广播                                        │
│  场景: 上线/离线、进出群、状态变化                          │
│                                                          │
│  <presence from="user@server">                           │
│    <show>away</show>                                     │
│    <status>Be right back</status>                        │
│  </presence>                                             │
└──────────────────────────────────────────────────────────┘
```

### 4.3 支持的 XEP 标准

| XEP | 名称 | 用途 |
|-----|------|------|
| XEP-0045 | Multi-User Chat | 群聊功能 |
| XEP-0059 | Result Set Management | 分页查询 |
| XEP-0184 | Message Delivery Receipts | 送达回执 |
| XEP-0199 | XMPP Ping | 心跳检测 |
| XEP-0280 | Message Carbons | 多设备同步 |
| XEP-0308 | Last Message Correction | 消息编辑 |
| XEP-0313 | Message Archive Management | 历史消息 |
| XEP-0333 | Chat Markers | 已读标记 |
| XEP-0359 | Unique and Stable Stanza IDs | 消息唯一标识 |
| XEP-0424 | Message Retraction | 消息撤回 |
| XEP-0461 | Message Replies | 消息回复 |

---

## 5. 数据流

### 5.1 发送消息流程

```
┌─────────────────────────────────────────────────────────────────┐
│ 1. UI 层                                                        │
│    User taps "Send" → MessagesProvider.sendMessage()            │
└────────────────────────────────┬────────────────────────────────┘
                                 ▼
┌─────────────────────────────────────────────────────────────────┐
│ 2. Domain 层                                                    │
│    SendMessageUseCase.execute()                                 │
│    - 验证消息内容                                                │
│    - 调用 MessageRepository                                     │
└────────────────────────────────┬────────────────────────────────┘
                                 ▼
┌─────────────────────────────────────────────────────────────────┐
│ 3. Data 层                                                      │
│    SendCoordinator.sendMessage()                                │
│    ┌─────────────────────────────────────────────────────────┐  │
│    │ a. 保存消息到本地数据库（status = sending）              │  │
│    │ b. 上传媒体附件（如有）                                  │  │
│    │ c. 构建 XMPP Stanza                                     │  │
│    │ d. 发送到服务器                                          │  │
│    │ e. 更新消息状态（status = sent）                         │  │
│    │ f. 更新会话 lastMessage                                  │  │
│    └─────────────────────────────────────────────────────────┘  │
└────────────────────────────────┬────────────────────────────────┘
                                 ▼
┌─────────────────────────────────────────────────────────────────┐
│ 4. Infrastructure 层                                            │
│    XmppConnection.sendStanza()                                  │
│    - 序列化为 XML                                               │
│    - 通过 TCP/WebSocket 发送                                    │
└─────────────────────────────────────────────────────────────────┘
```

### 5.2 接收消息流程

```
┌─────────────────────────────────────────────────────────────────┐
│ 1. Infrastructure 层                                            │
│    XmppConnection 收到 XML 数据                                  │
│    - 解析为 whixp Stanza 对象                                    │
└────────────────────────────────┬────────────────────────────────┘
                                 ▼
┌─────────────────────────────────────────────────────────────────┐
│ 2. Protocol 层                                                  │
│    MessageReceiver.onStanza()                                   │
│    ┌─────────────────────────────────────────────────────────┐  │
│    │ a. MessageParser 解析 Stanza → ParsedMessage            │  │
│    │ b. MessageProcessor 处理业务逻辑                         │  │
│    │ c. 生成 PersistenceAction（保存消息、更新会话）           │  │
│    └─────────────────────────────────────────────────────────┘  │
└────────────────────────────────┬────────────────────────────────┘
                                 ▼
┌─────────────────────────────────────────────────────────────────┐
│ 3. Infrastructure 层                                            │
│    PersistenceQueue.enqueue()                                   │
│    - 串行执行数据库操作                                          │
│    - 确保操作顺序一致                                           │
└────────────────────────────────┬────────────────────────────────┘
                                 ▼
┌─────────────────────────────────────────────────────────────────┐
│ 4. Presentation 层                                              │
│    EventBus.emit(NewMessageEvent)                               │
│    - Provider 监听事件                                          │
│    - 触发 UI 刷新                                               │
└─────────────────────────────────────────────────────────────────┘
```

### 5.3 数据同步流程

```
┌─────────────────────────────────────────────────────────────────┐
│                    LOGIN / RECONNECT                             │
└────────────────────────────────┬────────────────────────────────┘
                                 ▼
┌─────────────────────────────────────────────────────────────────┐
│               DataSyncOrchestrator.startSync()                   │
│                                                                  │
│  ┌──────────────────────────────────────────────────────────┐   │
│  │ Phase 1: Roster 同步                                      │   │
│  │ - 获取联系人列表                                          │   │
│  │ - 更新本地 Roster 表                                      │   │
│  └──────────────────────────────────────────────────────────┘   │
│                          ↓                                       │
│  ┌──────────────────────────────────────────────────────────┐   │
│  │ Phase 2: Bookmarks 同步                                   │   │
│  │ - 获取群组书签列表                                        │   │
│  │ - 自动加入群聊                                           │   │
│  └──────────────────────────────────────────────────────────┘   │
│                          ↓                                       │
│  ┌──────────────────────────────────────────────────────────┐   │
│  │ Phase 3: MAM 历史消息同步                                 │   │
│  │ - 检测离线期间的新消息                                    │   │
│  │ - 批量拉取历史消息                                        │   │
│  │ - 去重（stanzaId）                                        │   │
│  └──────────────────────────────────────────────────────────┘   │
│                          ↓                                       │
│  ┌──────────────────────────────────────────────────────────┐   │
│  │ Phase 4: 用户信息同步                                     │   │
│  │ - 拉取用户头像、昵称                                      │   │
│  │ - 更新本地缓存                                           │   │
│  └──────────────────────────────────────────────────────────┘   │
└─────────────────────────────────────────────────────────────────┘
```

---

## 6. 关键配置参数

### 6.1 连接与心跳

| 参数 | 默认值 | 说明 |
|-----|-------|------|
| `maxReconnectAttempts` | 10 | 最大重连次数 |
| `reconnectBaseDelaySec` | 2 | 重连基础延迟（秒） |
| `connectionTimeoutSec` | 30 | 连接超时（秒） |
| `pingMinIntervalSec` | 30 | UI 活跃时心跳间隔 |
| `pingMaxIntervalSec` | 300 | 后台空闲时心跳间隔 |
| `pingTimeoutSec` | 30 | 心跳响应超时 |

### 6.2 同步与限流

| 参数 | 默认值 | 说明 |
|-----|-------|------|
| `mamCatchupDays` | 3 | MAM 追赶天数上限 |
| `mamCatchupMaxMessages` | 750 | MAM 追赶消息数上限 |
| `mamBatchConcurrency` | 3 | MAM 并发批次数 |
| `defaultMessageLoadLimit` | 50 | 默认消息加载数量 |

### 6.3 消息与重试

| 参数 | 默认值 | 说明 |
|-----|-------|------|
| `maxMessageRetryCount` | 3 | 消息重试次数 |
| `messageRetryExpireHours` | 24 | 重试过期时间（小时） |
| `retractTimeout` | 2分钟 | 消息撤回时限 |
| `persistenceQueueMaxSize` | 100 | 持久化队列上限 |

---

## 7. 目录导航

### 7.1 快速定位

| 需求 | 位置 |
|-----|------|
| 修改配置参数 | `core/config/im_config.dart` |
| 添加新实体 | `domain/entities/` |
| 添加新 UseCase | `domain/usecases/` |
| 处理新 Stanza 类型 | `data/protocol/parsers/` + `processors/` |
| 添加发送器 | `data/features/messaging/senders/` |
| 添加新页面 | `presentation/pages/` |
| 添加新 Provider | `presentation/providers/` |

### 7.2 关键文件

| 文件 | 说明 |
|-----|------|
| `core/config/im_config.dart` | 所有可配置参数 |
| `core/utils/jid_helper.dart` | JID 处理工具 |
| `domain/entities/im_message.dart` | 消息实体 |
| `domain/entities/conversation.dart` | 会话实体 |
| `data/module/im_module_manager.dart` | 模块生命周期 |
| `data/module/send_coordinator.dart` | 发送协调 |
| `data/infrastructure/xmpp/xmpp_connection.dart` | XMPP 连接 |
| `data/infrastructure/storage/persistence_queue.dart` | 持久化队列 |

---

## 8. 开发指南

### 8.1 添加新功能的步骤

1. **Domain 层**
   - 定义 Entity（如需要）
   - 定义 Repository 接口
   - 实现 UseCase

2. **Data 层**
   - 实现 Repository
   - 添加 DAO 方法（如需要）
   - 处理协议层（如涉及新 Stanza）

3. **Presentation 层**
   - 创建 Provider
   - 实现 Page/Widget

### 8.2 常见模式

**Provider 依赖注入**:
```dart
final myUseCaseProvider = Provider<MyUseCase>((ref) {
  return MyUseCase(
    repository: ref.watch(myRepositoryProvider),
  );
});
```

**UseCase 模式**:
```dart
class SendMessageUseCase {
  final MessageRepository _messageRepository;

  Future<Result<void>> execute(SendMessageRequest request) async {
    // 1. 验证
    // 2. 执行
    // 3. 返回结果
  }
}
```

**事件通知**:
```dart
// 发送事件
eventBus.emit(NewMessageEvent(message));

// 监听事件
eventBus.on<NewMessageEvent>((event) {
  // 处理新消息
});
```

---

## 9. 相关文档

| 文档 | 说明 |
|-----|------|
| `JID_CONVENTION.md` | JID 命名和处理规范 |
| `MESSAGE_OPERATION_DESIGN.md` | 消息操作设计（发送、编辑、撤回） |
| `IM_DEBUG_TOOLS.md` | 调试工具使用指南 |

---

## 10. FAQ

### Q1: 为什么使用 XMPP 而不是自研协议？
XMPP 是成熟的即时通讯标准，有丰富的 XEP 扩展支持离线消息、群聊、已读回执等功能，减少重复造轮子。

### Q2: 为什么本地数据库是唯一数据源？
Offline First 设计：用户打开 App 时立即显示缓存数据，后台同步新数据。避免网络延迟导致白屏。

### Q3: PersistenceQueue 的作用是什么？
串行化数据库操作，避免并发写入导致的数据不一致。特别是消息接收时，需要保证消息和会话更新的顺序。

### Q4: 如何处理离线消息？
通过 MAM (XEP-0313) 协议从服务器拉取离线期间的历史消息，使用 stanzaId 去重避免重复入库。

### Q5: 如何追踪消息发送状态？
消息有 `status` 字段：`sending` → `sent` → `delivered` → `read`，通过送达回执 (XEP-0184) 和已读标记 (XEP-0333) 更新。

---

**最后更新**: 2026-01-11
