# Block 21: 消息实体设计对比

> 对比 Conversations 与 arise_edx 的消息实体设计

---

## 1. 概述

消息实体是 IM 应用的核心领域模型，需要支持：

1. **多种消息类型**: 文本、图片、文件、音视频、状态消息
2. **消息状态追踪**: 发送中、已发送、已送达、已读
3. **消息操作**: 编辑、撤回、回复、引用
4. **加密支持**: 端到端加密状态（Conversations）
5. **群聊特性**: occupantId、发送者昵称、真实 JID

---

## 2. 实体设计对比

### 2.1 Conversations - Message.java

**继承结构**:

```java
public class Message extends AbstractEntity
        implements AvatarService.Avatar, MucOptions.IdentifiableUser {
    // 继承 uuid 字段
    // 实现头像和用户识别接口
}
```

**状态常量** (8 种):

```java
public static final int STATUS_RECEIVED = 0;      // 收到
public static final int STATUS_UNSEND = 1;        // 待发送
public static final int STATUS_SEND = 2;          // 已发送
public static final int STATUS_SEND_FAILED = 3;   // 发送失败
public static final int STATUS_WAITING = 5;       // 等待中
public static final int STATUS_OFFERED = 6;       // 已提供（文件）
public static final int STATUS_SEND_RECEIVED = 7; // 已送达
public static final int STATUS_SEND_DISPLAYED = 8;// 已读
```

**加密类型** (8 种):

```java
public static final int ENCRYPTION_NONE = 0;
public static final int ENCRYPTION_PGP = 1;
public static final int ENCRYPTION_OTR = 2;
public static final int ENCRYPTION_DECRYPTED = 3;
public static final int ENCRYPTION_DECRYPTION_FAILED = 4;
public static final int ENCRYPTION_AXOLOTL = 5;   // OMEMO
public static final int ENCRYPTION_AXOLOTL_NOT_FOR_THIS_DEVICE = 6;
public static final int ENCRYPTION_AXOLOTL_FAILED = 7;
```

**消息类型** (7 种):

```java
public static final int TYPE_TEXT = 0;
public static final int TYPE_IMAGE = 1;
public static final int TYPE_FILE = 2;
public static final int TYPE_STATUS = 3;      // 系统消息
public static final int TYPE_PRIVATE = 4;     // 私聊（MUC 中）
public static final int TYPE_PRIVATE_FILE = 5;
public static final int TYPE_RTP_SESSION = 6; // 音视频通话
```

**核心字段**:

```java
// JID 相关
protected Jid counterpart;       // 对方 JID
protected Jid trueCounterpart;   // 真实 JID（群聊中）
protected String conversationUuid;

// 内容
protected String body;
protected String encryptedBody;
protected long timeSent;

// 状态
protected int encryption;
protected int status;
protected int type;
protected boolean deleted = false;
protected boolean carbon = false;  // Carbons 复制

// 编辑历史
protected List<Edit> edits = new ArrayList<>();

// 文件
protected String relativeFilePath;
protected boolean oob = false;     // Out of Band Data

// 已读追踪
protected boolean read = true;
public boolean markable = false;
private Set<ReadByMarker> readByMarkers;

// 群聊
private String occupantId;         // XEP-0421
private Collection<Reaction> reactions;

// 链表结构（内存中）
private Message mNextMessage = null;
private Message mPreviousMessage = null;
```

### 2.2 arise_edx - ImMessage

**设计理念**:

```dart
/// IM消息实体
///
/// 在Clean Architecture中的作用：
/// - Domain层的核心实体，代表业务领域中的消息概念
/// - 独立于外部框架和实现细节
/// - 纯Dart对象，不包含任何框架依赖
class ImMessage with Debuggable {
  // 不可变数据类，使用 copyWith 模式
}
```

**状态枚举** (5 种):

```dart
enum MessageStatus {
  sending,   // 发送中
  sent,      // 已发送
  delivered, // 已送达
  read,      // 已读
  failed,    // 失败
}
```

**内容类型枚举** (5 种):

```dart
enum MessageContentType {
  text,   // 文本
  image,  // 图片
  file,   // 文件
  audio,  // 音频
  video,  // 视频
}
```

**核心字段**:

```dart
class ImMessage {
  // 标识
  final String id;           // 客户端 UUID
  final String fromJid;      // 发送者
  final String toJid;        // 接收者/群
  final String type;         // chat/groupchat

  // 内容
  final String body;
  final DateTime timestamp;
  final MessageContentType contentType;
  final MessageMediaInfo? media;  // 媒体详情

  // 状态
  final MessageStatus status;
  final bool isRead;
  final bool isSentByMe;
  final String? errorMessage;

  // 编辑/撤回
  final bool isEdited;
  final String? originalMessageId;
  final bool isRetracted;
  final DateTime? lastEditedAt;

  // 回复（XEP-0461）
  final MessageReplyInfo? reply;

  // MAM 相关（XEP-0359）
  final String? stanzaId;
  final String? stanzaIdBy;

  // 群聊
  final String? senderNickname;

  // 软删除
  final bool isDeleted;
  final DateTime createdAt;
}
```

