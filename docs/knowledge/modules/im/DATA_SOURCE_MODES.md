# IM 数据源模式指南

> 本文档详细说明 IM 模块的三种数据源模式，帮助开发者理解不同模式下的数据来源和处理逻辑。

## 目录

1. [概述](#1-概述)
2. [模式 1: 纯 XMPP (xmpp)](#2-模式-1-纯-xmpp-xmpp)
3. [模式 2: ClassId + XMPP (hybridClassId)](#3-模式-2-classid--xmpp-hybridclassid)
4. [模式 3: 全 API 增量 (apiIncremental)](#4-模式-3-全-api-增量-apiincremental)
5. [数据流对比](#5-数据流对比)
6. [数据表使用对比](#6-数据表使用对比)
7. [切换模式](#7-切换模式)
8. [开发建议](#8-开发建议)

---

## 1. 概述

IM 模块支持三种数据源模式，用于适应不同的业务场景和渐进式迁移：

| 模式 | Key | 描述 | 当前状态 |
|------|-----|------|---------|
| 纯 XMPP | `xmpp` | 完全基于 XMPP 协议 | 降级方案（未维护） |
| ClassId + XMPP | `hybrid` | 班级群通过 API 获取成员 | 旧默认模式 |
| 全 API 增量 | `api` | API 初始列表 + XMPP 实时更新 | **当前默认** ✅ 已完整实现 |

### 1.1 设计目标

- **运行时可切换**：Debug 模式下支持切换数据源对比验证
- **渐进式迁移**：从纯 XMPP 逐步迁移到全 API 模式
- **降级能力**：API 不可用时可降级到纯 XMPP 模式

### 1.2 核心文件

```
lib/features/im_v2/data/features/conversations/datasources/
├── data_source_mode.dart              # 模式枚举定义
├── conversation_list_data_source.dart # 抽象接口
├── xmpp_conversation_list_source.dart # 模式 1 实现
├── hybrid_conversation_list_source.dart # 模式 2 实现
├── api_conversation_list_source.dart  # 模式 3 实现
└── conversation_list_data_source_provider.dart # Provider
```

---

## 2. 模式 1: 纯 XMPP (xmpp)

### 2.1 数据来源

```
┌─────────────────────────────────────────────────────────────┐
│                      纯 XMPP 模式                            │
├─────────────────────────────────────────────────────────────┤
│                                                             │
│  会话列表                                                    │
│  ┌─────────┐     ┌─────────────┐     ┌─────────────┐       │
│  │  XMPP   │────→│  Bookmarks  │────→│ Conversations│       │
│  │ Server  │     │   同步      │     │    表       │       │
│  └─────────┘     └─────────────┘     └─────────────┘       │
│                                                             │
│  群成员                                                      │
│  ┌─────────┐     ┌─────────────┐     ┌─────────────┐       │
│  │  XMPP   │────→│  Presence/  │────→│ GroupMembers│       │
│  │ Server  │     │   Disco     │     │    表       │       │
│  └─────────┘     └─────────────┘     └─────────────┘       │
│                                                             │
│  用户信息                                                    │
│  ┌─────────┐     ┌─────────────┐     ┌─────────────┐       │
│  │  XMPP   │────→│   VCard     │────→│   VCards    │       │
│  │ Server  │     │   协议      │     │    表       │       │
│  └─────────┘     └─────────────┘     └─────────────┘       │
│                                                             │
└─────────────────────────────────────────────────────────────┘
```

### 2.2 数据表

| 数据类型 | 表名 | 来源 |
|---------|------|------|
| 会话列表 | `conversations` | XMPP Bookmarks |
| 群组信息 | `groups` | XMPP Bookmarks |
| 群成员 | `group_members` | XMPP Presence/Disco |
| 用户信息 | `vcards` | XMPP VCard 协议 |
| 联系人 | `rosters` | XMPP Roster 协议 |
| 消息 | `messages` | XMPP MAM |

### 2.3 优缺点

**优点：**
- 不依赖业务 API，纯协议层实现
- 可作为 API 不可用时的降级方案
- 数据一致性由 XMPP 协议保证

**缺点：**
- 无法获取业务扩展字段（classId, communityId, avatar 等）
- 群成员发现依赖 Presence，可能有延迟
- VCard 用户信息不完整（缺少业务头像等）

### 2.4 适用场景

- XMPP 基础功能验证
- 业务 API 不可用时的降级
- 开发调试

---

## 3. 模式 2: ClassId + XMPP (hybridClassId)

### 3.1 数据来源

```
┌─────────────────────────────────────────────────────────────┐
│                   ClassId + XMPP 混合模式                    │
├─────────────────────────────────────────────────────────────┤
│                                                             │
│  会话列表（同模式 1）                                         │
│  ┌─────────┐     ┌─────────────┐     ┌─────────────┐       │
│  │  XMPP   │────→│  Bookmarks  │────→│ Conversations│       │
│  │ Server  │     │   同步      │     │    表       │       │
│  └─────────┘     └─────────────┘     └─────────────┘       │
│                                                             │
│  班级群成员 ⭐                                               │
│  ┌─────────┐     ┌─────────────┐     ┌─────────────┐       │
│  │ 业务API │────→│ /api/class/ │────→│ ApiGroupMem-│       │
│  │ Server  │     │ {id}/members│     │   bers 表   │       │
│  └─────────┘     └─────────────┘     └─────────────┘       │
│                         │                                   │
│                         ↓ classId 映射                      │
│               ┌─────────────────┐                          │
│               │   ApiGroups 表   │                          │
│               │ (classId ↔ jid) │                          │
│               └─────────────────┘                          │
│                                                             │
│  用户信息 ⭐                                                 │
│  ┌─────────┐     ┌─────────────┐     ┌─────────────┐       │
│  │ 业务API │────→│ /api/users/ │────→│  ApiUsers   │       │
│  │ Server  │     │   batch     │     │    表       │       │
│  └─────────┘     └─────────────┘     └─────────────┘       │
│                                                             │
│  实时消息/状态（同模式 1）                                    │
│  ┌─────────┐                        ┌─────────────┐       │
│  │  XMPP   │───────────────────────→│  Messages   │       │
│  │ Server  │                        │    表       │       │
│  └─────────┘                        └─────────────┘       │
│                                                             │
└─────────────────────────────────────────────────────────────┘
```

### 3.2 数据表

| 数据类型 | 表名 | 来源 | 说明 |
|---------|------|------|------|
| 会话列表 | `conversations` | XMPP Bookmarks | 同模式 1 |
| 群组信息 | `groups` | XMPP Bookmarks | 基础信息 |
| 群组业务信息 | `api_groups` | 业务 API | classId 映射 |
| 班级群成员 | `api_group_members` | 业务 API | 包含 uid、角色等 |
| 用户信息 | `api_users` | 业务 API | 业务头像、昵称 |
| VCard 备用 | `vcards` | XMPP VCard | ApiUsers 无数据时回退 |
| 联系人 | `rosters` | XMPP Roster | 同模式 1 |
| 消息 | `messages` | XMPP MAM | 同模式 1 |

### 3.3 classId 映射机制

```dart
// ClassSyncManager 负责班级发现和 classId 映射
// 流程：
// 1. API 获取班级列表 → 获得 classId 和 classBareJid
// 2. 存储到 ApiGroups 表（classId ↔ roomBareJid 映射）
// 3. 群成员同步时通过 classId 调用 API

// ApiGroups 表结构
CREATE TABLE api_groups (
  room_bare_jid TEXT PRIMARY KEY,  -- 群 JID
  class_id INTEGER,                -- 班级 ID（业务标识）
  name TEXT,                       -- 班级名称
  avatar TEXT,                     -- 班级头像
  ...
);
```

### 3.4 用户信息获取优先级

```dart
// ImUserInfoService 获取用户信息的优先级：
// 1. 先查 ApiUsers 表（业务数据，包含头像、昵称等）
// 2. ApiUsers 无数据或过期 → 调用 API 同步
// 3. API 失败 → 回退查 VCards 表
// 4. VCards 也没有 → 显示默认头像和 JID
```

### 3.5 优缺点

**优点：**
- 班级群成员信息完整（uid、角色、业务头像）
- 用户信息更准确（业务头像、昵称）
- 会话列表仍由 XMPP 保证实时性

**缺点：**
- 依赖 classId 映射，非班级群无法获取成员
- API 和 XMPP 数据可能不一致
- 数据分散在多个表

### 3.6 适用场景

- 班级群需要完整成员信息
- 业务头像和昵称展示
- **已不再是默认模式**（2025-01-22 起默认为 apiIncremental）

---

## 4. 模式 3: 全 API 增量 (apiIncremental)

### 4.1 数据来源

```
┌─────────────────────────────────────────────────────────────┐
│                    全 API 增量混合模式                        │
├─────────────────────────────────────────────────────────────┤
│                                                             │
│  初始会话列表 ⭐                                             │
│  ┌─────────┐     ┌─────────────┐     ┌─────────────┐       │
│  │ 业务API │────→│ GET /api/v2/│────→│ Conversations│       │
│  │ Server  │     │im/conversa- │     │    表       │       │
│  │         │     │   tions     │     │            │       │
│  └─────────┘     └─────────────┘     └─────────────┘       │
│                         │                                   │
│                         ↓ 返回完整业务数据                    │
│         ┌───────────────────────────────────────┐          │
│         │ - bareJid, type, name, avatar         │          │
│         │ - communityId, communityName          │          │
│         │ - lastMessage, unreadCount            │          │
│         │ - memberCount, isAdmin, isMuted       │          │
│         └───────────────────────────────────────┘          │
│                                                             │
│  群成员 ⭐                                                   │
│  ┌─────────┐     ┌─────────────┐     ┌─────────────┐       │
│  │ 业务API │────→│ GET /api/v2/│────→│ ApiGroupMem-│       │
│  │ Server  │     │im/conversa- │     │   bers 表   │       │
│  │         │     │tions/:id/   │     │            │       │
│  │         │     │  members    │     │            │       │
│  └─────────┘     └─────────────┘     └─────────────┘       │
│                                                             │
│  实时更新（增量）                                            │
│  ┌─────────┐                        ┌─────────────┐       │
│  │  XMPP   │───────────────────────→│ 更新本地数据 │       │
│  │ Server  │   消息/Presence         │            │       │
│  └─────────┘                        └─────────────┘       │
│       │                                                     │
│       ↓ 发现新群                                            │
│  ┌─────────────────────────────────────────────────────┐   │
│  │ XMPP 发现新群 → 调用 API by-jid 接口补充业务数据       │   │
│  │ GET /api/v2/im/conversations/by-jid/{bareJid}       │   │
│  └─────────────────────────────────────────────────────┘   │
│                                                             │
└─────────────────────────────────────────────────────────────┘
```

### 4.2 数据表

| 数据类型 | 表名 | 来源 | 说明 |
|---------|------|------|------|
| 会话列表 | `conversations` | 业务 API | 包含完整业务字段 |
| 群组业务信息 | `api_groups` | 业务 API | 社区信息等 |
| 群成员 | `api_group_members` | 业务 API | 完整成员信息 |
| 用户信息 | `api_users` | 业务 API | 业务数据 |
| 消息 | `messages` | XMPP MAM | 实时更新 |
| 联系人 | `rosters` | 业务 API + XMPP | 混合 |

### 4.3 社区聚合

```dart
// 模式 3 支持社区聚合显示
// ConversationListItem 可以是：
// - SingleConversationItem: 普通会话
// - CommunityConversationItem: 社区聚合（包含多个群）

abstract class ConversationListItem {
  String get displayName;
  String? get avatar;
  DateTime get lastMessageTimestamp;
  int get unreadCount;
}

class CommunityConversationItem implements ConversationListItem {
  final int communityId;
  final String communityName;
  final List<SingleConversationItem> groups; // 社区下的群
  // 聚合 unreadCount、lastMessageTimestamp 等
}
```

### 4.4 增量更新机制

```dart
// 1. 初始加载：调用 API 获取会话列表
// 2. XMPP 实时更新：
//    - 新消息 → 更新 lastMessage、unreadCount
//    - Presence → 更新在线状态
//    - Bookmarks 变化 → 检查是否有新群
// 3. 新群发现：
//    - XMPP 收到新群消息/Presence
//    - 调用 API by-jid 接口获取业务数据
//    - 合并到会话列表
```

### 4.5 优缺点

**优点：**
- 业务数据完整（社区、权限、扩展字段）
- 支持社区聚合显示
- 服务端统一数据源，一致性更好

**缺点：**
- 首次加载依赖 API 响应
- XMPP 和 API 数据可能短暂不一致
- 实现复杂度更高

### 4.6 实现状态

**✅ 已完整实现**（2025-01-22 起为默认模式）

| 功能 | 状态 | 说明 |
|------|------|------|
| API 会话列表 | ✅ | GET `/api/v2/im/conversations`（分页获取） |
| 单会话查询 | ✅ | GET `/api/v2/im/conversations/by-jid/:jid` |
| 群成员同步 | ✅ | GET `/api/v2/im/conversations/:id/members`（支持增量 version） |
| 社区聚合显示 | ✅ | 解析 `communityList`，支持社区 UI 聚合 |
| 本地数据合并 | ✅ | API 业务数据 + XMPP 实时数据（lastMessage, unreadCount） |
| XMPP 实时更新 | ✅ | 监听 `ConversationRepository` 变化自动合并 |
| 新群发现 | ✅ | `GroupApiSyncTrigger` 监听消息，自动同步未知群 |
| 后台成员同步 | ✅ | 首次加载后自动同步所有群成员 |
| 隐藏会话 | ✅ | 支持隐藏和收到新消息自动恢复 |
| API 失败回退 | ✅ | 失败时从 `ApiGroups` 本地缓存加载 |
| 单聊支持 | ✅ | 从 VCards/ApiUsers 创建单聊 DTO |

### 4.7 适用场景

- **当前生产环境默认模式**
- 社群改造后的目标模式
- 需要社区聚合显示
- 需要更丰富的业务字段

---

## 5. 数据流对比

### 5.1 会话列表获取

| 模式 | 数据来源 | 首次加载 | 实时更新 |
|------|---------|---------|---------|
| xmpp | XMPP Bookmarks | Bookmarks 同步 | Bookmarks 事件 |
| hybridClassId | XMPP Bookmarks | Bookmarks 同步 | Bookmarks 事件 |
| apiIncremental | 业务 API | API 请求 | XMPP 事件增量 |

### 5.2 群成员获取

| 模式 | 数据来源 | 获取方式 | 数据完整度 |
|------|---------|---------|-----------|
| xmpp | XMPP Presence/Disco | Disco items 查询 | 基础（JID、昵称） |
| hybridClassId | 业务 API (班级群) | /api/class/{id}/members | 完整（uid、角色、头像） |
| apiIncremental | 业务 API | /api/v2/im/conversations/:id/members | 完整 |

### 5.3 用户信息获取

| 模式 | 数据来源 | 数据表 | 信息完整度 |
|------|---------|--------|-----------|
| xmpp | XMPP VCard | vcards | 基础 |
| hybridClassId | 业务 API + VCard | api_users > vcards | 完整 |
| apiIncremental | 业务 API | api_users | 完整 |

---

## 6. 数据表使用对比

```
┌─────────────────┬────────┬─────────────┬────────────────┐
│      表名       │  xmpp  │ hybridClass │ apiIncremental │
├─────────────────┼────────┼─────────────┼────────────────┤
│ conversations   │   ✓    │      ✓      │       ✓        │
│ messages        │   ✓    │      ✓      │       ✓        │
│ groups          │   ✓    │      ✓      │       ✓        │
│ rosters         │   ✓    │      ✓      │       ✓        │
│ group_members   │   ✓    │      -      │       -        │
│ vcards          │   ✓    │   备用      │       -        │
├─────────────────┼────────┼─────────────┼────────────────┤
│ api_groups      │   -    │      ✓      │       ✓        │
│ api_group_mem.. │   -    │      ✓      │       ✓        │
│ api_users       │   -    │      ✓      │       ✓        │
└─────────────────┴────────┴─────────────┴────────────────┘

✓ = 主要使用
- = 不使用
备用 = ApiUsers 无数据时回退
```

---

## 7. 切换模式

### 7.1 运行时切换（Debug）

```dart
// 在 Debug 模式下，可以通过 Provider 切换数据源
ref.read(conversationListDataSourceModeProvider.notifier).state =
    DataSourceMode.xmpp;

// 或使用数据源对比页面
// Debug Tools → 数据源对比
```

### 7.2 默认模式配置

```dart
// data_source_mode.dart
static DataSourceMode fromKey(String key) {
  return DataSourceMode.values.firstWhere(
    (m) => m.key == key.toLowerCase(),
    orElse: () => DataSourceMode.apiIncremental, // 默认全 API 增量模式
  );
}

// app_settings.dart
static final imDataSourceMode = ConfigEntry<DataSourceMode>(
  key: keyImDataSourceMode,
  defaultValue: DataSourceMode.apiIncremental, // 默认全 API 增量模式
  parse: DataSourceMode.fromKey,
  serialize: (m) => m.key,
);
```

### 7.3 Provider 实现

```dart
// conversation_list_data_source_provider.dart
final conversationListDataSourceProvider = Provider<ConversationListDataSource>((ref) {
  final mode = ref.watch(conversationListDataSourceModeProvider);

  switch (mode) {
    case DataSourceMode.xmpp:
      return XmppConversationListSource(...);
    case DataSourceMode.hybridClassId:
      return HybridConversationListSource(...);
    case DataSourceMode.apiIncremental:
      return ApiConversationListSource(...);
  }
});
```

---

## 8. 开发建议

### 8.1 新功能开发

1. **首先确认目标模式**：新功能需要支持哪些模式？
2. **抽象接口优先**：通过 `ConversationListDataSource` 接口开发
3. **模式兼容**：确保在所有模式下都能正常工作或优雅降级

### 8.2 数据获取

```dart
// 推荐：通过 DataSource 接口获取数据
final dataSource = ref.watch(conversationListDataSourceProvider);
final conversations = await dataSource.fetchConversations();

// 不推荐：直接访问特定表
final conversations = await conversationsDao.getAll(); // 缺少模式适配
```

### 8.3 测试验证

```dart
// 使用数据源对比工具验证一致性
// Debug Tools → 数据源对比
// 对比三种模式下的：
// - 会话列表数量
// - 群成员数量
// - 用户信息完整度
```

### 8.4 迁移注意事项

- **模式 1 → 模式 2**：需要班级发现和 classId 映射
- **模式 2 → 模式 3**：需要 API 接口支持、社区聚合逻辑
- **降级方案**：API 不可用时自动切换到模式 1

---

## 附录

### A. 环境配置状态汇总

> 更新时间: 2025-01-22

#### IM 配置项默认值

| 配置项 | 默认值 | 状态 | 说明 |
|--------|--------|------|------|
| XMPP 传输协议 | WebSocket | ⚠️ 自动降级 | **whixp 库不支持 WebSocket，运行时自动降级到 TCP** |
| IM 认证方式 | Token | ✅ 已完整实现 | 根据 `AppSettings.currentImAuthMethod` 自动选择密码或 Token |
| 数据源模式 | apiIncremental | ✅ 已完整实现 | 全 API 增量模式已完整实现 |

#### XMPP 传输协议 (XmppTransport)

| 配置层 | 状态 | 说明 |
|--------|------|------|
| `XmppTransport` 枚举 | ✅ | TCP / WebSocket 两种选项 |
| `AppSettings.xmppTransport` | ✅ | 默认 WebSocket |
| 环境切换 UI | ✅ | 可选择 WebSocket |
| `XmppConnectionParams` | ✅ | 支持 WebSocket URL 解析 |
| **whixp 底层库** | ❌ | **不支持 WebSocket，选择 WebSocket 会自动降级到 TCP** |

#### IM 认证方式 (ImAuthMethod)

| 配置层 | 状态 | 说明 |
|--------|------|------|
| `ImAuthMethod` 枚举 | ✅ | password / token 两种选项 |
| `AppSettings.imAuthMethod` | ✅ | 默认 Token |
| 环境切换 UI | ✅ | 可选择 Token |
| Token 获取接口 | ✅ | `getImToken()` API 已实现 |
| Token 刷新处理器 | ✅ | `ImTokenRefreshHandler` 已实现 |
| **im_module_provider.dart** | ✅ | 已根据 `AppSettings.currentImAuthMethod` 自动切换认证方式 |

#### 数据源模式 (DataSourceMode)

| 配置层 | 状态 | 说明 |
|--------|------|------|
| `DataSourceMode` 枚举 | ✅ | hybridClassId / apiIncremental |
| `AppSettings.imDataSourceMode` | ✅ | 默认 apiIncremental |
| 环境切换 UI | ✅ | 可选择数据源模式 |
| `ApiConversationListSource` | ✅ | 全 API 增量模式已完整实现 |
| `HybridConversationListSource` | ✅ | ClassId + XMPP 模式仍可用 |

### B. 相关文档

- [DATABASE_GUIDE.md](./DATABASE_GUIDE.md) - 数据库表结构详解
- [DATA_SYNC_GUIDE.md](./DATA_SYNC_GUIDE.md) - 数据同步流程
- [IM_DEBUG_TOOLS.md](./IM_DEBUG_TOOLS.md) - 数据源对比工具
- [WEBSOCKET_IMPLEMENTATION_PLAN.md](../../vendor/whixp/WEBSOCKET_IMPLEMENTATION_PLAN.md) - WebSocket 实现计划

### C. API 接口

| 接口 | 用途 | 模式 |
|------|------|------|
| `GET /api/classes` | 班级列表 | hybridClassId |
| `GET /api/class/{id}/members` | 班级成员 | hybridClassId |
| `POST /api/users/batch` | 批量用户信息 | hybridClassId |
| `GET /api/v2/im/conversations` | 会话列表 | apiIncremental |
| `GET /api/v2/im/conversations/:id/members` | 群成员 | apiIncremental |
| `GET /api/v2/im/conversations/by-jid/{jid}` | 单个会话 | apiIncremental |

---

**最后更新**: 2025-01-22
**当前默认模式**: apiIncremental (全 API 增量) ✅
