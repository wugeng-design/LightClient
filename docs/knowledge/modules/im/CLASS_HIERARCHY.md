# IM 模块架构图谱

> 更新时间: 2025-12-23
> 用途: 确保代码放置正确，避免架构混乱

## 版本说明

| 版本类型 | 当前值 | 说明 |
|---------|--------|------|
| 模块目录 | `im_v2/` | Clean Architecture 重构版本 |
| 数据库 Schema | v14 | Drift 迁移版本（见 app_database.dart） |

## 相关规范文档

- [JID 命名与处理规范](./JID_CONVENTION.md) - JID 必须小写化存储，禁止使用模糊命名
- [IM 架构详解](./IM_ARCHITECTURE.md) - 完整架构说明
- [已归档设计文档](./ARCHIVED_DESIGNS.md) - MAM/媒体上传/搜索等设计

## 数据表重构记录

**用户信息表重构**（Schema v7 引入，当前 v14）：
- `ImUserCache` - 用户详情缓存（nickname, avatar, gender）
- `ImRoster` - XMPP 好友关系（subscription, rosterGroups）
- `Contacts` (废弃) - 已合并到上述两表
- `ImUserProfiles` (废弃) - 已合并到 ImUserCache

**迁移策略**：渐进式迁移，新旧表并存，双写兼容

---

## 1. 架构概览

```
┌─────────────────────────────────────────────────────────────┐
│                    PRESENTATION 层                          │
│  Pages, Widgets, Providers, UI Mappers, Theme              │
│  职责: UI 渲染、状态管理、用户交互                           │
└─────────────────────────────────────────────────────────────┘
                              │ 依赖
                              ▼
┌─────────────────────────────────────────────────────────────┐
│                      DOMAIN 层                              │
│  Entities, Repository接口, UseCases, Events                │
│  职责: 业务逻辑、数据契约、领域事件                          │
└─────────────────────────────────────────────────────────────┘
                              │ 依赖
                              ▼
┌─────────────────────────────────────────────────────────────┐
│                       DATA 层                               │
│  Repository实现, DataSource, DAO, Parser, Mapper, Model    │
│  职责: 数据访问、持久化、网络通信、格式转换                   │
└─────────────────────────────────────────────────────────────┘
                              │ 依赖
                              ▼
┌─────────────────────────────────────────────────────────────┐
│                       CORE 层                               │
│  Config, Helpers, Constants, Metrics                       │
│  职责: 纯工具函数、配置管理、无业务逻辑                       │
└─────────────────────────────────────────────────────────────┘
```

**依赖规则**: 上层可依赖下层，下层禁止依赖上层

---

## 2. CORE 层 (7 文件)

| 类名 | 职责 | 位置 |
|------|------|------|
| `ImConfig` | IM 模块统一配置（xmppDomain, 超时等） | `core/im_config.dart` |
| `JidHelper` | JID 解析和构建（纯静态方法） | `core/jid_helper.dart` |
| `MessageIdGenerator` | UUID 消息 ID 生成 | `core/message_id_generator.dart` |
| `TimestampHelper` | 时间戳转换工具 | `core/timestamp_helper.dart` |
| `EventBus` | 全局事件总线 | `core/event_bus.dart` |
| `EventKeys` | 事件常量定义 | `core/event_keys.dart` |
| `ImMetrics` | 性能统计收集 | `core/im_metrics.dart` |

### 放置规则
- ✅ 纯函数、无状态
- ✅ 不依赖任何业务类
- ✅ 可被所有层使用
- ❌ 不包含 Repository、UseCase、Provider

---

## 3. DOMAIN 层

### 3.1 Entities (8 文件)

