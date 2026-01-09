# IM 模块架构分析 - Data 层

> 创建时间: 2025-12-24
> 上一文档: analysis-02-domain.md
> **重点**: 这是最需要重构的层

---

## 1. Data 层结构图

```
data/
├── coordinators/           # 🔴 核心问题区域
│   ├── data_sync_coordinator.dart    (1,658 行) 🚨 P0
│   ├── mam_sync_manager.dart         (1,319 行) 🚨 P1
│   ├── send_coordinator.dart         (350 行)
│   ├── receive_coordinator.dart      (290 行)
│   ├── im_lifecycle_coordinator.dart (190 行)
│   ├── muc_rejoin_handler.dart       (65 行)
│   ├── receipt_handler.dart          (105 行)
│   ├── subscription_handler.dart     (160 行)
│   ├── xmpp_stream_bridge.dart       (90 行)
│   └── senders/
│       ├── media_message_sender.dart (975 行) 🚨 P0
│       ├── message_sender.dart       (335 行)
│       ├── sync_sender.dart          (250 行)
│       ├── room_sender.dart          (230 行)
│       ├── roster_sender.dart        (165 行)
│       ├── bookmarks_sender.dart     (130 行)
│       ├── audio_message_sender.dart (155 行)
│       └── sender_types.dart         (20 行)
│
├── database/
│   ├── app_database.dart (.g.dart 10,586 行)
│   ├── tables.dart
│   ├── daos/                    # 数据访问对象
│   │   ├── messages_dao.dart    (1,034 行) ⚠️
│   │   ├── groups_dao.dart      (755 行) ⚠️
│   │   ├── conversations_dao.dart
│   │   ├── im_roster_dao.dart
│   │   ├── im_user_cache_dao.dart
│   │   ├── mam_sync_tasks_dao.dart
│   │   ├── conversation_sync_meta_dao.dart
│   │   └── retracted_originals_dao.dart
│   └── mappers/
│
├── repositories/        # Repository 实现
│   ├── message_repository_impl.dart
│   ├── conversation_repository_impl.dart
│   ├── contact_repository_impl.dart
│   ├── group_repository_impl.dart
│   ├── connection_repository_impl.dart
│   └── presence_repository_impl.dart
│
├── processors/          # 消息处理器
│   ├── message_processor.dart
│   ├── presence_processor.dart
│   └── iq_processor.dart
│
├── services/            # 服务类
│   ├── image_processor.dart
│   ├── video_processor.dart
│   └── ...
│
├── upload/              # 上传相关
│   ├── media_upload_queue.dart
│   ├── media_validator.dart
│   └── upload_types.dart
│
├── persistence/         # 持久化队列
│   └── persistence_queue.dart (897 行) ⚠️
│
├── parsers/             # 解析器
├── mappers/             # 数据映射
├── models/              # 数据模型
├── cache/               # 缓存
├── outbound/            # 出站消息
└── datasources/         # 数据源
    ├── xmpp_connection.dart (931 行) ⚠️
    ├── xmpp_reconnect_manager.dart
    ├── xmpp_heartbeat_manager.dart
    └── ...
```

---

## 2. 核心 Coordinator 分析

### 2.1 DataSyncCoordinator (1,658 行) 🚨

**文件**: `data/coordinators/data_sync_coordinator.dart`

**职责（过多！）**:
1. 协调连接后的数据同步
2. 同步 Roster（联系人）
3. 同步 Bookmarks（群组书签）
4. 同步 MAM（历史消息）
5. 加入群聊房间
6. 同步群成员
7. 获取班级信息
8. 重试失败消息
9. 清理过期数据
10. 管理同步状态

**依赖项（过多！）**:
```dart
class DataSyncCoordinator {
  final SendCoordinator _sendCoordinator;
  final EventBus _eventBus;
  final ImRosterDao _imRosterDao;
  final ConversationsDao _conversationsDao;
  final ConversationSyncMetaDao _syncMetaDao;
  final GroupsDao _groupsDao;
  final ImUserCacheDao _imUserCacheDao;
  final ImConfig _config;
  final RetractedOriginalsDao? _retractedOriginalsDao;
  final MessagesDao? _messagesDao;
  final MamSyncManager? _mamSyncManager;
  final ClassRepository? _classRepository;
  // ... 更多
}
```

