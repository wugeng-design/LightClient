# IM V2 目标架构

> 本文档描述 IM 模块重构后的目标架构，包括分层设计、类职责和交互关系。

## 0. whixp 库功能边界（重要！）

> **警告**：在实现 XMPP 功能前，必须先检查 whixp 是否已提供相关 API，避免重复实现。

### 0.1 whixp 已提供的功能

| 插件 | XEP | whixp 类/方法 | 功能 | 我们应该做什么 |
|-----|-----|--------------|------|--------------|
| **bookmarks** | XEP-0048 | `BookmarksManager.getBookmarks()` | 获取书签列表 | ✅ 直接调用 |
| | | `BookmarksManager.addBookmarkSafe()` | 添加书签 | ✅ 直接调用 |
| | | `BookmarksManager.removeBookmarkSafe()` | 删除书签 | ✅ 直接调用 |
| | | `ConferenceBookmark` | 书签数据类 | ✅ 直接使用 |
| **mam** | XEP-0313 | `MAM.queryArchive()` | 查询消息归档 | ✅ 直接调用 |
| | | `MAM.createFilter()` | 创建过滤条件 | ✅ 直接调用 |
| | | `MAM.retrieveMetadata()` | 获取归档元数据 | ✅ 直接调用 |
| **muc** | XEP-0045 | `Muc.createJoinPresence()` | 创建加入房间的 Presence | ✅ 直接调用 |
| | | `Muc.parsePresence()` | 解析 MUC Presence | ✅ 直接调用 |
| | | `MucUserX` | MUC 用户信息 | ✅ 直接使用 |
| | | `MucAffiliation` / `MucRole` | 成员权限/角色 | ✅ 直接使用 |
| **roster** | XEP-0144 | `Roster` 插件 | Roster 查询 | ⚠️ 通过 Whixp 调用 |
| **receipts** | XEP-0184 | `Receipts` 插件 | 消息回执 | ✅ 直接调用 |
| **chatstates** | XEP-0085 | `ChatStates` 插件 | 输入状态 | ✅ 直接调用 |
| **markers** | XEP-0333 | `Markers` 插件 | 已读标记 | ✅ 直接调用 |
| **carbons** | XEP-0280 | `Carbons` 插件 | 消息副本 | ✅ 直接调用 |
| **retraction** | XEP-0424 | `Retraction` 插件 | 消息撤回 | ✅ 直接调用 |
| **http_upload** | XEP-0363 | `HttpUpload` 插件 | 文件上传 | ✅ 直接调用 |
| **disco** | XEP-0030 | `Disco` 插件 | 服务发现 | ✅ 直接调用 |
| **rsm** | XEP-0059 | `RSMSet` | 结果集分页 | ✅ 直接使用 |
| **form** | XEP-0004 | `Form` / `Field` | 数据表单 | ✅ 直接使用 |

### 0.2 我们的代码边界

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                          arise_edx (我们的代码)                              │
│                                                                             │
│  ┌─────────────────────────────────────────────────────────────────────┐   │
│  │                        Manager 层                                    │   │
│  │  负责：                                                              │   │
│  │  - 业务逻辑编排（何时同步、增量策略、并发控制）                         │   │
│  │  - 本地数据库读写                                                    │   │
│  │  - 事件发射                                                          │   │
│  │  - 取消控制                                                          │   │
│  │                                                                      │   │
│  │  ⚠️ 不应该：                                                         │   │
│  │  - 构建 XMPP Stanza XML                                             │   │
│  │  - 解析 XMPP 协议细节                                                │   │
│  │  - 实现 XEP 规范                                                     │   │
│  └──────────────────────────────────┬──────────────────────────────────┘   │
│                                     │                                       │
│  ┌──────────────────────────────────┴──────────────────────────────────┐   │
│  │                     SendCoordinator                                  │   │
│  │  负责：                                                              │   │
│  │  - 封装 whixp API 调用                                               │   │
│  │  - 提供类型安全的接口                                                 │   │
│  │  - 统一错误处理                                                      │   │
│  │                                                                      │   │
│  │  ⚠️ 不应该：                                                         │   │
│  │  - 包含业务逻辑                                                      │   │
│  │  - 直接操作数据库                                                    │   │
│  └──────────────────────────────────┬──────────────────────────────────┘   │
│                                     │                                       │
└─────────────────────────────────────┼───────────────────────────────────────┘
                                      │ 调用
