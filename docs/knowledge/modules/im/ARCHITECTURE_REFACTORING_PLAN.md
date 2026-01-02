# IM 模块架构重构方案

> 基于 whixp 功能利用分析和 arise_edx 架构审计的全面优化计划

**创建日期**: 2026-01-01 | **状态**: 待讨论

---

## 1. 架构现状总览

### 1.1 代码规模

```
lib/features/im_v2/
├── domain/      ~70 files   (Entity, UseCase, Repository接口)
├── data/        100+ files  (Coordinator, DAO, Processor)
├── presentation/ 145 files  (Provider, Page, Widget)
└── core/        ~15 files   (Config, Logger, Helper)

总计: 328 个文件, ~15,000 行代码
```

### 1.2 当前分层架构

```
┌─────────────────────────────────────────────────────────────────┐
│                    PRESENTATION LAYER (145 files)                │
│         Pages │ Widgets │ Providers │ Mappers │ Theme           │
│  ❌ 问题: Provider 直接创建 Data 层对象，越权访问 DAO            │
└────────────────────────────┬────────────────────────────────────┘
                             │
┌────────────────────────────▼────────────────────────────────────┐
│                     DOMAIN LAYER (~70 files)                     │
│       Entities │ UseCases (40+) │ Repositories │ Events          │
│  ⚠️ 问题: UseCase 数量过多，业务规则散落各处                      │
└────────────────────────────┬────────────────────────────────────┘
                             │
┌────────────────────────────▼────────────────────────────────────┐
│                      DATA LAYER (100+ files)                     │
│   Repositories │ Coordinators │ Processors │ Database │ Sources │
│  ❌ 问题: DataSyncCoordinator 1678行，职责混乱                   │
└────────────────────────────┬────────────────────────────────────┘
                             │
┌────────────────────────────▼────────────────────────────────────┐
│                   CORE + EXTERNAL LIBRARIES                      │
│          Config │ Logger │ EventBus │ JidHelper │ whixp          │
│  ⚠️ 问题: whixp 功能未充分利用                                   │
└─────────────────────────────────────────────────────────────────┘
```

---

## 2. whixp 功能利用分析

### 2.1 whixp 插件清单

| 插件 | XEP | 功能 | arise_edx 使用情况 |
|------|-----|------|-------------------|
| `sm` | XEP-0198 | Stream Management | ✅ 已用 |
| `mam` | XEP-0313 | 消息归档 | ✅ 已用 |
| `muc` | XEP-0045 | 群聊 | ✅ 已用 |
| `roster` | RFC-6121 | 好友列表 | ✅ 已用 |
| `bookmarks` | XEP-0048 | 书签 | ✅ 已用 |
| `carbons` | XEP-0280 | 多设备同步 | ⚠️ 部分用 |
| `receipts` | XEP-0184 | 送达回执 | ✅ 已用 |
| `chatmarkers` | XEP-0333 | 已读标记 | ✅ 已用 |
| `chatstates` | XEP-0085 | 输入状态 | ✅ 已用 |
| `correction` | XEP-0308 | 消息编辑 | ✅ 已用 |
| `retract` | XEP-0424 | 消息撤回 | ✅ 已用 |
| `reply` | XEP-0461 | 消息引用 | ✅ 已用 |
| `httpupload` | XEP-0363 | 文件上传 | ✅ 已用 |
| `disco` | XEP-0030 | 服务发现 | ⚠️ 部分用 |
| `ping` | XEP-0199 | 心跳 | ✅ 已用 |
| `blocking` | XEP-0191 | 黑名单 | ❌ 未用 |
| `reactions` | XEP-0444 | 消息反应 | ❌ 未实现 |
| `pubsub` | XEP-0060 | 发布订阅 | ⚠️ 部分用 |
| `caps` | XEP-0115 | 能力发现 | ⚠️ 部分用 |

### 2.2 未充分利用的功能

| 功能 | whixp 状态 | arise_edx 问题 |
|------|-----------|----------------|
| **Carbons 检测** | ✅ 支持 | 未主动检测服务器是否支持 |
| **Disco 缓存** | ✅ 支持 | 每次重新查询，无缓存 |
| **Blocking** | ✅ 支持 | 完全未实现黑名单 |
| **Caps 缓存** | ✅ 支持 | 未缓存能力哈希 |
| **Native Bookmarks** | ❌ 需实现 | 仍用旧版 XEP-0048 |