| 类名 | 职责 | 位置 |
|------|------|------|
| `ImMessage` | 消息实体（核心业务对象） | `domain/entities/im_message.dart` |
| `Conversation` | 会话实体 | `domain/entities/conversation.dart` |
| `ContactInfo` | 联系人信息 | `domain/entities/contact_info.dart` |
| `ImPresence` | 在线状态 | `domain/entities/im_presence.dart` |
| `ChatState` | 聊天状态枚举（typing 等） | `domain/entities/chat_state.dart` |
| `MessageStatus` | 消息状态枚举 | `domain/entities/message_enums.dart` |
| `MessageMediaInfo` | 媒体附件信息 | `domain/entities/message_media_info.dart` |
| `MessageReplyInfo` | 回复引用信息 | `domain/entities/message_reply_info.dart` |

### 3.2 Repository 接口 (4 文件)

| 接口名 | 职责 | 位置 |
|--------|------|------|
| `MessagingRepository` | 消息发送契约 | `domain/repositories/messaging_repository.dart` |
| `ConversationRepository` | 会话管理契约 | `domain/repositories/conversation_repository.dart` |
| `ContactRepository` | 联系人管理契约 | `domain/repositories/contact_repository.dart` |
| `UserInfoRepository` | 用户信息契约（已废弃） | `domain/repositories/user_info_repository.dart` |

### 3.3 UseCases (5 文件)

| 类名 | 职责 | 依赖 |
|------|------|------|
| `SendMessageUseCase` | 发送消息业务流程 | MessagingRepository |
| `GetConversationMessagesUseCase` | 获取会话消息 | MessagesDao |
| `MarkMessageAsReadUseCase` | 标记消息已读 | MessagesDao |
| `GetContactInfoUseCase` | 获取联系人信息（JID→User） | UserRepository(Shared) |
| `ConnectUseCase` | XMPP 连接管理 | XmppConnection |

### 3.4 Events (11 文件)

| 事件族 | 包含事件 |
|--------|---------|
| `ConnectionEvent` | Connected, Disconnected, Reconnecting, Error |
| `MessageEvent` | Received, Sent, Delivered, Read, Failed |
| `PresenceEvent` | Online, Offline, Away, DND |
| `ConversationEvent` | Created, Updated, Deleted |
| `ContactEvent` | Added, Removed, Updated |
| `GroupEvent` | Created, Joined, Left, MemberChanged |

### 放置规则
- ✅ Entity: 纯数据类，可包含简单计算属性
- ✅ Repository 接口: 只定义方法签名，不实现
- ✅ UseCase: 协调多个 Repository，包含业务逻辑
- ✅ Event: 不可变数据类，用于层间通信
- ❌ 不包含 UI 代码、Provider、具体实现

---

## 4. DATA 层

### 4.1 Repository 实现 (4 文件)

| 类名 | 实现接口 | 依赖 |
|------|---------|------|
| `MessagingRepositoryImpl` | MessagingRepository | XmppConnection, MessagesDao |
| `ConversationRepositoryImpl` | ConversationRepository | ConversationsDao, ContactRepository |
| `ContactRepositoryImpl` | ContactRepository | ContactsDao, GetContactInfoUseCase |
| `UserInfoRepositoryImpl` | UserInfoRepository | UserInfoRemoteDataSource |

### 4.2 Database (Drift)

| 类名 | 职责 | 位置 | 状态 |
|------|------|------|------|
| `AppDatabase` | 数据库主类（单例，Schema v14） | `data/database/app_database.dart` | ✅ |
| `Messages` | 消息表定义 | `data/database/tables.dart` | ✅ |
| `Conversations` | 会话表定义 | `data/database/tables.dart` | ✅ |
| `Groups` | 群组表定义 | `data/database/tables.dart` | ✅ |
| `GroupMembers` | 群成员表定义 | `data/database/tables.dart` | ✅ |
| `ImUserCache` | 用户详情缓存（nickname, avatar, gender） | `data/database/tables.dart` | ✅ |
| `ImRoster` | XMPP 好友关系（subscription, rosterGroups） | `data/database/tables.dart` | ✅ |
| `Contacts` | JID-UID 映射 | `data/database/tables.dart` | ⚠️ @Deprecated |
| `ImUserProfiles` | 用户详情（旧） | `data/database/tables.dart` | ⚠️ @Deprecated |

