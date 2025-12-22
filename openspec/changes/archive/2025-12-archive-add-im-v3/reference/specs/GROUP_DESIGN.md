# 群聊(MUC)设计规范

> 从 im-v1 GROUP_FEATURE_ANALYSIS.md 提取核心设计 (2025-11-25)

---

## 1. 当前实现状态

### 已完成 ✅

| 模块 | 说明 |
|------|------|
| Domain实体 | `ImGroup`, `GroupMember`, `GroupRole` |
| 数据库表 | Groups, GroupMembers 表已定义 |
| Repository接口 | 完整的群组操作接口 |
| 基础操作 | 加入/离开/创建群组 |
| 消息类型 | 支持 `type='groupchat'` |

### 待完成 🚧

| 模块 | 优先级 |
|------|--------|
| 群聊UseCase | P0 |
| 实时成员更新 | P1 |
| 群组邀请 (XEP-0249) | P2 |
| 群组发现 (disco#items) | P2 |

---

## 2. 数据库设计

### Groups 表

```dart
class Groups extends Table {
  TextColumn get jid => text()();           // 主键: room@conference.domain
  TextColumn get name => text()();          // 群组名称
  TextColumn get description => text().nullable()();
  TextColumn get subject => text().nullable()();  // 可变主题
  TextColumn get myNickname => text().nullable()();
  TextColumn get myRole => text().nullable()();   // owner/admin/member/visitor
  BoolColumn get isJoined => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime().nullable()();
  DateTimeColumn get lastActiveAt => dateTime().nullable()();
  DateTimeColumn get syncedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {jid};
}
```

### GroupMembers 表

```dart
class GroupMembers extends Table {
  TextColumn get groupJid => text()();      // 所属群组
  TextColumn get memberJid => text()();     // 成员JID
  TextColumn get nickname => text()();      // 群内昵称
  TextColumn get role => text()();          // owner/admin/member/visitor
  BoolColumn get isOnline => boolean().withDefault(const Constant(false))();
  DateTimeColumn get joinedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {groupJid, memberJid};
}
```

---

## 3. 核心UseCase

### 3.1 CreateGroupUseCase

```dart
/// 创建群组（仅管理员可用）
class CreateGroupUseCase {
  Future<Result<ImGroup>> execute({
    required String name,
    required String creatorNickname,
    String? description,
  });
}
```

**权限**: 仅管理员角色可创建

### 3.2 InviteMemberUseCase

```dart
/// 邀请成员加入群组
class InviteMemberUseCase {
  Future<Result<void>> execute({
    required String groupJid,
    required String targetJid,
    String? reason,
  });
}
```

### 3.3 RemoveMemberUseCase

```dart
/// 移除群成员（需管理员权限）
class RemoveMemberUseCase {
  Future<Result<void>> execute({
    required String groupJid,
    required String targetJid,
  });
}
```

### 3.4 DisbandGroupUseCase

```dart
/// 解散群组（仅群主可用）
class DisbandGroupUseCase {
  Future<Result<void>> execute({
    required String groupJid,
  });
}
```

---

## 4. XMPP协议要点

### 4.1 MUC Presence

**加入群组**:
```xml
<presence to='room@conference.example.com/nickname'>
  <x xmlns='http://jabber.org/protocol/muc'/>
</presence>
```

**离开群组**:
```xml
<presence to='room@conference.example.com/nickname' type='unavailable'/>
```

### 4.2 群组消息

**发送**:
```xml
<message to='room@conference.example.com' type='groupchat'>
  <body>Hello everyone</body>
</message>
```

**接收**: 消息 `from` 包含 `room@conference.domain/sendernickname`

### 4.3 群组邀请 (XEP-0249)

```xml
<message to='user@example.com'>
  <x xmlns='jabber:x:conference'
     jid='room@conference.example.com'
     reason='Join our discussion!'/>
</message>
```

---

## 5. UI要点

### 5.1 会话列表区分

```dart
final isGroup = conversation.jid.contains('@conference.');

ListTile(
  leading: Icon(isGroup ? Icons.group : Icons.person),
  title: Text(isGroup ? group.name : contact.name),
  subtitle: isGroup
    ? Text('${lastSender}: ${lastMessage}')  // 群聊显示发送者
    : Text(lastMessage),
);
```

### 5.2 群聊消息显示

- 非自己的消息需显示发送者昵称
- 使用 `message.senderNickname` 字段
- 系统消息（加入/离开）需特殊样式

---

## 6. 技术风险

| 风险 | 缓解措施 |
|------|----------|
| whixp无MUC插件 | 封装 MucHelper 辅助类 |
| 成员状态同步 | 监听群组 presence 事件 |
| 大群性能 | 成员列表分页加载 |

---

## 7. XEP参考

- [XEP-0045](https://xmpp.org/extensions/xep-0045.html): Multi-User Chat
- [XEP-0249](https://xmpp.org/extensions/xep-0249.html): Direct MUC Invitations
- [XEP-0030](https://xmpp.org/extensions/xep-0030.html): Service Discovery
