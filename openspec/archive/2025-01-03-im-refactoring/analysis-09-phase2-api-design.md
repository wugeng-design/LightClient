# 二期 API 数据格式设计(只是设计，具体看服务器api文档)

> 创建时间: 2025-12-26
> 状态: ✅ 已确认 - 采用 ejabberd Admin API 透传方案

---

## 1. 问题分析

### 1.1 用户提出的问题

```
"我的理解像会话列表，应该是 roomBareJid 列表，但群管理需要什么样的数据？
是我直接把 xmpp 的包扔给服务器，让它用一个群管理账号代为操作？
这样服务器不关心包内容，但我这边需要把底层的数据截断，从打包后，发送前的数据通过 api 转发。
感觉有难度"
```

### 1.2 核心挑战

| 挑战 | 描述 |
|------|------|
| **数据格式** | 客户端和服务器之间用什么格式通信？ |
| **操作主体** | 谁执行 XMPP 操作？客户端还是服务器？ |
| **透传 vs 抽象** | 透传 XMPP 包还是定义高层 API？ |
| **拦截点** | 在哪个层面拦截数据？ |

---

## 2. 四种架构方案对比

### 方案 A: ejabberd Admin API 透传（⭐ 推荐）

```
┌─────────────────────────────────────────────────────────────────────────┐
│                    方案 A: ejabberd Admin API 透传                       │
├─────────────────────────────────────────────────────────────────────────┤
│                                                                          │
│  客户端                     业务服务器                    ejabberd       │
│  ┌─────────────────┐       ┌─────────────────┐          ┌──────────┐   │
│  │                 │       │                 │          │          │   │
│  │  UseCase        │       │  业务 API       │          │  Admin   │   │
│  │                 │       │                 │          │  API     │   │
│  │  参数:          │ HTTP  │  参数透传       │  HTTP    │          │   │
│  │  - room         │──────→│  + 业务校验     │─────────→│  执行    │   │
│  │  - service      │       │  + 审计日志     │          │  操作    │   │
│  │  - jid          │       │                 │          │          │   │
│  │  - affiliation  │       │                 │          │          │   │
│  │                 │       │                 │          │          │   │
│  └─────────────────┘       └─────────────────┘          └──────────┘   │
│                                                                          │
│  参考: https://docs.ejabberd.im/archive/25.10/admin-api/                │
│                                                                          │
└─────────────────────────────────────────────────────────────────────────┘
```

**ejabberd Admin API 示例**:
```json
POST /api/set_room_affiliation
{
  "room": "room1",                    // 房间名（不含 service）
  "service": "conference.example.com", // MUC 服务地址
  "jid": "user1@example.com",          // 目标用户
  "affiliation": "admin"               // owner | admin | member | none | outcast
}
```

**其他可用的 Admin API**:
| API | 用途 |
|-----|------|
| `set_room_affiliation` | 设置成员权限 |
| `get_room_affiliations` | 获取成员列表 |
| `create_room` | 创建房间 |
| `destroy_room` | 销毁房间 |
| `subscribe_room` | 订阅房间 |
| `get_room_occupants` | 获取在线成员 |

**优点**:
- ✅ **参数可透传**: 客户端参数格式与 ejabberd API 一致
- ✅ **无需 XMPP 长连接**: 业务服务器只做 HTTP 转发
- ✅ **官方支持**: ejabberd 文档完善，稳定可靠
- ✅ **简化服务器实现**: 不需要实现 XMPP 客户端
- ✅ **可添加业务逻辑**: 服务器可在转发前做权限校验

**缺点**:
- ⚠️ 需要拆分 `roomJid` 为 `room` + `service`
- ⚠️ 需要配置 ejabberd Admin API 访问权限

---

### 方案 B: 高层业务 API（备选）

