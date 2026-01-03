# Conversations (Android) vs AriseEdx (Flutter) 架构映射对比

> 本文档对比开源 XMPP 客户端 **Conversations** (Android/Java) 和我们的 **AriseEdx** (Flutter/Dart) 实现的架构映射关系。

---

## 1. 整体架构对比

```
┌─────────────────────────────────────────────────────────────────────────────────┐
│                        Conversations (Android)                                   │
├─────────────────────────────────────────────────────────────────────────────────┤
│  ┌─────────────┐   ┌─────────────┐   ┌─────────────┐   ┌─────────────┐          │
│  │     UI      │   │   Services  │   │   Managers  │   │   Entities  │          │
│  │  (Activity) │ → │ XmppConn.   │ → │ (XEP impl)  │ → │  (Models)   │          │
│  └─────────────┘   │   Service   │   └─────────────┘   └─────────────┘          │
│                    └─────────────┘                                              │
│                           ↓                                                     │
│                    ┌─────────────┐   ┌─────────────┐                            │
│                    │ Persistence │   │    Parser   │                            │
│                    │ (SQLite)    │   │ (XML→Java)  │                            │
│                    └─────────────┘   └─────────────┘                            │
└─────────────────────────────────────────────────────────────────────────────────┘
                                    ↕ 对比
┌─────────────────────────────────────────────────────────────────────────────────┐
│                         AriseEdx (Flutter)                                       │
├─────────────────────────────────────────────────────────────────────────────────┤
│  ┌─────────────┐   ┌─────────────┐   ┌─────────────┐   ┌─────────────┐          │
│  │Presentation │   │   Domain    │   │    Data     │   │   whixp     │          │
│  │ (Widgets +  │ → │ (UseCases + │ → │ (Repos +    │ → │  (XMPP库)   │          │
│  │  Providers) │   │  Entities)  │   │  Managers)  │   └─────────────┘          │
│  └─────────────┘   └─────────────┘   └─────────────┘                            │
│                                            ↓                                    │
│                    ┌─────────────┐   ┌─────────────┐   ┌─────────────┐          │
│                    │    DAOs     │   │   Mappers   │   │Coordinators │          │
│                    │  (Drift)    │   │ (转换层)    │   │  (编排层)   │          │
│                    └─────────────┘   └─────────────┘   └─────────────┘          │
└─────────────────────────────────────────────────────────────────────────────────┘
```

---

## 2. 核心模块映射

### 2.1 XMPP Manager 对照表

| Conversations Manager (Java) | AriseEdx 对应实现 | XEP | 状态 |
|------------------------------|-------------------|-----|------|
| **MessageArchiveManager** | `MamManager` + whixp/mam | XEP-0313 | ✅ 已实现 |
| **RosterManager** | `RosterManager` + whixp/roster | XEP-0144 | ✅ 已实现 |
| **MultiUserChatManager** | `MucManager` + whixp/muc | XEP-0045 | ✅ 已实现 |
| **BookmarkManager** | `MucManager` (含书签) + whixp/bookmarks | XEP-0048 | ✅ 已实现 |
| **CarbonsManager** | whixp/carbons | XEP-0280 | ✅ whixp层 |
| **ChatStateManager** | whixp/chatstates | XEP-0085 | ✅ whixp层 |
| **DeliveryReceiptManager** | whixp/receipts | XEP-0184 | ✅ whixp层 |
| **DisplayedManager** | whixp/markers | XEP-0333 | ✅ whixp层 |
| **HttpUploadManager** | whixp/http_upload | XEP-0363 | ✅ whixp层 |
| **PresenceManager** | whixp (Connection层) | RFC 6121 | ✅ whixp层 |
| **PingManager** | whixp/ping | XEP-0199 | ✅ whixp层 |
| **DiscoManager** | whixp/disco | XEP-0030 | ✅ whixp层 |
| **AxolotlManager** | whixp/omemo | XEP-0384 | 🚧 计划中 |
| **VCardManager** | whixp/vcard_update | XEP-0054 | ✅ whixp层 |
| **AvatarManager** | `AvatarService` (presentation) | - | ✅ 已实现 |
| **BlockingManager** | - | XEP-0191 | ❌ 未实现 |
| **ModerationManager** | - | XEP-0425 | ❌ 未实现 |
| **ReactionManager** | - | XEP-0444 | ❌ 未实现 |

### 2.2 AriseEdx 特有模块

