# IM 模块 ID 映射与标识符规则

> 创建时间: 2025-12-16
> 适用范围: IM v2 模块所有涉及 ID 映射和标识符处理的代码
> 目的: 指导实现，确保 ID 映射正确，避免混淆

---

## 1. 核心标识符体系

### 1.1 三大标识符类型

| 标识符 | 来源 | 格式 | 用途 | 可空性 |
|--------|------|------|------|--------|
| **UID** | 业务系统 | 整数 | 业务用户唯一标识 | 部分可空 ⚠️ |
| **bareJid** | XMPP | `localPart@domain` | XMPP 用户唯一标识 | 不可空 |
| **classId** | 业务系统 | 字符串 | 班级业务标识 | 不可空 |
| **roomBareJid** | XMPP | `room@conference.domain` | XMPP 群聊标识 | 不可空 |

### 1.2 关键关系图

```
业务系统                           XMPP 系统
┌─────────────┐                   ┌──────────────────┐
│ User (UID)  │ ←─────关联─────→ │ bareJid          │
│             │                   │ localPart@domain │
└─────────────┘                   └──────────────────┘
       │                                   │
       │                                   │
       ▼                                   ▼
┌─────────────┐                   ┌──────────────────┐
│ Class       │ ←─────映射─────→ │ roomBareJid      │
│ (classId)   │ 服务器提供        │ room@conference  │
└─────────────┘                   └──────────────────┘
       │                                   │
       │                                   │
       ▼                                   ▼
┌─────────────┐                   ┌──────────────────┐
│ Member List │ ←─────同步─────→ │ GroupMembers     │
│ (API)       │                   │ (Database)       │
└─────────────┘                   └──────────────────┘
```

---

## 2. UID (业务用户标识)

### 2.1 UID 规则

| 规则 | 说明 |
|------|------|
| **来源** | 业务系统 API |
| **可空性** | ⚠️ **部分可空**（见下方说明） |
| **用途** | 业务关联、头像/昵称获取 |
| **存储位置** | `ImUserCache.uid`（辅助索引） |

### 2.2 UID 可空性详解 ⭐

```dart
// ✅ 不为空场景
// 1. 从班级成员 API 获取
GET /api/v1/classes/{classId}/members
Response: [
  {
    "uid": 12345,      // ✅ 保证不为空
    "bareJid": "user@domain",
    "nickname": "张三",
    "avatar": "https://...",
  }
]

// ⚠️ 可能为空场景
// 1. 用户已被删除
// 2. XMPP Roster 同步（无业务关联）
// 3. 历史消息中的发送者（用户已离职）

// 数据库设计
class ImUserCache {
  String bareJid;       // 主键（XMPP 标识）
  int? uid;             // ⚠️ 可空（业务标识）
  String? nickname;
  String? avatarUrl;
  String? gender;
}

// UI 兜底逻辑
String displayName(ImUserCacheData? user) {
  if (user == null || user.nickname == null) {
    // ⚠️ 用户被删除或无数据，使用 bareJid 的 localPart
    return JidHelper.getJidLocalpart(bareJid) ?? 'Unknown';
  }
  return user.nickname!;
}
```

### 2.3 UID 使用原则

```dart
// ✅ 正确：UID 仅用于业务关联
final user = await userRepository.getUserByUid(uid);  // 获取详细信息

// ✅ 正确：XMPP 操作使用 bareJid
await sendMessage(toBareJid: recipientBareJid);

// ❌ 错误：不要用 UID 构建 JID
final jid = '$uid@$domain';  // 错！UID 可能为空
```

---

## 3. bareJid (XMPP 用户标识)

### 3.1 bareJid 规则

| 规则 | 说明 |
|------|------|
| **格式** | `localPart@domain` |
| **来源** | XMPP 服务器、业务 API |
| **唯一性** | XMPP 全局唯一 |
| **大小写** | ⭐ **强制小写化存储** |
| **用途** | XMPP 消息收发、群组加入、ImUserCache 主键 |