### 2.3 arise_edx 重复实现的功能

| 功能 | whixp 已有 | arise_edx 重复 | 建议 |
|------|-----------|----------------|------|
| Stanza 解析 | ✅ Parser | ⚠️ MessageParser 部分重复 | 统一使用 whixp |
| 重连逻辑 | ✅ Reconnection | ⚠️ XmppReconnectManager | 整合 |
| SM 队列 | ✅ Hive 持久化 | - | 继续使用 whixp |

---

## 3. 核心问题分析

### 3.1 上帝类问题

| 文件 | 行数 | 职责数 | 问题 |
|------|------|--------|------|
| `DataSyncCoordinator` | 1,678 | 5+ | 严重超标 |
| `MAMSyncManager` | 1,350 | 4+ | 严重超标 |
| `coordinator_providers.dart` | 926 | 10+ | Presentation 越权 |
| `conversation_provider.dart` | 790 | 5+ | 职责混乱 |
| `media_message_sender.dart` | 975 | 3+ | 可拆分 |

### 3.2 DataSyncCoordinator 职责分析

```
当前 DataSyncCoordinator (1678行) 包含:

职责 A: 同步编排 (~200行)
├── startSync() - 启动同步流程
├── stopSync() - 停止同步
└── 进度管理

职责 B: Roster 同步 (~150行)
├── _syncRosterQuick()
└── _batchEnsureChatUsersInfo()

职责 C: Bookmarks 同步 (~200行)
├── _syncBookmarksQuick()
├── _discoverAndAddClassBookmarks()
└── _joinBookmarkedRooms()

职责 D: MAM 同步 (~300行)
├── _fetchMamForConversations()
├── _fetchRemainingHistoricalMam()
└── _requestChatMam() / _requestMucMam()

职责 E: 群成员同步 (~200行)
├── _syncGroupMembersBackground()
├── _syncClassGroupMembers()
└── _saveGroupMembers()

职责 F: 班级群处理 (~300行)
├── _discoverAndAddClassBookmarks()
├── 班级 API 调用
└── 班级成员同步

职责 G: 用户信息缓存 (~150行)
├── _batchEnsureUsersInfo()
└── ImUserCacheDao 交互
```

### 3.3 Presentation 层越权问题

```dart
// ❌ 问题: coordinator_providers.dart 直接创建 Data 层对象
final sendCoordinatorProvider = Provider<SendCoordinator>((ref) {
  // 100+ 行代码，包含:
  // - 获取 DAO
  // - 构建 Serializer
  // - 配置回调
  // → 应该在 Data 层的 Factory
});

// ❌ 问题: conversation_provider.dart 直接访问 DAO
final conversationsDaoProvider = Provider<ConversationsDao>((ref) {
  final database = ref.watch(appDatabaseRequiredProvider);
  return ConversationsDao(database);  // 绕过 Repository!
});
```

### 3.4 服务位置错误

```
❌ 当前位置（错误）:
lib/features/im_v2/presentation/services/
├── im_user_info_service.dart  (38KB!)
├── class_group_sync_service.dart
└── im_navigation_service.dart

✅ 应该位置:
lib/features/im_v2/data/services/
├── user_info_service.dart
└── class_group_service.dart

lib/features/im_v2/presentation/services/
└── im_navigation_service.dart  (只有这个属于 Presentation)
```

---

## 4. 重构方案

### 4.1 Phase 1: 拆分上帝类（2-3天）

#### 4.1.1 拆分 DataSyncCoordinator

```
目标: 1678行 → 5个类，每个 <300行

DataSyncCoordinator (新，~150行)
├── 职责: 同步流程编排
├── 依赖: 下面4个Manager
└── 方法: startSync(), stopSync(), getProgress()

RosterSyncManager (~100行)
├── 职责: Roster 同步
├── 方法: syncRoster(), ensureUserInfo()
└── 从 DataSyncCoordinator 提取

BookmarksSyncManager (~150行)
├── 职责: Bookmarks + 群聊加入
├── 方法: syncBookmarks(), joinRooms()
└── 从 DataSyncCoordinator 提取

ClassGroupSyncManager (~200行)
├── 职责: 班级群处理
├── 方法: discoverClassGroups(), syncClassMembers()
└── 从 DataSyncCoordinator 提取

UserInfoSyncManager (~100行)
├── 职责: 用户信息缓存
├── 方法: batchEnsureUsersInfo()
└── 从 DataSyncCoordinator 提取
```

