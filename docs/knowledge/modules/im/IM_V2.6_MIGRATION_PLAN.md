# IM v2.6 数据架构迁移方案（渐进式显示 + 批量请求优化版）

> 创建时间: 2025-12-16
> 最后更新: 2025-12-16 18:30
> 目标: 完成 v7 数据架构迁移，实现渐进式UI显示 + 智能批量请求

---

## 📊 现状评估

### 当前表结构状态

| 表名 | v7 状态 | 问题 |
|------|---------|------|
| `ImUserCache` | ✅ 已存在 | 已实现但未充分使用 |
| `ImRoster` | ✅ 已存在 | 已实现但未充分使用 |
| `GroupMembers` | ⚠️ 部分冗余 | 包含 uid 和 nickname 字段（应从 ImUserCache 获取） |
| `Contacts` | ⚠️ 待废弃 | 功能已被 ImUserCache + ImRoster 替代 |
| `ImUserProfiles` | ⚠️ 待废弃 | 功能已被 ImUserCache 替代 |

### 代码实现状态

| 组件 | 状态 | 说明 |
|------|------|------|
| `ImUserCacheDao` | ✅ 已完成 | 完整的 CRUD，支持批量操作 |
| `ImRosterDao` | ✅ 已完成 | 完整的订阅关系管理 |
| `GroupsDao` | ⚠️ 需更新 | 仍使用 GroupMembers 的 uid/nickname 字段 |
| `MessageProcessorHelpers` | ⚠️ 需优化 | isSentByMe 判断可优化 |
| `DataSyncCoordinator` | ⚠️ 需重构 | 阻塞式同步，未实现渐进式显示 |

### 业务 API 支持状态

| 群组类型 | 成员信息 API | 返回格式 | 状态 |
|---------|-------------|---------|------|
| **班级群** | `GET /api/v1/classes/{classId}/members` | `[{id, bareJid, nickname, avatar, gender}]` | ✅ 已有 |
| **非班级群** | `POST /api/v1/users/batch-jid` | 同上 | ✅ 已有 |

---

## 🎯 目标架构

### 数据表职责分离

```
┌──────────────────┐
│  ImUserCache     │  全局用户详情缓存
│  - bareJid (PK)  │  - nickname (用户昵称，非群昵称)
│  - uid           │  - avatar (头像)
│  - nickname      │  - gender (性别)
│  - avatar        │
│  - gender        │
└──────────────────┘
         ▲
         │ 外键引用（逻辑）
         │
┌──────────────────┐
│  ImRoster        │  XMPP 好友关系
│  - bareJid (PK)  │  - subscription (both/from/to/none)
│  - uid           │  - rosterGroups (分组)
│  - subscription  │
│  - rosterGroups  │
└──────────────────┘
         ▲
         │ 外键引用（逻辑）
         │
┌──────────────────┐
│  GroupMembers    │  群组成员关系（精简版）
│  - roomBareJid   │  - role (owner/admin/member)
│  - memberBareJid │  - isOnline (当前在线状态)
│  ❌ uid (删除)   │  - isAnonymous (是否匿名)
│  ❌ nickname     │  - joinedAt (加入时间)
│   (删除)         │  - leftAt (退出时间，软删除)
│  - role          │
└──────────────────┘
```

**关键变化**：
- ✅ `GroupMembers` 删除 `uid` 和 `nickname` 字段
- ✅ 用户详情统一从 `ImUserCache` 获取
- ✅ XMPP 订阅关系在 `ImRoster` 管理
- ✅ `GroupMembers` 仅存储群组关系元数据

---

## 📋 迁移阶段

### 阶段 1: 表结构迁移 (1-2 小时)

#### 1.1 修改 `GroupMembers` 表

**文件**: `lib/features/im_v2/data/database/tables.dart`

```dart
// 当前（lines 305-350）
class GroupMembers extends Table {
  TextColumn get roomBareJid => text()();
  TextColumn get memberBareJid => text()();
  IntColumn get uid => integer().nullable()();  // ❌ 删除
  TextColumn get nickname => text().nullable()();  // ❌ 删除
  TextColumn get role => text().withDefault(const Constant('member'))();
  BoolColumn get isOnline => boolean().withDefault(const Constant(false))();
  BoolColumn get isAnonymous => boolean().withDefault(const Constant(false))();
  DateTimeColumn get joinedAt => dateTime().nullable()();
  DateTimeColumn get leftAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {roomBareJid, memberBareJid};
}

// 目标（v2.6）
class GroupMembers extends Table {
  TextColumn get roomBareJid => text()();
  TextColumn get memberBareJid => text()();
  // uid 和 nickname 字段已删除
  TextColumn get role => text().withDefault(const Constant('member'))();
  BoolColumn get isOnline => boolean().withDefault(const Constant(false))();
  BoolColumn get isAnonymous => boolean().withDefault(const Constant(false))();
  DateTimeColumn get joinedAt => dateTime().nullable()();
  DateTimeColumn get leftAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {roomBareJid, memberBareJid};
}
```

#### 1.2 生成数据库迁移

```bash
# 1. 更新 schema version
# 文件: lib/features/im_v2/data/database/app_database.dart
# @DriftDatabase(
#   tables: [...],
#   schemaVersion: 8,  // 7 → 8
# )

# 2. 生成迁移 SQL
flutter pub run build_runner build --delete-conflicting-outputs
```

**迁移 SQL**:

```sql
-- schema version 7 → 8
-- Step 1: 迁移现有数据到 ImUserCache（如果 uid/nickname 不为空）
INSERT OR IGNORE INTO im_user_cache (bare_jid, uid, nickname, updated_at)
SELECT
  member_bare_jid,
  uid,
  nickname,
  CURRENT_TIMESTAMP
FROM group_members
WHERE uid IS NOT NULL OR nickname IS NOT NULL;

-- Step 2: 创建新表（不含 uid/nickname）
CREATE TABLE group_members_new (
  room_bare_jid TEXT NOT NULL,
  member_bare_jid TEXT NOT NULL,
  role TEXT NOT NULL DEFAULT 'member',
  is_online INTEGER NOT NULL DEFAULT 0,
  is_anonymous INTEGER NOT NULL DEFAULT 0,
  joined_at INTEGER,
  left_at INTEGER,
  PRIMARY KEY (room_bare_jid, member_bare_jid)
);

-- Step 3: 迁移数据
INSERT INTO group_members_new
  (room_bare_jid, member_bare_jid, role, is_online, is_anonymous, joined_at, left_at)
SELECT
  room_bare_jid, member_bare_jid, role, is_online, is_anonymous, joined_at, left_at
FROM group_members;

-- Step 4: 替换旧表
DROP TABLE group_members;
ALTER TABLE group_members_new RENAME TO group_members;

-- Step 5: 创建索引
CREATE INDEX idx_group_members_room ON group_members(room_bare_jid);
CREATE INDEX idx_group_members_member ON group_members(member_bare_jid);
```

#### 1.3 更新 DAO 方法

**文件**: `lib/features/im_v2/data/database/daos/groups_dao.dart`

```dart
// 新增：获取群成员（带用户详情）
Future<List<GroupMemberWithUserInfo>> getActiveGroupMembersWithInfo(
  String roomBareJid,
) async {
  final query = select(groupMembers).join([
    leftOuterJoin(
      imUserCache,
      imUserCache.bareJid.equalsExp(groupMembers.memberBareJid),
    ),
  ])
    ..where(groupMembers.roomBareJid.equals(roomBareJid))
    ..where(groupMembers.leftAt.isNull());

  final results = await query.get();

  return results.map((row) {
    final member = row.readTable(groupMembers);
    final userInfo = row.readTableOrNull(imUserCache);

    return GroupMemberWithUserInfo(
      member: member,
      nickname: userInfo?.nickname ?? JidHelper.getJidLocalpart(member.memberBareJid) ?? '',
      avatar: userInfo?.avatar,
      uid: userInfo?.uid,
    );
  }).toList();
}
```

---

### 阶段 2: 渐进式显示优化 ⭐ 核心改进 (4-6 小时)

#### 2.1 核心设计理念

**✅ UI 可见即显示**：
- 不等待所有数据完备
- 本地数据优先（0.5秒）
- 远程数据渐进追加（3秒+）
- 后台异步补全（不阻塞）

**✅ 业务信息优先**：
- 不显示 bareJid 等技术细节
- 必须有 title/nickname/avatar 才显示
- 会话 title 生成规则明确