### 3.2 bareJid 示例

```dart
// 示例
"12345@xmpp.example.com"
"user123@xmpp.example.com"

// 解析
final parsed = JidHelper.parseJid(bareJid);
parsed.jidLocalpart  // "12345"
parsed.jidDomain     // "xmpp.example.com"

// ⭐ 强制小写化（存储前必须）
final normalized = JidHelper.normalizeBareJid(rawJid);
await dao.insert(normalized);
```

### 3.3 bareJid 与 UID 关联

```dart
// 从业务 API 获取映射
GET /api/v1/classes/{classId}/members
Response: [
  {
    "uid": 12345,
    "bareJid": "12345@xmpp.example.com",  // 服务器提供映射
  }
]

// 存储到 ImUserCache
await imUserCacheDao.upsert(
  bareJid: "12345@xmpp.example.com",  // 主键
  uid: 12345,                          // 辅助索引
  nickname: "张三",
);

// 查询方式
// 1. 通过 bareJid 查询（主键，最快）
final user = await dao.getByBareJid(bareJid);

// 2. 通过 UID 查询（辅助索引）
final user = await dao.getByUid(uid);
```

---

## 4. classId 和 roomBareJid 映射

### 4.1 映射规则 ⭐ 重要

| 规则 | 说明 |
|------|------|
| **映射来源** | ⭐ **服务器提供**，不是客户端构建 |
| **当前服务器规则** | `classId@conference.domain = classBareJid` |
| **客户端原则** | ❌ 不假设规则，✅ 从 API 获取 |
| **存储位置** | `Groups.classId` + `Groups.roomBareJid` |

### 4.2 映射获取流程

```dart
// ✅ 正确：从 API 获取映射
GET /api/v1/classes
Response: [
  {
    "classId": "class_abc123",
    "classBareJid": "class_abc123@conference.example.com",  // 服务器提供
    "name": "高一（1）班",
  }
]

// 存储到数据库
await groupsDao.upsert(
  roomBareJid: "class_abc123@conference.example.com",
  classId: "class_abc123",
  name: "高一（1）班",
);

// ❌ 错误：客户端构建映射
final roomBareJid = '$classId@conference.$domain';  // 错！服务器规则可能变化
```

### 4.3 映射使用场景

```dart
// 场景1: 从 classId 查找 roomBareJid
final group = await groupsDao.getByClassId(classId);
final roomBareJid = group?.roomBareJid;

// 场景2: 从 roomBareJid 查找 classId
final group = await groupsDao.getByRoomBareJid(roomBareJid);
final classId = group?.classId;

// 场景3: 加入群聊
await sendCoordinator.joinRoom(
  roomBareJid,  // XMPP 标识
  nickname,     // localPart
);
```

---

## 5. nickname 和 occupation 规则

### 5.1 nickname 规则 ⭐ 强制

| 规则 | 说明 |
|------|------|
| **定义** | `nickname = bareJid 的 localPart` |
| **来源** | XMPP MUC 协议要求（XEP-0045） |
| **唯一性** | 全局唯一（不是群内别名） |
| **匿名性** | 仅真名群（非匿名） |
| **强制性** | ⭐ **不允许使用其他格式** |

### 5.2 nickname 提取

```dart
// ✅ 正确：从 bareJid 提取 nickname
final currentJid = _currentUserBareJid;  // "12345@xmpp.example.com"
final nickname = JidHelper.getJidLocalpart(currentJid);  // "12345"

// 加入群聊时使用
await sendCoordinator.joinRoom(
  roomBareJid,
  nickname,  // "12345"
);
```

### 5.3 occupation 格式 ⭐