```
┌─────────────────────────────────────────────────────────────────────────┐
│                          方案 A: 高层业务 API                            │
├─────────────────────────────────────────────────────────────────────────┤
│                                                                          │
│  客户端                           业务服务器                             │
│  ┌───────────────┐               ┌───────────────────────────────┐      │
│  │               │               │                               │      │
│  │  UseCase      │──── HTTP ────→│  业务 API                     │      │
│  │               │               │  POST /api/group/admin        │      │
│  │  参数:        │               │  {                            │      │
│  │  - roomJid    │               │    roomJid: "...",            │      │
│  │  - targetUser │               │    targetUser: "...",         │      │
│  │  - action     │               │    action: "promote"          │      │
│  │               │               │  }                            │      │
│  │               │               │                               │      │
│  └───────────────┘               │        ↓                      │      │
│                                  │  业务逻辑校验                  │      │
│                                  │  - 检查权限                    │      │
│                                  │  - 记录日志                    │      │
│                                  │  - 通知相关方                  │      │
│                                  │        ↓                      │      │
│                                  │  XMPP Admin 账号执行           │      │
│                                  │  (服务器内部处理)              │      │
│                                  └───────────────────────────────┘      │
│                                                                          │
└─────────────────────────────────────────────────────────────────────────┘
```

**优点**:
- ✅ 客户端逻辑简单，不需要了解 XMPP 细节
- ✅ 服务器可以添加业务规则（权限、审计）
- ✅ API 易于版本化和维护
- ✅ 安全性好，不暴露 XMPP 协议

**缺点**:
- ❌ 每个操作都需要服务器定义 API
- ❌ 新功能需要前后端同步开发

---

### 方案 C: XMPP 包透传（不推荐）

```
┌─────────────────────────────────────────────────────────────────────────┐
│                        方案 B: XMPP 包透传                               │
├─────────────────────────────────────────────────────────────────────────┤
│                                                                          │
│  客户端                           业务服务器                             │
│  ┌───────────────┐               ┌───────────────────────────────┐      │
│  │               │               │                               │      │
│  │  XMPP 层      │               │  代理层                       │      │
│  │  构建 Stanza  │               │                               │      │
│  │      ↓        │               │  接收 XML                     │      │
│  │  序列化为 XML │──── HTTP ────→│      ↓                        │      │
│  │               │               │  [可选] 解析验证              │      │
│  │  <iq type=..  │               │      ↓                        │      │
│  │    <query>    │               │  用 Admin 账号发送            │      │
│  │    ...        │               │                               │      │
│  │               │               │                               │      │
│  └───────────────┘               └───────────────────────────────┘      │
│                                                                          │
└─────────────────────────────────────────────────────────────────────────┘
```

**优点**:
- ✅ 服务器不需要理解 XMPP 语义
- ✅ 客户端现有 XMPP 代码可复用

**缺点**:
- ❌ 安全风险：恶意客户端可以发送任意 XMPP 包
- ❌ 难以添加业务规则
- ❌ 调试困难
- ❌ 拦截点不好确定（Stanza 构建后、发送前）
- ❌ 需要修改 whixp 底层

---

### 方案 D: 混合模式（折中）

```
┌─────────────────────────────────────────────────────────────────────────┐
│                          方案 C: 混合模式                                │
├─────────────────────────────────────────────────────────────────────────┤
│                                                                          │
│  客户端                           业务服务器                             │
│  ┌───────────────────────────────────────────────────────────────┐      │
│  │                                                               │      │
│  │  简单操作 → 高层 API          复杂操作 → 结构化数据透传       │      │
│  │  (置顶、免打扰、删除)          (批量邀请、复杂权限)            │      │
│  │                                                               │      │
│  │  POST /api/conversation/pin   POST /api/group/batch-action   │      │
│  │  { roomJid: "..." }           {                              │      │
│  │                                 action: "invite",            │      │
│  │                                 targets: [...],              │      │
│  │                                 options: {...}               │      │
│  │                               }                              │      │
│  │                                                               │      │
│  └───────────────────────────────────────────────────────────────┘      │
│                                                                          │
└─────────────────────────────────────────────────────────────────────────┘
```

**优点**:
- ✅ 简单操作用简单 API
- ✅ 复杂操作保留灵活性
- ✅ 可以渐进式迁移

**缺点**:
- ❌ 两套模式增加复杂度
- ❌ 需要明确划分边界

---

## 3. 推荐方案：ejabberd Admin API 透传（方案 A）

### 3.1 为什么这个方案最优？

你找到的 ejabberd Admin API 完美解决了之前的难题：