**✅ 数据来源分层**：
```
本地数据（立即显示）
  ├─ Conversations（有 title）
  ├─ ImUserCache（有 nickname、avatar）
  └─ Messages（最新 10 条）

远程数据（渐进追加）
  ├─ Bookmarks（XMPP 群聊列表）
  ├─ Classes（班级信息 + 成员）
  └─ Roster（好友列表）

后台数据（异步加载）
  ├─ 加入群聊（逐个）
  ├─ 群成员信息（批量）
  └─ MAM 历史消息（分页）
```

#### 2.2 优化后的启动流程

```dart
// 文件: lib/features/im_v2/data/coordinators/data_sync_coordinator.dart

Future<void> startSync() async {
  try {
    // ═══════════════════════════════════════════════
    // 阶段 0: 快速显示本地数据（0.5秒）⭐ 立即可用
    // ═══════════════════════════════════════════════

    _displayLocalDataImmediately();  // 不等待，立即显示

    // ═══════════════════════════════════════════════
    // 阶段 1: 并行获取远程数据（2-3秒）⚠️ 时序保障
    // ═══════════════════════════════════════════════

    _logPerformance('开始并行获取远程数据');
    final dataBundle = await _fetchAllDataSources();  // 并行
    _logPerformance('远程数据获取完成');

    // ═══════════════════════════════════════════════
    // 阶段 2: 内存合并数据（0.1秒）
    // ═══════════════════════════════════════════════

    _logPerformance('开始合并数据');
    final mergedData = _mergeAndPrepareData(dataBundle);
    _logPerformance('数据合并完成');

    // ═══════════════════════════════════════════════
    // 阶段 3: 批量写入数据库（0.5秒）✅ classId 已填充
    // ═══════════════════════════════════════════════

    _logPerformance('开始批量写入');
    await _batchWriteToDatabase(mergedData);
    _logPerformance('批量写入完成');

    // ✅ 关键：此时 Groups.classId 已正确填充

    // ═══════════════════════════════════════════════
    // 阶段 4: 发现新会话并渐进追加（0.5秒）⭐ 渐进式
    // ═══════════════════════════════════════════════

    await _discoverAndDisplayNewConversations();

    // ═══════════════════════════════════════════════
    // 阶段 5: 后台并行执行（不阻塞 UI）⭐ 非阻塞
    // ═══════════════════════════════════════════════

    // 并行执行：群成员同步 + 加入群聊
    Future.wait([
      // 线程 A: 群成员信息同步（2-3秒）
      _syncAllGroupMembersBackground(),

      // 线程 B: 加入群聊（8-10秒，渐进式）
      _joinBookmarkedRoomsBackground(),
    ]);

    // ═══════════════════════════════════════════════
    // 阶段 6: MAM 同步（后台，优先活跃会话）⭐ 异步
    // ═══════════════════════════════════════════════

    _syncAllMamBackground();  // 不等待

  } catch (e) {
    _logger.error('数据同步失败', error: e);
    _eventBus.emit(DataSyncFailed(error: e));
  }
}
```

#### 2.3 阶段 0: 快速显示本地数据

```dart
void _displayLocalDataImmediately() {
  Future(() async {
    try {
      // 1. 读取本地会话（有 title 的）
      final conversations = await _conversationsDao.getAll();

      // 2. 读取用户缓存（有 nickname/avatar 的）
      final userCache = await _imUserCacheDao.getAll();

      // 3. 读取每个会话的最新 10 条消息
      final conversationsWithMessages = await Future.wait(
        conversations.map((conv) async {
          final messages = await _messagesDao.getLatestMessages(
            conv.bareJid,
            limit: 10,
          );
          return (conv, messages);
        }),
      );

      // 4. 过滤：只显示有业务信息的会话
      final displayableConversations = conversationsWithMessages.where((item) {
        final conv = item.$1;
        return _canDisplayConversation(conv);
      }).toList();

      // 5. 立即通知 UI 显示
      _eventBus.emit(LocalDataReady(
        conversations: displayableConversations.map((e) => e.$1).toList(),
        messagesMap: Map.fromEntries(
          displayableConversations.map((e) => MapEntry(e.$1.bareJid, e.$2)),
        ),
      ));

      _logger.info('本地数据已显示: ${displayableConversations.length} 个会话');
    } catch (e) {
      _logger.error('本地数据加载失败', error: e);
    }
  });
}

/// 判断会话是否可以显示（不显示 bareJid 等技术信息）
bool _canDisplayConversation(Conversation conv) {
  // 1. 必须有业务可见的 title（不能只有 bareJid）
  if (conv.title == null || conv.title!.isEmpty) {
    return false;
  }

  // 2. 群聊：至少有一个成员有用户信息
  if (conv.type == ConversationType.groupChat) {
    final members = _getCachedGroupMembers(conv.bareJid);
    return members.isNotEmpty && members.any((m) =>
      m.nickname != null || m.avatar != null
    );
  }

  // 3. 单聊：对方有用户信息
  if (conv.type == ConversationType.single) {
    final userInfo = _getCachedUserInfo(conv.bareJid);
    return userInfo != null &&
           (userInfo.nickname != null || userInfo.avatar != null);
  }

  return true;
}
```

#### 2.4 阶段 1-3: 并行获取 + 合并 + 写入（时序保障）

```dart
// 1. 并行获取所有数据源
Future<_SyncDataBundle> _fetchAllDataSources() async {
  final results = await Future.wait([
    _sendCoordinator.getBookmarks(),        // XMPP Bookmarks
    _classJidsFetcher?.call() ?? Future.value([]),  // ⭐ 班级 API
    _sendCoordinator.getRoster(),           // XMPP Roster
  ]);

  return _SyncDataBundle(
    bookmarks: results[0] as List<ConferenceBookmark>,
    classes: results[1] as List<ClassInfo>,  // ⭐ 包含 classId 映射
    rosterItems: results[2] as List<RosterItem>,
  );
}

// 2. 内存合并数据（构建完整 classId 映射）
_MergedData _mergeAndPrepareData(_SyncDataBundle bundle) {
  // 2.1 创建班级 JID → classId 映射
  final classIdMap = Map.fromEntries(
    bundle.classes.map((c) => MapEntry(
      JidHelper.normalizeBareJid(c.classBareJid),
      c.classId,
    )),
  );

  // 2.2 合并所有群组 JID
  final allGroupJids = <String>{
    ...bundle.bookmarks.map((b) => JidHelper.normalizeBareJid(b.jid)),
    ...bundle.classes.map((c) => JidHelper.normalizeBareJid(c.classBareJid)),
  };

  // 2.3 构建 GroupsCompanion（完整数据，含 classId）
  final groupCompanions = allGroupJids.map((jid) {
    final bookmark = bundle.bookmarks.firstWhereOrNull(
      (b) => JidHelper.normalizeBareJid(b.jid) == jid,
    );
    final classId = classIdMap[jid];  // ⭐ 关键：classId 已准备好

    return GroupsCompanion.insert(
      roomBareJid: jid,
      name: bookmark?.name ?? _getDefaultGroupName(jid, classId),
      classId: Value(classId),  // ✅ 一次性写入 classId
      syncedAt: Value(DateTime.now()),
    );
  }).toList();

  // ... 其他 Companion 构建

  return _MergedData(
    groupCompanions: groupCompanions,
    conversationCompanions: conversationCompanions,
    rosterCompanions: rosterCompanions,
    userCacheCompanions: userCacheCompanions,
  );
}

// 3. 批量写入数据库
Future<void> _batchWriteToDatabase(_MergedData data) async {
  await _db.transaction(() async {
    await _db.batch((batch) {
      for (final companion in data.groupCompanions) {
        batch.insert(_db.groups, companion, mode: InsertMode.insertOrReplace);
      }
      // ... 其他批量插入
    });
  });

  // ✅ 关键：此时 Groups.classId 已正确填充
}
```

#### 2.5 阶段 4: 发现新会话并渐进追加