#### 4.1.2 重构 MAMSyncManager

```
目标: 1350行 → 3个类

MAMSyncManager (新，~200行)
├── 职责: MAM 同步协调
└── 依赖: MAMQueryBuilder, MAMPageProcessor

MAMQueryBuilder (~150行)
├── 职责: 构建 MAM 查询
└── 方法: buildChatQuery(), buildMucQuery()

MAMPageProcessor (~200行)
├── 职责: 处理 MAM 分页
└── 方法: processPage(), handleComplete()
```

### 4.2 Phase 2: 修复层级问题（1-2天）

#### 4.2.1 创建 Data 层 Factory

```dart
// lib/features/im_v2/data/factories/coordinator_factory.dart
class CoordinatorFactory {
  static SendCoordinator createSendCoordinator({
    required PersistenceQueue queue,
    required MessageSerializer serializer,
    required SendStanzaCallback send,
    required EventBus eventBus,
  }) {
    return SendCoordinator(
      queue: queue,
      serializer: serializer,
      send: send,
      eventBus: eventBus,
      // ... 其他配置
    );
  }

  static ReceiveCoordinator createReceiveCoordinator(...) { ... }
  static DataSyncCoordinator createDataSyncCoordinator(...) { ... }
}
```

#### 4.2.2 简化 Provider

```dart
// 重构后的 coordinator_providers.dart (~200行)
final sendCoordinatorProvider = Provider<SendCoordinator>((ref) {
  return CoordinatorFactory.createSendCoordinator(
    queue: ref.watch(persistenceQueueProvider),
    serializer: ref.watch(messageSerializerProvider),
    send: ref.watch(xmppConnectionProvider).send,
    eventBus: ref.watch(eventBusProvider),
  );
});
```

#### 4.2.3 移动服务到正确位置

```bash
# 移动文件
mv lib/features/im_v2/presentation/services/im_user_info_service.dart \
   lib/features/im_v2/data/services/user_info_service.dart

mv lib/features/im_v2/presentation/services/class_group_sync_service.dart \
   lib/features/im_v2/data/services/class_group_service.dart
```

### 4.3 Phase 3: 统一基类和接口（1天）

#### 4.3.1 创建 Processor 基类

```dart
// lib/features/im_v2/data/processors/base_processor.dart
abstract class BaseProcessor<T extends ParsedXmppStanza> {
  ProcessResult process(T stanza);

  ProcessResult safeProcess(T stanza) {
    try {
      return process(stanza);
    } catch (e, stack) {
      imLogError('Processor error: $e', tag: runtimeType.toString());
      return ProcessResult.error(e);
    }
  }
}
```

#### 4.3.2 创建 DAO 基类

```dart
// lib/features/im_v2/data/database/base_dao.dart
abstract class BaseDao<T, ID> {
  Stream<List<T>> watchAll();
  Future<List<T>> getAll();
  Future<T?> getById(ID id);
  Future<void> insert(T entity);
  Future<void> update(T entity);
  Future<void> delete(ID id);
}
```

#### 4.3.3 创建 Sender 基类

```dart
// lib/features/im_v2/data/coordinators/senders/base_sender.dart
abstract class BaseSender {
  final XmppConnection _connection;

  Future<void> sendWithRetry(
    Future<void> Function() sendFn, {
    int maxRetries = 3,
  }) async {
    for (int i = 0; i < maxRetries; i++) {
      try {
        await sendFn();
        return;
      } catch (e) {
        if (i == maxRetries - 1) rethrow;
        await Future.delayed(Duration(seconds: 1 << i));
      }
    }
  }
}
```

### 4.4 Phase 4: 充分利用 whixp（2天）

#### 4.4.1 实现 Disco 缓存

```dart
// lib/features/im_v2/data/services/disco_cache_service.dart
class DiscoCacheService {
  final Map<String, Set<String>> _serverFeatures = {};
  final Map<String, Set<String>> _userCapabilities = {};

  bool hasServerFeature(String domain, String feature) {
    return _serverFeatures[domain]?.contains(feature) ?? false;
  }

  Future<void> cacheServerFeatures(String domain) async {
    final features = await _whixp.disco.queryInfo(domain);
    _serverFeatures[domain] = features.toSet();
  }
}
```