```dart
// occupation 格式
"room@conference.domain/nickname"

// 示例
"class_abc123@conference.example.com/12345"
 │                                   │
 │                                   └── nickname = localPart
 └── roomBareJid

// 解析
final occupationFullJid = "class_abc123@conference.example.com/12345";
final roomBareJid = JidHelper.toBareJid(occupationFullJid);
// → "class_abc123@conference.example.com"

final nickname = JidHelper.getJidResource(occupationFullJid);
// → "12345"

// 从 nickname 恢复 bareJid
final memberBareJid = '$nickname@$domain';
// → "12345@xmpp.example.com"
```

### 5.4 为什么 nickname = localPart？

```
XMPP MUC 协议要求：
1. 加入群聊必须提供 nickname
2. nickname 在群内唯一
3. 服务器使用 occupation (room/nickname) 标识成员

我们的设计选择：
1. 使用 bareJid 的 localPart 作为 nickname
2. 优势：
   - 全局唯一（避免冲突）
   - 可快速恢复 bareJid（避免额外映射表）
   - 简化数据同步逻辑
3. 限制：
   - 仅支持真名群（非匿名）
   - 不支持群内别名
```

---

## 6. ImUserCache 表设计

### 6.1 表结构

```dart
@DataClassName('ImUserCacheData')
class ImUserCache extends Table {
  // 主键：XMPP 唯一标识
  TextColumn get bareJid => text()();

  // 辅助索引：业务唯一标识（可空）
  IntColumn get uid => integer().nullable()();

  // 用户信息
  TextColumn get nickname => text().nullable()();
  TextColumn get avatarUrl => text().nullable()();
  TextColumn get gender => text().nullable()();

  // 缓存元数据
  DateTimeColumn get cachedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {bareJid};
}
```

### 6.2 索引策略

```dart
// 主键索引（自动创建）
// PRIMARY KEY (bareJid)

// 辅助索引（手动创建）
CREATE INDEX idx_im_user_cache_uid ON im_user_cache(uid);
```

### 6.3 查询模式

```dart
// 模式1: 通过 bareJid 查询（最快，主键查询）
final user = await dao.getByBareJid("12345@xmpp.example.com");

// 模式2: 通过 UID 查询（较快，索引查询）
final user = await dao.getByUid(12345);

// 模式3: 批量查询（批量主键查询）
final users = await dao.getByBareJids([
  "12345@xmpp.example.com",
  "67890@xmpp.example.com",
]);
```

### 6.4 UI 兜底逻辑

```dart
// ⚠️ 用户被删除或无缓存时的兜底
Widget buildUserAvatar(String bareJid) {
  final user = ref.watch(userCacheByJidProvider(bareJid)).valueOrNull;

  if (user == null) {
    // 兜底：使用 bareJid 的 localPart
    final localPart = JidHelper.getJidLocalpart(bareJid) ?? 'Unknown';
    return PlaceholderAvatar(name: localPart);
  }

  return CachedNetworkImage(
    imageUrl: user.avatarUrl ?? '',
    placeholder: (context, url) => PlaceholderAvatar(name: user.nickname),
  );
}
```

---

## 7. GroupMembers 表设计

### 7.1 表结构

```dart
@DataClassName('GroupMemberData')
class GroupMembers extends Table {
  // 复合主键 Part 1: 群聊标识
  TextColumn get roomBareJid => text()();

  // 复合主键 Part 2: 成员标识（bareJid）
  TextColumn get memberJid => text()();

  // 群内信息（不包含用户详情）
  TextColumn get role => text()();           // owner/admin/member
  BoolColumn get isOnline => boolean().withDefault(const Constant(false))();
  DateTimeColumn get joinedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {roomBareJid, memberJid};
}
```

### 7.2 关键设计决策 ⭐

| 问题 | 方案 | 理由 |
|------|------|------|
| **主键** | `(roomBareJid, memberJid)` 复合主键 | 符合 3NF，高效索引 |
| **memberJid** | 存储 bareJid（不是 occupationJid） | 避免 LIKE 查询，性能更好 |
| **nickname** | ❌ 不存储（在 ImUserCache） | 避免冗余，数据一致性 |
| **uid** | ❌ 不存储（在 ImUserCache） | 避免冗余，数据一致性 |
| **avatarUrl** | ❌ 不存储（在 ImUserCache） | 避免冗余，数据一致性 |