#### 用户表重构说明

```
旧架构:
┌─────────────┐    ┌─────────────────┐
│  Contacts   │    │  ImUserProfiles │
│ - bareJid   │    │ - bareJid       │
│ - uid       │    │ - uid           │
│ - subscrip. │    │ - nickname      │  ← 字段重叠、职责不清
│ - groups    │    │ - avatar        │
└─────────────┘    │ - subscrip.     │
                   │ - groups        │
                   └─────────────────┘

当前架构:
┌─────────────┐    ┌─────────────┐
│ ImUserCache │    │  ImRoster   │
│ - bareJid   │    │ - bareJid   │
│ - uid       │    │ - uid       │
│ - nickname  │    │ - subscrip. │  ← 职责分离
│ - avatar    │    │ - groups    │
│ - gender    │    └─────────────┘
└─────────────┘
   用户详情          XMPP 关系
```

### 4.3 DAOs (6+ 文件)

| 类名 | 职责 | 关键方法 | 状态 |
|------|------|---------|------|
| `MessagesDao` | 消息 CRUD | insert, update, delete, watchByConversation | ✅ |
| `ConversationsDao` | 会话 CRUD | upsert, watchAll, updateLastMessage | ✅ |
| `GroupsDao` | 群组 CRUD | insert, getMembers | ✅ |
| `ImUserCacheDao` | 用户详情缓存 | upsert, batchUpsert, getByBareJid, getByUid | ✅ 推荐 |
| `ImRosterDao` | XMPP 好友关系 | getBothSubscribed, getPendingRequests, getByGroup | ✅ 推荐 |
| `ContactsDao` | JID-UID 映射（旧） | batchUpsert, getByJid | ⚠️ @Deprecated |
| `ImUserProfilesDao` | 用户详情（旧） | batchUpsert, getByBareJid | ⚠️ @Deprecated |

### 4.4 DataSource (2 文件)

| 类名 | 职责 |
|------|------|
| `XmppConnection` | XMPP 连接管理（Native/Web 双平台） |
| `UserInfoRemoteDataSource` | 远程用户信息 API |

### 4.5 Parser (5 文件)

| 类名 | 职责 |
|------|------|
| `StanzaParser` | XMPP Stanza 解析基类 |
| `MessageParser` | Message Stanza 解析 |
| `IqParser` | IQ Stanza 解析 |
| `PresenceParser` | Presence Stanza 解析 |
| `XmlUtils` | XML 工具函数 |

### 4.6 Processor (5 文件)

| 类名 | 职责 |
|------|------|
| `StanzaProcessor` | 处理基类（策略模式） |
| `MessageProcessor` | 消息处理 → PersistenceAction |
| `IqProcessor` | IQ 处理 |
| `PresenceProcessor` | 在线状态处理 |
| `ProcessorRegistry` | 处理器工厂 |

### 4.7 Mapper (2 文件)

| 类名 | 转换方向 |
|------|---------|
| `ContactMapper` | ContactInfo ↔ Contact (Drift) |
| `ConversationMapper` | Conversation ↔ ConversationRow (Drift) |

### 4.8 其他

| 类名 | 职责 |
|------|------|
| `MessageSerializer` | Domain Entity → XMPP XML |
| `InboundPipeline` | 入站消息处理流程 |
| `OutboundPipeline` | 出站消息处理流程 |
| `PersistenceQueue` | 消息发送可靠性队列 |
| `PresenceCache` | 在线状态内存缓存 |