#### 4.4.2 实现 Carbons 检测

```dart
// lib/features/im_v2/data/coordinators/carbons_manager.dart
class CarbonsManager {
  Future<void> enableIfSupported() async {
    final supported = _discoCache.hasServerFeature(
      _serverDomain,
      'urn:xmpp:carbons:2',
    );

    if (supported) {
      await _whixp.carbons.enable();
      imLogSuccess('Carbons 已启用');
    } else {
      imLogWarn('服务器不支持 Carbons');
    }
  }
}
```

#### 4.4.3 实现 Blocking（黑名单）

```dart
// lib/features/im_v2/data/services/blocking_service.dart
class BlockingService {
  Future<void> blockUser(String bareJid) async {
    await _whixp.blocking.block(bareJid);
    await _conversationsDao.hideConversation(bareJid);
    _eventBus.emit(UserBlocked(bareJid));
  }

  Future<void> unblockUser(String bareJid) async {
    await _whixp.blocking.unblock(bareJid);
    _eventBus.emit(UserUnblocked(bareJid));
  }
}
```

---

## 5. 重构后的架构

### 5.1 目标架构图

```
┌─────────────────────────────────────────────────────────────────┐
│                    PRESENTATION LAYER                            │
│  Pages │ Widgets │ Providers (仅依赖注入 + UI 状态)              │
│                                                                  │
│  ✅ Provider 只调用 UseCase 和 Repository                        │
│  ✅ 不直接访问 DAO                                               │
│  ✅ 不创建 Coordinator                                           │
└────────────────────────────┬────────────────────────────────────┘
                             │
┌────────────────────────────▼────────────────────────────────────┐
│                     DOMAIN LAYER                                 │
│  Entities │ UseCases (分组后 ~15个文件) │ Repository接口         │
│                                                                  │
│  ✅ UseCase 按功能分组                                           │
│  ✅ 业务规则集中管理                                             │
└────────────────────────────┬────────────────────────────────────┘
                             │
┌────────────────────────────▼────────────────────────────────────┐
│                      DATA LAYER                                  │
│                                                                  │
│  ┌─────────────────────────────────────────────────────────┐   │
│  │ Factories (新增)                                         │   │
│  │ ├── CoordinatorFactory                                   │   │
│  │ ├── RepositoryFactory                                    │   │
│  │ └── ServiceFactory                                       │   │
│  └─────────────────────────────────────────────────────────┘   │
│                                                                  │
│  ┌─────────────────────────────────────────────────────────┐   │
│  │ Coordinators (重构后)                                    │   │
│  │ ├── SendCoordinator (360行，保持)                        │   │
│  │ ├── ReceiveCoordinator (370行，保持)                     │   │
│  │ ├── DataSyncCoordinator (150行，新)                      │   │
│  │ │   ├── RosterSyncManager                                │   │
│  │ │   ├── BookmarksSyncManager                             │   │
│  │ │   ├── ClassGroupSyncManager                            │   │
│  │ │   └── UserInfoSyncManager                              │   │
│  │ └── MAMSyncManager (200行，重构)                         │   │
│  │     ├── MAMQueryBuilder                                  │   │
│  │     └── MAMPageProcessor                                 │   │
│  └─────────────────────────────────────────────────────────┘   │
│                                                                  │
│  ┌─────────────────────────────────────────────────────────┐   │
│  │ Services (新增/移动)                                     │   │
│  │ ├── DiscoCacheService                                    │   │
│  │ ├── CarbonsManager                                       │   │
│  │ ├── BlockingService                                      │   │
│  │ ├── UserInfoService (从 Presentation 移入)               │   │
│  │ └── ClassGroupService (从 Presentation 移入)             │   │
│  └─────────────────────────────────────────────────────────┘   │
│                                                                  │
│  ┌─────────────────────────────────────────────────────────┐   │
│  │ Database (保持)                                          │   │
│  │ ├── BaseDao<T, ID> (新增基类)                            │   │
│  │ ├── ConversationsDao extends BaseDao                     │   │
│  │ ├── MessagesDao extends BaseDao                          │   │
│  │ └── ...                                                  │   │
│  └─────────────────────────────────────────────────────────┘   │
└────────────────────────────┬────────────────────────────────────┘
                             │
┌────────────────────────────▼────────────────────────────────────┐
│                         whixp                                    │
│  ✅ 充分利用: disco, carbons, blocking, caps                    │
│  ✅ 统一使用 whixp 的 Parser                                     │
│  ✅ 利用 whixp 的 SM 持久化                                      │
└─────────────────────────────────────────────────────────────────┘
```