| 之前的担心 | ejabberd Admin API 如何解决 |
|------------|----------------------------|
| "把 XMPP 包扔给服务器" | 不需要！直接用 HTTP API 参数 |
| "服务器用管理账号代发" | 不需要！ejabberd 直接提供 HTTP 接口 |
| "拦截打包后的数据" | 不需要！在 UseCase 层直接调用 |

### 3.2 数据流对比

```
❌ 之前担心的方案（复杂）:
   UseCase → 构建 Stanza → toXML() → 拦截 → HTTP → 业务服务器 → XMPP Admin 账号 → ejabberd

✅ ejabberd Admin API 方案（简单）:
   UseCase → HTTP 参数 → 业务服务器 → HTTP → ejabberd Admin API
```

### 3.3 参数格式对比

```dart
// 客户端 UseCase 的参数
class SetAffiliationParams {
  final String room;        // "room1"
  final String service;     // "conference.example.com"
  final String jid;         // "user1@example.com"
  final String affiliation; // "admin"
}

// 直接透传给业务服务器，业务服务器再透传给 ejabberd
// 格式完全一致！
```

### 3.4 从 roomBareJid 拆分参数

```dart
/// 工具函数：拆分 roomBareJid 为 room + service
class MucJidHelper {
  /// 输入: "room1@conference.example.com"
  /// 输出: (room: "room1", service: "conference.example.com")
  static ({String room, String service}) split(String roomBareJid) {
    final parts = roomBareJid.split('@');
    return (room: parts[0], service: parts[1]);
  }
}
```

---

## 4. API 数据格式设计

### 4.1 会话列表 API

```yaml
# 获取我的会话列表
GET /api/im/conversations

# 响应
{
  "conversations": [
    {
      "roomJid": "room1@conference.example.com",
      "type": "group",           # group | direct
      "name": "项目讨论群",
      "avatar": "https://...",
      "isPinned": true,
      "isMuted": false,
      "unreadCount": 5,
      "lastMessagePreview": "张三: 好的",
      "lastMessageTime": "2025-12-26T10:30:00Z",
      "businessMeta": {          # 业务附加数据
        "courseId": "course-123",
        "courseName": "Flutter 进阶"
      }
    }
  ],
  "syncToken": "abc123"          # 用于增量同步
}
```

**设计要点**:
- `roomJid` 是唯一标识，用于后续操作
- `businessMeta` 存放业务相关数据（课程关联等）
- `syncToken` 支持增量同步，避免每次全量拉取

---

### 4.2 群成员 API

```yaml
# 获取群成员列表
GET /api/im/groups/{roomJid}/members

# 响应
{
  "members": [
    {
      "userJid": "user1@example.com",
      "nickname": "张三",
      "avatar": "https://...",
      "businessRole": "teacher",      # 业务角色: teacher | assistant | student
      "xmppAffiliation": "admin",     # XMPP 角色: owner | admin | member | none
      "joinedAt": "2025-12-01T10:00:00Z",
      "businessMeta": {
        "studentId": "2025001",
        "className": "2025级1班"
      }
    }
  ]
}
```

**设计要点**:
- `businessRole` 和 `xmppAffiliation` 分开，映射关系由服务器维护
- 客户端展示 `businessRole`，底层操作用 `xmppAffiliation`

---

### 4.3 群管理 API

```yaml
# 设置群管理员（业务层面）
POST /api/im/groups/{roomJid}/admins
{
  "userJid": "user1@example.com",
  "action": "add"    # add | remove
}

# 服务器处理流程:
# 1. 验证请求者权限（业务权限）
# 2. 记录操作日志
# 3. 用 admin 账号发送 XMPP 命令
# 4. 返回结果

# 响应
{
  "success": true,
  "message": "已设置 user1 为群管理员",
  "updatedMember": {
    "userJid": "user1@example.com",
    "businessRole": "assistant",
    "xmppAffiliation": "admin"
  }
}
```

---

### 4.4 邀请成员 API

```yaml
# 邀请成员入群
POST /api/im/groups/{roomJid}/invitations
{
  "userJids": [
    "user1@example.com",
    "user2@example.com"
  ],
  "reason": "课程学习交流"    # 可选
}

# 响应
{
  "results": [
    {
      "userJid": "user1@example.com",
      "success": true
    },
    {
      "userJid": "user2@example.com",
      "success": false,
      "error": "用户不存在"
    }
  ]
}
```