**媒体信息拆分**:

```dart
class MessageMediaInfo {
  final String? fileUrl;
  final String? fileName;
  final int? fileSize;
  final String? mimeType;
  final String? thumbnailUrl;
  final int? width;
  final int? height;
  final int? duration;      // 音视频时长
  final String? waveform;   // 音频波形
}
```

**回复信息拆分**:

```dart
class MessageReplyInfo {
  final String replyToId;
  final String? replyToBody;
  final String? replyToSenderName;
}
```

---

## 3. 功能对比矩阵

| 功能 | Conversations | arise_edx | 状态 |
|------|---------------|-----------|------|
| **消息状态** | 8 种 | 5 种 | arise_edx 简化 |
| **加密类型** | 8 种 | ❌ 不支持 | 不需要 OMEMO |
| **消息类型** | 7 种 | 5 种 | arise_edx 简化 |
| **编辑历史** | List\<Edit\> | isEdited + originalMessageId | 可扩展 |
| **消息反应** | Collection\<Reaction\> | ❌ | 需添加 |
| **已读回执** | ReadByMarker Set | isRead 布尔 | 可扩展 |
| **occupantId** | ✅ XEP-0421 | ❌ | 可添加 |
| **RTP 通话** | TYPE_RTP_SESSION | ❌ | 场景不同 |
| **链表结构** | mNext/mPrevious | ❌ | 设计不同 |
| **stanzaId/By** | serverMsgId | ✅ 完整元组 | arise_edx 更规范 |
| **软删除** | deleted 布尔 | isDeleted 布尔 | 一致 |
| **Carbons 标记** | carbon 布尔 | ❌ | 可添加 |
| **媒体详情** | FileParams 解析 | MessageMediaInfo 独立类 | arise_edx 更清晰 |
| **回复信息** | 无独立类 | MessageReplyInfo 独立类 | arise_edx 更清晰 |

---

## 4. 编辑历史对比

### 4.1 Conversations - Edit 列表

```java
// 支持完整编辑历史
protected List<Edit> edits = new ArrayList<>();

public static class Edit {
    private final String editedId;     // 被编辑的消息 ID
    private final long editedAt;       // 编辑时间

    public static List<Edit> fromJson(String edited) {
        // 从 JSON 解析编辑历史
    }
}

// 获取最后编辑时间
public long getEditedAt() {
    if (edits.isEmpty()) return 0;
    return Iterables.getLast(edits).editedAt;
}
```

### 4.2 arise_edx - 简化版本

```dart
class ImMessage {
  final bool isEdited;              // 是否被编辑
  final String? originalMessageId;  // 原始消息 ID
  final DateTime? lastEditedAt;     // 最后编辑时间
}
```

**差异说明**:
- Conversations 保存完整编辑历史链
- arise_edx 只记录是否编辑过和最后编辑时间
- 如需完整历史，可添加 `List<EditRecord>` 字段

---

## 5. 消息状态机对比

### 5.1 Conversations 状态流转

```
创建消息
    ↓
STATUS_UNSEND (待发送)
    ↓
STATUS_WAITING (网络等待)
    ↓
STATUS_SEND (已发送) ←→ STATUS_SEND_FAILED (发送失败)
    ↓
STATUS_SEND_RECEIVED (已送达，对方收到)
    ↓
STATUS_SEND_DISPLAYED (已读，对方阅读)

接收消息:
STATUS_RECEIVED (收到) → read = true (已读)
```

### 5.2 arise_edx 状态流转

```
创建消息
    ↓
MessageStatus.sending (发送中)
    ↓
MessageStatus.sent (已发送) ←→ MessageStatus.failed (失败)
    ↓
MessageStatus.delivered (已送达)
    ↓
MessageStatus.read (已读)

接收消息:
isSentByMe = false → isRead = true (标记已读)
```

---

## 6. 数据库映射对比

### 6.1 Conversations - ContentValues

```java
public ContentValues getContentValues() {
    ContentValues values = new ContentValues();
    values.put(UUID, uuid);
    values.put(CONVERSATION, conversationUuid);
    values.put(COUNTERPART, counterpart.toString());
    values.put(TRUE_COUNTERPART, trueCounterpart != null ? trueCounterpart.toString() : null);
    values.put(BODY, body);
    values.put(TIME_SENT, timeSent);
    values.put(ENCRYPTION, encryption);
    values.put(STATUS, status);
    values.put(TYPE, type);
    values.put(CARBON, carbon ? 1 : 0);
    values.put(REMOTE_MSG_ID, remoteMsgId);
    values.put(RELATIVE_FILE_PATH, relativeFilePath);
    values.put(SERVER_MSG_ID, serverMsgId);
    values.put(FINGERPRINT, axolotlFingerprint);
    values.put(READ, read ? 1 : 0);
    values.put(EDITED, Edit.toJson(edits));
    values.put(OOB, oob ? 1 : 0);
    values.put(ERROR_MESSAGE, errorMessage);
    values.put(READ_BY_MARKERS, ReadByMarker.toJsonString(readByMarkers));
    values.put(MARKABLE, markable ? 1 : 0);
    values.put(DELETED, deleted ? 1 : 0);
    values.put(BODY_LANGUAGE, bodyLanguage);
    values.put(OCCUPANT_ID, occupantId);
    values.put(REACTIONS, Reaction.toString(reactions));
    return values;
}
```