### 7.3 为什么用 (roomBareJid, memberJid) 而不是 occupationJid？

```dart
// ❌ 方案1: 存储 occupationJid（不推荐）
class GroupMembers {
  String occupationJid;  // "room@conference/nickname"
}

// 查询群成员（需要 LIKE 模糊查询，慢）
SELECT * FROM group_members
WHERE occupation_jid LIKE 'room@conference/%';

// ✅ 方案2: 存储 (roomBareJid, memberJid)（推荐）
class GroupMembers {
  String roomBareJid;  // PK Part 1
  String memberJid;    // PK Part 2 (bareJid)
}

// 查询群成员（精确索引查询，快）
SELECT * FROM group_members
WHERE room_bare_jid = 'room@conference';

// 性能对比
// - 方案1: LIKE 查询无法使用索引，全表扫描
// - 方案2: 复合主键索引，O(log n) 查询
```

### 7.4 数据复用设计

```dart
// 用户信息全局复用
ImUserCache (bareJid as PK)
    ↓ 被引用
GroupMembers (roomBareJid, memberJid)
    ↓ JOIN
显示群成员列表

// 查询示例
SELECT
  gm.room_bare_jid,
  gm.member_jid,
  gm.role,
  gm.is_online,
  uc.nickname,        -- 从 ImUserCache 获取
  uc.avatar_url,      -- 从 ImUserCache 获取
  uc.uid              -- 从 ImUserCache 获取
FROM group_members gm
LEFT JOIN im_user_cache uc ON gm.member_jid = uc.bare_jid
WHERE gm.room_bare_jid = 'class_abc123@conference.example.com';

// Dart 查询
final members = await (select(groupMembers)
  ..where((gm) => gm.roomBareJid.equals(roomBareJid)))
  .join([
    leftOuterJoin(imUserCache, imUserCache.bareJid.equalsExp(groupMembers.memberJid))
  ])
  .get();
```

---

## 8. isSentByMe 判断逻辑

### 8.1 优化后的判断逻辑 ⭐

```dart
// File: message_processor_helpers.dart
bool isSentByMe(String fromJid, {String? messageType, String? senderNickname}) {
  if (messageType == 'groupchat') {
    // ✅ 基于 nickname = localPart 规则判断
    // 从 occupation 提取 nickname
    final senderNickname = JidHelper.getJidResource(fromJid);  // "12345"

    // 从 currentUserBareJid 提取 localPart
    final myLocalPart = JidHelper.getJidLocalpart(currentUserBareJid);  // "12345"

    // 直接对比
    return senderNickname == myLocalPart;
  }

  // 单聊消息：比较 bare JID
  return JidHelper.equalsBareJid(fromJid, currentUserBareJid);
}
```

### 8.2 为什么可以在数据层判断？⭐

```
前提条件：
1. nickname 强制等于 bareJid 的 localPart
2. occupation = room@conference/nickname
3. currentUserBareJid = localPart@domain

判断逻辑：
1. 从 occupation 提取 nickname (resource)
2. 从 currentUserBareJid 提取 localPart
3. 对比 nickname == localPart
   → 相等则是自己发送的

为什么之前是保守策略？
- 传统 XMPP 允许用户自定义 nickname，无法直接关联到 bareJid
- 需要维护 occupation → bareJid 映射表
- 但我们的设计强制 nickname = localPart，所以可以直接判断

注意事项：
⚠️ 此判断依赖于 nickname = localPart 的强制规则
⚠️ 如果未来支持自定义 nickname，需要调整逻辑
```

### 8.3 可选的表现层增强