┌─────────────────────────────────────┼───────────────────────────────────────┐
│                                     ▼                                       │
│                            whixp (XMPP 库)                                  │
│                                                                             │
│  ┌─────────────────────────────────────────────────────────────────────┐   │
│  │  BookmarksManager │ MAM │ Muc │ Roster │ Receipts │ Markers │ ...   │   │
│  │                                                                      │   │
│  │  负责：                                                              │   │
│  │  - XMPP Stanza 构建和解析                                            │   │
│  │  - XEP 规范实现                                                      │   │
│  │  - XML 序列化/反序列化                                                │   │
│  └──────────────────────────────────┬──────────────────────────────────┘   │
│                                     │                                       │
│  ┌──────────────────────────────────┴──────────────────────────────────┐   │
│  │                        Whixp / XmppConnection                        │   │
│  │                        (TCP/WebSocket 连接)                          │   │
│  └─────────────────────────────────────────────────────────────────────┘   │
└─────────────────────────────────────────────────────────────────────────────┘
```

### 0.3 检查清单（新功能开发前必读）

在实现新的 XMPP 功能前，按以下顺序检查：

1. **检查 whixp 插件目录**
   ```bash
   ls /path/to/whixp/lib/src/plugins/
   ```

2. **阅读 whixp 插件源码**
   ```bash
   cat /path/to/whixp/lib/src/plugins/<plugin>/<plugin>.dart
   ```

3. **检查 whixp 是否已有 API**
   - 有 → 在 `SendCoordinator` 中封装调用
   - 没有 → 考虑贡献到 whixp，或在 `SendCoordinator` 中扩展

### 0.4 常见错误示例

```dart
// ❌ 错误：在 Manager 中直接构建 XML
class MamManagerImpl implements MamManager {
  Future<void> requestMam() async {
    final xml = '<iq type="set"><query xmlns="urn:xmpp:mam:2">...</query></iq>';
    // 不要这样做！
  }
}