### 放置规则
- ✅ Repository 实现: 依赖注入 DataSource/DAO
- ✅ DAO: 只做数据库操作，不含业务逻辑
- ✅ Parser: XML → 中间数据结构
- ✅ Processor: 中间数据 → Domain Entity + Action
- ✅ Mapper: Domain ↔ Data 转换
- ❌ 不包含 UI 代码、Provider

---

## 5. PRESENTATION 层

### 5.1 Providers

#### 基础 Provider (conversation_provider.dart)

| Provider | 类型 | 职责 | 状态 |
|----------|------|------|------|
| `imConfigProvider` | Provider<ImConfig> | 提供 IM 配置 | ✅ |
| `appDatabaseProvider` | Provider<AppDatabase?> | 数据库单例（可空） | ✅ |
| `appDatabaseRequiredProvider` | Provider<AppDatabase> | 数据库单例（非空） | ✅ |
| `conversationsDaoProvider` | Provider<ConversationsDao> | 会话 DAO | ✅ |
| `contactsDaoProvider` | Provider<ContactsDao> | 联系人 DAO | ⚠️ @deprecated |
| `imUserProfilesDaoProvider` | Provider<ImUserProfilesDao> | 用户信息 DAO | ⚠️ @deprecated |
| `imUserCacheDaoProvider` | Provider<ImUserCacheDao> | 用户缓存 DAO | ✅ 推荐 |
| `imRosterDaoProvider` | Provider<ImRosterDao> | 好友关系 DAO | ✅ 推荐 |
| `currentUserJidProvider` | Provider<String> | 当前用户 JID | ✅ |
| `getContactInfoUseCaseProvider` | Provider<GetContactInfoUseCase> | 联系人获取 | ✅ |
| `contactRepositoryProvider` | Provider<ContactRepository> | 联系人仓库 | ✅ |
| `conversationRepositoryProvider` | Provider<ConversationRepository> | 会话仓库 | ✅ |

**推荐使用**:
- `imUserCacheDaoProvider`: 替代 `imUserProfilesDaoProvider`，仅存储用户详情
- `imRosterDaoProvider`: 替代 `contactsDaoProvider` 的关系部分，管理 XMPP 好友关系
- 旧 Provider 保留兼容，新代码应使用推荐的 Provider

#### 状态 Provider

| Provider | 类型 | 职责 |
|----------|------|------|
| `conversationProvider` | StreamProvider | 会话列表（响应式） |
| `conversationMessagesProvider` | StreamProvider.family | 会话消息（按 ID） |
| `currentConversationProvider` | StateProvider | 当前选中会话 |

#### UseCase Provider (usecase_providers.dart)

| Provider | 类型 | 职责 |
|----------|------|------|
| `sendMessageUseCaseProvider` | Provider | 发送消息用例 |
| `messageActionsProvider` | Provider | 消息操作封装 |

#### 用户信息 Provider (group_members_provider.dart)

| Provider | 类型 | 职责 | 状态 |
|----------|------|------|------|
| `userProfileByJidProvider` | FutureProvider.family | 用户信息（旧表） | ⚠️ @deprecated |
| `cachedUserProfileProvider` | Provider.family | 用户信息同步版（旧表） | ⚠️ @deprecated |
| `userCacheByJidProvider` | FutureProvider.family | 用户缓存（新表） | ✅ 推荐 |
| `cachedUserCacheProvider` | Provider.family | 用户缓存同步版（新表） | ✅ 推荐 |

**推荐使用**:
- 新代码使用 `userCacheByJidProvider` / `cachedUserCacheProvider`
- 返回 `ImUserCacheData`（仅含 nickname, avatar, gender）

#### 订阅状态 Provider (subscription_provider.dart)

| Provider | 类型 | 职责 | 状态 |
|----------|------|------|------|
| `contactSubscriptionProvider` | FutureProvider.family | 订阅状态（旧表） | ⚠️ @deprecated |
| `rosterSubscriptionProvider` | FutureProvider.family | 订阅状态（新表） | ✅ 推荐 |
| `rosterSubscriptionStreamProvider` | StreamProvider.family | 订阅状态流（新表） | ✅ 推荐 |