```dart
Future<void> _discoverAndDisplayNewConversations() async {
  // 1. 获取所有远程群组 JID
  final remoteJids = await _groupsDao.getAllGroupJids();

  // 2. 获取本地已有会话
  final localConvs = await _conversationsDao.getAll();
  final localJids = localConvs.map((c) => c.bareJid).toSet();

  // 3. 发现新会话
  final newJids = remoteJids.toSet().difference(localJids);

  // 4. 为每个新会话生成 title 并拉取成员信息
  for (final jid in newJids) {
    try {
      final group = await _groupsDao.getGroup(jid);
      if (group == null) continue;

      // 4.1 生成会话 title
      final title = await _generateConversationTitle(group);

      // 4.2 拉取成员信息（确保有用户信息才显示）
      final hasMembers = await _fetchGroupMembersInfo(jid, group.classId);

      // 4.3 只有有 title 和成员信息才创建会话
      if (title != null && hasMembers) {
        await _conversationsDao.insert(
          ConversationsCompanion.insert(
            bareJid: jid,
            title: Value(title),
            type: Value(ConversationType.groupChat),
          ),
        );

        // 4.4 拉取最新 10 条消息
        final messages = await _messagesDao.getLatestMessages(jid, limit: 10);

        // 4.5 通知 UI：新会话可显示
        _eventBus.emit(NewConversationReady(
          bareJid: jid,
          title: title,
          messages: messages,
        ));
      }
    } catch (e) {
      _logger.error('新会话创建失败: $jid', error: e);
    }
  }
}

/// 生成会话 title（不使用 bareJid）
Future<String?> _generateConversationTitle(Group group) async {
  // 班级群：使用班级名称
  if (group.classId != null) {
    // 从 Classes API 获取班级名称
    final className = await _getClassName(group.classId);
    if (className != null) return className;
  }

  // 非班级群：使用 Bookmark.name
  if (group.name != null && group.name!.isNotEmpty) {
    return group.name;
  }

  // 使用成员列表生成："张三、李四、王五"
  final members = await _imUserCacheDao.getByGroupJid(group.roomBareJid);
  if (members.isNotEmpty) {
    final names = members
        .take(3)
        .map((m) => m.nickname ?? JidHelper.getJidLocalpart(m.bareJid) ?? '未知')
        .join('、');
    return members.length > 3 ? '$names等' : names;
  }

  // 默认
  return '讨论组';
}

/// 拉取群成员信息（确保有用户信息）
Future<bool> _fetchGroupMembersInfo(String roomBareJid, String? classId) async {
  try {
    List<MemberInfo> members;

    // ⭐ 关键：根据 classId 判断群类型（此时 classId 已存在）
    if (classId != null) {
      // 班级群：直接调用班级 API
      members = await _api.getClassMembers(classId);
    } else {
      // 非班级群：先获取 occupants，再批量查询用户信息
      final occupants = await _xmpp.getOccupants(roomBareJid);
      final bareJids = occupants
          .map((o) => JidHelper.toBareJid(o.jid))
          .toList();

      // ⭐ 新增 API
      members = await _api.batchGetUsersByJids(bareJids);
    }

    // 批量写入 ImUserCache
    await _imUserCacheDao.batchUpsert(
      members.map((m) => ImUserCacheCompanion.insert(
        bareJid: m.bareJid,
        uid: Value(m.id),
        nickname: Value(m.nickname),
        avatar: Value(m.avatar),
        gender: Value(m.gender),
      )).toList(),
    );

    // 批量写入 GroupMembers（仅关系数据）
    await _groupsDao.batchInsertGroupMembers(
      roomBareJid: roomBareJid,
      memberBareJids: members.map((m) => m.bareJid).toList(),
    );

    return members.isNotEmpty;
  } catch (e) {
    _logger.error('群成员信息拉取失败: $roomBareJid', error: e);
    return false;
  }
}
```

#### 2.6 动态新群组发现与处理 ⭐ 新增场景

**触发场景**：
- 交作业通知
- 群邀请
- Presence 通知（有人邀请你加入群）
- XMPP 消息中出现未知的 roomBareJid

**核心要求**：
- ✅ 发现新群 → 重新拉取班级列表（可能有多个新班级）
- ✅ 批量加载群成员信息
- ✅ **强制等待业务数据**：UI 必须有真实业务信息才显示，不显示 bareJid/uid
- ✅ 无法解析 → nickname 留空 + 兜底头像
- ✅ 历史遗留：occupation nickname 可能是业务昵称，需映射

```dart
/// 动态新群组发现处理器
class DynamicGroupDiscoveryHandler {
  final GroupsDao _groupsDao;
  final ConversationsDao _conversationsDao;
  final ImUserCacheDao _imUserCacheDao;
  final ApiClient _api;
  final EventBus _eventBus;
  final Logger _logger;

  /// 处理新群组发现事件（交作业、群邀请等）
  Future<void> handleNewGroupDiscovered({
    required String roomBareJid,
    String? source,  // 'homework', 'invitation', 'presence'
  }) async {
    try {
      _logger.info('发现新群组: $roomBareJid (来源: $source)');

      // ═══════════════════════════════════════════════
      // Step 1: 检查是否已存在（避免重复处理）
      // ═══════════════════════════════════════════════

      final existingGroup = await _groupsDao.getGroup(roomBareJid);
      if (existingGroup != null) {
        _logger.info('群组已存在，跳过');
        return;
      }

      // ═══════════════════════════════════════════════
      // Step 2: 重新拉取班级列表（可能有多个新班级群）⭐ 关键
      // ═══════════════════════════════════════════════

      _logger.info('重新拉取班级列表，检查是否有其他新群组');
      final classes = await _api.getClasses();

      // 识别所有新群组（不在本地的）
      final localGroupJids = (await _groupsDao.getAllGroupJids()).toSet();
      final newClassGroups = classes.where(
        (c) => !localGroupJids.contains(
          JidHelper.normalizeBareJid(c.classBareJid),
        ),
      ).toList();

      if (newClassGroups.isEmpty && !localGroupJids.contains(roomBareJid)) {
        // 当前群不是班级群，但也是新的
        newClassGroups.add(ClassInfo(
          classId: null,
          classBareJid: roomBareJid,
          className: null,  // 稍后从 Bookmark 获取
        ));
      }

      _logger.info('发现 ${newClassGroups.length} 个新群组（含当前）');

      // ═══════════════════════════════════════════════
      // Step 3: 批量处理新群组（写入 Groups 表）
      // ═══════════════════════════════════════════════

      final groupCompanions = <GroupsCompanion>[];
      for (final classInfo in newClassGroups) {
        final normalizedJid = JidHelper.normalizeBareJid(classInfo.classBareJid);

        // 尝试从 Bookmarks 获取群名称
        String? groupName = classInfo.className;
        if (groupName == null) {
          final bookmark = await _xmpp.getBookmark(normalizedJid);
          groupName = bookmark?.name;
        }

        groupCompanions.add(GroupsCompanion.insert(
          roomBareJid: normalizedJid,
          name: groupName ?? '讨论组',  // 兜底名称
          classId: Value(classInfo.classId),
          syncedAt: Value(DateTime.now()),
        ));
      }

      // 批量写入 Groups
      await _groupsDao.batchInsertOrReplace(groupCompanions);

      // ═══════════════════════════════════════════════
      // Step 4: 批量拉取群成员信息 ⭐ 关键
      // ═══════════════════════════════════════════════

      final groupsWithMembers = <String, List<MemberInfo>>{};

      for (final classInfo in newClassGroups) {
        final normalizedJid = JidHelper.normalizeBareJid(classInfo.classBareJid);

        try {
          List<MemberInfo> members;

          if (classInfo.classId != null) {
            // 班级群：调用班级成员 API
            members = await _api.getClassMembers(classInfo.classId);
          } else {
            // 非班级群：先获取 occupants，再批量查询
            final occupants = await _xmpp.getOccupants(normalizedJid);
            final bareJids = occupants
                .map((o) => JidHelper.toBareJid(o.jid))
                .toList();

            members = await _api.batchGetUsersByJids(bareJids);
          }

          groupsWithMembers[normalizedJid] = members;

          // 批量写入 ImUserCache
          await _imUserCacheDao.batchUpsert(
            members.map((m) => ImUserCacheCompanion.insert(
              bareJid: m.bareJid,
              uid: Value(m.id),
              nickname: Value(m.nickname),
              avatar: Value(m.avatar),
              gender: Value(m.gender),
            )).toList(),
          );

          // 批量写入 GroupMembers（仅关系）
          await _groupsDao.batchInsertGroupMembers(
            roomBareJid: normalizedJid,
            memberBareJids: members.map((m) => m.bareJid).toList(),
          );

          _logger.info('群成员信息已加载: $normalizedJid (${members.length} 人)');
        } catch (e) {
          _logger.error('群成员信息加载失败: $normalizedJid', error: e);
          // ✅ 容错：单个群失败不影响其他群
        }
      }

      // ═══════════════════════════════════════════════
      // Step 5: 只显示有业务信息的群组 ⭐ 强制规则
      // ═══════════════════════════════════════════════

      for (final entry in groupsWithMembers.entries) {
        final roomBareJid = entry.key;
        final members = entry.value;

        // 检查：是否有业务信息
        final hasBusinessInfo = await _hasBusinessInfo(roomBareJid, members);

        if (hasBusinessInfo) {
          // ✅ 有业务信息 → 创建会话并通知 UI
          final group = await _groupsDao.getGroup(roomBareJid);
          final title = await _generateConversationTitle(group!);

          await _conversationsDao.insert(
            ConversationsCompanion.insert(
              bareJid: roomBareJid,
              title: Value(title),
              type: Value(ConversationType.groupChat),
            ),
          );

          // 拉取最新 10 条消息
          final messages = await _messagesDao.getLatestMessages(
            roomBareJid,
            limit: 10,
          );

          // 通知 UI：新会话可显示
          _eventBus.emit(NewConversationReady(
            bareJid: roomBareJid,
            title: title ?? '讨论组',
            messages: messages,
          ));

          _logger.info('新会话已就绪: $roomBareJid');
        } else {
          // ❌ 无业务信息 → 不显示，等待后续更新
          _logger.warning('群组缺少业务信息，暂不显示: $roomBareJid');
        }
      }

      // ═══════════════════════════════════════════════
      // Step 6: 后台加入群聊（不阻塞 UI）
      // ═══════════════════════════════════════════════

      for (final jid in groupsWithMembers.keys) {
        _joinRoomBackground(jid);
      }
    } catch (e) {
      _logger.error('新群组处理失败: $roomBareJid', error: e);
      // ✅ 容错：不抛出异常
    }
  }

  /// 检查群组是否有业务信息（可显示）
  Future<bool> _hasBusinessInfo(String roomBareJid, List<MemberInfo> members) async {
    // 1. 检查群名称（不能只有 bareJid）
    final group = await _groupsDao.getGroup(roomBareJid);
    if (group?.name == null || group!.name!.isEmpty) {
      return false;
    }

    // 2. 检查至少有一个成员有业务信息
    if (members.isEmpty) {
      return false;
    }

    final hasValidMember = members.any(
      (m) => m.nickname != null && m.nickname!.isNotEmpty,
    );

    return hasValidMember;
  }

  /// 后台加入群聊（不阻塞）
  void _joinRoomBackground(String roomBareJid) {
    Future(() async {
      try {
        await _xmpp.joinRoom(roomBareJid);
        _eventBus.emit(GroupJoined(roomBareJid: roomBareJid));
      } catch (e) {
        _logger.error('加入群聊失败: $roomBareJid', error: e);
      }
    });
  }
}
```