### 6.2 arise_edx - Mapper 分离

```dart
// Domain 层：纯实体，不知道数据库
class ImMessage { ... }

// Data 层：Mapper 处理转换
class MessageMapper {
  static ImMessage fromDatabase(Message dbMessage) {
    return ImMessage(
      id: dbMessage.id,
      fromJid: dbMessage.fromJid,
      toJid: dbMessage.toJid,
      body: dbMessage.body,
      timestamp: DateTime.fromMillisecondsSinceEpoch(dbMessage.timestamp),
      type: dbMessage.type,
      status: MessageStatus.values.byName(dbMessage.status),
      contentType: MessageContentType.values.byName(dbMessage.contentType),
      media: dbMessage.fileUrl != null ? MessageMediaInfo(
        fileUrl: dbMessage.fileUrl,
        // ...
      ) : null,
      // ...
    );
  }

  static MessagesCompanion toDatabase(ImMessage message) {
    return MessagesCompanion(
      id: Value(message.id),
      fromJid: Value(message.fromJid),
      // ...
    );
  }
}
```

---

## 7. 设计模式差异

| 方面 | Conversations | arise_edx |
|------|---------------|-----------|
| **可变性** | 可变对象 | 不可变 + copyWith |
| **层次分离** | 实体含 DB 方法 | Domain/Data 分离 |
| **类型安全** | int 常量 | enum 枚举 |
| **null 安全** | 注解检查 | 语言内置 |
| **调试支持** | toString() | Debuggable mixin |
| **复杂字段** | 内嵌解析 | 独立类拆分 |

---

## 8. 改进建议

### 8.1 添加 occupantId 支持

```dart
class ImMessage {
  // 添加 XEP-0421 支持
  final String? occupantId;

  // 用于 MUC 消息的身份识别
  String get mucIdentifier => occupantId ?? senderNickname ?? fromJid;
}
```

### 8.2 添加消息反应支持

```dart
class MessageReaction {
  final String emoji;
  final String senderJid;
  final DateTime timestamp;
}

class ImMessage {
  // 添加 XEP-0444 支持
  final List<MessageReaction> reactions;

  // 聚合显示
  Map<String, int> get reactionCounts {
    final counts = <String, int>{};
    for (final r in reactions) {
      counts[r.emoji] = (counts[r.emoji] ?? 0) + 1;
    }
    return counts;
  }
}
```

### 8.3 添加编辑历史链

```dart
class EditRecord {
  final String editedMessageId;
  final DateTime editedAt;
  final String? previousBody;
}

class ImMessage {
  // 完整编辑历史
  final List<EditRecord> editHistory;

  bool get isEdited => editHistory.isNotEmpty;
  DateTime? get lastEditedAt => editHistory.lastOrNull?.editedAt;
}
```

---

## 9. 文件索引

| 项目 | 文件 | 职责 |
|------|------|------|
| Conversations | `entities/Message.java` | 消息实体 + DB 映射 |
| Conversations | `entities/Reaction.java` | 消息反应 |
| Conversations | `entities/ReadByMarker.java` | 已读标记 |
| arise_edx | `domain/entities/im_message.dart` | 消息实体（纯 Domain） |
| arise_edx | `domain/entities/message_enums.dart` | 状态/类型枚举 |
| arise_edx | `domain/entities/message_media_info.dart` | 媒体信息 |
| arise_edx | `domain/entities/message_reply_info.dart` | 回复信息 |
| arise_edx | `data/mappers/message_mapper.dart` | 实体-DB 转换 |

---

## 10. 总结

| 维度 | 评估 |
|------|------|
| **Conversations** | 功能完整（加密、反应、RTP），但实体与 DB 耦合 |
| **arise_edx** | Clean Architecture 分离，类型安全，但功能较简化 |
| **arise_edx 优势** | 不可变设计、Mapper 分离、复杂字段独立类 |
| **arise_edx 待改进** | occupantId、消息反应、完整编辑历史 |

**arise_edx 的消息实体采用了更现代化的设计模式（不可变、分离），但功能上较 Conversations 简化。可根据需求逐步添加 occupantId 和消息反应支持。**

---

**最后更新**: 2026-01-01