| AriseEdx Manager | 功能 | Conversations 无对应 |
|------------------|------|---------------------|
| **ClassSyncManager** | 班级业务同步 | ✅ 业务特有 |
| **RetryManager** | 失败消息重试 | ✅ 内置于 XmppConnectionService |
| **DataSyncOrchestrator** | 同步流程编排 | ✅ 对应 XmppConnectionService 部分 |

---

## 3. 实体层映射

### 3.1 核心实体对照

```
┌───────────────────────────────────────────────────────────────────────────┐
│                    Conversations Entities (Java)                          │
├───────────────────────────────────────────────────────────────────────────┤
│  Conversation.java  ←──────────────────────→  Conversation (domain)       │
│    ├─ uuid: String                              ├─ id: String             │
│    ├─ accountUuid: String                       ├─ (implicit via user)    │
│    ├─ contactJid: Jid                           ├─ bareJid: String        │
│    ├─ name: String                              ├─ name: String           │
│    ├─ mode: int (SINGLE=0, MULTI=1)             ├─ type: ConversationType │
│    ├─ status: int (AVAILABLE, ARCHIVED)         ├─ (归档在 UI 层处理)     │
│    ├─ created: long                             ├─ (通过首条消息推断)     │
│    ├─ messages: ArrayList<Message>              ├─ lastMessage: ImMessage │
│    └─ attributes: JSONObject                    └─ metadata: Map          │
│                                                                           │
│  Message.java  ←───────────────────────────→  ImMessage (domain)          │
│    ├─ uuid: String                              ├─ id: String             │
│    ├─ conversationUuid: String                  ├─ conversationId: String │
│    ├─ counterpart: Jid                          ├─ from/to: String        │
│    ├─ body: String                              ├─ body: String           │
│    ├─ timeSent: long                            ├─ timestamp: DateTime    │
│    ├─ status: int                               ├─ status: MessageStatus  │
│    ├─ type: int                                 ├─ type: MessageType      │
│    ├─ encryption: int                           ├─ (OMEMO 计划中)         │
│    ├─ remoteMsgId: String                       ├─ originId: String       │
│    ├─ serverMsgId: String                       ├─ stanzaId: String       │
│    └─ read: boolean                             └─ isRead: bool           │
│                                                                           │
│  Contact.java  ←───────────────────────────→  ImRoster (domain)           │
│    ├─ account: Account                          ├─ userBareJid: String    │
│    ├─ jid: Jid                                  ├─ contactBareJid: String │
│    ├─ systemName: String                        ├─ name: String           │
│    ├─ presences: Presences                      ├─ presence: RosterPresence│
│    └─ subscription: String                      └─ subscription: String   │
│                                                                           │
│  MucOptions.java  ←────────────────────────→  MucRoom (domain)            │
│    ├─ conversation: Conversation                ├─ roomJid: String        │
│    ├─ users: List<User>                         ├─ members: List<Member>  │
│    ├─ self: User                                ├─ selfAffiliation: ...   │
│    └─ subject: String                           └─ subject: String        │
└───────────────────────────────────────────────────────────────────────────┘
```

### 3.2 状态枚举映射

```dart
// Message Status 映射
// Conversations (Java)              → AriseEdx (Dart)
// ──────────────────────────────────────────────────────
Message.STATUS_RECEIVED     = 0      → MessageStatus.received
Message.STATUS_UNSEND       = 1      → MessageStatus.pending
Message.STATUS_SEND         = 2      → MessageStatus.sent
Message.STATUS_SEND_FAILED  = 3      → MessageStatus.error
Message.STATUS_WAITING      = 5      → MessageStatus.pending
Message.STATUS_OFFERED      = 6      → (文件传输相关)
Message.STATUS_SEND_RECEIVED = 7     → MessageStatus.delivered
Message.STATUS_SEND_DISPLAYED = 8    → MessageStatus.seen

// Message Type 映射
Message.TYPE_TEXT           = 0      → MessageType.text
Message.TYPE_IMAGE          = 1      → MessageType.image
Message.TYPE_FILE           = 2      → MessageType.file
Message.TYPE_STATUS         = 3      → (系统消息)
Message.TYPE_PRIVATE        = 4      → MessageType.text + isPrivate
Message.TYPE_PRIVATE_FILE   = 5      → MessageType.file + isPrivate
Message.TYPE_RTP_SESSION    = 6      → MessageType.call

// Conversation Mode 映射
Conversation.MODE_SINGLE    = 0      → ConversationType.single
Conversation.MODE_MULTI     = 1      → ConversationType.group
```