// ✅ 正确：调用 whixp API
class MamManagerImpl implements MamManager {
  Future<void> requestMam() async {
    // 通过 SendCoordinator 调用 whixp 的 MAM.queryArchive()
    await _sendCoordinator.requestMamHistory(with_: jid, max: 50);
  }
}
```

---

## 1. 分层架构总览

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                           Presentation Layer                                 │
│  ┌─────────────────┐  ┌─────────────────┐  ┌─────────────────┐              │
│  │ ConversationList│  │   ChatPage      │  │  ContactList    │   Widgets    │
│  │     Page        │  │                 │  │     Page        │              │
│  └────────┬────────┘  └────────┬────────┘  └────────┬────────┘              │
│           │                    │                    │                        │
│  ┌────────┴────────────────────┴────────────────────┴────────┐              │
│  │                    Riverpod Providers                      │              │
│  └────────────────────────────┬──────────────────────────────┘              │
└───────────────────────────────┼──────────────────────────────────────────────┘
                                │
┌───────────────────────────────┼──────────────────────────────────────────────┐
│                               ▼                                              │
│                          Domain Layer                                        │
│  ┌─────────────────┐  ┌─────────────────┐  ┌─────────────────┐              │
│  │   SyncUseCase   │  │  SendUseCase    │  │ ConversationUC  │   UseCases   │
│  └────────┬────────┘  └────────┬────────┘  └────────┬────────┘              │
│           │                    │                    │                        │
│  ┌────────┴────────────────────┴────────────────────┴────────┐              │
│  │              Repository Interfaces (Contracts)             │              │
│  │  SyncRepository │ MessageRepository │ ConversationRepository│             │
│  └────────────────────────────┬──────────────────────────────┘              │
└───────────────────────────────┼──────────────────────────────────────────────┘
                                │ implements
┌───────────────────────────────┼──────────────────────────────────────────────┐
│                               ▼                                              │
│                           Data Layer                                         │
│                                                                              │
│  ┌─────────────────────────────────────────────────────────────┐            │
│  │                    Repository Implementations                │            │
│  │  SyncRepositoryImpl │ MessageRepositoryImpl │ ...            │            │
│  └────────────────────────────┬────────────────────────────────┘            │
│                               │ uses                                         │
│  ┌────────────────────────────┴────────────────────────────────┐            │
│  │                    DataSyncOrchestrator                      │ Orchestrator│
│  │              (流程编排、进度管理、取消控制)                    │            │
│  └─────┬──────────┬──────────┬──────────┬──────────┬───────────┘            │
│        │          │          │          │          │                         │
│        ▼          ▼          ▼          ▼          ▼                         │
│  ┌──────────┬──────────┬──────────┬──────────┬──────────┐                   │
│  │ Roster   │  Muc     │  Mam     │ ClassSync│  Retry   │     Managers      │
│  │ Manager  │ Manager  │ Manager  │ Manager  │ Manager  │   (协议能力层)     │
│  └────┬─────┴────┬─────┴────┬─────┴────┬─────┴────┬─────┘                   │
│       │          │          │          │          │                          │
└───────┼──────────┼──────────┼──────────┼──────────┼──────────────────────────┘
        │          │          │          │          │
┌───────┼──────────┼──────────┼──────────┼──────────┼──────────────────────────┐
│       ▼          ▼          ▼          ▼          ▼                          │
│                       Infrastructure Layer                                    │
│  ┌─────────────────────────────────────────────────────────────┐            │
│  │                      SendCoordinator                         │            │
│  │              (XMPP Stanza 发送统一入口)                       │            │
│  └──────────────────────────┬──────────────────────────────────┘            │
│                             │                                                │
│  ┌──────────────────────────┼──────────────────────────────────┐            │
│  │         DAOs             │           Core                    │            │
│  │  ┌─────────────────┐     │     ┌─────────────────┐          │            │
│  │  │  MessagesDao    │     │     │    EventBus     │          │            │
│  │  │  ConversationsDao│    │     │  CancellationToken│         │            │
│  │  │  GroupsDao      │     │     │    ImConfig     │          │            │
│  │  │  ImRosterDao    │     │     │    ImLogger     │          │            │
│  │  │  ImUserCacheDao │     │     └─────────────────┘          │            │
│  │  └─────────────────┘     │                                   │            │
│  └──────────────────────────┴──────────────────────────────────┘            │
│                             │                                                │
│  ┌──────────────────────────┴──────────────────────────────────┐            │
│  │                      XmppConnection                          │            │
│  │                   (whixp library)                            │            │
│  └─────────────────────────────────────────────────────────────┘            │
└──────────────────────────────────────────────────────────────────────────────┘
```

---

## 2. 各层职责

| 层 | 职责 | 关键原则 |
|---|------|---------|
| **Presentation** | UI 渲染、用户交互、状态展示 | 只调用 UseCase，不直接访问 Repository |
| **Domain** | 业务规则、用例编排、领域模型 | 纯 Dart，无框架依赖 |
| **Data** | 数据获取、协议交互、本地存储 | 实现 Domain 层接口 |
| **Infrastructure** | 底层通信、数据库、事件总线 | 可替换的技术实现 |

---

## 3. Manager 层类图

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                              Manager Layer                                   │
│                        (按 XMPP 协议能力划分)                                 │
└─────────────────────────────────────────────────────────────────────────────┘