---

### 4.5 踢出成员 API

```yaml
# 踢出成员
DELETE /api/im/groups/{roomJid}/members/{userJid}
{
  "reason": "违反群规"    # 可选
}

# 响应
{
  "success": true,
  "message": "已将 user1 移出群聊"
}
```

---

### 4.6 会话操作 API

```yaml
# 置顶会话
POST /api/im/conversations/{roomJid}/pin

# 取消置顶
DELETE /api/im/conversations/{roomJid}/pin

# 设置免打扰
POST /api/im/conversations/{roomJid}/mute

# 取消免打扰
DELETE /api/im/conversations/{roomJid}/mute

# 删除会话
DELETE /api/im/conversations/{roomJid}
{
  "keepMessages": false    # 是否保留消息记录
}
```

---

## 5. 客户端代码架构

### 5.1 DataSource 抽象

```dart
/// 会话数据源接口
abstract class ConversationDataSource {
  /// 获取会话列表
  Future<List<ConversationDto>> getConversations();

  /// 置顶会话
  Future<void> pinConversation(String roomJid);

  /// 取消置顶
  Future<void> unpinConversation(String roomJid);

  /// 删除会话
  Future<void> deleteConversation(String roomJid, {bool keepMessages = false});
}

/// 群管理数据源接口
abstract class GroupAdminDataSource {
  /// 获取群成员
  Future<List<GroupMemberDto>> getMembers(String roomJid);

  /// 设置管理员
  Future<void> setAdmin(String roomJid, String userJid);

  /// 取消管理员
  Future<void> removeAdmin(String roomJid, String userJid);

  /// 邀请成员
  Future<List<InviteResult>> inviteMembers(String roomJid, List<String> userJids);

  /// 踢出成员
  Future<void> kickMember(String roomJid, String userJid);
}
```

### 5.2 XMPP 实现（一期）

```dart
/// 一期: 纯 XMPP 实现
class XmppConversationDataSource implements ConversationDataSource {
  final WhixpClient _client;
  final ConversationRepository _repo;

  @override
  Future<List<ConversationDto>> getConversations() async {
    // 从本地数据库读取（Bookmarks 同步下来的）
    return _repo.getAllConversations();
  }

  @override
  Future<void> pinConversation(String roomJid) async {
    // 直接更新本地数据库
    await _repo.setPinned(roomJid, true);
  }
}

class XmppGroupAdminDataSource implements GroupAdminDataSource {
  final WhixpClient _client;

  @override
  Future<void> setAdmin(String roomJid, String userJid) async {
    // 直接发送 XMPP 命令
    await _client.setAffiliation(
      roomJid: roomJid,
      userJid: userJid,
      affiliation: Affiliation.admin,
    );
  }
}
```

### 5.3 业务 API 实现（二期）

```dart
/// 二期: 业务 API 实现
class BusinessConversationDataSource implements ConversationDataSource {
  final Dio _dio;

  @override
  Future<List<ConversationDto>> getConversations() async {
    // 从业务 API 获取
    final response = await _dio.get('/api/im/conversations');
    return (response.data['conversations'] as List)
        .map((e) => ConversationDto.fromJson(e))
        .toList();
  }

  @override
  Future<void> pinConversation(String roomJid) async {
    // 调用业务 API
    await _dio.post('/api/im/conversations/$roomJid/pin');
  }
}

class BusinessGroupAdminDataSource implements GroupAdminDataSource {
  final Dio _dio;

  @override
  Future<void> setAdmin(String roomJid, String userJid) async {
    // 调用业务 API，服务器用 admin 账号操作
    await _dio.post('/api/im/groups/$roomJid/admins', data: {
      'userJid': userJid,
      'action': 'add',
    });
  }
}
```

### 5.4 依赖注入切换

```dart
/// 环境配置
enum ImMode {
  pureXmpp,     // 一期：纯 XMPP
  hybrid,       // 二期：业务 API + XMPP
}

/// Provider 配置
@Riverpod(keepAlive: true)
ConversationDataSource conversationDataSource(Ref ref) {
  final mode = ref.watch(imModeProvider);

  switch (mode) {
    case ImMode.pureXmpp:
      return XmppConversationDataSource(
        ref.watch(whixpClientProvider),
        ref.watch(conversationRepositoryProvider),
      );
    case ImMode.hybrid:
      return BusinessConversationDataSource(
        ref.watch(dioProvider),
      );
  }
}
```