---

## 4. 数据流对比

### 4.1 消息接收流程

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                    Conversations (Android)                                   │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                             │
│  XmppConnection              MessageParser           XmppConnectionService  │
│  ┌─────────────┐           ┌─────────────┐          ┌─────────────────────┐ │
│  │ Socket      │ → stanza → │ parseMessage│ → Msg → │ updateConversation  │ │
│  │ InputStream │            │ (XML→Java) │          │ notify()            │ │
│  └─────────────┘            └─────────────┘          └─────────────────────┘ │
│                                                              ↓              │
│                              DatabaseBackend         UI (updateView)        │
│                             ┌─────────────┐          ┌─────────────┐        │
│                             │ SQLite      │ ←─────── │ Activity    │        │
│                             │ persist()   │          │ Fragment    │        │
│                             └─────────────┘          └─────────────┘        │
│                                                                             │
└─────────────────────────────────────────────────────────────────────────────┘
                                    ↕ 对比
┌─────────────────────────────────────────────────────────────────────────────┐
│                         AriseEdx (Flutter)                                   │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                             │
│  whixp Connection         ReceiveCoordinator         MessageRepository     │
│  ┌─────────────┐         ┌─────────────────┐        ┌───────────────────┐  │
│  │ WebSocket   │→stanza→ │ onMessageStanza │→DTO → │ saveMessage       │  │
│  │ EventBus    │         │ (Dart Model)    │        │ (via MessageDao)  │  │
│  └─────────────┘         └─────────────────┘        └───────────────────┘  │
│                                                              ↓             │
│                              Drift (SQLite)          Provider (Riverpod)   │
│                             ┌─────────────┐          ┌─────────────┐       │
│                             │ watch() →   │ ─ Stream │ Consumer    │       │
│                             │ messages    │ ───────→ │ Widget      │       │
│                             └─────────────┘          └─────────────┘       │
│                                                                            │
└─────────────────────────────────────────────────────────────────────────────┘
```

### 4.2 消息发送流程

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                    Conversations (Android)                                   │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                             │
│  ConversationActivity     XmppConnectionService       XmppConnection        │
│  ┌─────────────┐         ┌─────────────────────┐     ┌─────────────┐        │
│  │ sendMessage │ ──────→ │ sendMessage()       │ ──→ │ sendPacket  │        │
│  │   (UI)      │         │ queueMessage()      │     │ (Socket)    │        │
│  └─────────────┘         └─────────────────────┘     └─────────────┘        │
│                                   ↓                                         │
│                          markMessage(SENT/FAILED)                           │
│                                                                             │
└─────────────────────────────────────────────────────────────────────────────┘
                                    ↕ 对比
┌─────────────────────────────────────────────────────────────────────────────┐
│                         AriseEdx (Flutter)                                   │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                             │
│  ChatPage (Widget)       SendMessageUseCase         SendCoordinator         │
│  ┌─────────────┐        ┌───────────────────┐      ┌─────────────────┐      │
│  │ onSend()    │ ─────→ │ execute()         │ ───→ │ sendMessage()   │      │
│  │             │        │ (via Repository)  │      │ (via whixp)     │      │
│  └─────────────┘        └───────────────────┘      └─────────────────┘      │
│                                   ↓                        ↓                │
│                          MessageDao.update()     whixp Connection.send()    │
│                                   ↓                                         │
│                          RetryManager (失败时)                               │
│                                                                             │
└─────────────────────────────────────────────────────────────────────────────┘
```

---

## 5. 同步机制对比

### 5.1 MAM (Message Archive Management) 同步

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                    Conversations (Android)                                   │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                             │
│  MessageArchiveManager                                                      │
│  ┌─────────────────────────────────────────────────────────────────────┐   │
│  │ • query(conversation, after, before)                                │   │
│  │ • getLastMessageTransmitted() → MamReference                        │   │
│  │ • processPage() → 逐页处理                                           │   │
│  │ • catchup() → 启动时追赶                                             │   │
│  └─────────────────────────────────────────────────────────────────────┘   │
│                                                                             │
│  关键字段:                                                                   │
│  • Conversation.mFirstMamReference  - 最早的 MAM ID                         │
│  • Conversation.messagesLeftOnServer - 服务器是否还有消息                    │
│  • MamReference(timestamp, stanzaId) - MAM 锚点                             │
│                                                                             │
└─────────────────────────────────────────────────────────────────────────────┘
                                    ↕ 对比