┌─────────────────────┐     ┌─────────────────────┐     ┌─────────────────────┐
│   <<interface>>     │     │   <<interface>>     │     │   <<interface>>     │
│    RosterManager    │     │     MucManager      │     │     MamManager      │
├─────────────────────┤     ├─────────────────────┤     ├─────────────────────┤
│ +syncRoster()       │     │ +syncBookmarks()    │     │ +requestChatMam()   │
│ +getCachedRoster()  │     │ +joinGroups()       │     │ +requestMucMam()    │
│ +addContact()       │     │ +joinSingleRoom()   │     │ +fetchForConversations()│
│ +removeContact()    │     │ +leaveRoom()        │     │ +dispose()          │
│ +acceptSubscription()│    │ +getAllGroups()     │     └──────────┬──────────┘
│ +rejectSubscription()│    │ +getNewGroupJids()  │                │
│ +resetSyncState()   │     │ +markProcessed()    │                │
│ +dispose()          │     │ +resetSyncState()   │                │
└──────────┬──────────┘     │ +dispose()          │                │
           │                └──────────┬──────────┘                │
           │                           │                           │
           ▼                           ▼                           ▼
┌─────────────────────┐     ┌─────────────────────┐     ┌─────────────────────┐
│  RosterManagerImpl  │     │   MucManagerImpl    │     │   MamManagerImpl    │
├─────────────────────┤     ├─────────────────────┤     ├─────────────────────┤
│ -_sendCoordinator   │     │ -_sendCoordinator   │     │ -_sendCoordinator   │
│ -_eventBus          │     │ -_eventBus          │     │ -_syncMetaDao       │
│ -_imRosterDao       │     │ -_groupsDao         │     │ -_config            │
│ -_processedJids     │     │ -_conversationsDao  │     │ -_flushCallback     │
│ -_flushCallback     │     │ -_processedJids     │     └─────────────────────┘
└─────────────────────┘     │ -_flushCallback     │
                            └─────────────────────┘

┌─────────────────────┐     ┌─────────────────────┐
│   <<interface>>     │     │   <<interface>>     │
│  ClassSyncManager   │     │    RetryManager     │
├─────────────────────┤     ├─────────────────────┤
│ +discoverAndSyncClasses()│ │ +retryFailedMessages()│
│ +syncGroupMembersBackground()│ │ +getPendingRetryCount()│
│ +syncClassGroupMembers()│  │ +retryMessage()     │
│ +getClassId()       │     │ +dispose()          │
│ +dispose()          │     └──────────┬──────────┘
└──────────┬──────────┘                │
           │                           │
           ▼                           ▼