#### 2.6.1 UI 显示强制规则 ⭐ 核心原则

**🚫 强制约束：宁可空，不显示标识字段**

**判断标准：基于字段来源，而非格式 ⭐ 重要纠正**

| 字段类别 | 示例字段 | 是否显示 | 说明 |
|---------|---------|---------|------|
| **业务可显示字段** | `nickname`, `avatar`, `className`, `gender` | ✅ 显示 | 来自 API 的业务数据 |
| **标识字段** | `id`, `uid`, `classId`, `bareJid`, `classBareJid`, `roomBareJid` | ❌ 禁止显示 | 来自 API 但是标识类字段 |
| **本地生成字段** | 本地 JID、本地 UID | ❌ 禁止显示 | 本地生成的技术字段 |
| **占位符** | `""`, `"讨论组"`, `"加载中..."` | ✅ 显示 | 无业务数据时的兜底 |

**API 字段分类示例**：

```json
// /api/v1/classes/{classId}/members
{
  "id": 16,                     // ❌ 标识字段，禁止显示
  "bareJid": "user16@domain",   // ❌ 标识字段，禁止显示
  "nickname": "张三",            // ✅ 业务字段，可以显示
  "avatar": "http://...",       // ✅ 业务字段，可以显示
  "gender": 2                   // ✅ 业务字段，可以显示（但不直接显示数字，转为图标）
}

// 班级信息
{
  "classId": "abc123",          // ❌ 标识字段，禁止显示
  "classBareJid": "room@conf",  // ❌ 标识字段，禁止显示
  "className": "高一1班",        // ✅ 业务字段，可以显示
  "classAvatar": "http://..."   // ✅ 业务字段，可以显示
}
```

**无业务数据的处理策略 ⭐⭐⭐ 重要变化**：

```
❌ 旧策略（错误）：
无业务数据 → 不显示会话 → 阻塞 IM 数据拉取
→ 问题：业务 API 一直不返回 → 会话永远不显示

✅ 新策略（正确）：
无业务数据 → 继续拉取 IM 数据 → 显示占位符 → 业务数据返回后渐进刷新

流程：
1. 发现会话 → 立即拉取消息（不等待业务数据）
2. 先显示占位符（"讨论组"、空头像、"加载中..."）
3. 后台异步拉取业务数据（nickname、className 等）
4. 业务数据返回 → 刷新 UI（占位符 → 真实业务信息）
```

**示例**：

```
✅ 正确显示：
- "张三、李四、王五"（业务 nickname）
- "高一1班"（业务 className）
- "讨论组"（占位符，无业务数据时）
- "加载中..."（占位符，业务数据请求中）
- ""（空字符串，nickname 留空）

❌ 错误显示：
- "user123@xmpp.domain"（bareJid 标识字段）
- "123"（id/uid 标识字段）
- "abc-def-123"（classId 标识字段）
```

```dart
/// 会话列表显示规则（基于字段来源）
class ConversationDisplayRules {
  /// 标识字段列表（来自 API 但不可显示）
  static const identifierFields = {
    'id', 'uid', 'classId', 'bareJid', 'classBareJid',
    'roomBareJid', 'memberBareJid', 'userId', 'groupId',
    'localPart',  // XMPP JID 的 localPart
  };

  /// 判断字段值是否可能是标识字段（辅助判断）
  static bool looksLikeIdentifier(String value) {
    // 1. 检查是否包含 @ 符号（bareJid 格式）
    if (value.contains('@')) return true;

    // 2. 检查是否全是数字（uid）
    if (RegExp(r'^\d+$').hasMatch(value)) return true;

    // 3. 检查是否是 UUID 格式
    if (RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
        caseSensitive: false).hasMatch(value)) {
      return true;
    }

    return false;
  }

  /// 会话显示策略（占位符 + 渐进刷新）⭐ 核心变化
  static ConversationDisplayInfo getDisplayInfo({
    required Conversation conv,
    List<GroupMember>? members,
    bool hasBusinessData = false,  // ⭐ 是否有业务数据
  }) {
    String title;
    String? avatar;
    bool showPlaceholder = false;
    bool isLoading = false;

    if (!hasBusinessData) {
      // ⭐ 无业务数据：显示占位符（不阻塞 IM 数据）
      title = '讨论组';  // 占位符
      avatar = 'assets/images/default_group_avatar.png';
      showPlaceholder = true;
      isLoading = true;  // 显示加载状态
    } else {
      // ✅ 有业务数据：显示真实信息
      title = conv.title ?? '';

      // 检查 title 是否看起来像标识字段
      if (title.isEmpty || looksLikeIdentifier(title)) {
        // 是标识字段 → 使用成员昵称生成 title
        title = _generateTitleFromMembers(members) ?? '讨论组';
      }

      // Avatar
      if (conv.type == ConversationType.single && members?.isNotEmpty == true) {
        final member = members!.first;
        avatar = member.avatar;  // ✅ 业务字段，可显示
      } else if (conv.type == ConversationType.groupChat) {
        avatar = conv.groupAvatar;  // ✅ 业务字段，可显示
      }
      avatar ??= 'assets/images/default_group_avatar.png';
    }

    // Subtitle（最后一条消息）
    String subtitle = conv.lastMessageContent ?? '';
    if (subtitle.isEmpty) {
      subtitle = isLoading ? '加载中...' : '暂无消息';
    }

    return ConversationDisplayInfo(
      title: title,
      avatar: avatar,
      subtitle: subtitle,
      showPlaceholder: showPlaceholder,  // ⭐ 是否显示占位符样式（灰色、斜体）
      isLoading: isLoading,  // ⭐ 是否显示加载动画
      canDisplay: true,  // ⭐ 总是可以显示（占位或真实）
    );
  }

  /// 从成员列表生成 title（只使用业务字段）
  static String? _generateTitleFromMembers(List<GroupMember>? members) {
    if (members == null || members.isEmpty) return null;

    // ✅ 只使用业务字段 nickname，忽略标识字段
    final names = members
        .take(3)
        .map((m) => m.nickname)  // nickname 是业务字段
        .where((n) => n != null && n!.isNotEmpty && !looksLikeIdentifier(n!))
        .cast<String>()
        .toList();

    if (names.isEmpty) return null;

    return members.length > 3 ? '${names.join('、')}等' : names.join('、');
  }
}

/// 会话显示信息
class ConversationDisplayInfo {
  final String title;
  final String avatar;
  final String subtitle;
  final bool showPlaceholder;  // ⭐ 是否显示占位符样式
  final bool isLoading;  // ⭐ 是否正在加载业务数据
  final bool canDisplay;  // ⭐ 是否可以显示（总是 true，占位或真实）

  ConversationDisplayInfo({
    required this.title,
    required this.avatar,
    required this.subtitle,
    this.showPlaceholder = false,
    this.isLoading = false,
    this.canDisplay = true,
  });
}
```

