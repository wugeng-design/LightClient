# IM 模块架构分析 - 混合架构需求

> 创建时间: 2025-12-26
> 背景: IM 需要支持"业务层中转"模式

---

## 1. 需求分析

### 1.1 当前架构 vs 目标架构

```
┌─────────────────────────────────────────────────────────────────────────┐
│                         当前架构 (纯 XMPP)                               │
├─────────────────────────────────────────────────────────────────────────┤
│                                                                          │
│    会话列表          群成员            群管理                            │
│       ↓                ↓                 ↓                               │
│   Bookmarks        MUC Roster        MUC Admin                          │
│   (XEP-0048)       (XEP-0045)        (XEP-0045)                         │
│       ↓                ↓                 ↓                               │
│              ┌─────────────────────┐                                    │
│              │    XMPP Server      │                                    │
│              └─────────────────────┘                                    │
│                                                                          │
└─────────────────────────────────────────────────────────────────────────┘

                              ↓ 需要改造为 ↓

┌─────────────────────────────────────────────────────────────────────────┐
│                       目标架构 (业务层中转)                              │
├─────────────────────────────────────────────────────────────────────────┤
│                                                                          │
│    会话列表          群成员            群管理                            │
│       ↓                ↓                 ↓                               │
│   ┌─────────────────────────────────────────────────────────┐           │
│   │                    业务 API 层                           │           │
│   │                                                          │           │
│   │  GET /conversations    GET /groups/{id}/members         │           │
│   │  POST /conversations   POST /groups/{id}/admin          │           │
│   │                                                          │           │
│   │  业务规则：                                               │           │
│   │  - 会话列表 = 业务关系 (班级成员、课程参与者等)            │           │
│   │  - 群成员 = 业务权限 (不一定有 XMPP affiliation)         │           │
│   │  - 管理员 = 业务角色 (老师 ≠ MUC owner)                  │           │
│   └─────────────────────────────────────────────────────────┘           │
│                              ↓                                           │
│                   ┌──────────┴──────────┐                               │
│                   ↓                     ↓                               │
│   ┌───────────────────────┐  ┌───────────────────────┐                  │
│   │    Business Server    │  │    XMPP Server        │                  │
│   │    (权限/关系)         │  │    (消息传输)          │                  │
│   └───────────────────────┘  └───────────────────────┘                  │
│                                                                          │
└─────────────────────────────────────────────────────────────────────────┘
```

### 1.2 三个核心变化点

| 功能 | 当前数据源 | 目标数据源 | 变化 |
|------|-----------|-----------|------|
| **会话列表** | XMPP Bookmarks + Roster | 业务 API | 完全替换 |
| **群成员列表** | MUC Roster (XEP-0045) | 业务 API | 完全替换 |
| **群管理操作** | MUC Admin IQ | 业务 API → XMPP | 中转 |

---

## 2. 影响范围分析

### 2.1 会话列表 - 业务提供

**当前代码路径**:
```
DataSyncCoordinator.requestBookmarks()
       ↓
SendCoordinator.requestBookmarks()
       ↓
BookmarksSender → XMPP IQ
       ↓
IQProcessor → 解析 Bookmarks
       ↓
ConversationRepository.createOrUpdate()
```

**需要改造**:
```dart
// 当前: 从 XMPP 获取
class SyncBookmarksUseCase {
  Future<void> execute() async {
    final bookmarks = await _xmppBookmarksRepo.getAll();  // ❌ 需要替换
    for (final bookmark in bookmarks) {
      await _conversationRepo.createOrUpdate(...);
    }
  }
}

// 改造后: 从业务 API 获取
class SyncConversationsUseCase {
  final BusinessConversationDataSource _businessApi;  // ✅ 新数据源

  Future<void> execute() async {
    final conversations = await _businessApi.getMyConversations();
    for (final conv in conversations) {
      await _conversationRepo.createOrUpdate(...);
    }
  }
}
```

**涉及文件**:
| 文件 | 改动 |
|------|------|
| `data_sync_coordinator.dart` | 替换 bookmarks 同步逻辑 |
| `bookmarks_sender.dart` | 可能废弃或仅用于群标记 |
| 新增 `business_conversation_datasource.dart` | 业务 API 调用 |
| 新增 `SyncConversationsUseCase` | 业务逻辑封装 |

---

### 2.2 群成员列表 - 业务提供

**当前代码路径**:
```
GroupDetailPage → 查询成员
       ↓
SendCoordinator.queryRoomAffiliations()
       ↓
RoomSender → MUC Admin IQ
       ↓
IQProcessor → 解析 affiliations
       ↓
GroupMembersDao.saveMembers()
```

