# JID 命名与处理规范

> 创建时间: 2025-12-01
> 适用范围: IM v2 模块所有涉及 JID 处理的代码

---

## 1. 核心规则

### 1.1 强制小写化

**所有 JID 在存储到数据库前必须规范化为小写**

```dart
// ✅ 正确
final normalizedJid = JidHelper.normalizeBareJid(jid);
await dao.insert(normalizedJid);

// ❌ 错误
await dao.insert(jid);  // 可能是大写，导致查询不匹配
```

**原因**：
- XMPP 规范 (RFC 6122): localpart 和 domain 是大小写不敏感的
- SQLite 默认字符串比较是大小写敏感的
- 不同来源的 JID 大小写可能不一致（如 Bookmark 返回大写，Presence 使用小写）

### 1.2 禁止使用模糊命名

**禁止直接使用 `jid` 作为变量名**，必须明确指定类型：

```dart
// ✅ 正确 - 明确类型
final bareJid = JidHelper.toBareJid(input);
final fullJid = JidHelper.withJidResource(bareJid, resource);
final conversationBareJid = getConversationJid(stanza);

// ❌ 错误 - 模糊命名
final jid = stanza.from;  // 不知道是 full 还是 bare
String jid;  // 类型不明确
```

### 1.3 禁止直接 `==` 对比 ⭐ 强制规则

**所有 JID 对比必须收口到 JidHelper**，不允许直接使用 `==` 对比：

```dart
// ❌ 错误 - 直接对比可能因大小写、格式差异导致错误
if (jid1 == jid2) { ... }
if (conversationBareJid == targetBareJid) { ... }

// ✅ 正确 - 使用 JidHelper 统一对比
if (JidHelper.equalsBareJid(jid1, jid2)) { ... }
if (JidHelper.equalsFullJid(fullJid1, fullJid2)) { ... }
```

**原因**：
- XMPP JID 的 localpart 和 domain 是大小写不敏感的
- 不同来源的 JID 大小写可能不一致
- **Debug 校验**: 收口到 JidHelper 后，可在 Debug 环境下校验真实值与期望格式的差异，便于发现问题

**JidHelper 对比方法会自动**：
1. 统一处理大小写差异
2. Debug 模式下记录不规范的 JID（可选扩展）
3. 确保对比逻辑一致性

### 1.4 区分业务用户标识与 XMPP JID

**业务系统 UID 和 XMPP JID 是独立的**，Provider 命名应明确区分：

```dart
// ✅ 正确 - 明确区分来源
// 业务用户标识（从 AuthState 获取，格式: {uid}@{domain}）
final businessUserBareJidProvider = Provider<String>((ref) { ... });

// XMPP 连接 JID（真实的 XMPP 登录账号）
final connectedImJidProvider = StateProvider<String?>((ref) => null);

// ❌ 错误 - 名称模糊，不知道是业务还是 XMPP
final currentUserJidProvider = ...  // 模糊！
```

**使用场景**：
- `businessUserBareJidProvider`: 检测业务用户切换、清理缓存
- `connectedImJidProvider`: 消息发送、isSentByMe 判断

---

## 2. 标准术语

### 2.1 JID 组成部分

| 术语 | 含义 | 示例 |
|------|------|------|
| `jidLocalpart` | @ 前面的部分（用户名/房间名） | `alice` in `alice@example.com` |
| `jidDomain` | 域名部分 | `example.com` |
| `jidResource` | / 后面的部分（设备/昵称） | `mobile` in `alice@example.com/mobile` |

### 2.2 JID 类型

| 术语 | 含义 | 格式 | 示例 |
|------|------|------|------|
| `fullJid` | 完整 JID | `localpart@domain/resource` | `alice@example.com/mobile` |
| `bareJid` | 裸 JID | `localpart@domain` | `alice@example.com` |

### 2.3 群聊特殊术语 (XEP-0045 MUC)

| 术语 | 含义 | 示例 |
|------|------|------|
| `roomBareJid` | 群聊房间 JID | `chatroom@conference.example.com` |
| `occupantFullJid` | 群成员完整 JID | `chatroom@conference.example.com/alice` |
| `nickname` | 群成员昵称（技术上是 jidResource） | `alice` |

---

## 3. JidHelper 方法速查

### 3.1 解析方法

```dart
// 解析 JID 各部分
final parsed = JidHelper.parseJid('alice@example.com/mobile');
// parsed.jidLocalpart = 'alice'
// parsed.jidDomain = 'example.com'
// parsed.jidResource = 'mobile'

// 获取单个部分
JidHelper.getJidLocalpart(jid);  // → 'alice' 或 null
JidHelper.getJidDomain(jid);      // → 'example.com'
JidHelper.getJidResource(jid);    // → 'mobile' 或 null
```

### 3.2 转换方法