#### 2.6.2 历史 Nickname 迁移策略 ⭐ 遗留问题

**问题**：历史消息中 occupation 的 nickname 可能是业务昵称（而非 bareJid localPart）

**影响**：isSentByMe 判断可能不准确

**解决方案**：
```dart
/// 历史 nickname 迁移（一次性数据修复）
class HistoricalNicknameMigration {
  /// 修复历史消息中的业务昵称
  Future<void> migrateHistoricalNicknames() async {
    _logger.info('开始修复历史 occupation nickname...');

    // 1. 查询所有群聊消息
    final groupMessages = await _messagesDao.getAllGroupMessages();

    var fixedCount = 0;
    var totalCount = groupMessages.length;

    for (final message in groupMessages) {
      try {
        // 2. 解析 occupant fullJid（room@domain/nickname）
        final nickname = JidHelper.getJidResource(message.fromJid);
        if (nickname == null) continue;

        // 3. 检查是否是业务昵称（不等于任何用户的 localPart）
        final isBusinessNickname = await _isBusinessNickname(
          nickname,
          message.conversationBareJid,
        );

        if (isBusinessNickname) {
          // 4. 尝试通过 nickname 反查 bareJid
          final realBareJid = await _resolveBusinessNickname(
            nickname,
            message.conversationBareJid,
          );

          if (realBareJid != null) {
            // 5. 更新消息的 fromJid（规范化为标准格式）
            final correctedFromJid = JidHelper.withJidResource(
              message.conversationBareJid,
              JidHelper.getJidLocalpart(realBareJid)!,  // 使用 localPart
            );

            await _messagesDao.updateFromJid(
              message.id,
              correctedFromJid,
            );

            fixedCount++;
          }
        }
      } catch (e) {
        _logger.error('修复消息 ${message.id} 失败', error: e);
      }
    }

    _logger.info('历史 nickname 修复完成: $fixedCount/$totalCount');
  }

  /// 检查 nickname 是否是业务昵称
  Future<bool> _isBusinessNickname(String nickname, String roomBareJid) async {
    // 获取群成员列表
    final members = await _groupsDao.getActiveGroupMembers(roomBareJid);

    // 检查：nickname 是否等于任何成员的 localPart
    for (final member in members) {
      final localPart = JidHelper.getJidLocalpart(member.memberBareJid);
      if (localPart?.toLowerCase() == nickname.toLowerCase()) {
        return false;  // 是 localPart，不是业务昵称
      }
    }

    return true;  // 不等于任何 localPart → 是业务昵称
  }

  /// 通过业务昵称反查 bareJid
  Future<String?> _resolveBusinessNickname(
    String businessNickname,
    String roomBareJid,
  ) async {
    // 从 ImUserCache 中查找 nickname 匹配的用户
    final userCache = await _imUserCacheDao.getByNickname(businessNickname);

    if (userCache == null) {
      return null;
    }

    // 验证该用户是否在群中
    final isMember = await _groupsDao.isMember(
      roomBareJid,
      userCache.bareJid,
    );

    return isMember ? userCache.bareJid : null;
  }
}
```

#### 2.7 后台并行执行（非阻塞）

```dart
/// 后台同步所有群成员信息（班级群 + 非班级群）
Future<void> _syncAllGroupMembersBackground() async {
  Future(() async {
    try {
      final groups = await _groupsDao.getAllGroups();

      // 并发同步（5 并发）
      await _processConcurrently(
        groups,
        concurrency: 5,
        processor: (group) => _syncGroupMembers(group.roomBareJid, group.classId),
      );

      _logger.info('群成员同步完成: ${groups.length} 个群组');
    } catch (e) {
      _logger.error('群成员同步失败', error: e);
    }
  });
}

/// 同步单个群组的成员信息
Future<void> _syncGroupMembers(String roomBareJid, String? classId) async {
  // 复用 _fetchGroupMembersInfo() 的逻辑
  await _fetchGroupMembersInfo(roomBareJid, classId);
}

/// 后台加入群聊（渐进式，不阻塞 UI）
Future<void> _joinBookmarkedRoomsBackground() async {
  Future(() async {
    try {
      final groups = await _groupsDao.getAllGroups();

      // 并发加入（5 并发）
      await _processConcurrently(
        groups,
        concurrency: 5,
        processor: (group) async {
          try {
            await _joinRoom(group.roomBareJid);

            // ⭐ 每加入一个，立即通知 UI
            _eventBus.emit(GroupJoined(
              roomBareJid: group.roomBareJid,
              name: group.name,
            ));
          } catch (e) {
            _logger.error('加入群聊失败: ${group.roomBareJid}', error: e);
          }
        },
      );

      // 全部加入完成
      _eventBus.emit(AllGroupsJoined());
    } catch (e) {
      _logger.error('加入群聊失败', error: e);
    }
  });
}

/// 后台 MAM 同步（优先活跃会话）
void _syncAllMamBackground() {
  Future(() async {
    final conversations = await _conversationsDao.getAll();

    // 优先同步活跃会话（最近打开的）
    final activeConvs = conversations
        .where((c) => c.lastOpenedAt != null)
        .toList()
      ..sort((a, b) => b.lastOpenedAt!.compareTo(a.lastOpenedAt!));

    // 其他会话
    final otherConvs = conversations
        .where((c) => c.lastOpenedAt == null)
        .toList();

    // 先同步活跃会话
    for (final conv in activeConvs) {
      await _syncConversationMam(conv.bareJid, priority: true);
    }

    // 再同步其他会话
    for (final conv in otherConvs) {
      await _syncConversationMam(conv.bareJid, priority: false);
    }
  });
}
```

#### 2.7 批量请求优化（智能预热 UserCache）⭐ 新增

**目标**：平衡用户体验、请求次数、等待时长、容错

