# IM 技术参考手册

> 整合历史技术资料，更新至当前代码状态 (2025-11-25)

---

## 目录

1. [XMPP协议基础](#1-xmpp协议基础)
2. [ejabberd服务器](#2-ejabberd服务器)
3. [whixp客户端库](#3-whixp客户端库)
4. [消息流架构](#4-消息流架构)
5. [数据库设计](#5-数据库设计)
6. [第三方库](#6-第三方库)
7. [XEP扩展支持](#7-xep扩展支持)

---

## 1. XMPP协议基础

### 1.1 JID (Jabber ID)

格式: `user@domain/resource`

| 部分 | 示例 | 说明 |
|------|------|------|
| user | `12345` | 用户ID (AriseEdx使用业务userId) |
| domain | `chat.example.com` | XMPP服务器域名 |
| resource | `mobile` | 设备标识 (可选) |

**AriseEdx JID规则**:
- 使用业务userId作为user部分: `12345@chat.example.com`
- 无需额外的映射表
- `JidHelper` 工具类处理JID操作

### 1.2 三种Stanza类型

| 类型 | 用途 | 示例 |
|------|------|------|
| **Message** | 消息传递 | 聊天、群聊、系统通知 |
| **Presence** | 在线状态 | 在线/离线/忙碌、订阅请求 |
| **IQ** | 请求/响应 | Roster查询、vCard获取、Disco |

### 1.3 订阅关系 (Subscription)

| 状态 | 含义 |
|------|------|
| `none` | 无订阅关系 |
| `to` | 我订阅了对方 |
| `from` | 对方订阅了我 |
| `both` | 相互订阅 (好友) |

---

## 2. ejabberd服务器

### 2.1 默认端口

| 端口 | 协议 | 用途 |
|------|------|------|
| 5222 | TCP/TLS | 客户端标准连接 |
| 5280 | HTTP/WS | WebSocket连接 |
| 5269 | TCP | 服务器间通信 |
| 5443 | HTTPS | 管理界面 |

### 2.2 待确认配置

> ⚠️ 需与运维沟通

- [ ] 生产环境服务器地址
- [ ] WebSocket连接地址 (wss://?)
- [ ] 外部认证脚本配置
- [ ] JID域名配置

---

## 3. whixp客户端库

### 3.1 版本

**当前使用**: whixp 2.1.3 (fix-mam-issues分支)

### 3.2 基本连接 (已封装在XmppConnection)

```dart
// 当前实现位置: data/datasources/xmpp_connection.dart
final whixp = Whixp(
  jabberID: 'userId@domain/resource',
  password: password,
  host: ImConfig.xmppHost,
  port: ImConfig.xmppPort,
  useTLS: true,
  reconnectionPolicy: RandomBackoffReconnectionPolicy(0, 5),
);
```

### 3.3 事件监听

```dart
// 连接成功
whixp.addEventHandler('streamNegotiated', (_) { ... });

// 收到消息
whixp.addEventHandler<Message>('message', (msg) { ... });

// 收到Presence
whixp.addEventHandler<Presence>('presence', (p) { ... });
```

### 3.4 发送消息

```dart
whixp.sendMessage(
  JabberID('user@domain'),
  body: 'Hello',
  type: MessageType.chat,  // chat / groupchat
);
```

### 3.5 Presence 操作

```dart
// 发送在线状态
whixp.sendPresence();

// 订阅联系人
whixp.sendPresence(
  to: JabberID('user@domain'),
  type: PresenceType.subscribe,
);

// 取消订阅
whixp.sendPresence(
  to: JabberID('user@domain'),
  type: PresenceType.unsubscribe,
);
```

### 3.6 IQ 请求

```dart
// 创建 IQ 请求
final iq = IQ(
  type: IQType.get,
  to: JabberID('server.domain'),
);
iq.addChild(XMLBase(element: 'query', namespace: 'jabber:iq:roster'));

// 发送并处理响应
iq.send(callback: (response) {
  if (response.type == 'result') {
    // 处理结果
  }
});
```

### 3.7 MAM 历史消息

```dart
// 创建过滤器
final filter = MAM().createFilter(
  start: DateTime.now().subtract(Duration(days: 7)),
  with_: JabberID('user@domain'),
);

// 查询归档
await MAM.queryArchive(whixp, filter: filter);
```

### 3.8 Roster 操作

```dart
// 获取联系人列表
final roster = await whixp.getRoster();

// 添加联系人
await whixp.updateRosterItem(
  JabberID('newuser@domain'),
  name: '新联系人',
  groups: ['同事'],
);
```

---

## 4. 消息流架构

### 4.1 数据流图 (当前实现)

```
[XMPP Server]
     ↓ stanza (XML)
[XmppConnection] ← whixp事件监听
     ↓
[InboundPipeline]
     ├→ [StanzaParser] → ParsedStanza (DTO)
     │      ├── MessageParser
     │      ├── PresenceParser
     │      └── IqParser
     │
     ├→ [ProcessorRegistry] → 分发到对应Processor
     │      ├── MessageProcessor → IMEvent + PersistenceAction
     │      ├── PresenceProcessor
     │      └── IqProcessor
     │
     ├→ [PersistenceQueue] → Drift DB (批量写入)
     │
     └→ [EventBus] → IMEvent (发布给订阅者)
              ↓
[Provider] ← watch(DB) / listen(EventBus)
     ↓
[UI Widget]
```

### 4.2 核心组件位置

| 组件 | 路径 | 说明 |
|------|------|------|
| XmppConnection | data/datasources/ | whixp封装，连接管理 |
| InboundPipeline | data/pipeline/ | 入站消息处理 |
| StanzaParser | data/parsers/ | XML→DTO |
| Processor | data/processors/ | DTO→Event+Action |
| PersistenceQueue | data/persistence/ | 批量持久化 |
| EventBus | core/ | 事件发布订阅 |

### 4.3 关键类型

**ParsedStanza (DTO)** - 位于 `data/stanzas/`:
- `ParsedMessage` - 消息DTO
- `ParsedPresence` - Presence DTO
- `ParsedIQ` - IQ响应DTO

**IMEvent** - 位于 `domain/events/`:
- `MessageReceived`, `MessageSent`
- `PresenceUpdated`, `ChatStateChanged`
- `ConnectionStateChanged`
- `SystemError`

**PersistenceAction** - 位于 `domain/actions/`:
- `SaveMessage`, `UpdateMessageStatus`
- `UpdateConversation`, `IncrementUnread`

---

## 5. 数据库设计

### 5.1 表结构概览

**使用Drift ORM**

| 表 | 主键 | 说明 |
|-----|------|------|
| Messages | id (消息ID) | 消息存储 |
| Conversations | jid | 会话元数据 |
| Contacts | jid | 联系人信息 |
| Groups | jid | 群组信息 |

### 5.2 Messages表核心字段

```dart
class Messages extends Table {
  TextColumn get id => text()();           // 消息ID (主键)
  TextColumn get fromJid => text()();      // 发送者
  TextColumn get toJid => text()();        // 接收者
  TextColumn get conversationJid => text()(); // 会话JID (冗余)
  TextColumn get body => text()();         // 消息内容
  IntColumn get timestamp => integer()();  // 时间戳
  TextColumn get status => text()();       // sending/sent/delivered/read
  TextColumn get contentType => text()();  // text/image/file/audio/video
  // ... 更多字段
}
```

### 5.3 设计原则

1. **单一数据源** - DB是唯一真相源，UI通过watch监听
2. **冗余换性能** - conversationJid、lastMessageBody等冗余存储
3. **事务保证** - 关联操作在事务中执行
4. **幂等设计** - insertOnConflictUpdate避免重复

---

## 6. 第三方库

### 6.1 当前使用

| 库 | 版本 | 用途 | 状态 |
|----|------|------|------|
| whixp | 2.1.3 | XMPP客户端 | ✅ 稳定 |
| drift | 2.x | 数据库ORM | ✅ 稳定 |
| flutter_riverpod | 2.x | 状态管理 | ✅ 稳定 |
| flutter_chat_ui | 2.9.1 | 消息列表 | 🟡 可选替换 |

### 6.2 flutter_chat_ui 使用策略

**现状**:
- 使用其消息列表容器和虚拟滚动
- 所有消息Widget已自定义 (Builders)
- 输入框已完全自定义

**策略**: 暂时保留，功能稳定后可评估替换

### 6.3 推荐新增

| 库 | 用途 | 状态 |
|----|------|------|
| emoji_picker_flutter | 表情选择器 | 推荐 |
| extended_image | 图片查看 | im_v1已用 |
| video_player | 视频播放 | im_v1已用 |

---

## 7. XEP扩展支持

### 7.1 已实现

| XEP | 名称 | 实现位置 |
|-----|------|----------|
| XEP-0184 | 消息回执 | MessageParser |
| XEP-0333 | 聊天标记 (已读) | MessageParser |
| XEP-0085 | 聊天状态 | MessageParser/Processor |
| XEP-0308 | 消息编辑 | MessageParser |
| XEP-0424 | 消息撤回 | MessageParser |
| XEP-0461 | 消息回复 | MessageParser |
| XEP-0280 | 消息副本 (Carbons) | MessageParser |
| XEP-0313 | MAM历史同步 | 部分实现 |
| XEP-0153 | vCard头像 | IqProcessor |
| XEP-0045 | MUC群聊 | PresenceParser |

### 7.2 Parser支持的消息元素

```dart
// MessageParser 解析的XML元素
- <body>            // 消息内容
- <delay>           // 延迟投递时间
- <request/>        // 回执请求 (XEP-0184)
- <received/>       // 回执确认
- <displayed/>      // 已读标记 (XEP-0333)
- <active/><composing/>  // 聊天状态 (XEP-0085)
- <replace/>        // 消息编辑 (XEP-0308)
- <retract/>        // 消息撤回 (XEP-0424)
- <reply/>          // 消息回复 (XEP-0461)
- <no-store/>       // 不存储提示 (XEP-0334)
```

---

## 8. 配置中心

### 8.1 ImConfig

位置: `core/im_config.dart`

```dart
class ImConfig {
  // 连接配置
  static String xmppHost = 'chat.example.com';
  static int xmppPort = 5222;
  static String xmppDomain = 'chat.example.com';

  // 超时配置
  static int connectTimeoutSec = 30;
  static int messageSendTimeoutSec = 30;

  // 重连配置
  static int maxReconnectAttempts = 2;
  static int reconnectBaseDelaySec = 2;

  // 队列配置
  static int maxQueueSize = 100;
  static int backpressureDelayMs = 50;
}
```

### 8.2 ImMetrics

位置: `core/im_metrics.dart`

统计指标:
- 消息流量 (收发数量)
- 操作时延 (发送、持久化)
- 错误计数
- 队列深度
- 连接状态

---

## 附录: 代码位置速查

| 功能 | 文件路径 |
|------|----------|
| JID处理 | `core/jid_helper.dart` |
| 消息ID生成 | `core/message_id_generator.dart` |
| 时间戳处理 | `core/timestamp_helper.dart` |
| XMPP连接 | `data/datasources/xmpp_connection.dart` |
| 消息解析 | `data/parsers/message_parser.dart` |
| 消息处理 | `data/processors/message_processor.dart` |
| 消息持久化 | `data/persistence/persistence_queue.dart` |
| 数据库定义 | `data/database/tables.dart` |
| 消息实体 | `domain/entities/im_message.dart` |
| 领域事件 | `domain/events/im_event.dart` |
| UseCase | `domain/usecases/send_message_usecase.dart` |
| Provider | `presentation/providers/messages_provider.dart` |