```dart
// 如果需要更严格的校验，表现层可以再次确认
// File: presentation/providers/xxx_provider.dart
bool isSentByMe(ImMessage message) {
  // 数据层已经判断，这里可以信任
  return message.isSentByMe;

  // 或者再次校验（可选）
  if (message.isGroupMessage) {
    final senderNickname = JidHelper.getJidResource(message.fromJid);
    final myNickname = JidHelper.getJidLocalpart(currentUserBareJid);
    return senderNickname == myNickname;
  }
  return JidHelper.equalsBareJid(message.fromJid, currentUserBareJid);
}
```

---

## 9. 数据同步流程与 ID 映射

### 9.1 完整同步流程

```
连接成功
  ↓
1. 并行获取所有数据源 (2-3秒)
   ├─ XMPP Bookmarks                    → roomBareJid, name
   ├─ 业务 API: 班级列表                → classId, classBareJid (映射)
   ├─ 业务 API: 班级成员（每个班级）    → uid, bareJid, nickname, avatar
   └─ XMPP Roster                       → bareJid, subscription
  ↓
2. 内存合并数据 (0.1秒)
   ├─ classId → roomBareJid 映射
   ├─ uid → bareJid 映射
   ├─ bareJid → 用户详情（nickname, avatar）
   └─ 去重、规范化
  ↓
3. 批量写入数据库 (0.5秒) ⭐ 一次性写入
   ├─ Groups 表（classId + roomBareJid 完整映射）
   ├─ ImUserCache 表（uid + bareJid + 用户详情）
   ├─ GroupMembers 表（roomBareJid + memberJid）
   ├─ Conversations 表
   └─ ImRoster 表
  ↓
4. 后台操作（不阻塞 UI）
   ├─ 批量加入群聊 (8-10秒)
   └─ MAM 同步（异步）
```

### 9.2 关键数据获取

```dart
// 1. 获取班级列表（classId ↔ roomBareJid 映射）
final classes = await classApi.getClasses();
// Response: [
//   {classId: "class_abc", classBareJid: "class_abc@conference", name: "..."},
// ]

// 2. 获取每个班级的成员（uid ↔ bareJid 映射）
final allMembers = await Future.wait(
  classes.map((cls) => classApi.getClassMembers(cls.classId))
);
// Response per class: [
//   {uid: 12345, bareJid: "12345@xmpp", nickname: "张三", avatar: "..."},
// ]

// 3. 合并映射关系
final classIdMap = Map.fromEntries(
  classes.map((c) => MapEntry(c.classBareJid, c.classId))
);

final userCache = Map.fromEntries(
  allMembers.expand((members) => members).map((m) => MapEntry(
    m.bareJid,
    ImUserCacheCompanion(
      bareJid: Value(m.bareJid),
      uid: Value(m.uid),          // ✅ 不为空（从 class members API）
      nickname: Value(m.nickname),
      avatarUrl: Value(m.avatar),
    )
  ))
);

// 4. 批量写入
await db.transaction(() async {
  await groupsDao.batchInsert(groupCompanions);
  await imUserCacheDao.batchUpsert(userCache.values.toList());
  await groupMembersDao.batchInsert(memberCompanions);
});
```

---

## 10. 检查清单

### 10.1 实现检查

在实现涉及 ID 映射的功能时，确认：

- [ ] UID 允许为空（除了 class members API）
- [ ] UID 仅用于业务关联，不用于 XMPP 操作
- [ ] bareJid 存储前已规范化为小写
- [ ] classId ↔ roomBareJid 映射从 API 获取，不客户端构建
- [ ] nickname = bareJid 的 localPart（不使用其他格式）
- [ ] GroupMembers 只存储群内信息，用户详情在 ImUserCache
- [ ] isSentByMe 在数据层基于 nickname = localPart 规则判断
- [ ] 用户被删除时 UI 有兜底逻辑

### 10.2 数据库检查