---

## 6. 数据同步机制

### 6.1 会话列表同步

```
┌─────────────────────────────────────────────────────────────────────────┐
│                        会话列表同步流程                                   │
├─────────────────────────────────────────────────────────────────────────┤
│                                                                          │
│  登录成功                                                                │
│      ↓                                                                   │
│  一期 (XMPP):                    二期 (业务 API):                        │
│  ┌─────────────────────┐        ┌─────────────────────────────┐         │
│  │ 1. 请求 Bookmarks   │        │ 1. GET /api/im/conversations │         │
│  │ 2. 解析群 JID 列表  │        │ 2. 获取完整会话列表          │         │
│  │ 3. 本地合并更新     │        │ 3. 包含业务元数据            │         │
│  └─────────────────────┘        └─────────────────────────────┘         │
│                                                                          │
│  增量同步:                                                               │
│  ┌─────────────────────┐        ┌─────────────────────────────┐         │
│  │ 监听 Bookmark 推送  │        │ GET /api/im/conversations    │         │
│  │ 本地处理变更        │        │   ?syncToken=abc123          │         │
│  └─────────────────────┘        │ 返回增量变更                  │         │
│                                  └─────────────────────────────┘         │
│                                                                          │
└─────────────────────────────────────────────────────────────────────────┘
```

### 6.2 群成员同步

```
一期: 从 XMPP MUC Roster 获取
二期: 从业务 API 获取（包含业务角色）

关键点: 业务角色 ≠ XMPP affiliation
  - 业务角色: teacher, assistant, student
  - XMPP affiliation: owner, admin, member

映射关系由服务器维护:
  teacher → admin
  assistant → admin
  student → member
```

---

## 7. 服务器实现建议（ejabberd Admin API）

### 7.1 ejabberd 配置

```yaml
# ejabberd.yml - 启用 Admin API

api_permissions:
  "admin access":
    who:
      - ip: "10.0.0.0/8"        # 业务服务器 IP 段
      - ip: "172.16.0.0/12"
      - ip: "192.168.0.0/16"
    what:
      - "*"                      # 或者限制具体命令
      # - "set_room_affiliation"
      # - "get_room_affiliations"
      # - "create_room"
      # - "destroy_room"

listen:
  -
    port: 5280
    ip: "::"
    module: ejabberd_http
    request_handlers:
      /api: mod_http_api        # Admin API 端点
```

### 7.2 业务服务器处理流程

```
客户端请求: POST /api/im/groups/admins
{
  "room": "room1",
  "service": "conference.example.com",
  "jid": "user1@example.com",
  "affiliation": "admin"
}

业务服务器处理:
1. 认证: 验证请求者身份（JWT/Session）
2. 授权: 检查请求者是否有业务权限
3. 日志: 记录操作审计日志
4. 透传: 调用 ejabberd Admin API
   ────────────────────────────────────────
   POST http://ejabberd:5280/api/set_room_affiliation
   {
     "room": "room1",
     "service": "conference.example.com",
     "jid": "user1@example.com",
     "affiliation": "admin"
   }
   ────────────────────────────────────────
5. 响应: 返回结果给客户端
```

### 7.3 业务服务器代码示例（伪代码）

```python
# Python/FastAPI 示例
import httpx

EJABBERD_API = "http://ejabberd:5280/api"

@app.post("/api/im/groups/admins")
async def set_group_admin(request: SetAdminRequest, user: User = Depends(get_current_user)):
    # 1. 业务权限校验
    if not await check_business_permission(user, request.room):
        raise HTTPException(403, "No permission")

    # 2. 审计日志
    await audit_log.record(user, "set_admin", request)

    # 3. 透传给 ejabberd
    async with httpx.AsyncClient() as client:
        response = await client.post(
            f"{EJABBERD_API}/set_room_affiliation",
            json={
                "room": request.room,
                "service": request.service,
                "jid": request.jid,
                "affiliation": request.affiliation,
            }
        )

    # 4. 返回结果
    if response.status_code == 200:
        return {"success": True}
    else:
        raise HTTPException(500, "ejabberd error")
```