**主要方法**:
| 方法 | 行号 | 职责 | 应抽取为 |
|------|------|------|---------|
| `startSync()` | 267 | 启动同步 | 保留（协调） |
| `stopSync()` | 231 | 停止同步 | 保留 |
| `_syncRosterQuick()` | 500 | 同步联系人 | `SyncRosterUseCase` |
| `_syncBookmarksQuick()` | 562 | 同步书签 | `SyncBookmarksUseCase` |
| `_saveBookmarksToDatabase()` | 611 | 保存书签 | 移到 Repository |
| `_discoverAndAddClassBookmarks()` | 662 | 发现班级 | `DiscoverClassGroupsUseCase` |
| `_syncGroupMembersBackground()` | 821 | 同步群成员 | `SyncGroupMembersUseCase` |
| `_retryFailedMessagesBackground()` | 902 | 重试失败消息 | `RetryFailedMessagesUseCase` |
| `_fetchRemainingHistoricalMam()` | 1060 | 获取历史 | `FetchMamHistoryUseCase` |
| `_joinBookmarkedRooms()` | 1138 | 加入群聊 | `JoinBookmarkedRoomsUseCase` |
| `_requestChatMam()` | 1324 | 单聊 MAM | 移到 MamSyncManager |
| `_requestMucMam()` | 1369 | 群聊 MAM | 移到 MamSyncManager |

---

### 2.2 MediaMessageSender (975 行) 🚨

**文件**: `data/coordinators/senders/media_message_sender.dart`

**职责（过多！）**:
1. 校验媒体文件
2. 压缩图片
3. 生成缩略图
4. 处理视频
5. 上传到服务器
6. 发送 XMPP 消息
7. 管理上传队列
8. 处理重试
9. 处理取消

**依赖项**:
```dart
class MediaMessageSender {
  final SendCoordinator _sendCoordinator;
  final EventBus _eventBus;
  final MediaUploadQueue _uploadQueue;
  final MediaValidator _validator;
  final UploadTasksNotifier _uploadTasksNotifier;
  final PersistenceQueue _queue;
  final ImageProcessor _imageProcessor;
  final MessagesDao _messagesDao;
  final IsConnectionAvailableCallback? _isConnectionAvailable;
}
```

**应拆分为**:
| 现有逻辑 | 新 UseCase |
|---------|-----------|
| `validateImage/Video/File()` | `ValidateMediaFileUseCase` |
| 压缩逻辑 | `CompressImageUseCase` |
| 缩略图逻辑 | `GenerateThumbnailUseCase` |
| 上传逻辑 | `UploadMediaWithRetryUseCase` |
| 重试逻辑 | `RetryFailedUploadUseCase` |
| 取消逻辑 | `CancelUploadUseCase` |

---

### 2.3 MamSyncManager (1,319 行) 🚨

**文件**: `data/coordinators/mam_sync_manager.dart`

**职责**:
1. MAM（Message Archive Management）同步
2. 时间片隔离
3. 同步任务管理
4. 间隙检测
5. 断点续传

**应拆分为**:
| 现有逻辑 | 新 UseCase |
|---------|-----------|
| 创建同步任务 | `CreateMamSyncTaskUseCase` |
| 恢复同步任务 | `ResumeMamSyncTaskUseCase` |
| 取消同步任务 | `CancelMamSyncTaskUseCase` |
| 间隙检测 | `TriggerMamGapDetectionUseCase` |

---

## 3. 类依赖关系图