**需要改造**:
```dart
// 当前: 从 MUC 获取
class GetGroupMembersUseCase {
  Future<List<GroupMember>> execute(String roomBareJid) async {
    await _sendCoordinator.queryRoomAffiliations(roomBareJid);  // ❌ XMPP
    return _groupMembersDao.getByRoomJid(roomBareJid);
  }
}

// 改造后: 从业务 API 获取
class GetGroupMembersUseCase {
  final BusinessGroupDataSource _businessApi;  // ✅ 新数据源

  Future<List<GroupMember>> execute(String groupId) async {
    // 业务 API 返回成员列表（包含业务角色）
    final members = await _businessApi.getGroupMembers(groupId);

    // 保存到本地（带业务角色信息）
    await _groupMembersDao.saveMembers(members);

    return members;
  }
}
```

**涉及文件**:
| 文件 | 改动 |
|------|------|
| `room_sender.dart` | 成员查询可能废弃 |
| `iq_processor.dart` | MUC Admin 响应处理调整 |
| `group_members_dao.dart` | 增加业务角色字段 |
| 新增 `business_group_datasource.dart` | 业务 API 调用 |
| 新增 `GetGroupMembersUseCase` | 业务逻辑封装 |

---

### 2.3 群管理操作 - 业务中转

**当前代码路径**:
```
设置管理员按钮
       ↓
SetAdminUseCase
       ↓
SendCoordinator.setRoomAffiliation(admin)
       ↓
RoomSender → MUC Admin IQ
       ↓
XMPP Server 直接修改
```

**需要改造**:
```dart
// 当前: 直接调 XMPP
class SetAdminUseCase {
  Future<Result> execute(SetAdminRequest request) async {
    await _sendCoordinator.setRoomAffiliation(
      request.roomJid,
      request.memberJid,
      MucAffiliation.admin,  // ❌ 直接修改 XMPP
    );
  }
}

// 改造后: 先调业务 API，再同步 XMPP
class SetGroupAdminUseCase {
  final BusinessGroupDataSource _businessApi;
  final SendCoordinator _sendCoordinator;

  Future<Result> execute(SetAdminRequest request) async {
    // 1. 先调业务 API（检查权限、记录日志等）
    final result = await _businessApi.setAdmin(
      groupId: request.groupId,
      userId: request.userId,
    );

    if (!result.success) {
      return Failure(result.error);  // 业务层拒绝
    }

    // 2. 业务 API 成功后，同步到 XMPP（可选）
    if (result.needsXmppSync) {
      await _sendCoordinator.setRoomAffiliation(
        request.roomJid,
        request.memberJid,
        MucAffiliation.admin,
      );
    }

    return Success();
  }
}
```

**涉及文件**:
| 文件 | 改动 |
|------|------|
| `set_admin_usecase.dart` | 增加业务 API 调用 |
| `remove_member_usecase.dart` | 增加业务 API 调用 |
| `transfer_owner_usecase.dart` | 增加业务 API 调用 |
| 新增 `business_group_datasource.dart` | 业务 API 调用 |

---

## 3. 拆分后的优势

### 3.1 UseCase 层的价值

```
┌─────────────────────────────────────────────────────────────────────────┐
│                    UseCase 层的隔离作用                                  │
├─────────────────────────────────────────────────────────────────────────┤
│                                                                          │
│    Presentation 层                                                       │
│    (不关心数据来自哪里)                                                   │
│           ↓                                                              │
│    ┌─────────────────────────────────────────────────────────────┐      │
│    │                      UseCase 层                              │      │
│    │                                                              │      │
│    │  GetGroupMembersUseCase                                      │      │
│    │  SetGroupAdminUseCase                                        │      │
│    │  SyncConversationsUseCase                                    │      │
│    │                                                              │      │
│    │  ✅ 可以灵活选择数据源                                        │      │
│    │  ✅ 可以组合多个数据源                                        │      │
│    │  ✅ 业务规则集中在这里                                        │      │
│    └──────────────────────────┬──────────────────────────────────┘      │
│                               │                                          │
│              ┌────────────────┼────────────────┐                        │
│              ↓                ↓                ↓                        │
│    ┌──────────────┐  ┌──────────────┐  ┌──────────────┐                │
│    │ Business API │  │ XMPP Layer  │  │ Local DB     │                │
│    │ DataSource   │  │ (whixp)     │  │ (Drift)      │                │
│    └──────────────┘  └──────────────┘  └──────────────┘                │
│                                                                          │
└─────────────────────────────────────────────────────────────────────────┘
```

### 3.2 对比：当前 vs 拆分后

| 场景 | 当前（未拆分） | 拆分后（有 UseCase） |
|------|---------------|---------------------|
| 切换会话数据源 | 需要改 `DataSyncCoordinator` 1,658 行中的某处 | 只改 `SyncConversationsUseCase` ~100 行 |
| 切换群成员数据源 | 需要改多个 Processor + Sender | 只改 `GetGroupMembersUseCase` ~80 行 |
| 增加业务权限检查 | 不知道加在哪里 | UseCase 开头加 |
| 单元测试 | 难以 mock | 每个 UseCase 独立测试 |