### 7.4 关键优势

| 方面 | 说明 |
|------|------|
| **无 XMPP 连接** | 业务服务器只做 HTTP 转发，不需要维护 XMPP 长连接 |
| **无 Admin 账号** | 不需要创建专门的 XMPP admin 账号 |
| **简单实现** | 业务服务器就是一个普通的 HTTP 代理 |
| **可扩展** | 可以轻松添加业务逻辑（权限、日志、通知）|

---

## 8. 迁移路径

### 8.1 渐进式迁移

```
Phase 1 (一期): 纯 XMPP 实现
├── 所有数据源使用 Xmpp*DataSource
├── 客户端直连 XMPP 服务器
└── 群管理直接用 XMPP 协议

Phase 2.1: 会话列表迁移
├── ConversationDataSource 切换到 Business*
├── 其他保持 XMPP
└── 验证会话列表从业务 API 获取正常

Phase 2.2: 群成员迁移
├── GroupMemberDataSource 切换到 Business*
├── 展示业务角色而非 XMPP affiliation
└── 验证成员列表显示正确

Phase 2.3: 群管理迁移
├── GroupAdminDataSource 切换到 Business*
├── 操作通过业务 API
└── 验证设置管理员等操作正常

Phase 3: 完全混合模式
├── 会话/成员/管理 → 业务 API
├── 消息收发 → XMPP 直连
└── 可以按需切换回纯 XMPP 模式
```

---

## 9. 最终方案总结

### 9.1 ejabberd Admin API 透传 = 最佳方案

你发现的 ejabberd Admin API 是最优解：

```
┌─────────────────────────────────────────────────────────────────────────┐
│                        最终推荐架构                                      │
├─────────────────────────────────────────────────────────────────────────┤
│                                                                          │
│  Flutter App              业务服务器                      ejabberd       │
│  ┌──────────────┐        ┌──────────────┐              ┌──────────┐    │
│  │              │        │              │              │          │    │
│  │ UseCase      │  HTTP  │ 业务校验     │    HTTP      │ Admin    │    │
│  │ - room       │───────→│ 审计日志     │─────────────→│ API      │    │
│  │ - service    │        │ 参数透传     │              │          │    │
│  │ - jid        │        │              │              │          │    │
│  │ - affiliation│        │              │              │          │    │
│  │              │        │              │              │          │    │
│  └──────────────┘        └──────────────┘              └──────────┘    │
│                                                                          │
│  参数格式一致，几乎透传！                                                  │
│                                                                          │
└─────────────────────────────────────────────────────────────────────────┘
```

### 9.2 方案对比总结

| 方案 | 客户端改动 | 服务器改动 | 复杂度 | 推荐 |
|------|-----------|-----------|--------|------|
| **ejabberd Admin API** | 小（参数透传）| 小（HTTP 代理）| ⭐ 低 | ✅ **推荐** |
| 高层业务 API | 中（定义新 DTO）| 中（实现业务逻辑）| ⭐⭐ 中 | 备选 |
| XMPP 包透传 | 大（修改 whixp）| 大（XMPP 客户端）| ⭐⭐⭐ 高 | ❌ 不推荐 |

### 9.3 关键收益

1. **参数可透传**: 客户端参数格式与 ejabberd API 几乎一致
2. **无需 XMPP 连接**: 业务服务器不需要维护 XMPP 长连接
3. **无需 Admin 账号**: 不需要创建专门的 XMPP 管理员账号
4. **易于实现**: 业务服务器本质上就是一个带权限校验的 HTTP 代理
5. **官方支持**: ejabberd Admin API 是官方维护的稳定接口

---

## 10. ejabberd Admin API 功能支持矩阵

### 10.1 完整支持（直接 API 调用）

