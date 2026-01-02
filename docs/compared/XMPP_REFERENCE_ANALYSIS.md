# XMPP 客户端架构参考分析

> 基于 [Conversations](https://codeberg.org/iNPUTmice/Conversations) (Android/Java) 与 arise_edx 的对比分析

## 1. 参考项目概述

### Conversations 项目指标

| 指标 | 数值 |
|------|------|
| 项目历史 | 10+ 年 (2013-2025) |
| Java 文件数 | 784 个 |
| 总代码行数 | **111,773 行** |
| XmppConnection.java | 133,657 行 |
| DatabaseBackend.java | 111,678 行 |
| MessageParser.java | 56,739 行 |
| 支持 XEP 数量 | 30+ |

### 项目结构对比

```
Conversations (Java/Android)          arise_edx (Dart/Flutter)
├── entities/                         ├── domain/entities/
│   ├── Account.java                  │   └── im_message.dart
│   ├── Conversation.java             │   └── im_conversation.dart
│   ├── Message.java (35,600 行)      │   └── (较轻量)
│   └── Contact.java                  │
├── xmpp/                             ├── data/datasources/
│   ├── XmppConnection.java           │   ├── xmpp_connection.dart
│   └── manager/                      │   ├── xmpp_heartbeat_manager.dart
│       ├── MessageArchiveManager     │   └── xmpp_reconnect_manager.dart
│       ├── MultiUserChatManager      │
│       ├── BlockingManager           │
│       └── ... (36 个 Manager)       │
├── parser/                           ├── (whixp 负责解析)
│   ├── MessageParser.java            │
│   └── IqParser.java                 │
├── persistance/                      ├── data/repositories/
│   ├── DatabaseBackend.java          │   └── (Drift ORM)
│   └── FileBackend.java              │
└── services/                         └── presentation/
    └── XmppConnectionService.java        └── providers/
```

---

## 2. 核心流程对比

### 2.1 首次连接流程

```
┌─────────────────────────────────────────────────────────────────────┐
│                     Conversations 首次连接流程                        │
├─────────────────────────────────────────────────────────────────────┤
│                                                                     │
│  1. DNS 解析 (Resolver.resolve)                                     │
│     └─ SRV 记录查询 + 缓存                                          │
│                                                                     │
│  2. Socket 连接                                                     │
│     └─ 带超时的 TCP 连接 (Config.SOCKET_TIMEOUT)                    │
│                                                                     │
│  3. TLS 握手                                                        │
│     └─ STARTTLS 或 Direct TLS                                      │
│                                                                     │
│  4. Stream 开启                                                     │
│     └─ 发送 <stream:stream>                                        │
│                                                                     │
│  5. SASL 认证                                                       │
│     ├─ SASL2 (XEP-0388) 优先                                       │
│     ├─ SCRAM-SHA-256/512 + Channel Binding                         │
│     └─ 支持 Fast Authentication (XEP-0484)                         │
│                                                                     │
│  6. Bind 资源                                                       │
│     ├─ Bind2 (XEP-0386) 优先                                       │
│     └─ 旧式 Bind (XEP-0193)                                        │
│                                                                     │
│  7. Stream Management                                               │
│     └─ 发送 <enable resume="true"/>                                │
│                                                                     │
│  8. Post-Bind 初始化                                                │
│     ├─ Disco (服务发现)                                            │
│     ├─ Carbons 启用                                                 │
│     ├─ MAM 偏好设置获取                                             │
│     ├─ Roster 加载                                                  │
│     └─ Presence 发送                                                │
│                                                                     │
│  9. 历史同步 (MAM)                                                  │
│     └─ 增量查询离线消息                                             │
│                                                                     │
└─────────────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────────────┐
│                     arise_edx 首次连接流程                           │
├─────────────────────────────────────────────────────────────────────┤
│                                                                     │
│  1. 构建 Whixp 实例                                                 │
│     └─ 配置 host, port, credentials                                │
│                                                                     │
│  2. whixp.connect()                                                 │
│     ├─ Socket 连接 (connecta 库)                                   │
│     ├─ TLS 握手                                                     │
│     ├─ SASL 认证 (SCRAM-SHA-1)                                     │
│     ├─ Bind 资源                                                    │
│     └─ Stream Management enable                                    │
│                                                                     │
│  3. session_start 事件                                              │
│     ├─ markConnectionSuccess()                                     │
│     ├─ 启动 Heartbeat                                               │
│     └─ 触发 ConnectionProvider 状态更新                            │
│                                                                     │
│  4. 初始化数据同步                                                  │
│     ├─ Roster 加载                                                  │
│     ├─ MAM 同步 (通过 InitializationTracker)                       │
│     └─ 发送 Presence                                                │
│                                                                     │
└─────────────────────────────────────────────────────────────────────┘
```

**差距分析:**

| 方面 | Conversations | arise_edx | 改进建议 |
|------|---------------|-----------|----------|
| DNS 解析 | SRV 记录 + 缓存 | 直接 host/port | 可选优化 |
| SASL 机制 | SCRAM-SHA-256/512 + Channel Binding | SCRAM-SHA-1 | whixp 限制 |
| Bind | Bind2 (XEP-0386) 优先 | 旧式 Bind | whixp 限制 |
| Fast Auth | XEP-0484 支持 | 无 | 可扩展 |

---

### 2.2 再次启动 (Stream Resume)

```
┌─────────────────────────────────────────────────────────────────────┐
│                  Conversations Stream Resume 流程                    │
├─────────────────────────────────────────────────────────────────────┤
│                                                                     │
│  1. 检查 StreamId 存在性                                            │
│     └─ streamId != null && streamId.location != null               │
│                                                                     │
│  2. 优先使用 Resume Location                                        │
│     └─ 将 resume location 放在 DNS 结果第一位                      │
│                                                                     │
│  3. 连接 + SASL2 inline resume                                     │
│     └─ 在 SASL2 <authenticate> 中嵌入 <resume/>                    │
│                                                                     │
│  4. 或传统 resume                                                   │
│     └─ 认证后发送 <resume h="X" previd="Y"/>                       │
│                                                                     │
│  5. 处理 <resumed/>                                                 │
│     ├─ 验证 previd 匹配                                             │
│     ├─ 处理服务器 h 值                                              │
│     ├─ 确认已送达消息 (acknowledgeStanzaUpTo)                       │
│     ├─ 收集未确认消息 (failedStanzas)                               │
│     └─ 重发未确认消息                                                │
│                                                                     │
│  6. 处理 <failed/>                                                  │
│     ├─ 如果服务器返回 h 值，确认部分消息                            │
│     ├─ 重置 streamId                                                │
│     └─ 回退到完整认证流程                                           │
│                                                                     │
└─────────────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────────────┐
│                   arise_edx Stream Resume 流程                       │
├─────────────────────────────────────────────────────────────────────┤
│                                                                     │
│  1. Session.resume() 检查                                           │
│     ├─ fullJID 非空                                                 │
│     └─ features.doesStreamManagement                               │
│                                                                     │
│  2. 从本地加载 SMState                                              │
│     └─ StreamManagement.getSMStateFromLocal(fullJID)               │
│                                                                     │
│  3. 发送 <resume h="X" previd="Y"/>                                 │
│     └─ Transport.sendAwait<SMResumed, SMFailed>                    │
│                                                                     │
│  4. 处理响应                                                        │
│     ├─ SMResumed: 跳过 SASL/Bind，触发 startSession                │
│     └─ SMFailed: 回退到 enableStreamManagement()                   │
│                                                                     │
│  ⚠️ 差距: 没有重发未确认消息的逻辑                                   │
│                                                                     │
└─────────────────────────────────────────────────────────────────────┘
```

**关键差距:**

| 方面 | Conversations | arise_edx | 严重程度 |
|------|---------------|-----------|----------|
| 未确认消息重发 | ✅ 收集并重发 failedStanzas | ❌ 无 | **高** |
| Resume Location | ✅ 优先使用 | ❌ 无 | 中 |
| SASL2 inline resume | ✅ 支持 | ❌ 无 | 低 |
| Failed 时确认消息 | ✅ 利用 h 值 | ❌ 无 | 中 |

---

### 2.3 断连重连流程

```
┌─────────────────────────────────────────────────────────────────────┐
│                   Conversations 断连重连流程                         │
├─────────────────────────────────────────────────────────────────────┤
│                                                                     │
│  检测断连:                                                          │
│  ├─ Socket IOException                                              │
│  ├─ Stream Error                                                    │
│  ├─ Ping 超时 (PingManager)                                        │
│  └─ Read timeout                                                    │
│                                                                     │
│  状态转换:                                                          │
│  ├─ ONLINE → OFFLINE/CONNECTING                                     │
│  └─ 通知 UI 更新                                                    │
│                                                                     │
│  重连策略:                                                          │
│  ├─ 指数退避 (attempt^2 秒)                                        │
│  ├─ 最大延迟 300 秒                                                 │
│  ├─ 网络恢复时立即重连                                              │
│  └─ 用户交互时优先重连                                              │
│                                                                     │
│  重连执行:                                                          │
│  ├─ RECONNECTION_EXECUTOR 串行执行                                  │
│  ├─ 保留 streamId 尝试 resume                                       │
│  └─ resume 失败则完整认证                                           │
│                                                                     │
└─────────────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────────────┐
│                    arise_edx 断连重连流程                            │
├─────────────────────────────────────────────────────────────────────┤
│                                                                     │
│  检测断连:                                                          │
│  ├─ TransportState.disconnected/killed/terminated                   │
│  ├─ connectionFailure                                               │
│  └─ Heartbeat 连续失败 2 次                                         │
│                                                                     │
│  状态管理:                                                          │
│  ├─ XmppReconnectManager 管理重连                                   │
│  ├─ DisconnectReason 分类                                           │
│  └─ 认证失败不重连                                                  │
│                                                                     │
│  重连策略:                                                          │
│  ├─ 指数退避 (2^n 秒)                                               │
│  ├─ 最大延迟 300 秒                                                 │
│  ├─ ±10% 抖动                                                       │
│  ├─ appResumed 立即重连                                             │
│  └─ 最大重连次数限制                                                │
│                                                                     │
│  ⚠️ 问题: 竞争条件 (已修复)                                         │
│  ├─ 旧 Whixp 实例事件触发新重连                                     │
│  └─ 解决: _whixp = null 在 disconnect() 之前                       │
│                                                                     │
└─────────────────────────────────────────────────────────────────────┘
```

---

### 2.4 消息发送流程

```
┌─────────────────────────────────────────────────────────────────────┐
│                   Conversations 消息发送流程                         │
├─────────────────────────────────────────────────────────────────────┤
│                                                                     │
│  1. 用户输入 → Message 对象                                         │
│     ├─ uuid = UUID.randomUUID()                                    │
│     ├─ status = STATUS_UNSEND                                       │
│     └─ timeSent = System.currentTimeMillis()                       │
│                                                                     │
│  2. 持久化到 SQLite                                                 │
│     └─ DatabaseBackend.createMessage(message)                      │
│                                                                     │
│  3. 构建 XMPP Stanza                                                │
│     ├─ 设置 to, from, id, type                                     │
│     ├─ 添加 <body>                                                  │
│     ├─ 添加 <markable/> (XEP-0333)                                 │
│     ├─ 添加 <origin-id/> (XEP-0359)                                │
│     └─ 加密处理 (OMEMO/OTR)                                        │
│                                                                     │
│  4. Stream Management 追踪                                          │
│     ├─ 加入 mStanzaQueue                                            │
│     ├─ stanzasSent++                                                │
│     └─ 发送 <r/> 请求确认                                           │
│                                                                     │
│  5. 发送到服务器                                                    │
│     └─ tagWriter.writeStanzaAsync(message)                         │
│                                                                     │
│  6. 等待确认                                                        │
│     ├─ <a h="X"/> 收到                                              │
│     ├─ acknowledgeStanzaUpTo(h)                                    │
│     ├─ status = STATUS_SEND                                         │
│     └─ 更新数据库                                                   │
│                                                                     │
│  7. 送达回执 (XEP-0184)                                             │
│     ├─ 收到 <received/>                                             │
│     ├─ status = STATUS_SEND_RECEIVED                               │
│     └─ 更新数据库                                                   │
│                                                                     │
│  8. 已读回执 (XEP-0333)                                             │
│     ├─ 收到 <displayed/>                                            │
│     ├─ status = STATUS_SEND_DISPLAYED                              │
│     └─ 更新数据库                                                   │
│                                                                     │
└─────────────────────────────────────────────────────────────────────┘
```

**消息状态对比:**

| 状态 | Conversations | arise_edx |
|------|---------------|-----------|
| 未发送 | STATUS_UNSEND (1) | pending |
| 发送中 | - | sending |
| 已发送 | STATUS_SEND (2) | sent |
| 发送失败 | STATUS_SEND_FAILED (3) | failed |
| 已送达 | STATUS_SEND_RECEIVED (7) | delivered |
| 已读 | STATUS_SEND_DISPLAYED (8) | read |

---

### 2.5 消息接收与处理

```
┌─────────────────────────────────────────────────────────────────────┐
│                 Conversations MessageParser 流程                     │
├─────────────────────────────────────────────────────────────────────┤
│                                                                     │
│  1. 接收 <message> stanza                                           │
│                                                                     │
│  2. 类型判断                                                        │
│     ├─ type="chat" → 单聊消息                                      │
│     ├─ type="groupchat" → 群聊消息                                 │
│     ├─ type="error" → 错误处理                                     │
│     └─ type="headline" → 服务器通知                                │
│                                                                     │
│  3. Carbon 处理 (XEP-0280)                                          │
│     ├─ <sent> → 自己其他设备发送的消息                             │
│     └─ <received> → 其他设备收到的消息                             │
│                                                                     │
│  4. MAM 处理 (XEP-0313)                                             │
│     └─ <result> → 历史消息同步                                     │
│                                                                     │
│  5. 消息内容解析                                                    │
│     ├─ <body> → 文本内容                                           │
│     ├─ <x oob> → 文件 URL                                          │
│     ├─ <encrypted> → OMEMO 解密                                    │
│     ├─ <replace/> → 消息编辑 (XEP-0308)                            │
│     ├─ <retract/> → 消息撤回 (XEP-0424)                            │
│     ├─ <reply/> → 引用回复 (XEP-0461)                              │
│     ├─ <reactions/> → 消息反应 (XEP-0444)                          │
│     └─ <thread/> → 会话线程                                        │
│                                                                     │
│  6. 去重检查                                                        │
│     ├─ origin-id 检查 (XEP-0359)                                   │
│     ├─ stanza-id 检查                                               │
│     └─ 时间窗口内的 body 相同检查                                   │
│                                                                     │
│  7. 创建/更新 Message 实体                                          │
│     └─ DatabaseBackend.createMessage() 或 updateMessage()          │
│                                                                     │
│  8. 更新 Conversation                                               │
│     ├─ lastMessage 更新                                             │
│     └─ unreadCount 更新                                             │
│                                                                     │
│  9. 发送回执                                                        │
│     ├─ <received/> 送达回执                                        │
│     └─ <displayed/> 已读回执 (如果在前台)                          │
│                                                                     │
│  10. 通知 UI                                                        │
│      └─ XmppConnectionService.updateConversationUi()               │
│                                                                     │
└─────────────────────────────────────────────────────────────────────┘
```

---

### 2.6 消息编辑 (XEP-0308)

```
┌─────────────────────────────────────────────────────────────────────┐
│                  Conversations 消息编辑流程                          │
├─────────────────────────────────────────────────────────────────────┤
│                                                                     │
│  发送编辑:                                                          │
│  ├─ 构建新消息，添加 <replace id="original-id"/>                   │
│  ├─ 原消息添加 Edit 记录                                            │
│  └─ 更新 Conversation.lastMessage                                  │
│                                                                     │
│  接收编辑:                                                          │
│  ├─ 解析 <replace id="X"/>                                         │
│  ├─ 查找原消息 by id                                                │
│  ├─ 添加 Edit 记录 (保留历史)                                       │
│  ├─ 更新消息 body                                                   │
│  └─ 如果是 lastMessage，更新 Conversation                          │
│                                                                     │
│  Edit 实体:                                                         │
│  └─ {editedAt: timestamp, body: oldBody}                           │
│                                                                     │
└─────────────────────────────────────────────────────────────────────┘
```

### 2.7 消息撤回 (XEP-0424)

```
┌─────────────────────────────────────────────────────────────────────┐
│                  Conversations 消息撤回流程                          │
├─────────────────────────────────────────────────────────────────────┤
│                                                                     │
│  发送撤回:                                                          │
│  ├─ 发送 <message><apply-to id="X"><retract/></apply-to></message> │
│  ├─ 标记本地消息为 deleted                                          │
│  └─ 更新 Conversation.lastMessage                                  │
│                                                                     │
│  接收撤回 (ModerationManager):                                      │
│  ├─ 解析 <retract/>                                                │
│  ├─ 查找原消息                                                      │
│  ├─ 标记 deleted = true                                             │
│  ├─ 可选: 保留 "此消息已撤回" 占位                                   │
│  └─ 更新 Conversation                                               │
│                                                                     │
└─────────────────────────────────────────────────────────────────────┘
```

### 2.8 消息引用 (XEP-0461)

```
┌─────────────────────────────────────────────────────────────────────┐
│                  Conversations 消息引用流程                          │
├─────────────────────────────────────────────────────────────────────┤
│                                                                     │
│  发送引用:                                                          │
│  ├─ <message>                                                       │
│  │    <reply to="jid" id="original-msg-id"/>                       │
│  │    <fallback for="urn:xmpp:reply:0"/>                           │
│  │    <body>> 原消息内容\n新消息内容</body>                         │
│  │ </message>                                                       │
│  └─ 存储 replyToId 到 metadata                                     │
│                                                                     │
│  接收引用:                                                          │
│  ├─ 解析 <reply to="jid" id="X"/>                                  │
│  ├─ 提取 fallback 内容                                              │
│  ├─ 查找被引用消息 (本地或远程)                                     │
│  └─ UI 显示引用气泡                                                 │
│                                                                     │
└─────────────────────────────────────────────────────────────────────┘
```

### 2.9 消息转发

```
┌─────────────────────────────────────────────────────────────────────┐
│                  Conversations 消息转发流程                          │
├─────────────────────────────────────────────────────────────────────┤
│                                                                     │
│  1. 选择消息 + 选择目标会话                                         │
│                                                                     │
│  2. 创建新消息                                                      │
│     ├─ 新 uuid                                                      │
│     ├─ 复制 body                                                    │
│     ├─ 复制 attachments (如果有)                                   │
│     └─ 可选: 添加 <forwarded> 标记                                 │
│                                                                     │
│  3. 发送到目标会话                                                  │
│     └─ 与普通发送流程相同                                           │
│                                                                     │
│  4. 媒体消息转发                                                    │
│     ├─ 本地文件: 直接发送                                           │
│     └─ 远程文件: 获取 URL 并发送                                   │
│                                                                     │
└─────────────────────────────────────────────────────────────────────┘
```

---

## 3. 数据库设计对比

### 3.1 Conversations 数据库表

```sql
-- 消息表
CREATE TABLE messages (
    uuid TEXT PRIMARY KEY,
    conversationUuid TEXT,      -- 外键 → conversations
    counterpart TEXT,           -- 发送者 JID
    trueCounterpart TEXT,       -- 真实 JID (群聊时)
    body TEXT,
    bodyLanguage TEXT,
    timeSent INTEGER,           -- 发送时间戳
    encryption INTEGER,         -- 加密类型 (0=无, 5=OMEMO)
    status INTEGER,             -- 消息状态
    type INTEGER,               -- 消息类型 (0=文本, 1=图片, 2=文件)
    carbon INTEGER,             -- 是否 Carbon 消息
    oob INTEGER,                -- Out-of-Band 数据
    edited TEXT,                -- 编辑历史 JSON
    remoteMsgId TEXT,           -- 对方消息 ID
    serverMsgId TEXT,           -- 服务器消息 ID (MAM)
    relativeFilePath TEXT,      -- 本地文件路径
    axolotl_fingerprint TEXT,   -- OMEMO 指纹
    read INTEGER,               -- 是否已读
    errorMsg TEXT,              -- 错误消息
    readByMarkers TEXT,         -- 已读标记
    markable INTEGER,           -- 可标记
    deleted INTEGER,            -- 是否删除
    occupantId TEXT,            -- 群成员 ID
    reactions TEXT,             -- 反应 JSON
    FOREIGN KEY(conversationUuid) REFERENCES conversations(uuid)
);

-- 索引
CREATE INDEX message_time_index ON messages(timeSent);
CREATE INDEX message_conversation_index ON messages(conversationUuid);
CREATE INDEX message_deleted_index ON messages(deleted);
CREATE INDEX message_file_path_index ON messages(relativeFilePath);

-- 会话表
CREATE TABLE conversations (
    uuid TEXT PRIMARY KEY,
    accountUuid TEXT,           -- 外键 → accounts
    contactJid TEXT,            -- 对方 JID
    mode INTEGER,               -- 0=单聊, 1=群聊
    attributes TEXT,            -- 扩展属性 JSON
    FOREIGN KEY(accountUuid) REFERENCES accounts(uuid)
);

-- 账号表
CREATE TABLE accounts (
    uuid TEXT PRIMARY KEY,
    username TEXT,
    server TEXT,
    password TEXT,
    options INTEGER,
    rosterVersion TEXT,
    keys TEXT,                  -- 加密密钥
    avatar TEXT,
    displayName TEXT,
    hostname TEXT,
    port INTEGER
);
```

### 3.2 arise_edx 数据库表 (Drift)

```dart
// messages 表
class Messages extends Table {
  TextColumn get id => text()();                    // 消息 ID
  TextColumn get conversationBareJid => text()();   // 会话 JID
  TextColumn get senderBareJid => text()();         // 发送者
  TextColumn get senderFullJid => text().nullable()();
  TextColumn get body => text()();                  // 消息内容
  IntColumn get timestamp => integer()();           // 时间戳
  IntColumn get status => intEnum<MessageStatus>()(); // 状态
  IntColumn get contentType => intEnum<MessageContentType>()();
  TextColumn get metadata => text().nullable()();   // 扩展数据 JSON
  TextColumn get localPath => text().nullable()();  // 本地文件
  TextColumn get remoteUrl => text().nullable()();  // 远程 URL
  IntColumn get editedAt => integer().nullable()(); // 编辑时间
  BoolColumn get isRecalled => boolean().withDefault(const Constant(false))();
}

// conversations 表
class Conversations extends Table {
  TextColumn get bareJid => text()();               // 会话 JID (主键)
  TextColumn get type => text()();                  // single/group
  TextColumn get displayName => text().nullable()();
  TextColumn get avatarUrl => text().nullable()();
  TextColumn get lastMessageBody => text().nullable()();
  IntColumn get lastMessageTimestamp => integer().nullable()();
  IntColumn get unreadCount => integer().withDefault(const Constant(0))();
  BoolColumn get isPinned => boolean().withDefault(const Constant(false))();
  BoolColumn get isMuted => boolean().withDefault(const Constant(false))();
}
```

### 3.3 数据库设计差距

| 方面 | Conversations | arise_edx | 建议 |
|------|---------------|-----------|------|
| 编辑历史 | 保留完整历史 (edits JSON) | 仅 editedAt | 可扩展 |
| 反应 | reactions JSON | 无 | 按需添加 |
| 已读标记 | readByMarkers JSON | 无 | 群聊需要 |
| 加密指纹 | axolotl_fingerprint | 无 | OMEMO 需要 |
| Carbon 标记 | carbon 字段 | 无 | 多设备需要 |
| 服务器 ID | serverMsgId | 无 | MAM 去重需要 |

---

## 4. XEP 支持对比

| XEP | 名称 | Conversations | arise_edx (whixp) | 优先级 |
|-----|------|---------------|-------------------|--------|
| 0030 | Service Discovery | ✅ | ✅ | - |
| 0045 | Multi-User Chat | ✅ | ✅ | - |
| 0085 | Chat State Notifications | ✅ | ✅ | - |
| 0184 | Message Delivery Receipts | ✅ | ✅ | - |
| 0198 | Stream Management | ✅ | ✅ | - |
| 0199 | XMPP Ping | ✅ | ✅ | - |
| 0280 | Message Carbons | ✅ | ⚠️ 部分 | 高 |
| 0308 | Last Message Correction | ✅ | ⚠️ 部分 | 高 |
| 0313 | Message Archive Management | ✅ | ✅ | - |
| 0333 | Chat Markers | ✅ | ⚠️ 部分 | 高 |
| 0352 | Client State Indication | ✅ | ❌ | 低 |
| 0359 | Unique Stanza IDs | ✅ | ⚠️ 部分 | 中 |
| 0363 | HTTP File Upload | ✅ | ✅ | - |
| 0384 | OMEMO Encryption | ✅ | ❌ | 低 |
| 0386 | Bind 2.0 | ✅ | ❌ | 低 |
| 0388 | SASL 2.0 | ✅ | ❌ | 低 |
| 0424 | Message Retraction | ✅ | ⚠️ 部分 | 高 |
| 0444 | Message Reactions | ✅ | ❌ | 低 |
| 0461 | Message Replies | ✅ | ⚠️ 部分 | 高 |
| 0484 | Fast Authentication | ✅ | ❌ | 低 |

---

## 5. 关键改进建议

### 5.1 高优先级

1. **未确认消息重发**
   - 问题: Stream Resume 成功后未重发队列中的消息
   - 参考: `XmppConnection.processResumed()` 的 failedStanzas 处理
   - 影响: 消息可能丢失

2. **lastMessage 更新逻辑**
   - 问题: 编辑消息时时间戳相同导致不更新
   - 参考: Conversations 使用编辑历史 + 单独更新方法
   - 状态: 已在 openspec/changes/fix-message-operations 中规划

3. **消息去重增强**
   - 问题: 缺少 origin-id 和 stanza-id 支持
   - 参考: MessageParser 的多重去重检查
   - 影响: 可能出现重复消息

### 5.2 中优先级

1. **Carbons 完整支持**
   - 当前: 基本支持
   - 需要: 正确处理 sent/received 碳消息

2. **Stream Resume Location**
   - 当前: 无
   - 需要: 保存并优先使用 resume location

3. **消息状态同步**
   - 当前: 基本状态
   - 需要: STATUS_SEND_RECEIVED 和 STATUS_SEND_DISPLAYED

### 5.3 低优先级

1. Client State Indication (XEP-0352)
2. OMEMO 加密 (XEP-0384)
3. 消息反应 (XEP-0444)
4. SASL 2.0 / Bind 2.0

---

## 6. 参考资料

- [Conversations 源码](https://codeberg.org/iNPUTmice/Conversations)
- [Monal 源码](https://github.com/monal-im/Monal)
- [XEP 列表](https://xmpp.org/extensions/)
- [whixp 文档](https://github.com/vsevex/whixp)

---

**最后更新:** 2026-01-01