**推荐使用**:
- 新代码使用 `rosterSubscriptionProvider` / `rosterSubscriptionStreamProvider`
- 从 `ImRoster` 表获取 XMPP 订阅关系

### 5.2 Pages (3 主要页面)

| 页面 | 职责 | 依赖 Provider |
|------|------|--------------|
| `ConversationListPage` | 会话列表展示 | conversationProvider |
| `ChatDetailPage` | 聊天详情 | conversationMessagesProvider, currentUserJidProvider |
| `ImDebugPageV2` | 调试工具 | 多个 Provider |

### 5.3 Widgets

#### 基础组件 (widgets/base/)

| 组件 | 职责 | 属性 |
|------|------|------|
| `ImAvatar` | 头像显示 | userId, name, avatarUrl, size, showOnlineStatus |
| `ImBadge` | 未读角标 | count, showDot |
| `ImTimeLabel` | 时间显示 | time（自动格式化） |

#### 业务组件 (widgets/business/)

| 组件 | 职责 |
|------|------|
| `ConversationTile` | 会话列表项 |
| `MessageBubble` | 消息气泡 |
| `MessageInputArea` | 消息输入框 |
| `ChatStateWidgets` | 空状态/错误状态/滚动按钮 |

### 5.4 UI Utils (utils/)

| 类名 | 职责 |
|------|------|
| `TimeFormatter` | 时间格式化（今天/昨天/星期） |
| `DateSeparatorHelper` | 日期分隔符插入 |

### 5.5 Mappers (mappers/)

| 类名 | 职责 |
|------|------|
| `MessageMapper` | ImMessage → flutter_chat_core.Message |

### 5.6 Theme (theme/)

| 类名 | 职责 |
|------|------|
| `ImDesignTokens` | 颜色、尺寸、字体、间距常量 |
| `ImColorScheme` | 主题颜色方案 |

### 放置规则
- ✅ Provider: 状态管理、依赖注入、数据获取
- ✅ Page: 页面级 UI，组合 Widget
- ✅ Widget: 可复用 UI 组件
- ✅ UI Mapper: Domain Entity → UI 展示格式
- ✅ Utils: UI 层专用工具（时间格式化等）
- ❌ 不包含业务逻辑、数据库操作、网络请求

---

## 6. 快速判断表

| 功能需求 | 应放位置 | 理由 |
|---------|---------|------|
| JID 解析/构建 | Core/JidHelper | 纯工具，无业务 |
| xmppDomain 配置 | Core/ImConfig | 配置管理 |
| 当前用户 JID | Presentation/currentUserJidProvider | 依赖 AuthState |
| 消息实体定义 | Domain/entities | 业务核心对象 |
| 发送消息逻辑 | Domain/SendMessageUseCase | 业务流程 |
| 消息持久化 | Data/MessagesDao | 数据库操作 |
| XMPP 通信 | Data/XmppConnection | 网络层 |
| 消息列表 UI | Presentation/ChatDetailPage | UI 展示 |
| 时间格式化（UI 用） | Presentation/TimeFormatter | UI 工具 |
| 消息 → chat_core.Message | Presentation/MessageMapper | UI 转换 |

---

## 7. 常见错误

### ❌ 错误 1: 在页面中实现工具逻辑

```dart
// 错误：chat_detail_page.dart
String get _currentUserJid {
  final uid = authState.user?.id ?? 0;
  const xmppDomain = 'xmpp.server.com';  // 硬编码！
  return '$uid@$xmppDomain';
}
```

```dart
// 正确：使用 Provider
final currentUserJid = ref.watch(currentUserJidProvider);
```

### ❌ 错误 2: Domain 层依赖 Presentation

```dart
// 错误：domain/usecases/xxx_usecase.dart
import '../../../presentation/providers/xxx_provider.dart';  // 禁止！
```

