# IM 协议层指南

> 版本: 2.7
> 更新: 2025-01
> 模块: `lib/features/im_v2/data/protocol/`

---

## 目录

1. [概述](#1-概述)
2. [目录结构](#2-目录结构)
3. [数据流概览](#3-数据流概览)
4. [入站流程：解析链](#4-入站流程解析链)
5. [出站流程：序列化链](#5-出站流程序列化链)
6. [Stanza 类型](#6-stanza-类型)
7. [支持的 XEP 扩展](#7-支持的-xep-扩展)
8. [PersistenceAction 详解](#8-persistenceaction-详解)
9. [IMEvent 事件系统](#9-imevent-事件系统)
10. [如何添加新协议支持](#10-如何添加新协议支持)
11. [最佳实践](#11-最佳实践)
12. [故障排查](#12-故障排查)

---

## 1. 概述

### 1.1 什么是协议层

协议层是 IM v2 架构中连接 **whixp XMPP 库** 和 **Domain 业务层** 的桥梁。

```
┌─────────────────────────────────────────────────────────────┐
│                        IM v2 架构                            │
├─────────────────────────────────────────────────────────────┤
│                                                              │
│   ┌─────────────┐                                           │
│   │   whixp     │  ← XMPP 库，处理 TCP/WebSocket 通信         │
│   │ (XML/Stanza)│                                           │
│   └──────┬──────┘                                           │
│          │                                                   │
│          ▼                                                   │
│   ┌─────────────────────────────────────────┐               │
│   │           Protocol 层 (本文档)           │               │
│   │   • 解析器 (Parsers)    XML → DTO        │               │
│   │   • 处理器 (Processors) DTO → Events     │               │
│   │   • 接收器 (Receivers)  完整入站流程      │               │
│   │   • 序列化器 (Serializers) Domain → XML  │               │
│   └──────┬──────────────────────────────────┘               │
│          │                                                   │
│          ▼                                                   │
│   ┌─────────────┐                                           │
│   │   Domain    │  ← 业务逻辑、实体、用例                     │
│   │ (业务模型)   │                                           │
│   └─────────────┘                                           │
│                                                              │
└─────────────────────────────────────────────────────────────┘
```

### 1.2 核心职责

| 职责 | 说明 |
|------|------|
| **入站解析** | whixp Stanza → ParsedXmppStanza (DTO) |
| **业务处理** | ParsedXmppStanza → ProcessResult (Events + Actions) |
| **出站序列化** | Domain 实体 → whixp Stanza |
| **协议封装** | 隐藏 XMPP 协议细节，提供类型安全的 API |

### 1.3 设计原则

1. **单一职责**: 每个组件只做一件事
2. **无状态**: Processor 不保存状态，便于测试
3. **类型安全**: 使用 sealed class 确保穷尽匹配
4. **可扩展**: 添加新 XEP 支持不影响现有代码

---

## 2. 目录结构

```
lib/features/im_v2/data/protocol/
├── README.md                      # 协议层说明
│
├── stanzas/                       # 解析后的 Stanza 类型定义
│   ├── parsed_xmpp_stanza.dart    # 基类 + part of
│   ├── parsed_message.dart        # 消息 (Message Stanza)
│   ├── parsed_presence.dart       # 在线状态 (Presence Stanza)
│   ├── parsed_iq_mam_result.dart  # MAM 查询结果
│   ├── parsed_iq_roster.dart      # Roster 联系人列表
│   └── ...                        # 其他 IQ 类型
│
├── parsers/                       # XML → Stanza 解析器
│   ├── stanza_parser.dart         # 解析器基类 + 命名空间常量
│   ├── message_parser.dart        # Message 解析
│   ├── presence_parser.dart       # Presence 解析
│   └── iq_parser.dart             # IQ 解析 (MAM/Roster/Disco)
│
├── processors/                    # Stanza → 业务事件处理
│   ├── stanza_processor.dart      # 处理器基类 + ProcessResult
│   ├── message_processor.dart     # Message 业务逻辑
│   ├── message_processor_helpers.dart  # Message 处理辅助方法
│   ├── presence_processor.dart    # Presence 业务逻辑
│   └── iq_processor.dart          # IQ 业务逻辑
│
├── receivers/                     # XMPP 消息接收入口
│   ├── message_receiver.dart      # Message 完整处理流程
│   ├── presence_receiver.dart     # Presence 完整处理流程
│   └── iq_receiver.dart           # IQ 完整处理流程
│
└── serializers/                   # Domain → Stanza 出站序列化
    ├── message_serializer.dart    # 消息序列化 (门面)
    ├── muc_serializer.dart        # MUC 群聊操作序列化
    ├── media_serializer.dart      # 媒体消息序列化
    ├── sync_serializer.dart       # MAM 同步查询序列化
    └── serializer_utils.dart      # 序列化工具方法
```

---

## 3. 数据流概览

### 3.1 入站数据流

```
┌─────────────────────────────────────────────────────────────────┐
│                        入站数据流                                │
├─────────────────────────────────────────────────────────────────┤
│                                                                  │
│   whixp Message/Presence/IQ                                     │
│          │                                                       │
│          ▼                                                       │
│   ┌──────────────────┐                                          │
│   │    Receiver      │  MessageReceiver / PresenceReceiver      │
│   │   (入口协调)      │                                          │
│   └────────┬─────────┘                                          │
│            │                                                     │
│    ┌───────┴───────┐                                            │
│    ▼               ▼                                            │
│ ┌──────────┐  ┌──────────┐                                      │
│ │  Parser  │  │ Processor│                                      │
│ │  (解析)   │→│  (处理)   │                                      │
│ └──────────┘  └────┬─────┘                                      │
│                    │                                             │
│                    ▼                                             │
│            ┌───────────────┐                                    │
│            │ ProcessResult │                                    │
│            │ ┌───────────┐ │                                    │
│            │ │  Events   │ │ → EventDispatcher → UI 更新         │
│            │ └───────────┘ │                                    │
│            │ ┌───────────┐ │                                    │
│            │ │  Actions  │ │ → PersistenceQueue → 数据库         │
│            │ └───────────┘ │                                    │
│            └───────────────┘                                    │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
```

### 3.2 出站数据流

```
┌─────────────────────────────────────────────────────────────────┐
│                        出站数据流                                │
├─────────────────────────────────────────────────────────────────┤
│                                                                  │
│   Domain Entity (ImMessage, ChatState, etc.)                    │
│          │                                                       │
│          ▼                                                       │
│   ┌──────────────────┐                                          │
│   │   Serializer     │  MessageSerializer (门面)                 │
│   │   (序列化)        │                                          │
│   └────────┬─────────┘                                          │
│            │                                                     │
│            ▼                                                     │
│   ┌──────────────────┐                                          │
│   │  whixp Message   │  类型化的 Stanza 对象                      │
│   │  Presence / IQ   │                                          │
│   └────────┬─────────┘                                          │
│            │                                                     │
│            ▼                                                     │
│   ┌──────────────────┐                                          │
│   │ XmppConnection   │  发送到服务器                              │
│   │    .send()       │                                          │
│   └──────────────────┘                                          │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
```

---

## 4. 入站流程：解析链

### 4.1 Parser 解析器

Parser 负责将 whixp 的 Stanza 对象转换为类型安全的 DTO。

#### 基类定义

```dart
// stanza_parser.dart
abstract class StanzaParser<TInput, TOutput extends ParsedXmppStanza> {
  TOutput parse(TInput stanza);
}
```

#### XmppNamespaces 常量

```dart
// stanza_parser.dart
class XmppNamespaces {
  // XEP-0203: Delayed Delivery
  static const delay = 'urn:xmpp:delay';

  // XEP-0085: Chat State Notifications
  static const chatStates = 'http://jabber.org/protocol/chatstates';

  // XEP-0184: Message Delivery Receipts
  static const receipts = 'urn:xmpp:receipts';

  // XEP-0308: Last Message Correction
  static const corrections = 'urn:xmpp:message-correct:0';

  // XEP-0461: Message Replies
  static const replies = 'urn:xmpp:reply:0';

  // XEP-0333: Chat Markers
  static const markers = 'urn:xmpp:chat-markers:0';

  // XEP-0045: Multi-User Chat
  static const muc = 'http://jabber.org/protocol/muc';
  static const mucUser = 'http://jabber.org/protocol/muc#user';

  // XEP-0313: Message Archive Management
  static const mam = 'urn:xmpp:mam:2';

  // XEP-0359: Unique and Stable Stanza IDs
  static const stanzaId = 'urn:xmpp:sid:0';

  // XEP-0424: Message Retraction
  static const retract = 'urn:xmpp:message-retract:1';

  // XEP-0363: HTTP File Upload
  static const httpUpload = 'urn:xmpp:http:upload:0';

  // XEP-0385: Stateless Inline Media Sharing
  static const sims = 'urn:xmpp:sims:1';
}
```

### 4.2 MessageParser 示例

```dart
// message_parser.dart
class MessageParser extends StanzaParser<Message, ParsedMessage> {
  @override
  ParsedMessage parse(Message message) {
    // 提取基础字段
    final id = message.id ?? generateId();
    final from = message.from?.toString() ?? '';
    final to = message.to?.toString() ?? '';
    final type = message.type ?? 'chat';

    // 使用 whixp 的 get<T>() 提取扩展数据
    final delay = message.get<Delay>();
    final chatState = message.get<ChatStates>();
    final receipt = message.get<Receipt>();
    final correction = message.get<Correction>();
    // ... 更多扩展

    return ParsedMessage(
      id: id,
      from: from,
      to: to,
      type: type,
      body: message.body,
      delayedTimestamp: delay?.stamp,
      chatState: _mapChatState(chatState),
      receiptId: receipt?.id,
      replaceId: correction?.id,
      // ... 更多字段
    );
  }
}
```

### 4.3 ParsedMessage DTO

```dart
// parsed_message.dart
class ParsedMessage extends ParsedXmppStanza {
  // 基础字段 (RFC 6121)
  final String id;
  final String from;
  final String to;
  final String type;
  final String? body;

  // XEP-0203: Delayed Delivery
  final DateTime? delayedTimestamp;

  // XEP-0085: Chat State
  final ChatState? chatState;

  // XEP-0184: Receipt
  final String? receiptId;
  final bool requestReceipt;

  // XEP-0308: Correction
  final String? replaceId;

  // XEP-0333: Chat Markers
  final String? markerId;
  final String? markerType;

  // XEP-0424: Retraction
  final String? retractedId;

  // XEP-0359: Stanza ID
  final String? stanzaId;
  final String? stanzaIdBy;

  // XEP-0313: MAM
  final String? mamArchiveId;

  // XEP-0363: File Transfer
  final String? fileUrl;
  final String? fileName;
  final String? mimeType;
  // ... 更多媒体字段

  // 便捷判断方法
  bool get isError => type == 'error';
  bool get isGroupChat => type == 'groupchat';
  bool get isReceipt => receiptId != null;
  bool get isMarker => markerId != null;
  bool get isRetraction => retractedId != null;
  bool get isMamMessage => mamArchiveId != null;
  bool get isChatStateOnly => chatState != null && body == null;

  DateTime get effectiveTimestamp => delayedTimestamp ?? DateTime.now();
}
```

---

## 5. 出站流程：序列化链

### 5.1 Serializer 架构

MessageSerializer 作为门面，委托给专门的序列化器：

```dart
class MessageSerializer {
  final MucSerializer _mucSerializer = MucSerializer();
  final SyncSerializer _syncSerializer = SyncSerializer();
  final MediaSerializer _mediaSerializer = MediaSerializer();

  // 消息操作
  whixp.Message serializeMessage(ImMessage message, {...}) { ... }
  whixp.Message serializeRetraction(String messageId, String to, String type) { ... }

  // 回执与状态
  whixp.Message serializeReadReceipt(String messageId, String to) { ... }
  whixp.Message serializeDeliveryReceipt(String messageId, String to) { ... }
  whixp.Message serializeChatState(String to, ChatState state) { ... }

  // MUC 操作 → 委托给 MucSerializer
  whixp.Presence serializeJoinRoom(...) => _mucSerializer.serializeJoinRoom(...);
  whixp.Presence serializeLeaveRoom(...) => _mucSerializer.serializeLeaveRoom(...);
  whixp.Message serializeInviteToRoom(...) => _mucSerializer.serializeInviteToRoom(...);

  // MAM 查询 → 委托给 SyncSerializer
  whixp.IQ serializeMamQuery({...}) => _syncSerializer.serializeMamQuery(...);
  whixp.IQ serializeMucMamQuery({...}) => _syncSerializer.serializeMucMamQuery(...);
}
```

### 5.2 消息序列化示例

```dart
whixp.Message serializeMessage(
  ImMessage message, {
  ImConfig? config,
  bool? requestReceipt,
}) {
  // 1. 创建消息体
  final body = message.media != null
      ? _mediaSerializer.generateFallbackBody(message)
      : message.body;

  final msg = whixp.Message(body: body.isNotEmpty ? body : null)
    ..type = message.type
    ..id = message.id
    ..to = whixp.JabberID(message.toJid);

  // 2. 媒体消息：添加 OOB 和 SIMS
  if (message.media != null) {
    final media = message.media!;

    // XEP-0066: Out of Band Data (基础兼容性)
    msg.makeOob(url: media.fileUrl, desc: media.fileName);

    // XEP-0385: SIMS (完整元数据)
    msg.makeSims(whixp.SimsMedia(
      url: media.fileUrl,
      mimeType: media.mimeType,
      fileName: media.fileName,
      fileSize: media.fileSize,
      width: media.mediaWidth,
      height: media.mediaHeight,
      thumbnailUrl: media.thumbnailUrl,
      duration: media.mediaDuration,
    ));
  }

  // 3. XEP-0461: 回复消息
  if (message.reply != null) {
    msg.makeReply(
      toMessageId: message.reply!.replyToId,
      toJid: message.reply!.replyToJid,
    );
  }

  // 4. XEP-0308: 编辑消息
  if (message.isEdited && message.originalMessageId != null) {
    msg.makeCorrection(message.originalMessageId!);
  }

  // 5. XEP-0184: 请求回执
  if (shouldRequestReceipt) {
    msg.requestReceipt;
  }

  // 6. XEP-0334: 存储提示
  msg.addStore;

  return msg;
}
```

---

## 6. Stanza 类型

XMPP 有三种基本 Stanza 类型：

### 6.1 Message Stanza

用于即时消息和通知。

| 类型 | 用途 |
|------|------|
| `chat` | 单聊消息 |
| `groupchat` | 群聊消息 |
| `normal` | 普通消息（类似邮件） |
| `headline` | 通知消息（不期望回复） |
| `error` | 错误消息 |

```xml
<message type="chat" id="msg-123" from="alice@domain" to="bob@domain">
  <body>Hello!</body>
  <request xmlns="urn:xmpp:receipts"/>
</message>
```

### 6.2 Presence Stanza

用于在线状态管理。

| 类型 | 用途 |
|------|------|
| (无/available) | 上线通知 |
| `unavailable` | 下线通知 |
| `subscribe` | 订阅请求 |
| `subscribed` | 订阅确认 |
| `unsubscribe` | 取消订阅 |
| `unsubscribed` | 拒绝订阅 |
| `probe` | 状态查询 |

```xml
<presence from="alice@domain/mobile">
  <show>away</show>
  <status>外出中</status>
</presence>
```

### 6.3 IQ Stanza

用于请求-响应模式的信息交换。

| 类型 | 用途 |
|------|------|
| `get` | 查询请求 |
| `set` | 设置请求 |
| `result` | 成功响应 |
| `error` | 错误响应 |

```xml
<iq type="get" id="roster-1">
  <query xmlns="jabber:iq:roster"/>
</iq>
```

---

## 7. 支持的 XEP 扩展

### 7.1 核心通信

| XEP | 名称 | 用途 | 实现位置 |
|-----|------|------|----------|
| XEP-0045 | Multi-User Chat | 群聊功能 | `muc_serializer.dart` |
| XEP-0085 | Chat State | 输入状态 | `message_processor.dart` |
| XEP-0184 | Receipts | 送达回执 | `message_serializer.dart` |
| XEP-0199 | Ping | 心跳检测 | `xmpp_heartbeat_manager.dart` |
| XEP-0203 | Delayed Delivery | 离线消息时间 | `message_parser.dart` |

### 7.2 消息操作

| XEP | 名称 | 用途 | 实现位置 |
|-----|------|------|----------|
| XEP-0308 | Message Correction | 消息编辑 | `message_serializer.dart` |
| XEP-0333 | Chat Markers | 已读回执 | `message_processor.dart` |
| XEP-0424 | Message Retraction | 消息撤回 | `message_serializer.dart` |
| XEP-0461 | Message Replies | 消息回复 | `message_serializer.dart` |

### 7.3 历史同步

| XEP | 名称 | 用途 | 实现位置 |
|-----|------|------|----------|
| XEP-0313 | MAM | 历史消息归档 | `sync_serializer.dart` |
| XEP-0359 | Stanza IDs | 消息去重 | `message_parser.dart` |
| XEP-0334 | Message Hints | 存储控制 | `message_serializer.dart` |

### 7.4 媒体传输

| XEP | 名称 | 用途 | 实现位置 |
|-----|------|------|----------|
| XEP-0066 | OOB | 基础文件链接 | `message_serializer.dart` |
| XEP-0363 | HTTP File Upload | 文件上传槽 | `media_uploader.dart` |
| XEP-0385 | SIMS | 富媒体元数据 | `message_serializer.dart` |

### 7.5 服务发现

| XEP | 名称 | 用途 | 实现位置 |
|-----|------|------|----------|
| XEP-0030 | Service Discovery | 服务能力查询 | `muc_serializer.dart` |
| XEP-0048 | Bookmarks | 群聊书签 | `bookmarks_sync_service.dart` |

---

## 8. PersistenceAction 详解

### 8.1 概念

PersistenceAction 是从 Processor 到 Repository 的**命令对象**，告诉数据库层应该执行什么操作。

```dart
// Processor 返回
ProcessResult(
  events: [MessageReceived(message)],     // → UI
  actions: [SaveMessage(message)],        // → 数据库
)

// Repository 执行
void execute(PersistenceAction action) {
  switch (action) {
    case SaveMessage(:final message):
      _db.messages.insert(message.toJson());
    case UpdateMessageStatus(:final messageId, :final newStatus):
      _db.messages.update(messageId, {'status': newStatus.name});
  }
}
```

### 8.2 Action 分类

#### 消息操作

| Action | 用途 | 是否关键 |
|--------|------|----------|
| `SaveMessage` | 保存新消息 | 自己发送的: 是 |
| `SaveMessageWithUnread` | 保存消息+增加未读（原子操作） | 否 |
| `UpdateMessageStatus` | 更新发送状态 | 是 |
| `UpdateMessageContent` | 编辑消息内容 | 是 |
| `RetractMessage` | 标记消息撤回 | 是 |
| `DeleteMessage` | 删除消息 | 是 |
| `MarkMessageAsRead` | 标记已读 | 是 |

#### 会话操作

| Action | 用途 | 是否关键 |
|--------|------|----------|
| `UpdateConversationMetadata` | 更新 lastMessage/时间 | 否 |
| `IncrementUnreadCount` | 增加未读数 | 否 |
| `UpsertConversation` | 创建或更新会话 | 否 |
| `DeleteConversation` | 删除会话 | 是 |

#### 群聊操作

| Action | 用途 | 是否关键 |
|--------|------|----------|
| `SaveGroupInfo` | 保存群信息 | 否 |
| `SaveGroupMember` | 保存群成员 | 否 |
| `UpdateGroupMyRole` | 更新自己的群角色 | 否 |
| `UpdateGroupSubject` | 更新群公告 | 否 |
| `DeleteGroupMember` | 删除群成员 | 否 |
| `DeleteGroup` | 删除群聊 | 否 |

### 8.3 关键性判断

```dart
sealed class PersistenceAction {
  /// 是否是关键操作（关闭时不能丢弃）
  bool get isCritical {
    return switch (this) {
      // 关键操作（用户主动触发，丢失不可恢复）
      SaveMessage(:final message) =>
        message.isSentByMe && message.status != MessageStatus.sent,
      UpdateMessageStatus() => true,
      MarkMessageAsRead() => true,
      UpdateMessageContent() => true,
      RetractMessage() => true,
      DeleteMessage() => true,
      DeleteConversation() => true,

      // 可恢复操作（服务器数据，MAM/重连可恢复）
      SaveMessageWithUnread() => false,
      UpdateConversationMetadata() => false,
      SaveGroupInfo() => false,
      SaveGroupMember() => false,
      // ...
    };
  }
}
```

---

## 9. IMEvent 事件系统

### 9.1 概念

IMEvent 是从 Processor 到 UI 的通知对象，告诉展示层发生了什么。

```dart
// Processor 生成事件
final event = MessageReceived(message);

// EventDispatcher 分发
_eventDispatcher.dispatchAll([event]);

// UI 层订阅
eventBus.on<MessageReceived>((event) {
  // 更新消息列表
  notifyListeners();
});
```

### 9.2 主要事件类型

#### 消息事件

| Event | 触发场景 |
|-------|----------|
| `MessageReceived` | 收到新消息 |
| `MessageStatusUpdated` | 消息状态变化 |
| `MessageEdited` | 消息被编辑 |
| `MessageRetracted` | 消息被撤回 |
| `ChatStateChanged` | 输入状态变化 |
| `ReceiptRequested` | 对方请求回执 |

#### 会话事件

| Event | 触发场景 |
|-------|----------|
| `ConversationUpdated` | 会话元数据更新 |
| `ChatMarkerReceived` | 收到已读标记 |

#### 群聊事件

| Event | 触发场景 |
|-------|----------|
| `GroupInvitationReceived` | 收到群邀请 |
| `GroupEventReceived` | 群事件（成员变化等） |

#### 系统事件

| Event | 触发场景 |
|-------|----------|
| `MessageProcessingError` | 消息处理错误 |
| `SystemError` | 系统级错误 |

---

## 10. 如何添加新协议支持

### 10.1 添加新 XEP 扩展

以添加 XEP-0xxx 为例：

#### Step 1: 扩展 ParsedMessage

```dart
// parsed_message.dart
class ParsedMessage extends ParsedXmppStanza {
  // 新增字段
  final String? newXepField;
  final bool hasNewXepFeature;

  // 新增便捷方法
  bool get isNewXepMessage => newXepField != null;
}
```

#### Step 2: 更新 Parser

```dart
// message_parser.dart
@override
ParsedMessage parse(Message message) {
  // 解析新扩展
  final newXep = message.get<NewXepPayload>();

  return ParsedMessage(
    // ... 现有字段
    newXepField: newXep?.field,
    hasNewXepFeature: newXep != null,
  );
}
```

#### Step 3: 更新 Processor

```dart
// message_processor.dart
@override
ProcessResult process(ParsedMessage stanza) {
  // 新的处理分支
  if (stanza.isNewXepMessage) {
    return _processNewXepMessage(stanza);
  }
  // ... 现有逻辑
}

ProcessResult _processNewXepMessage(ParsedMessage stanza) {
  final event = NewXepEvent(stanza.newXepField!);
  final action = NewXepAction(/* ... */);
  return ProcessResult.singlePair(event: event, action: action);
}
```

#### Step 4: 添加 Serializer 方法

```dart
// message_serializer.dart
whixp.Message serializeNewXepMessage(/* 参数 */) {
  return whixp.Message()
    ..type = 'chat'
    ..id = SerializerUtils.generateId()
    ..to = whixp.JabberID(to)
    ..makeNewXep(/* whixp 扩展方法 */);
}
```

### 10.2 添加新 Stanza 类型

如果是新的 IQ 类型：

```dart
// 1. 创建新的 DTO
// parsed_iq_new_feature.dart
class ParsedIqNewFeature extends ParsedXmppStanza {
  final String feature;
  // ...
}

// 2. 扩展 IqParser
// iq_parser.dart
ParsedXmppStanza? parseNewFeature(IQ iq) {
  final payload = iq.get<NewFeaturePayload>();
  if (payload == null) return null;
  return ParsedIqNewFeature(feature: payload.value);
}

// 3. 扩展 IqProcessor
// iq_processor.dart
ProcessResult processNewFeature(ParsedIqNewFeature stanza) {
  // 处理逻辑
}
```

---

## 11. 最佳实践

### 11.1 解析器设计

```dart
// ✅ 好：防御性解析，处理缺失数据
ParsedMessage parse(Message message) {
  return ParsedMessage(
    id: message.id ?? generateId(),  // 提供默认值
    from: message.from?.toString() ?? '',
    // ...
  );
}

// ❌ 差：假设数据总是存在
ParsedMessage parse(Message message) {
  return ParsedMessage(
    id: message.id!,  // 可能抛出异常
    from: message.from!.toString(),
    // ...
  );
}
```

### 11.2 处理器设计

```dart
// ✅ 好：使用 sealed class 确保穷尽匹配
sealed class MessageType { ... }

ProcessResult process(ParsedMessage stanza) {
  return switch (stanza.type) {
    'chat' => _processChat(stanza),
    'groupchat' => _processGroupchat(stanza),
    'normal' => _processNormal(stanza),
    'headline' => ProcessResult.empty(),
    'error' => _processError(stanza),
    _ => ProcessResult.empty(),  // 未知类型安全忽略
  };
}

// ✅ 好：一个 Stanza 可以产生多个事件和操作
ProcessResult _processNormalMessage(ParsedMessage stanza) {
  final events = <IMEvent>[];
  final actions = <PersistenceAction>[];

  // 主事件
  events.add(MessageReceived(message));

  // 条件事件
  if (stanza.chatState != null) {
    events.add(ChatStateChanged(jid, stanza.chatState!));
  }
  if (stanza.requestReceipt && !sentByMe) {
    events.add(ReceiptRequested(stanza.id, stanza.from));
  }

  // 持久化操作
  actions.add(SaveMessageWithUnread(message: message, ...));
  actions.add(UpdateConversationMetadata(...));

  return ProcessResult(events: events, actions: actions);
}
```

### 11.3 序列化器设计

```dart
// ✅ 好：返回类型化对象，让 whixp 处理 XML
whixp.Message serializeMessage(ImMessage message) {
  return whixp.Message(body: message.body)
    ..type = message.type
    ..id = message.id
    ..to = whixp.JabberID(message.toJid);
}

// ❌ 差：手动构建 XML
String serializeMessage(ImMessage message) {
  return '''
  <message type="${message.type}" id="${message.id}">
    <body>${message.body}</body>
  </message>
  ''';  // 容易出错，缺少转义
}
```

---

## 12. 故障排查

### 12.1 消息未被处理

**症状**: 发送的消息没有触发事件或保存到数据库

**检查步骤**:

1. 确认 Parser 正确解析
   ```dart
   imLog('Parsed: ${parsed.toString()}', tag: 'MessageParser');
   ```

2. 确认 Processor 没有返回空结果
   ```dart
   if (result.isEmpty) {
     imLog('Empty result for: ${stanza.id}', tag: 'MessageProcessor');
   }
   ```

3. 确认 PersistenceQueue 正在执行
   ```dart
   imLog('Enqueuing ${actions.length} actions', tag: 'MessageReceiver');
   ```

### 12.2 消息重复

**症状**: 同一条消息被处理多次

**检查点**:

1. 确认使用 stanzaId 去重
   ```dart
   // SaveMessageWithUnread 会检查 stanzaId 是否已存在
   actions.add(SaveMessageWithUnread(message: message, ...));
   ```

2. 确认 MAM 消息与实时消息区分
   ```dart
   if (stanza.isMamMessage) {
     // MAM 消息走不同逻辑
   }
   ```

### 12.3 编辑/撤回不生效

**症状**: 编辑或撤回操作没有更新消息

**检查点**:

1. 确认 replaceId / retractedId 正确解析
2. 确认 UpdateMessageContent / RetractMessage 被执行
3. 确认会话同步 ConversationSyncHandler 被调用

### 12.4 调试日志

```dart
// 启用协议层详细日志
ImConfig.protocolLogging = true;

// 查看完整数据流
imLog('Parse: ${message.toXml()}', tag: 'MessageParser');
imLog('Process: ${parsed.toString()}', tag: 'MessageProcessor');
imLog('Result: ${result.toString()}', tag: 'MessageProcessor');
imLog('Persist: ${actions.map((a) => a.toString()).join(', ')}', tag: 'MessageReceiver');
```

---

## 附录

### A. 参考文档

- [whixp 库文档](https://github.com/example/whixp)
- [XMPP RFC 6120](https://xmpp.org/rfcs/rfc6120.html)
- [XMPP RFC 6121](https://xmpp.org/rfcs/rfc6121.html)
- [XEP 标准列表](https://xmpp.org/extensions/)

### B. 相关文档

- [ARCHITECTURE_OVERVIEW.md](./ARCHITECTURE_OVERVIEW.md) - 架构概述
- [DATA_SYNC_GUIDE.md](./DATA_SYNC_GUIDE.md) - 数据同步指南
- [MESSAGE_OPERATION_DESIGN.md](./MESSAGE_OPERATION_DESIGN.md) - 消息操作设计

---

*最后更新: 2025-01*