┌─────────────────────┐     ┌─────────────────────┐
│ ClassSyncManagerImpl│     │  RetryManagerImpl   │
├─────────────────────┤     ├─────────────────────┤
│ -_groupsDao         │     │ -_messagesDao       │
│ -_conversationsDao  │     │ -_sendCoordinator   │
│ -_imUserCacheDao    │     │ -_config            │
│ -_config            │     └─────────────────────┘
│ -_classListFetcher  │
│ -_membersFetcher    │
│ -_classRepository   │
│ -_flushCallback     │
└─────────────────────┘
```

---

## 4. 类职责详解

### 4.1 Orchestrator 层

| 类 | 文件 | 职责 |
|---|------|------|
| `DataSyncOrchestrator` | `data_sync_orchestrator.dart` | 编排同步流程：首屏优先 → Roster/Bookmarks 并行 → 新会话 MAM → 后台任务。管理进度状态，传递取消令牌，发射同步事件。**不包含具体同步逻辑**。 |

### 4.2 Manager 层

| 类 | 文件 | XMPP 能力 | 职责 |
|---|------|----------|------|
| `RosterManager` | `roster_manager.dart` | XEP-0144 | Roster 同步、联系人 CRUD、订阅关系管理。维护已处理 JID 去重。 |
| `MucManager` | `muc_manager.dart` | XEP-0045 + Bookmarks | Bookmarks 同步、保存群组到数据库、加入/离开 MUC 房间。使用事件驱动等待 self-presence 确认。 |
| `MamManager` | `mam_manager.dart` | XEP-0313 | 单聊/群聊 MAM 请求、批量并发控制、增量同步（afterId/beforeId）。区分单聊查 archive 和群聊查 room archive。 |
| `ClassSyncManager` | `class_sync_manager.dart` | 业务 API | 班级发现（补全 Bookmarks）、classId 映射、班级成员同步、用户信息缓存。 |
| `RetryManager` | `retry_manager.dart` | 本地 | 失败消息重试、重试次数控制、过期检查。 |

### 4.3 数据类

| 类 | 所属 Manager | 用途 |
|---|-------------|------|
| `RosterSyncResult` | RosterManager | Roster 同步结果（成功/失败、联系人数、新增 JID） |
| `RosterEntry` | RosterManager | 联系人条目（JID、名称、订阅状态、分组） |
| `BookmarksSyncResult` | MucManager | Bookmarks 同步结果（书签数、新增群组 JID） |
| `MucJoinResult` | MucManager | MUC 加入结果（成功/失败计数） |
| `MamRequestResult` | MamManager | 单次 MAM 请求结果（成功/失败、是否增量） |
| `MamBatchResult` | MamManager | 批量 MAM 结果（成功/失败计数、耗时） |
| `ClassDiscoveryResult` | ClassSyncManager | 班级发现结果（新书签数、映射数） |
| `MemberSyncResult` | ClassSyncManager | 成员同步结果（群数、成员数） |
| `RetryResult` | RetryManager | 重试结果（成功/失败计数） |

---

## 5. 依赖关系图

```
                    ┌─────────────────────┐
                    │ DataSyncOrchestrator│
                    └──────────┬──────────┘
                               │
          ┌────────────────────┼────────────────────┐
          │                    │                    │
          ▼                    ▼                    ▼
   ┌─────────────┐     ┌─────────────┐     ┌─────────────┐
   │RosterManager│     │  MucManager │     │  MamManager │
   └──────┬──────┘     └──────┬──────┘     └──────┬──────┘
          │                   │                   │
          │     ┌─────────────┼─────────────┐     │
          │     │             │             │     │
          ▼     ▼             ▼             ▼     ▼
   ┌─────────────────────────────────────────────────────┐
   │                  SendCoordinator                     │
   │          (XMPP Stanza 发送统一入口)                   │
   └──────────────────────────┬──────────────────────────┘
                              │
                              ▼
   ┌─────────────────────────────────────────────────────┐
   │                   XmppConnection                     │
   │                  (whixp library)                     │
   └─────────────────────────────────────────────────────┘
```

---

## 6. 同步流程序列图

```
┌─────────┐ ┌──────────────────┐ ┌────────────┐ ┌────────────┐ ┌────────────┐ ┌──────────────┐
│ UI/Repo │ │DataSyncOrchestrator│ │RosterManager│ │ MucManager │ │ MamManager │ │ClassSyncMgr  │
└────┬────┘ └────────┬─────────┘ └─────┬──────┘ └─────┬──────┘ └─────┬──────┘ └──────┬───────┘
     │               │                 │              │              │               │
     │  startSync()  │                 │              │              │               │
     │──────────────>│                 │              │              │               │
     │               │                 │              │              │               │
     │               │ ═══════════════ Phase 1: 首屏优先 ═══════════════               │
     │               │                 │              │              │               │
     │               │ fetchForConversations(firstScreen, priority=true)             │
     │               │─────────────────────────────────────────────>│               │
     │               │                 │              │      <MAM>  │               │
     │               │                 │              │              │               │
     │               │ ═══════════════ Phase 2: 并行同步 ═══════════════              │
     │               │                 │              │              │               │
     │               │ syncRoster()    │              │              │               │
     │               │────────────────>│              │              │               │
     │               │                 │<Roster IQ>   │              │               │
     │               │                 │              │              │               │
     │               │ syncBookmarks() │              │              │               │
     │               │───────────────────────────────>│              │               │
     │               │                 │              │<Bookmarks IQ>│               │
     │               │                 │              │              │               │
     │               │ discoverAndSyncClasses()       │              │               │
     │               │───────────────────────────────────────────────────────────────>│
     │               │                 │              │              │               │
     │               │ joinGroups()    │              │              │               │
     │               │───────────────────────────────>│              │               │
     │               │                 │              │<Presence>    │               │
     │               │                 │              │              │               │
     │               │ ═══════════════ Phase 3: 新会话 MAM ═══════════════            │
     │               │                 │              │              │               │
     │               │ fetchForConversations(newJids) │              │               │
     │               │─────────────────────────────────────────────>│               │
     │               │                 │              │              │               │
     │               │ ═══════════════ Phase 4: 后台任务（异步）═══════════════       │
     │               │                 │              │              │               │
     │               │ syncGroupMembersBackground()   │              │               │
     │               │───────────────────────────────────────────────────────────────>│
     │               │                 │              │              │               │
     │               │ retryFailedMessages()          │              │               │
     │               │────────────> (RetryManager)    │              │               │
     │               │                 │              │              │               │
     │  <complete>   │                 │              │              │               │
     │<──────────────│                 │              │              │               │
     │               │                 │              │              │               │