```
┌─────────────────────────────────────────────────────────────────┐
│                        Data Layer                                │
├─────────────────────────────────────────────────────────────────┤
│                                                                  │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │                    Coordinators (臃肿)                      │  │
│  │                                                            │  │
│  │  ┌──────────────────┐   ┌──────────────────┐              │  │
│  │  │DataSyncCoordinator│   │  MamSyncManager  │              │  │
│  │  │   (1,658 行) 🚨   │   │   (1,319 行) 🚨  │              │  │
│  │  │                  │   │                  │              │  │
│  │  │ - 同步 Roster    │   │ - MAM 同步       │              │  │
│  │  │ - 同步 Bookmarks │   │ - 间隙检测       │              │  │
│  │  │ - 同步 MAM       │   │ - 断点续传       │              │  │
│  │  │ - 加入群聊       │   │                  │              │  │
│  │  │ - 重试消息       │   │                  │              │  │
│  │  └────────┬─────────┘   └────────┬─────────┘              │  │
│  │           │                      │                         │  │
│  │  ┌────────┴──────────────────────┴─────────┐              │  │
│  │  │              SendCoordinator             │              │  │
│  │  │               (350 行)                   │              │  │
│  │  └────────┬─────────────────────────────────┘              │  │
│  │           │                                                │  │
│  │  ┌────────┴───────────────────────────────────────────┐   │  │
│  │  │                     Senders                         │   │  │
│  │  │                                                     │   │  │
│  │  │  ┌──────────────────┐  ┌──────────────────┐        │   │  │
│  │  │  │MediaMessageSender│  │  MessageSender   │        │   │  │
│  │  │  │   (975 行) 🚨    │  │   (335 行)       │        │   │  │
│  │  │  │                  │  │                  │        │   │  │
│  │  │  │ - 校验           │  │ - 文本消息发送   │        │   │  │
│  │  │  │ - 压缩           │  │ - 序列化         │        │   │  │
│  │  │  │ - 上传           │  │                  │        │   │  │
│  │  │  │ - 发送           │  │                  │        │   │  │
│  │  │  └──────────────────┘  └──────────────────┘        │   │  │
│  │  │                                                     │   │  │
│  │  │  ┌──────────────┐  ┌──────────────┐  ┌────────────┐│   │  │
│  │  │  │  RoomSender  │  │ SyncSender   │  │RosterSender││   │  │
│  │  │  │  (230 行)    │  │ (250 行)     │  │ (165 行)   ││   │  │
│  │  │  └──────────────┘  └──────────────┘  └────────────┘│   │  │
│  │  └─────────────────────────────────────────────────────┘   │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                  │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │                      Repositories                          │  │
│  │                                                            │  │
│  │  MessageRepositoryImpl  ConversationRepositoryImpl         │  │
│  │  GroupRepositoryImpl    ContactRepositoryImpl              │  │
│  │  ConnectionRepositoryImpl  PresenceRepositoryImpl          │  │
│  └───────────────────────────────────────────────────────────┘  │
│                              ↓                                   │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │                         DAOs                               │  │
│  │                                                            │  │
│  │  MessagesDao (1,034 行)   GroupsDao (755 行)              │  │
│  │  ConversationsDao         ImRosterDao                      │  │
│  │  ImUserCacheDao           MamSyncTasksDao                  │  │
│  └───────────────────────────────────────────────────────────┘  │
│                              ↓                                   │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │                      DataSources                           │  │
│  │                                                            │  │
│  │  XmppConnection (931 行)   ContactsApiDataSource          │  │
│  │  XmppReconnectManager      XmppHeartbeatManager            │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
```

---

## 4. 问题分析

### 4.1 DataSyncCoordinator 问题

**问题 1: 职责过多**
```
DataSyncCoordinator 当前职责:
├── 同步协调 (应保留)
├── Roster 同步逻辑 → 应移到 SyncRosterUseCase
├── Bookmarks 同步逻辑 → 应移到 SyncBookmarksUseCase
├── MAM 同步逻辑 → 已有 MamSyncManager，但仍有重复
├── 群聊加入逻辑 → 应移到 JoinGroupUseCase
├── 群成员同步 → 应移到 SyncGroupMembersUseCase
├── 班级发现 → 应移到 DiscoverClassGroupsUseCase
├── 失败消息重试 → 应移到 RetryFailedMessagesUseCase
└── 清理任务 → 应移到 CleanupExpiredDataUseCase
```