```dart
// full → bare
JidHelper.toBareJid('alice@example.com/mobile');  // → 'alice@example.com'

// 添加 resource
JidHelper.withJidResource('alice@example.com', 'mobile');  // → 'alice@example.com/mobile'

// 移除 resource（等同于 toBareJid）
JidHelper.withoutJidResource('alice@example.com/mobile');  // → 'alice@example.com'
```

### 3.3 规范化方法 ⭐ 关键

```dart
// 规范化为小写（保留 resource 原样）
JidHelper.normalizeJid('Alice@Example.COM/Mobile');
// → 'alice@example.com/Mobile'

// 规范化 bareJid 为小写（推荐用于存储）
JidHelper.normalizeBareJid('Alice@Example.COM/Mobile');
// → 'alice@example.com'
```

### 3.4 判断方法

```dart
JidHelper.isFullJid(jid);       // 是否包含 resource
JidHelper.isBareJid(jid);       // 是否不包含 resource
JidHelper.isGroupJid(jid);      // 是否是群聊 JID（domain 包含 conference/muc/room）
JidHelper.isOccupantFullJid(jid); // 是否是群成员 JID
JidHelper.isValidJid(jid);      // 是否是有效 JID 格式
```

### 3.5 比较方法

```dart
// 比较完整 JID（localpart/domain 不区分大小写，resource 区分）
JidHelper.equalsFullJid(jid1, jid2);

// 比较裸 JID（不区分大小写）
JidHelper.equalsBareJid(jid1, jid2);
```

---

## 4. 存储规范

### 4.1 数据库存储

| 表 | 字段 | 规范化方式 |
|-----|------|-----------|
| Conversations | jid | `normalizeBareJid()` |
| Groups | jid | `normalizeBareJid()` |
| Contacts | jid | `normalizeBareJid()` |
| Messages | fromJid, toJid | 保持原样（需要保留 resource） |

### 4.2 PersistenceQueue 规范化点

以下操作已在 `PersistenceQueue._executeAction()` 中自动规范化：

- `SaveGroupInfo` → roomJid
- `UpsertConversation` → conversationJid
- `UpdateConversationMetadata` → conversationJid
- `IncrementUnreadCount` → conversationJid
- `DeleteConversation` → conversationJid
- `MarkConversationAsRead` → conversationJid
- `DeleteConversationMessages` → conversationJid

---

## 5. 命名规范检查表

### 变量命名

```dart
// ✅ 好的命名
String userBareJid;
String roomBareJid;
String senderFullJid;
String conversationBareJid;
String occupantFullJid;

// ❌ 坏的命名
String jid;           // 类型不明确
String userJid;       // 是 full 还是 bare?
String targetJid;     // 模糊
```

### 参数命名

```dart
// ✅ 好的参数命名
void sendMessage({required String toBareJid});
void joinRoom({required String roomBareJid});
Stream<List<Message>> watchMessages(String conversationBareJid);

// ❌ 坏的参数命名
void sendMessage({required String jid});
void joinRoom({required String jid});
```

### 方法返回值

```dart
// ✅ 明确返回类型
String getConversationBareJid();
String buildFullJid({...});

// ❌ 模糊返回类型
String getJid();  // 返回什么类型的 JID?
```

---

## 6. 常见错误

### 错误 1: 未规范化就存储

```dart
// ❌ 错误
await conversationsDao.ensureExists(conversationJid);

// ✅ 正确
final normalizedJid = JidHelper.normalizeBareJid(conversationJid);
await conversationsDao.ensureExists(normalizedJid);
```

### 错误 2: 直接使用 `==` 对比 JID ⭐

```dart
// ❌ 错误 - 禁止直接对比
if (jid1 == jid2) { ... }
if (senderBareJid == currentUserBareJid) { ... }

// ✅ 正确 - 必须使用 JidHelper
if (JidHelper.equalsBareJid(jid1, jid2)) { ... }
if (JidHelper.equalsFullJid(fullJid1, fullJid2)) { ... }
```

**为什么必须收口到 JidHelper**：
- 统一处理大小写差异（`Alice@Example.COM` vs `alice@example.com`）
- Debug 环境可校验真实值与期望格式的差异
- 便于后续扩展（如添加日志、统计不规范 JID）

### 错误 3: 混淆 fullJid 和 bareJid

```dart
// ❌ 错误：用 fullJid 查询会话
final messages = await dao.getMessages(stanza.from);  // stanza.from 可能含 resource

// ✅ 正确：先转换为 bareJid
final bareJid = JidHelper.toBareJid(stanza.from);
final messages = await dao.getMessages(bareJid);
```

---

## 7. 代码审查检查点

1. [ ] 所有数据库存储的 JID 是否经过 `normalizeBareJid()` 处理？
2. [ ] 变量名是否明确指定了 JID 类型（fullJid/bareJid）？
3. [ ] JID 比较是否使用了 `equalsBareJid()` 或 `equalsFullJid()`？
4. [ ] 从 stanza 获取的 JID 在用于查询前是否转换为 bareJid？

---

**最后更新**: 2025-12-07
**维护者**: IM 开发组
