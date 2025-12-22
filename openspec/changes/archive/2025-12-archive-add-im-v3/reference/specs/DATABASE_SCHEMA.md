# 数据库 Schema 文档

> 基于 `im_v2/data/database/tables.dart` 生成 (2025-11-25)

---

## 表结构总览

| 表名 | 主键 | 说明 | 字段数 |
|------|------|------|--------|
| Messages | id | 消息存储 | 28 |
| Contacts | jid | 联系人信息 | 10 |
| Conversations | jid | 会话元数据 | 8 |
| Groups | jid | 群组信息 | 10 |
| GroupMembers | (groupJid, memberJid) | 群成员 | 6 |

---

## 1. Messages 表

**主键**: `id` (消息ID, 字符串)

### 基础字段

| 字段 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| id | TEXT | - | 消息ID (主键) |
| fromJid | TEXT | - | 发送者JID |
| toJid | TEXT | - | 接收者/群JID |
| body | TEXT | - | 消息内容 |
| type | TEXT | 'chat' | chat/groupchat/normal |
| timestamp | INT | - | 毫秒时间戳 |
| isRead | BOOL | false | 是否已读 |
| isSentByMe | BOOL | false | 是否我发送 |
| status | TEXT | 'sent' | sending/sent/delivered/read/failed |
| errorMessage | TEXT? | null | 失败错误信息 |
| senderNickname | TEXT? | null | 群消息发送者昵称 |

### 媒体字段

| 字段 | 类型 | 说明 |
|------|------|------|
| contentType | TEXT | text/image/file/audio/video |
| fileUrl | TEXT? | 文件URL |
| fileName | TEXT? | 原始文件名 |
| fileSize | INT? | 文件大小(字节) |
| mimeType | TEXT? | MIME类型 |
| thumbnailUrl | TEXT? | 缩略图URL |
| mediaWidth | INT? | 宽度(像素) |
| mediaHeight | INT? | 高度(像素) |
| mediaDuration | INT? | 时长(毫秒) |
| audioWaveform | TEXT? | 音频波形JSON |

### 编辑/撤回字段

| 字段 | 类型 | 说明 |
|------|------|------|
| isEdited | BOOL | 是否已编辑 |
| originalMessageId | TEXT? | 原消息ID |
| isRetracted | BOOL | 是否已撤回 |
| lastEditedAt | INT? | 最后编辑时间 |

### 回复字段 (XEP-0461)

| 字段 | 类型 | 说明 |
|------|------|------|
| replyToId | TEXT? | 回复的消息ID |
| replyToBody | TEXT? | 回复消息摘要 |
| replyToSenderName | TEXT? | 回复消息发送者 |

### 系统字段

| 字段 | 类型 | 说明 |
|------|------|------|
| createdAt | DATETIME | 本地记录时间 |

---

## 2. Contacts 表

**主键**: `jid` (Bare JID)

| 字段 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| jid | TEXT | - | 主键 (user@domain) |
| uid | INT | - | 业务系统用户ID |
| name | TEXT | - | 显示名称 |
| avatar | TEXT? | null | 头像URL (CDN) |
| gender | TEXT? | null | male/female/unknown |
| email | TEXT? | null | 邮箱 |
| role | TEXT? | null | admin/member/guest |
| subscription | TEXT? | null | both/to/from/none |
| groups | TEXT | '[]' | 分组JSON数组 |
| updatedAt | DATETIME | now | 最后更新时间 |

---

## 3. Conversations 表

**主键**: `jid` (对方JID或群JID)

| 字段 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| jid | TEXT | - | 主键 |
| lastMessageBody | TEXT | '' | 最后消息内容 |
| lastMessageTimestamp | INT | 0 | 最后消息时间 |
| unreadCount | INT | 0 | 未读数量 |
| isPinned | BOOL | false | 是否置顶 |
| isMuted | BOOL | false | 是否静音 |
| draft | TEXT | '' | 草稿消息 |
| updatedAt | DATETIME | now | 最后更新时间 |

---

## 4. Groups 表

**主键**: `jid` (群组JID)

| 字段 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| jid | TEXT | - | room@conference.domain |
| name | TEXT | - | 群组名称 |
| description | TEXT? | null | 群组描述 |
| subject | TEXT? | null | 群组主题 |
| myNickname | TEXT? | null | 我的群昵称 |
| myRole | TEXT? | null | owner/admin/member/visitor |
| isJoined | BOOL | false | 是否已加入 |
| createdAt | DATETIME? | null | 创建时间 |
| lastActiveAt | DATETIME? | null | 最后活跃时间 |
| syncedAt | DATETIME | now | 同步时间 |

---

## 5. GroupMembers 表

**主键**: `(groupJid, memberJid)` 复合主键

| 字段 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| groupJid | TEXT | - | 群组JID |
| memberJid | TEXT | - | 成员JID |
| nickname | TEXT | - | 群内昵称 |
| role | TEXT | - | owner/admin/member/visitor |
| isOnline | BOOL | false | 是否在线 |
| joinedAt | DATETIME? | null | 加入时间 |

---

## 设计原则

### 1. 单一数据源
- DB是唯一真相源
- UI通过 `watch()` 监听变化

### 2. 冗余换性能
- `lastMessageBody` 冗余存储避免JOIN
- `senderNickname` 冗余存储避免查询

### 3. 事务保证
```dart
await database.transaction(() async {
  await insertMessage(message);
  await updateConversation(conversation);
});
```

### 4. 幂等设计
```dart
await into(messages).insertOnConflictUpdate(message);
```

---

## 索引建议

```sql
-- Messages 常用查询
CREATE INDEX idx_messages_conversation ON messages(toJid, timestamp DESC);
CREATE INDEX idx_messages_status ON messages(status) WHERE status != 'sent';

-- Conversations 排序
CREATE INDEX idx_conversations_time ON conversations(lastMessageTimestamp DESC);
CREATE INDEX idx_conversations_pinned ON conversations(isPinned, lastMessageTimestamp DESC);

-- GroupMembers 查询
CREATE INDEX idx_group_members_group ON group_members(groupJid);
```

---

## 迁移注意

从 im_v1 迁移时:
1. Messages 新增 `replyTo*` 系列字段
2. Groups/GroupMembers 表是新增的
3. Contacts 新增 `uid`, `gender`, `email` 字段