**问题 2: 依赖过多**
- 直接依赖 7+ 个 DAO
- 直接依赖 3+ 个 Repository
- 直接依赖多个回调函数
- 难以测试

**问题 3: 状态管理混乱**
- 多个私有状态变量
- 多个 Stream 控制器
- 后台任务管理复杂

---

### 4.2 MediaMessageSender 问题

**问题 1: 业务逻辑混杂**
```dart
// 当前结构 (伪代码)
class MediaMessageSender {
  Future<void> sendImage(path) async {
    // 1. 校验 (应该是 UseCase)
    final valid = await _validator.validateImage(path);

    // 2. 压缩 (应该是 UseCase)
    final compressed = await _imageProcessor.compress(path);  //review: 为什么是useCase呢？ _imageProcessor 为什么不可以呢？ 不可以是工具类吗？

    // 3. 生成缩略图 (应该是 UseCase)
    final thumbnail = await _imageProcessor.generateThumbnail(path);

    // 4. 创建消息 (应该在 UseCase)
    final message = ImMessage(...);

    // 5. 保存到数据库 (应该通过 Repository)
    await _queue.add(SaveMessageAction(message));

    // 6. 上传 (应该是 UseCase)
    await _uploadQueue.add(UploadTask(...));

    // 7. 发送 XMPP (应该通过 Repository)
    await _sendCoordinator.sendMessage(message);
  }
}
```

**问题 2: 与 SendCoordinator 边界模糊**
- MediaMessageSender 直接操作数据库
- SendCoordinator 也操作数据库
- 职责重叠

---

## 5. 重构方案

### 5.1 DataSyncCoordinator 重构后

```
重构后结构:

DataSyncCoordinator (瘦身后 ~300 行)
├── startSync() - 协调启动
├── stopSync() - 协调停止
└── 调用以下 UseCase:
    ├── SyncRosterUseCase
    ├── SyncBookmarksUseCase
    ├── SyncConversationsUseCase
    ├── JoinBookmarkedRoomsUseCase
    ├── SyncGroupMembersUseCase
    ├── DiscoverClassGroupsUseCase
    ├── RetryFailedMessagesUseCase
    └── CleanupExpiredDataUseCase
```

### 5.2 MediaMessageSender 重构后

```
重构后结构:

MediaMessageSender (瘦身后 ~200 行)
├── sendImage() - 协调图片发送
├── sendVideo() - 协调视频发送
├── sendFile() - 协调文件发送
└── 调用以下 UseCase:
    ├── ValidateMediaFileUseCase
    ├── CompressImageUseCase
    ├── GenerateThumbnailUseCase
    ├── UploadMediaWithRetryUseCase
    └── SendMessageUseCase (已有)
```

---

## 6. 代码量变化预估

| 组件 | 重构前 | 重构后 | 变化 |
|------|--------|--------|------|
| DataSyncCoordinator | 1,658 | ~300 | -82% |
| MediaMessageSender | 975 | ~200 | -79% |
| MamSyncManager | 1,319 | ~400 | -70% |
| 新增 UseCase | 0 | ~1,500 | +1,500 |
| **总计** | 3,952 | ~2,400 | -39% |

> 虽然新增 UseCase，但每个 UseCase 职责单一、可测试，整体复杂度降低

---

## 7. 优先级排序

| 任务 | 优先级 | 工作量 | 价值 |
|------|--------|--------|------|
| 拆分 MediaMessageSender | P0 | 2-3 天 | 高 |
| 拆分 DataSyncCoordinator | P0 | 3-5 天 | 高 |
| 优化 MamSyncManager | P1 | 2 天 | 中 |
| 优化 DAO | P2 | 1 天 | 低 |

---

**下一文档**: analysis-04-presentation.md (Presentation 层分析)