### ❌ 错误 3: Widget 直接访问数据库

```dart
// 错误：widgets/xxx_widget.dart
final db = AppDatabase();  // 禁止！
final messages = await db.messagesDao.getAll();
```

```dart
// 正确：通过 Provider
final messages = ref.watch(conversationMessagesProvider(conversationId));
```

### ❌ 错误 4: UseCase 做 UI 相关事情

```dart
// 错误：domain/usecases/xxx_usecase.dart
showDialog(context, ...);  // 禁止！
```

---

## 8. 检查清单

### 新增文件时

- [ ] 确定功能属于哪一层
- [ ] 检查依赖方向是否正确
- [ ] 文件放在正确的目录
- [ ] 类名遵循命名规范

### 代码审查时

- [ ] Core 层无业务逻辑
- [ ] Domain 层无 UI/数据库代码
- [ ] Data 层无 Provider/Widget
- [ ] Presentation 层无直接数据库访问
- [ ] 配置集中在 ImConfig
- [ ] 工具函数放在 Core 或对应层的 utils

---

## 9. 目录结构总览

```
lib/features/im_v2/
├── core/                          # 工具层
│   ├── im_config.dart            # 统一配置 ⭐
│   ├── jid_helper.dart           # JID 工具 ⭐
│   ├── message_id_generator.dart
│   ├── timestamp_helper.dart
│   ├── event_bus.dart
│   ├── event_keys.dart
│   └── im_metrics.dart
│
├── domain/                        # 业务逻辑层
│   ├── entities/                 # 实体
│   │   ├── im_message.dart       # 消息实体 ⭐
│   │   ├── conversation.dart
│   │   ├── contact_info.dart
│   │   └── ...
│   ├── repositories/             # 接口
│   │   ├── messaging_repository.dart
│   │   └── ...
│   ├── usecases/                 # 用例
│   │   ├── send_message_usecase.dart
│   │   ├── get_contact_info_usecase.dart  ⭐
│   │   └── ...
│   ├── events/                   # 领域事件
│   │   └── ...
│   └── actions/
│       └── persistence_action.dart
│
├── data/                          # 数据访问层
│   ├── database/                 # Drift 数据库
│   │   ├── app_database.dart
│   │   ├── tables.dart
│   │   └── daos/
│   ├── datasources/              # 数据源
│   │   ├── xmpp_connection.dart
│   │   └── user_info_remote_datasource.dart
│   ├── repositories/             # 接口实现
│   │   ├── messaging_repository_impl.dart
│   │   └── ...
│   ├── parsers/                  # XML 解析
│   ├── processors/               # Stanza 处理
│   ├── mappers/                  # 数据转换
│   ├── pipeline/                 # 消息流程
│   └── ...
│
└── presentation/                  # UI 层
    ├── providers/                # 状态管理 ⭐
    │   ├── conversation_provider.dart  # 核心 Provider
    │   ├── messages_provider.dart
    │   └── ...
    ├── pages/                    # 页面
    │   ├── conversation_list_page.dart
    │   ├── chat_detail_page.dart
    │   └── ...
    ├── widgets/                  # 组件
    │   ├── base/                # 基础组件
    │   └── business/            # 业务组件
    ├── mappers/                  # UI 转换
    │   └── message_mapper.dart   # ⭐ UI 层专用
    ├── utils/                    # UI 工具
    │   ├── time_formatter.dart
    │   └── date_separator_helper.dart
    └── theme/                    # 主题
        └── im_design_tokens.dart
```

---

**记住**:
- **配置** → `ImConfig`
- **JID 转换** → `JidHelper` + `currentUserJidProvider`
- **用户信息** → `GetContactInfoUseCase` (IM) / `authProvider` (当前用户)
- **UI 格式化** → `presentation/utils/` 或 `presentation/mappers/`