```dart
/// 批量预热用户缓存（智能合并请求）
Future<void> _batchPreheatUserCache({
  required List<String> rosterBareJids,
  required List<String> groupMemberBareJids,
  bool prioritize = false,  // 是否优先处理（活跃会话）
}) async {
  try {
    // ═══════════════════════════════════════════════
    // Step 1: 识别已缓存 vs 缺失的用户（避免重复请求）
    // ═══════════════════════════════════════════════

    final allJids = <String>{
      ...rosterBareJids,
      ...groupMemberBareJids,
    }.toList();

    // 检查缓存状态
    final cachedUsers = await _imUserCacheDao.getByBareJids(allJids);
    final cachedJids = cachedUsers.map((u) => u.bareJid).toSet();

    // 识别缺失的
    final missingJids = allJids.where((jid) => !cachedJids.contains(jid)).toList();

    if (missingJids.isEmpty) {
      _logger.info('用户信息已全部缓存，无需请求');
      return;
    }

    _logger.info('需要获取 ${missingJids.length}/${allJids.length} 个用户信息');

    // ═══════════════════════════════════════════════
    // Step 2: 智能分批（平衡请求次数与等待时长）
    // ═══════════════════════════════════════════════

    const maxBatchSize = 50;  // 单次请求最多 50 个
    const concurrentBatches = 3;  // 最多 3 个并发请求

    final batches = <List<String>>[];
    for (var i = 0; i < missingJids.length; i += maxBatchSize) {
      batches.add(missingJids.sublist(
        i,
        math.min(i + maxBatchSize, missingJids.length),
      ));
    }

    _logger.info('分为 ${batches.length} 批次，每批最多 $maxBatchSize 个');

    // ═══════════════════════════════════════════════
    // Step 3: 渐进式批量请求（容错 + 渐进显示）
    // ═══════════════════════════════════════════════

    var successCount = 0;
    var failedCount = 0;

    // 分组执行（每组 3 个并发）
    for (var i = 0; i < batches.length; i += concurrentBatches) {
      final concurrentGroup = batches.sublist(
        i,
        math.min(i + concurrentBatches, batches.length),
      );

      final results = await Future.wait(
        concurrentGroup.map((batch) => _fetchUserBatch(batch)),
        eagerError: false,  // ✅ 容错：部分失败不影响其他
      );

      // 统计成功/失败
      for (final result in results) {
        if (result != null) {
          successCount += result.length;

          // ✅ 立即写入缓存 + 通知 UI 更新
          await _imUserCacheDao.batchUpsert(
            result.map((u) => ImUserCacheCompanion.insert(
              bareJid: u.bareJid,
              uid: Value(u.id),
              nickname: Value(u.nickname),
              avatar: Value(u.avatar),
              gender: Value(u.gender),
            )).toList(),
          );

          // 通知 UI：用户信息已更新
          _eventBus.emit(UserCacheUpdated(
            bareJids: result.map((u) => u.bareJid).toList(),
          ));
        } else {
          failedCount += 1;
        }
      }

      // ✅ 渐进式：每组完成后立即可用，不等待所有批次
      _logger.info('批次进度: ${i + concurrentGroup.length}/${batches.length}, 成功: $successCount, 失败: $failedCount');
    }

    // ═══════════════════════════════════════════════
    // Step 4: 容错降级（失败的 JID 使用 localPart 兜底）
    // ═══════════════════════════════════════════════

    if (failedCount > 0) {
      final failedJids = missingJids.toSet().difference(
        (await _imUserCacheDao.getByBareJids(missingJids))
          .map((u) => u.bareJid)
          .toSet(),
      );

      for (final jid in failedJids) {
        // ✅ 降级：写入占位符（nickname = localPart）
        await _imUserCacheDao.insert(
          ImUserCacheCompanion.insert(
            bareJid: jid,
            nickname: Value(JidHelper.getJidLocalpart(jid)),  // 兜底
            avatar: const Value(null),
            gender: const Value(null),
          ),
        );
      }

      _logger.warning('${failedJids.length} 个用户信息获取失败，已使用降级策略');
    }

    _logger.info('用户缓存预热完成: 成功 $successCount, 失败（已降级）$failedCount');
  } catch (e) {
    _logger.error('批量预热用户缓存失败', error: e);
    // ✅ 容错：不抛出异常，不阻塞整体流程
  }
}

/// 获取单批用户信息（带重试）
Future<List<UserInfo>?> _fetchUserBatch(List<String> bareJids) async {
  const maxRetries = 2;
  var retries = 0;

  while (retries <= maxRetries) {
    try {
      // 调用批量 API
      final users = await _api.batchGetUsersByJids(bareJids);
      return users;
    } catch (e) {
      retries++;
      if (retries > maxRetries) {
        _logger.error('批量获取用户信息失败（已重试 $maxRetries 次）: ${bareJids.length} 个', error: e);
        return null;  // ✅ 容错：返回 null，不抛出异常
      }

      // 指数退避
      await Future.delayed(Duration(milliseconds: 200 * retries));
    }
  }

  return null;
}

/// ImUserCacheDao 新增方法：批量查询
extension ImUserCacheDaoBatchQuery on ImUserCacheDao {
  Future<List<ImUserCacheData>> getByBareJids(List<String> bareJids) async {
    final query = select(imUserCache)
      ..where((t) => t.bareJid.isIn(bareJids));
    return await query.get();
  }
}
```

#### 2.8 优化后的阶段 1-3（整合批量预热）

```dart
Future<void> _fetchAllDataSources() async {
  // 并行获取所有数据源
  final results = await Future.wait([
    _sendCoordinator.getBookmarks(),        // XMPP Bookmarks
    _classJidsFetcher?.call() ?? Future.value([]),  // 班级 API
    _sendCoordinator.getRoster(),           // XMPP Roster
  ]);

  final bookmarks = results[0] as List<ConferenceBookmark>;
  final classes = results[1] as List<ClassInfo>;
  final rosterItems = results[2] as List<RosterItem>;

  // ═══════════════════════════════════════════════
  // ⭐ 新增：智能批量预热 UserCache
  // ═══════════════════════════════════════════════

  // 收集所有需要用户信息的 JID
  final rosterBareJids = rosterItems
      .map((r) => JidHelper.normalizeBareJid(r.jid))
      .toList();

  // 群成员 JID（从 Bookmarks 获取）
  final groupMemberBareJids = <String>[];
  for (final bookmark in bookmarks) {
    final occupants = await _xmpp.getOccupants(bookmark.jid);
    groupMemberBareJids.addAll(
      occupants.map((o) => JidHelper.toBareJid(o.jid)),
    );
  }

  // ✅ 批量预热（不阻塞后续流程）
  // 并行执行：1) 数据合并 + 写入，2) 批量预热缓存
  await Future.wait([
    // 主流程：合并 + 写入
    _mergeAndWriteData(_SyncDataBundle(
      bookmarks: bookmarks,
      classes: classes,
      rosterItems: rosterItems,
    )),

    // 后台：批量预热用户缓存
    _batchPreheatUserCache(
      rosterBareJids: rosterBareJids,
      groupMemberBareJids: groupMemberBareJids,
      prioritize: true,  // 优先处理
    ),
  ]);
}
```

#### 2.9 性能与容错优化策略

| 优化点 | 策略 | 收益 |
|--------|------|------|
| **减少请求次数** | 50 个 JID/批次，最多 3 批并发 | 100 个用户：2 批（vs 100 次单独请求） |
| **缩短等待时长** | 渐进式批量返回，立即刷新 UI | 第一批 1 秒返回 → 立即显示 50 个用户 |
| **容错处理** | 部分失败不影响整体，降级使用 localPart | 网络抖动不阻塞 UI |
| **避免重复请求** | 检查缓存再请求，只拉取缺失的 | 已有 80 个缓存 → 只请求 20 个 |
| **重试机制** | 指数退避重试（最多 2 次） | 临时网络错误自动恢复 |
| **UI 体验** | 每批完成立即通知 UI 更新 | 用户看到渐进式加载，无长时间空白 |

#### 2.10 辅助工具方法

```dart
/// 并发处理列表项
Future<void> _processConcurrently<T>(
  List<T> items, {
  required int concurrency,
  required Future<void> Function(T) processor,
}) async {
  final chunks = <List<T>>[];
  for (var i = 0; i < items.length; i += concurrency) {
    chunks.add(items.sublist(
      i,
      math.min(i + concurrency, items.length),
    ));
  }

  for (final chunk in chunks) {
    await Future.wait(
      chunk.map(processor),
      eagerError: false,
    );
  }
}
```

---

### 阶段 3: isSentByMe 优化 (1 小时)

#### 3.1 更新判断逻辑

**文件**: `lib/features/im_v2/data/parsers/helpers/message_processor_helpers.dart`

```dart
// 新逻辑（v2.6，基于 nickname = localPart 规则）
static bool determineIsSentByMe({
  required String fromJid,
  required String currentUserBareJid,
  required ConversationType conversationType,
}) {
  if (conversationType == ConversationType.single) {
    // 单聊：直接对比 bareJid
    return JidHelper.equalsBareJid(fromJid, currentUserBareJid);
  } else {
    // 群聊：对比 occupant 的 nickname 是否等于当前用户的 localPart
    // 格式: room@conference.domain/nickname
    final nickname = JidHelper.getJidResource(fromJid);
    final currentUserLocalPart = JidHelper.getJidLocalpart(currentUserBareJid);

    if (nickname == null || currentUserLocalPart == null) {
      return false;
    }

    // nickname = bareJid 的 localPart（见 ID_MAPPING_RULES.md）
    return nickname.toLowerCase() == currentUserLocalPart.toLowerCase();
  }
}
```

---

### 阶段 4: Provider 和 UI 更新 (2-3 小时)

#### 4.1 更新 Provider 使用新表

**文件**: `lib/features/im_v2/presentation/providers/group_members_provider.dart`

```dart
// 新 Provider（使用 ImUserCache）
final userCacheByJidProvider = FutureProvider.family<ImUserCacheData?, String>((ref, bareJid) async {
  final dao = ref.watch(imUserCacheDaoProvider);
  return await dao.getByBareJid(bareJid);
});

// 新增：群成员列表（带用户详情）
final groupMembersWithInfoProvider = FutureProvider.family<List<GroupMemberWithUserInfo>, String>(
  (ref, roomBareJid) async {
    final dao = ref.watch(groupsDaoProvider);
    return await dao.getActiveGroupMembersWithInfo(roomBareJid);
  },
);
```