### 5.2 文件规模对比

| 文件 | 重构前 | 重构后 | 变化 |
|------|--------|--------|------|
| DataSyncCoordinator | 1,678 | 150 | -91% |
| MAMSyncManager | 1,350 | 200 | -85% |
| coordinator_providers | 926 | 200 | -78% |
| conversation_provider | 790 | 300 | -62% |
| media_message_sender | 975 | 400 | -59% |

### 5.3 新增文件

```
lib/features/im_v2/data/
├── factories/
│   ├── coordinator_factory.dart     (新增)
│   ├── repository_factory.dart      (新增)
│   └── service_factory.dart         (新增)
├── coordinators/
│   ├── sync/
│   │   ├── data_sync_coordinator.dart (重构)
│   │   ├── roster_sync_manager.dart   (新增)
│   │   ├── bookmarks_sync_manager.dart (新增)
│   │   ├── class_group_sync_manager.dart (新增)
│   │   └── user_info_sync_manager.dart (新增)
│   └── mam/
│       ├── mam_sync_manager.dart      (重构)
│       ├── mam_query_builder.dart     (新增)
│       └── mam_page_processor.dart    (新增)
├── services/
│   ├── disco_cache_service.dart       (新增)
│   ├── carbons_manager.dart           (新增)
│   ├── blocking_service.dart          (新增)
│   ├── user_info_service.dart         (移入)
│   └── class_group_service.dart       (移入)
├── database/
│   └── base_dao.dart                  (新增)
└── processors/
    └── base_processor.dart            (新增)
```

---

## 6. 实施计划

### 6.1 Phase 1: 拆分上帝类（优先级最高）

| 任务 | 工作量 | 依赖 |
|------|--------|------|
| 拆分 DataSyncCoordinator | 1.5d | 无 |
| 重构 MAMSyncManager | 1d | 无 |
| 更新相关 Provider | 0.5d | 上两项 |

### 6.2 Phase 2: 修复层级问题

| 任务 | 工作量 | 依赖 |
|------|--------|------|
| 创建 Factory 层 | 0.5d | Phase 1 |
| 简化 Provider | 0.5d | Factory |
| 移动 Service 位置 | 0.5d | 无 |

### 6.3 Phase 3: 统一基类

| 任务 | 工作量 | 依赖 |
|------|--------|------|
| 创建 BaseProcessor | 2h | 无 |
| 创建 BaseDao | 2h | 无 |
| 创建 BaseSender | 2h | 无 |

### 6.4 Phase 4: 充分利用 whixp

| 任务 | 工作量 | 依赖 |
|------|--------|------|
| 实现 DiscoCacheService | 4h | 无 |
| 实现 CarbonsManager | 2h | DiscoCacheService |
| 实现 BlockingService | 4h | 无 |

---

## 7. 风险评估

| 风险 | 影响 | 缓解措施 |
|------|------|----------|
| 拆分导致 Bug | 高 | 充分的单元测试覆盖 |
| Provider 依赖链断裂 | 中 | 逐步迁移，保持兼容 |
| 新增文件过多 | 低 | 遵循命名规范，清晰目录结构 |

---

## 8. 成功标准

- [ ] 所有文件 < 300 行
- [ ] 单个类职责 < 3 个
- [ ] Provider 不直接访问 DAO
- [ ] Provider 不创建 Coordinator
- [ ] whixp 功能利用率 > 90%
- [ ] 单元测试覆盖率 > 80%

---

## 9. 附录：当前架构评分

| 维度 | 当前 | 目标 |
|------|------|------|
| 架构分层 | 7/10 | 9/10 |
| 职责划分 | 5/10 | 9/10 |
| 代码重复 | 6/10 | 8/10 |
| 可测试性 | 7/10 | 9/10 |
| 可维护性 | 4/10 | 9/10 |
| 可扩展性 | 6/10 | 9/10 |
| **总体** | **6/10** | **9/10** |

---

**导航**: [返回 IM 模块](./) | [初始化分析](./INITIALIZATION_ANALYSIS.md)