┌─────────────────────────────────────────────────────────────────────────────┐
│                         AriseEdx (Flutter)                                   │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                             │
│  MamManager (data/managers/)                                                │
│  ┌─────────────────────────────────────────────────────────────────────┐   │
│  │ • requestChatMam(jid, MamQuery)                                     │   │
│  │ • fetchForConversations(List<Conversation>)                         │   │
│  │ • _processPage() → 逐页处理                                          │   │
│  └─────────────────────────────────────────────────────────────────────┘   │
│                                                                             │
│  关键结构:                                                                   │
│  • ConversationSyncMeta (数据库表)                                          │
│  │   ├─ lastSyncedUntil: DateTime                                          │
│  │   ├─ lastOnlineStanzaId: String                                         │
│  │   └─ isSyncInProgress: bool                                             │
│  • MamSyncTask (数据库表) - 同步任务队列                                     │
│                                                                             │
│  whixp 层:                                                                   │
│  • MamPlugin.queryArchive(query: MamQuery)                                 │
│  • MamResult { messages, isComplete, rsm }                                 │
│                                                                             │
└─────────────────────────────────────────────────────────────────────────────┘
```

### 5.2 Gap Detection (消息间隙检测)

```
Conversations:
├─ 在 MessageArchiveManager.catchup() 中隐式处理
├─ 通过 MamReference 追踪位置
└─ messagesLeftOnServer 标记是否完整

AriseEdx:
├─ SyncRepository.triggerGapDetection() 显式触发
├─ 对比 lastOnlineTimestamp vs lastSyncedUntil
├─ 创建 MamSyncTask 修复任务
└─ 后台周期执行 (每5分钟)
```

---

## 6. 服务层对比

### 6.1 核心服务映射

| Conversations Service | AriseEdx 对应 | 说明 |
|----------------------|---------------|------|
| **XmppConnectionService** | `ImLifecycleCoordinator` + `DataSyncOrchestrator` | 连接生命周期 + 同步编排 |
| **NotificationService** | Flutter 本地通知 + `flutter_local_notifications` | 推送通知 |
| **AvatarService** | `AvatarService` (presentation) | 头像管理 |
| **ChannelDiscoveryService** | - | 频道发现 (未实现) |
| **MediaPlayer** | `audioplayers` 包 | 语音播放 |

### 6.2 架构差异

```
┌────────────────────────────────────┬────────────────────────────────────┐
│    Conversations (Android 服务)    │     AriseEdx (Clean Architecture)  │
├────────────────────────────────────┼────────────────────────────────────┤
│                                    │                                    │
│  XmppConnectionService (God Class) │  分层架构:                          │
│  ├─ 连接管理                        │  ├─ Presentation (UI + Providers) │
│  ├─ 消息发送                        │  ├─ Domain (UseCases + Entities)  │
│  ├─ 同步逻辑                        │  ├─ Data (Repos + Managers)       │
│  ├─ 通知                           │  └─ Infrastructure (whixp + Drift) │
│  └─ 状态管理                        │                                    │
│                                    │  协调层:                            │
│  优点: 简单直接                     │  ├─ DataSyncOrchestrator (同步)    │
│  缺点: 职责过多, 难测试             │  ├─ SendCoordinator (发送)         │
│                                    │  └─ ReceiveCoordinator (接收)      │
│                                    │                                    │
│                                    │  优点: 可测试, 清晰分层             │
│                                    │  缺点: 文件较多, 学习成本           │
│                                    │                                    │
└────────────────────────────────────┴────────────────────────────────────┘
```

---

## 7. 数据持久化对比

### 7.1 数据库表映射

| Conversations Table | AriseEdx Table (Drift) | 说明 |
|--------------------|------------------------|------|
| `conversations` | `im_conversations` | 会话表 |
| `messages` | `im_messages` | 消息表 |
| (Roster 在内存) | `im_roster` | 联系人表 |
| (无) | `mam_sync_tasks` | 同步任务队列 |
| (无) | `conversation_sync_meta` | 同步元信息 |
| `accounts` | (应用级用户) | 账户表 |

### 7.2 查询模式对比

```java
// Conversations (Android) - 直接 SQL
Cursor cursor = db.query(TABLENAME, columns, selection, selectionArgs, ...);
Message.fromCursor(cursor);

// AriseEdx (Flutter) - Drift ORM + Stream
final messages = await (select(imMessages)
    ..where((m) => m.conversationId.equals(conversationId))
    ..orderBy([(m) => OrderingTerm.desc(m.timestamp)]))
  .watch();  // 返回 Stream<List<Message>>