- [ ] ImUserCache 主键为 bareJid
- [ ] ImUserCache.uid 有索引
- [ ] GroupMembers 复合主键为 (roomBareJid, memberJid)
- [ ] GroupMembers 不存储冗余字段（nickname, uid, avatar）

### 10.3 代码审查检查

```dart
// ❌ 错误示例
final jid = '$uid@$domain';  // 错！UID 可能为空
final roomJid = '$classId@conference.$domain';  // 错！应从 API 获取
final nickname = 'custom_name';  // 错！必须用 localPart
await dao.insert(rawJid);  // 错！未规范化

// ✅ 正确示例
final jid = apiResponse.bareJid;  // 从 API 获取
final roomJid = apiResponse.classBareJid;  // 从 API 获取
final nickname = JidHelper.getJidLocalpart(bareJid);  // 提取 localPart
await dao.insert(JidHelper.normalizeBareJid(rawJid));  // 规范化后存储
```

---

## 11. 常见错误

### 错误 1: 用 UID 构建 JID

```dart
// ❌ 错误
final bareJid = '$uid@$domain';  // UID 可能为空！

// ✅ 正确
final bareJid = apiResponse.bareJid;  // 从 API 获取
```

### 错误 2: 客户端构建 classId ↔ roomBareJid 映射

```dart
// ❌ 错误
final roomBareJid = '$classId@conference.$domain';  // 假设规则！

// ✅ 正确
final mapping = await classApi.getClasses();
final roomBareJid = mapping.firstWhere((c) => c.classId == classId).classBareJid;
```

### 错误 3: 使用自定义 nickname

```dart
// ❌ 错误
final nickname = 'MyCustomName';  // 不允许！

// ✅ 正确
final nickname = JidHelper.getJidLocalpart(currentUserBareJid);  // 必须用 localPart
```

### 错误 4: GroupMembers 存储冗余字段

```dart
// ❌ 错误（旧设计）
class GroupMembers {
  String roomBareJid;
  String memberJid;
  String nickname;    // ❌ 冗余！在 ImUserCache
  int uid;            // ❌ 冗余！在 ImUserCache
}

// ✅ 正确（新设计）
class GroupMembers {
  String roomBareJid;
  String memberJid;
  String role;
  bool isOnline;
  DateTime joinedAt;
  // ✅ nickname/uid 从 ImUserCache 获取
}
```

### 错误 5: 数据层返回 false（已优化）

```dart
// ❌ 旧代码（保守策略，已过时）
bool isSentByMe(String fromJid, String messageType) {
  if (messageType == 'groupchat') {
    return false;  // 不必要的保守策略
  }
  return JidHelper.equalsBareJid(fromJid, currentUserBareJid);
}

// ✅ 优化后（基于 nickname = localPart 规则）
bool isSentByMe(String fromJid, String messageType) {
  if (messageType == 'groupchat') {
    final senderNickname = JidHelper.getJidResource(fromJid);
    final myLocalPart = JidHelper.getJidLocalpart(currentUserBareJid);
    return senderNickname == myLocalPart;
  }
  return JidHelper.equalsBareJid(fromJid, currentUserBareJid);
}
```

---

## 12. 总结

### 核心原则

1. **UID 辅助性**：UID 仅用于业务关联，XMPP 操作使用 bareJid
2. **映射服务器化**：classId ↔ roomBareJid 映射从服务器获取，不客户端构建
3. **nickname 强制性**：nickname = localPart（XMPP MUC 协议要求）
4. **数据规范化**：ImUserCache 为全局用户信息中心，避免冗余
5. **性能优化**：复合主键 + 索引优化查询性能
6. **判断精确化**：基于 nickname = localPart 规则，数据层可精确判断 isSentByMe

### 数据流

```
API 获取 → 内存合并 → 批量写入 → 数据库
   ↓           ↓           ↓          ↓
 映射关系   去重+规范化   单事务   高效查询
```

---

**创建时间**: 2025-12-16
**最后更新**: 2025-12-16
**维护者**: IM 开发团队