```

---

## 7. 文件结构

```
lib/features/im_v2/
├── core/                           # 核心基础设施
│   ├── cancellation_token.dart     # 取消令牌
│   ├── event_bus.dart              # 事件总线
│   ├── im_config.dart              # 配置
│   ├── im_logger.dart              # 日志
│   └── jid_helper.dart             # JID 工具
│
├── data/
│   ├── coordinators/
│   │   ├── data_sync_orchestrator.dart  # ⭐ 同步编排器（新）
│   │   ├── data_sync_coordinator.dart   # 旧 God Class（待废弃）
│   │   ├── send_coordinator.dart        # 发送协调器
│   │   ├── receive_coordinator.dart     # 接收协调器
│   │   └── mam_sync_manager.dart        # MAM 时间片管理
│   │
│   ├── managers/                    # ⭐ Manager 层（新）
│   │   ├── managers.dart            # Barrel 导出
│   │   ├── retry_manager.dart       # 重试管理器
│   │   ├── roster_manager.dart      # Roster 管理器
│   │   ├── mam_manager.dart         # MAM 管理器
│   │   ├── muc_manager.dart         # MUC 管理器
│   │   └── class_sync_manager.dart  # 班级同步管理器
│   │
│   ├── database/
│   │   ├── app_database.dart        # Drift 数据库
│   │   └── daos/                    # 数据访问对象
│   │       ├── messages_dao.dart
│   │       ├── conversations_dao.dart
│   │       ├── groups_dao.dart
│   │       ├── im_roster_dao.dart
│   │       └── im_user_cache_dao.dart
│   │
│   └── repositories/                # Repository 实现
│       ├── message_repository_impl.dart
│       ├── conversation_repository_impl.dart
│       └── sync_repository_impl.dart
│
├── domain/
│   ├── entities/                    # 领域实体
│   ├── repositories/                # Repository 接口
│   ├── usecases/                    # 用例
│   └── events/                      # 领域事件
│
└── presentation/
    ├── pages/                       # 页面
    ├── widgets/                     # 组件
    └── providers/                   # Riverpod Providers
```

---

## 8. 扩展指南

### 添加新的 XMPP 能力

1. 在 `managers/` 下创建新 Manager（接口 + 实现）
2. 在 `managers.dart` 中导出
3. 在 `DataSyncOrchestrator` 构造函数中注入
4. 在适当的同步阶段调用

### 添加新的业务同步

1. 评估是否与现有 Manager 紧密相关
2. 如果是 → 扩展现有 Manager
3. 如果否 → 创建新 Manager 或放在 Repository 层

### 测试策略

```dart
// Mock Manager 接口
class MockRosterManager implements RosterManager {
  @override
  Future<RosterSyncResult> syncRoster(CancellationToken token) async {
    return RosterSyncResult.success(
      totalCount: 10,
      newJids: {'user1@example.com'},
      duration: Duration.zero,
    );
  }
  // ...
}

// 测试 Orchestrator
test('should complete sync with all managers', () async {
  final orchestrator = DataSyncOrchestrator(
    rosterManager: MockRosterManager(),
    mucManager: MockMucManager(),
    // ...
  );

  await orchestrator.startSync();
  expect(orchestrator.currentProgress.isCompleted, isTrue);
});
```

---

## 9. 版本历史

| 版本 | 日期 | 变更 |
|-----|------|------|
| 1.0 | 2026-01-03 | 初始版本：Manager 层 + Orchestrator 架构 |