#### 4.2 监听渐进式事件

```dart
// 文件: lib/features/im_v2/presentation/pages/conversation_list_page.dart

class ConversationListPage extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 监听渐进式加载事件
    ref.listen(dataSyncEventProvider, (prev, event) {
      if (event is LocalDataReady) {
        // ✅ 0.5秒：本地数据已显示
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${event.conversations.length} 个会话已加载')),
        );
      }

      if (event is NewConversationReady) {
        // ✅ 3秒+：新会话渐进追加
        // 自动刷新列表
      }

      if (event is GroupJoined) {
        // ✅ 8秒+：群聊逐个加入完成，可以发送消息
        // 可选：显示"群聊已就绪"提示
      }

      if (event is AllGroupsJoined) {
        // ✅ 13秒：所有群聊已就绪
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('所有群聊已准备就绪')),
        );
      }
    });

    // 立即显示会话列表（本地数据或渐进追加的）
    final conversations = ref.watch(conversationListProvider);

    return ListView.builder(
      itemCount: conversations.length,
      itemBuilder: (context, index) {
        final conv = conversations[index];
        return ConversationTile(
          conversation: conv,
          // ✅ 显示"加入中"状态
          isJoining: !conv.isJoined,
        );
      },
    );
  }
}
```

---

## 📊 性能对比（渐进式优化版 + 批量请求优化）

| 指标 | 旧方案（阻塞） | 新方案（渐进式 + 批量） | 提升 |
|------|---------------|----------------------|------|
| **UI 可用时间** | 15-20秒 | **0.5秒** | ✅ 减少 97% |
| **首屏显示** | 等待所有完成 | 本地数据立即显示 | ✅ 立即可用 |
| **数据完备时间** | 15-20秒 | 3-4秒 | ✅ 减少 80% |
| **数据库写入次数** | Groups: 2-3次 | Groups: 1次 | ✅ 减少 66% |
| **数据库查询次数** | getAllGroups: 4次 | 1次（缓存） | ✅ 减少 75% |
| **消息接收延迟** | 1分钟 | 立即 | ✅ 解决 |
| **用户信息请求次数** | 100 个用户 100 次 | **2 批次（50+50）** | ✅ 减少 98% |
| **网络容错** | 一个失败全失败 | 部分失败不影响 | ✅ 高可用 |
| **用户体验** | 长时间等待 | 渐进增强 + 降级兜底 | ✅ 显著提升 |

### 批量请求优化效果（100 个用户场景）

| 维度 | 旧方案 | 新方案（批量） | 说明 |
|------|--------|--------------|------|
| **请求次数** | 100 次 | **2 次**（2 批 × 50） | 减少 98% |
| **等待时长** | 100 秒（串行） | **2 秒**（并发批量） | 减少 98% |
| **容错率** | 1% 失败 = 全失败 | 部分失败不影响 | 高可用 |
| **缓存命中** | 无缓存检查 | 80 个已缓存 → 只请求 20 个 | 智能优化 |
| **UI 体验** | 全部完成才显示 | 第一批 1 秒返回 → 立即显示 50 个 | 渐进式 |

### 用户视角的时间线

```
T = 0s     启动应用
  ↓
T = 0.5s   ✅ UI 已显示（本地数据）
           - 5-8 个会话可见
           - 每个会话显示最新 10 条消息
           - 用户可以立即浏览、发送消息

T = 3s     ✅ 新会话渐进追加
           - 发现 2-3 个新群组
           - 有 title + 成员信息 → 立即显示
           - 会话数：8 → 10 个

T = 5s     ✅ 前 5 个群加入完成 → 可以发送消息

T = 8s     ✅ 后 5 个群加入完成 → 可以发送消息

T = 13s    ✅ 所有群聊就绪
           - 群成员信息已同步
           - 提示"所有群聊已准备就绪"

T = 20s+   MAM 历史消息继续同步（后台）
```

---

## 🎯 时序保障（关键）

### ⚠️ 必须保证的顺序

```
阶段 1-3: 获取班级列表 + 合并 + 写入数据库
  ↓
  ✅ 此时 Groups.classId 已存在
  ↓
阶段 4-5: 群成员信息同步
  ├─ 读取 Groups.classId
  ├─ 根据 classId 判断群类型
  │   ├─ 有 classId → 班级群 → GET /api/v1/classes/{classId}/members
  │   └─ 无 classId → 非班级群 → POST /api/v1/users/batch-jid
  └─ 填充 ImUserCache + GroupMembers
```

### ❌ 错误时序（会导致误判）

```
错误示例：

T1: 获取 Bookmarks，写入 Groups（classId = null）
T2: 开始同步群成员
    ├─ 读取 Groups 表 → classId = null
    ├─ 误判为"非班级群"
    └─ 错误调用 POST /api/v1/users/batch-jid

T3: 获取班级信息，更新 Groups.classId ← 太晚了！
```

### ✅ 正确时序（代码保障）

```dart
// ✅ 使用 await 确保顺序
final dataBundle = await _fetchAllDataSources();  // 班级信息已获取
final mergedData = _mergeAndPrepareData(dataBundle);  // classId 已准备
await _batchWriteToDatabase(mergedData);  // classId 已写入数据库

// ✅ 此时才能正确判断群类型
await _syncAllGroupMembersBackground();
```

---

## 🧪 测试策略

### 渐进式显示测试

```dart
testWidgets('渐进式显示：本地数据立即显示', (tester) async {
  // 1. Mock 本地数据
  when(conversationsDao.getAll()).thenAnswer((_) async => [
    Conversation(bareJid: 'conv1', title: '群组1'),
    Conversation(bareJid: 'conv2', title: '群组2'),
  ]);

  when(messagesDao.getLatestMessages(any, limit: 10)).thenAnswer((_) async => [
    Message(content: '消息1'),
    Message(content: '消息2'),
  ]);

  // 2. 启动同步
  await dataSyncCoordinator.startSync();

  // 3. 验证：立即收到 LocalDataReady 事件
  expect(eventBus.events, contains(isA<LocalDataReady>()));

  // 4. 验证：UI 可以立即显示
  final event = eventBus.events.firstWhere((e) => e is LocalDataReady) as LocalDataReady;
  expect(event.conversations, hasLength(2));
  expect(event.messagesMap['conv1'], hasLength(10));
});

testWidgets('新会话渐进追加', (tester) async {
  // 1. 远程有新会话
  when(groupsDao.getAllGroupJids()).thenAnswer((_) async => [
    'conv1', 'conv2', 'conv3',  // conv3 是新的
  ]);

  when(conversationsDao.getAll()).thenAnswer((_) async => [
    Conversation(bareJid: 'conv1'),
    Conversation(bareJid: 'conv2'),
  ]);

  // 2. 执行同步
  await dataSyncCoordinator.startSync();

  // 3. 验证：收到 NewConversationReady 事件
  expect(eventBus.events, contains(isA<NewConversationReady>()));

  final event = eventBus.events.firstWhere((e) => e is NewConversationReady) as NewConversationReady;
  expect(event.bareJid, equals('conv3'));
  expect(event.title, isNotNull);  // 不是 bareJid
});
```

---

## 🛡️ 回滚计划

（保持不变）

---

## ✅ 验收标准（渐进式优化 + 批量请求版）

### 核心功能

- [ ] 数据库迁移成功（schema version 7 → 8）
- [ ] GroupMembers 表不再包含 uid/nickname 字段
- [ ] **UI 0.5秒内显示本地数据** ⭐
- [ ] **新会话渐进式追加（3秒内）** ⭐
- [ ] **群聊逐个加入，不阻塞 UI** ⭐
- [ ] **班级群和非班级群成员信息正确获取** ⭐
- [ ] 群成员列表正常显示（nickname 来自 ImUserCache）
- [ ] isSentByMe 判断正确（单聊 + 群聊）
- [ ] MAM 后台异步加载，优先活跃会话
- [ ] 消息接收无延迟（imLifecycleCoordinator 立即激活）

### 占位符 + 渐进刷新策略 ⭐⭐⭐ 新增核心策略

**🎯 不阻塞 IM 数据，先占位后刷新**