| 功能 | ejabberd API | 参数 | 说明 |
|------|-------------|------|------|
| **群创建** | `create_room` | room, service, host | ✅ 直接支持 |
| **群销毁** | `destroy_room` | room, service | ✅ 直接支持 |
| **获取用户的群列表** | `get_user_rooms` | user, host | ✅ 直接支持 |
| **获取群成员列表** | `get_room_affiliations` | room, service | ✅ 直接支持 |
| **设置群管理员** | `set_room_affiliation` | room, service, jid, affiliation="admin" | ✅ 直接支持 |
| **取消群管理员** | `set_room_affiliation` | room, service, jid, affiliation="member" | ✅ 直接支持 |
| **邀请成员入群** | `set_room_affiliation` | room, service, jid, affiliation="member" | ✅ 直接支持 |
| **踢出成员** | `set_room_affiliation` | room, service, jid, affiliation="none" | ✅ 直接支持 |
| **封禁成员** | `set_room_affiliation` | room, service, jid, affiliation="outcast" | ✅ 直接支持 |
| **发送群邀请** | `send_direct_invitation` | room, service, reason, users | ✅ 直接支持 |
| **群订阅** | `subscribe_room` | user, host, room, service, nodes | ✅ 直接支持 |
| **获取群历史消息** | `get_room_history` | room, service | ✅ 直接支持 |
| **修改群设置** | `change_room_option` | room, service, option, value | ✅ 直接支持 |

### 10.2 需要 send_stanza 的功能

| 功能 | 实现方式 | 复杂度 | 说明 |
|------|---------|--------|------|
| **禁言成员** | `send_stanza` + role 变更 | ⚠️ 中等 | 需要构造 XMPP stanza 设置 role=visitor |
| **取消禁言** | `send_stanza` + role 变更 | ⚠️ 中等 | 需要构造 XMPP stanza 设置 role=participant |
| **管理员撤回消息** | `send_stanza` + XEP-0424 | ⚠️ 中等 | 需要构造 message retraction stanza |

### 10.3 禁言实现详解

**XMPP 中的禁言机制**:
- `affiliation`: 长期身份（owner/admin/member/none/outcast）
- `role`: 当前会话角色（moderator/participant/visitor）
- 禁言 = 将 role 设为 visitor（无发言权限）

```xml
<!-- 禁言：通过 send_stanza 发送 -->
<iq from='admin@example.com'
    to='room1@conference.example.com'
    type='set'>
  <query xmlns='http://jabber.org/protocol/muc#admin'>
    <item nick='targetuser' role='visitor'>
      <reason>禁言原因</reason>
    </item>
  </query>
</iq>
```

**业务服务器实现**:
```python
@app.post("/api/im/groups/mute")
async def mute_user(request: MuteRequest):
    # 构造禁言 stanza
    stanza = f"""
    <iq from='{ADMIN_JID}'
        to='{request.room}@{request.service}'
        type='set'>
      <query xmlns='http://jabber.org/protocol/muc#admin'>
        <item nick='{request.nick}' role='visitor'>
          <reason>{request.reason}</reason>
        </item>
      </query>
    </iq>
    """

    # 通过 ejabberd API 发送
    await httpx.post(f"{EJABBERD_API}/send_stanza", json={
        "user": "admin",
        "host": "example.com",
        "stanza": stanza
    })
```

### 10.4 消息撤回实现详解

**XEP-0424 Message Retraction**:
```xml
<!-- 管理员撤回消息：通过 send_stanza 发送 -->
<message to='room1@conference.example.com' type='groupchat'>
  <apply-to xmlns='urn:xmpp:fasten:0' id='original-message-id'>
    <retract xmlns='urn:xmpp:message-retract:0'/>
  </apply-to>
</message>
```

**注意**: 消息撤回需要：
1. 知道原消息的 stanza-id
2. ejabberd 需要启用 XEP-0424 支持（mod_mam + mod_message_retract）

### 10.5 功能分类总结

```
┌─────────────────────────────────────────────────────────────────────────┐
│                    ejabberd Admin API 功能分类                           │
├─────────────────────────────────────────────────────────────────────────┤
│                                                                          │
│  ✅ 直接 API 调用（简单透传）                                             │
│     ├─ 群创建/销毁                                                       │
│     ├─ 群成员 affiliation 管理                                           │
│     ├─ 获取群列表/成员列表                                               │
│     └─ 群设置修改                                                        │
│                                                                          │
│  ⚠️ 需要 send_stanza（构造 XML）                                         │
│     ├─ 禁言/取消禁言（role 变更）                                         │
│     └─ 管理员撤回消息（XEP-0424）                                         │
│                                                                          │
│  ❌ 不支持（需要其他方案）                                                │
│     └─ 暂无发现                                                          │
│                                                                          │
└─────────────────────────────────────────────────────────────────────────┘
```