### 3.3 拆分的必要性结论

```
┌─────────────────────────────────────────────────────────────────────────┐
│                          结论                                            │
├─────────────────────────────────────────────────────────────────────────┤
│                                                                          │
│  ✅ 需要拆分的理由：                                                     │
│                                                                          │
│  1. 会话列表数据源需要替换                                                │
│     - 从 XMPP Bookmarks → 业务 API                                       │
│     - 需要 SyncConversationsUseCase 封装                                 │
│                                                                          │
│  2. 群成员数据源需要替换                                                  │
│     - 从 MUC Roster → 业务 API                                           │
│     - 需要 GetGroupMembersUseCase 封装                                   │
│                                                                          │
│  3. 群管理需要业务层中转                                                  │
│     - 业务权限检查 + XMPP 同步                                            │
│     - 需要 SetGroupAdminUseCase 等封装                                   │
│                                                                          │
│  4. 需要灵活切换/组合数据源                                               │
│     - 有的环境用纯 XMPP（开发测试）                                       │
│     - 有的环境用业务 API（生产）                                          │
│     - UseCase 可以通过依赖注入切换                                        │
│                                                                          │
└─────────────────────────────────────────────────────────────────────────┘
```

---

## 4. 重构路径建议

### 4.1 第一步：定义抽象接口

```dart
/// 会话数据源抽象
abstract class ConversationDataSource {
  Future<List<ConversationDto>> getMyConversations();
  Future<void> createConversation(CreateConversationRequest request);
}

/// XMPP 实现（当前）
class XmppConversationDataSource implements ConversationDataSource {
  // 使用 Bookmarks
}

/// 业务 API 实现（新增）
class BusinessConversationDataSource implements ConversationDataSource {
  // 调用业务 API
}
```

### 4.2 第二步：创建 UseCase 封装

```dart
class SyncConversationsUseCase {
  final ConversationDataSource _dataSource;  // 可注入不同实现
  final ConversationRepository _repo;

  Future<Result> execute() async {
    final conversations = await _dataSource.getMyConversations();
    // ...
  }
}
```

### 4.3 第三步：通过 Provider 注入

```dart
final conversationDataSourceProvider = Provider<ConversationDataSource>((ref) {
  final config = ref.watch(appConfigProvider);

  if (config.useBusinessApi) {
    return BusinessConversationDataSource(ref.watch(businessApiProvider));
  } else {
    return XmppConversationDataSource(ref.watch(xmppClientProvider));
  }
});
```

---

## 5. 涉及的文件清单

### 5.1 需要重构/拆分的文件

| 优先级 | 文件 | 原因 |
|--------|------|------|
| **P0** | `data_sync_coordinator.dart` | 会话同步逻辑需要替换数据源 |
| **P0** | `get_group_members_usecase.dart` (新建) | 群成员需要从业务 API 获取 |
| **P0** | `set_admin_usecase.dart` | 需要增加业务 API 中转 |
| **P1** | `remove_member_usecase.dart` | 需要增加业务 API 中转 |
| **P1** | `transfer_owner_usecase.dart` | 需要增加业务 API 中转 |
| **P1** | `invite_member_usecase.dart` | 需要增加业务 API 中转 |

### 5.2 需要新建的文件

| 文件 | 职责 |
|------|------|
| `business_conversation_datasource.dart` | 业务 API - 会话 |
| `business_group_datasource.dart` | 业务 API - 群组 |
| `sync_conversations_usecase.dart` | 会话同步 UseCase |
| `get_group_members_usecase.dart` | 群成员获取 UseCase |
| `business_group_admin_usecase.dart` | 群管理中转 UseCase |

---

## 6. 总结

`★ Insight ─────────────────────────────────────`

**你的需求改变了重构的性质**：

| 之前 | 现在 |
|------|------|
| 重构是为了"代码规范" | 重构是为了**支持业务需求** |
| 可做可不做 | **必须做** |
| 纯技术收益 | 业务可行性收益 |

**UseCase 层的核心价值**：
1. **隔离数据源** - Presentation 层不关心数据来自 XMPP 还是业务 API
2. **组合数据源** - 群管理可以 业务API + XMPP 组合
3. **便于切换** - 通过依赖注入切换实现
4. **便于测试** - 可以 mock 不同数据源

**建议的执行顺序**：
1. 先定义 `DataSource` 抽象接口
2. 创建业务 API 实现类
3. 创建 UseCase 封装
4. 最后拆分 `DataSyncCoordinator`

`─────────────────────────────────────────────────`