- [ ] **占位符显示：无业务数据时显示"讨论组" + 默认头像 + 加载动画**
- [ ] **不阻塞 IM：拉取会话和消息，立即显示占位符，不等待业务 API**
- [ ] **渐进刷新：业务数据到达后，自动刷新为真实信息**
- [ ] **加载状态：`showPlaceholder=true` + `isLoading=true` 时显示灰色斜体样式**
- [ ] **刷新完成：`showPlaceholder=false` + `isLoading=false` 时显示正常样式**
- [ ] **始终可显示：`canDisplay=true`（无论是占位符还是真实数据）**

### UI 显示强制规则 ⭐⭐⭐ 最高优先级

**🚫 宁可空，不显示标识字段（零容忍）**

- [ ] **禁止显示标识字段**：`id`, `uid`, `classId`, `bareJid`, `classBareJid`, `roomBareJid`, `localPart`
- [ ] **字段来源判断**：根据字段来源（API 返回字段名）而非格式判断是否是标识
- [ ] **UI 检查通过**：人工审查所有页面，无任何标识字段泄露
- [ ] **降级兜底正确**：无业务信息时，显示占位符（"讨论组" + 默认头像），不显示标识字段

### 批量请求优化 ⭐ 新增

- [ ] **智能缓存检查：只请求缺失的用户信息**
- [ ] **批量请求：50 个 JID/批次，最多 3 批并发**
- [ ] **渐进式返回：第一批完成立即更新 UI**
- [ ] **容错机制：部分失败不影响整体**
- [ ] **降级兜底：失败的用户使用 localPart 显示**
- [ ] **重试机制：网络失败自动重试（最多 2 次）**
- [ ] **性能提升：100 个用户请求次数从 100 次 → 2 次**

### 动态新群组发现 ⭐ 新增场景

- [ ] **交作业触发新群组：重新拉取班级列表，批量处理**
- [ ] **群邀请触发新群组：先显示占位符，业务数据到达后刷新** ⭐ 占位符策略
- [ ] **新群组显示流程：占位符（讨论组 + 默认头像）→ 业务数据渐进刷新** ⭐ 不阻塞 IM 数据
- [ ] **历史 nickname 迁移：业务昵称正确映射到 localPart**

### 测试与性能

- [ ] UI 无功能回归（所有页面正常）
- [ ] 集成测试通过
- [ ] 性能测试通过（启动时间、内存占用、网络请求次数）
- [ ] 容错测试：50% 网络失败仍能正常显示

### UI 显示测试 ⭐⭐⭐ 强制检查

**测试场景 1：占位符策略 - 无业务数据时显示占位符**
```dart
testWidgets('占位符策略：无业务数据时显示占位符，不阻塞', (tester) async {
  // 1. 构造无业务数据的会话（IM 数据已拉取，业务数据未到达）
  final conversations = [
    Conversation(bareJid: 'user123@domain', title: null),  // 无业务数据
    Conversation(bareJid: 'room456@conf', title: null),    // 无业务数据
  ];

  // 2. 调用显示规则（无业务数据）
  final displayInfo1 = ConversationDisplayRules.getDisplayInfo(
    conv: conversations[0],
    members: null,
    hasBusinessData: false,  // ⭐ 无业务数据
  );

  // 3. 验证：显示占位符
  expect(displayInfo1.showPlaceholder, isTrue);  // ✅ 显示占位符
  expect(displayInfo1.isLoading, isTrue);        // ✅ 显示加载状态
  expect(displayInfo1.canDisplay, isTrue);       // ✅ 可以显示（不阻塞）
  expect(displayInfo1.title, equals('讨论组'));   // ✅ 占位符文案
  expect(displayInfo1.title, isNot(contains('@')));  // ❌ 不包含技术 ID

  // 4. 渐进刷新：业务数据到达后
  final displayInfo2 = ConversationDisplayRules.getDisplayInfo(
    conv: Conversation(bareJid: 'user123@domain', title: '张三'),
    members: null,
    hasBusinessData: true,  // ⭐ 业务数据已到达
  );

  // 5. 验证：刷新为真实数据
  expect(displayInfo2.showPlaceholder, isFalse);  // ✅ 不再是占位符
  expect(displayInfo2.isLoading, isFalse);        // ✅ 加载完成
  expect(displayInfo2.title, equals('张三'));     // ✅ 真实业务数据
});
```

**测试场景 2：UI 不显示任何技术 ID - 零容忍**
```dart
testWidgets('UI 不显示任何标识字段 - 零容忍', (tester) async {
  // 1. 构造边界数据（标识字段 vs 业务字段）
  final conversations = [
    Conversation(bareJid: 'user123@domain', title: 'user123@domain'),  // ❌ bareJid
    Conversation(bareJid: 'room789@conf', title: '123'),  // ❌ 纯数字
    Conversation(bareJid: 'groupA@conf', title: 'user_abc'),  // ❌ 技术前缀（假设）
    Conversation(bareJid: 'groupB@conf', title: '高一1班'),  // ✅ 业务名称
  ];

  await tester.pumpWidget(ConversationListPage());

  // 2. 验证：业务字段显示
  expect(find.text('高一1班'), findsOneWidget);  // ✅ 业务名称显示

  // 3. 验证：标识字段不显示（或显示占位符）
  expect(find.textContaining('user123@domain'), findsNothing);  // ❌ bareJid
  expect(find.text('123'), findsNothing);  // ❌ 纯数字（如果是标识字段）
  // 如果无法确定是业务还是标识，应显示占位符
  expect(find.text('讨论组'), findsWidgets);  // ✅ 占位符兜底
});
```

**测试场景 3：降级兜底 - 无业务信息时占位符策略**
```dart
testWidgets('降级兜底：无业务信息时显示占位符而非技术 ID', (tester) async {
  // 构造无业务信息的会话
  final conv = Conversation(
    bareJid: 'unknown@domain',
    title: null,  // 无 title
  );

  final displayInfo = ConversationDisplayRules.getDisplayInfo(
    conv: conv,
    members: null,  // 无成员信息
    hasBusinessData: false,  // ⭐ 无业务数据
  );

  // 验证：使用占位符，不显示 bareJid
  expect(displayInfo.showPlaceholder, isTrue);  // ✅ 占位符模式
  expect(displayInfo.title, equals('讨论组'));   // ✅ 兜底文案
  expect(displayInfo.title, isNot(contains('@')));  // ❌ 不包含 @
  expect(displayInfo.title, isNot(contains('unknown')));  // ❌ 不包含技术 ID
  expect(displayInfo.canDisplay, isTrue);  // ✅ 可以显示（占位符）
});
```

---

## 📅 实施时间表

| 阶段 | 时间 | 负责人 | 状态 |
|------|------|--------|------|
| 阶段 1: 表结构迁移 | 2h | 开发 | 待开始 |
| 阶段 2: 渐进式显示优化 + 批量请求 | 8h | 开发 | 待开始 |
| 阶段 3: isSentByMe 优化 | 1h | 开发 | 待开始 |
| 阶段 4: Provider/UI 更新 | 3h | 开发 | 待开始 |
| 测试（含批量请求容错测试） | 5h | 测试 | 待开始 |
| Code Review | 2h | 团队 | 待开始 |
| 发布 | 1h | DevOps | 待开始 |

**总计**: ~22 小时（约 3 个工作日）

---

## 📚 相关文档

- [ID 映射规则](./docs/knowledge/modules/im/ID_MAPPING_RULES.md)
- [数据同步优化方案](/tmp/optimization_proposal.md)
- [数据同步流程分析](/tmp/data_sync_analysis.md)
- [JID 命名与处理规范](./docs/knowledge/modules/im/JID_CONVENTION.md)
- [IM 架构图谱](./docs/knowledge/modules/im/CLASS_HIERARCHY.md)

---

**创建时间**: 2025-12-16
**最后更新**: 2025-12-16 19:00
**目标版本**: v2.6
**核心优化**: 渐进式显示 + 非阻塞 + 智能批量请求 + 容错降级 + 动态新群组发现
**关键创新**:
- ⭐ 用户体验：0.5秒首屏显示，渐进增强
- ⭐ 请求优化：100 次 → 2 批次（减少 98%）
- ⭐ 容错机制：部分失败不影响整体，降级兜底
- ⭐ 等待优化：并发批量 + 渐进返回，第一批 1 秒可用
- ⭐⭐⭐ **UI 强制规则：宁可空，不显示 ID（零容忍）**
- ⭐ 动态新群组：交作业/群邀请触发，重新拉取班级列表
- ⭐ 历史迁移：业务昵称映射到 localPart
**维护者**: IM 开发团队