---

## 11. 待讨论事项

在开始二期开发前，需要和服务器团队确认：

- [ ] API 路径规范（/api/im/... 还是其他）
- [ ] 认证方式（Bearer Token？Session？）
- [ ] 错误码定义
- [ ] ejabberd Admin API 访问权限配置
- [ ] 增量同步机制（syncToken 实现）
- [ ] 实时推送机制（WebSocket？轮询？）
- [ ] 禁言功能是否需要（如需要，服务器需实现 send_stanza 封装）
- [ ] 消息撤回功能是否需要（如需要，ejabberd 需启用 XEP-0424）

---

## 附录 A: 客户端 API → ejabberd Admin API 映射

### A.1 群管理 API（可透传）

| 业务操作 | 业务服务器 API | ejabberd Admin API | 参数 |
|----------|---------------|-------------------|------|
| 设置管理员 | `POST /api/im/groups/affiliation` | `set_room_affiliation` | room, service, jid, affiliation="admin" |
| 取消管理员 | `POST /api/im/groups/affiliation` | `set_room_affiliation` | room, service, jid, affiliation="member" |
| 邀请成员 | `POST /api/im/groups/affiliation` | `set_room_affiliation` | room, service, jid, affiliation="member" |
| 踢出成员 | `POST /api/im/groups/affiliation` | `set_room_affiliation` | room, service, jid, affiliation="none" |
| 获取成员列表 | `GET /api/im/groups/members` | `get_room_affiliations` | room, service |
| 创建群 | `POST /api/im/groups` | `create_room` | room, service, host |
| 解散群 | `DELETE /api/im/groups` | `destroy_room` | room, service |

### A.2 会话管理 API（业务层实现）

| 业务操作 | 业务服务器 API | 存储位置 | 说明 |
|----------|---------------|---------|------|
| 获取会话列表 | `GET /api/im/conversations` | 业务数据库 | 包含业务元数据 |
| 置顶会话 | `POST /api/im/conversations/pin` | 业务数据库 | 纯业务功能 |
| 免打扰 | `POST /api/im/conversations/mute` | 业务数据库 | 纯业务功能 |
| 删除会话 | `DELETE /api/im/conversations` | 业务数据库 | 纯业务功能 |

### A.3 ejabberd Admin API 完整参数

```json
// set_room_affiliation - 设置成员权限
{
  "room": "room1",                     // 房间名（不含 @service）
  "service": "conference.example.com", // MUC 服务地址
  "jid": "user1@example.com",          // 目标用户的 bareJid
  "affiliation": "admin"               // owner | admin | member | none | outcast
}

// get_room_affiliations - 获取成员列表
{
  "room": "room1",
  "service": "conference.example.com"
}
// 返回: [{"username": "user1", "domain": "example.com", "affiliation": "admin", "reason": ""}]

// create_room - 创建房间
{
  "room": "newroom",
  "service": "conference.example.com",
  "host": "example.com"
}

// destroy_room - 销毁房间
{
  "room": "oldroom",
  "service": "conference.example.com"
}
```

### A.4 客户端 DataSource 实现

```dart
/// 二期: 透传到业务服务器，业务服务器再透传到 ejabberd
class BusinessGroupAdminDataSource implements GroupAdminDataSource {
  final Dio _dio;

  @override
  Future<void> setAffiliation({
    required String roomBareJid,
    required String userBareJid,
    required String affiliation,
  }) async {
    // 拆分 roomBareJid
    final parts = roomBareJid.split('@');
    final room = parts[0];
    final service = parts[1];

    // 透传给业务服务器（格式与 ejabberd API 一致）
    await _dio.post('/api/im/groups/affiliation', data: {
      'room': room,
      'service': service,
      'jid': userBareJid,
      'affiliation': affiliation,
    });
  }

  @override
  Future<List<GroupMember>> getMembers(String roomBareJid) async {
    final parts = roomBareJid.split('@');
    final response = await _dio.get('/api/im/groups/members', queryParameters: {
      'room': parts[0],
      'service': parts[1],
    });
    return (response.data as List).map((e) => GroupMember.fromJson(e)).toList();
  }
}
```