```

---

## 8. whixp 与 Conversations XMPP 层对比

### 8.1 插件系统对比

```
┌────────────────────────────────────┬────────────────────────────────────┐
│    Conversations (Java)            │     whixp (Dart)                   │
├────────────────────────────────────┼────────────────────────────────────┤
│                                    │                                    │
│  xmpp/manager/*Manager.java        │  plugins/*.dart                    │
│  ├─ 紧耦合到 XmppConnection        │  ├─ 独立插件, 可选加载             │
│  ├─ 直接操作实体                    │  ├─ 通过 EventBus 通信             │
│  └─ 同步回调                        │  └─ 异步 Stream/Future            │
│                                    │                                    │
│  示例: MessageArchiveManager       │  示例: MamPlugin                   │
│  ├─ query() 直接调用               │  ├─ queryArchive() 返回 Future    │
│  ├─ onMessage() 回调处理           │  ├─ onMamResult Stream 监听        │
│  └─ 直接存 DatabaseBackend         │  └─ 返回 MamResult 由上层处理      │
│                                    │                                    │
└────────────────────────────────────┴────────────────────────────────────┘
```

### 8.2 whixp 插件清单 (已实现)

```dart
// whixp/lib/src/plugins/ 目录
├─ bind.dart           // XEP-0225 Component Connection
├─ bookmarks/          // XEP-0048 Bookmarks
├─ caps/               // XEP-0115 Entity Capabilities
├─ carbons/            // XEP-0280 Message Carbons
├─ chatstates/         // XEP-0085 Chat State Notifications
├─ corrections/        // XEP-0308 Last Message Correction
├─ csi.dart            // XEP-0352 Client State Indication
├─ delay/              // XEP-0203 Delayed Delivery
├─ disco/              // XEP-0030 Service Discovery
├─ http_upload/        // XEP-0363 HTTP File Upload
├─ id/                 // XEP-0359 Unique Stanza IDs
├─ mam/                // XEP-0313 Message Archive Management ⭐
├─ markers/            // XEP-0333 Chat Markers
├─ muc/                // XEP-0045 Multi-User Chat ⭐
├─ omemo/              // XEP-0384 OMEMO Encryption
├─ ping/               // XEP-0199 XMPP Ping
├─ pubsub/             // XEP-0060 Publish-Subscribe
├─ push/               // XEP-0357 Push Notifications
├─ receipts/           // XEP-0184 Message Delivery Receipts
├─ roster/             // RFC 6121 Roster Management ⭐
├─ rsm/                // XEP-0059 Result Set Management
├─ sm/                 // XEP-0198 Stream Management ⭐
└─ vcard_update/       // XEP-0054 vCard
```

---

## 9. 关键设计差异总结

| 方面 | Conversations | AriseEdx | 说明 |
|------|---------------|----------|------|
| **架构模式** | Service-based (God Class) | Clean Architecture | AriseEdx 更易测试 |
| **状态管理** | 回调 + LiveData | Riverpod + Stream | Flutter 响应式 |
| **数据库** | SQLite 直接操作 | Drift ORM | Drift 类型安全 |
| **XMPP 层** | 嵌入式 | 独立库 (whixp) | whixp 可复用 |
| **同步策略** | 隐式 catchup | 显式任务队列 | AriseEdx 可追踪 |
| **消息类型** | int 常量 | 枚举 | Dart 类型安全 |
| **并发** | Java Thread | Dart async/await | Dart 更简洁 |
| **依赖注入** | 无 (直接引用) | Riverpod Provider | 可测试性高 |

---

## 10. 快速参考

### 寻找 Conversations 功能对应实现

1. **Conversations 某功能怎么实现的？**
   ```
   github codes/conversations/src/main/java/eu/siacs/conversations/
   ├─ xmpp/manager/*Manager.java  → XMPP 协议实现
   ├─ entities/*.java             → 数据模型
   └─ services/XmppConnectionService.java → 核心逻辑
   ```

2. **AriseEdx 对应位置？**
   ```
   arise_edx/lib/features/im_v2/
   ├─ data/managers/*.dart        → 对应 *Manager.java
   ├─ domain/entities/*.dart      → 对应 entities/*.java
   └─ data/coordinators/*.dart    → 对应 XmppConnectionService

   whixp/lib/src/plugins/*.dart   → 底层 XMPP 协议实现
   ```

---

**Last Updated:** 2026-01-03
