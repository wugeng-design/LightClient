# IM v2 实施路线图

> 创建日期: 2025-11-17
> 状态: 待执行
> 目标: 最小化弯路，最大化复用，TDD驱动开发

---

## 1. 核心洞察

### 1.1 复用率分析

**总体复用率：85%**

| 层级 | 文件数 | 可复用 | 复用率 | 说明 |
|------|--------|--------|--------|------|
| Domain Entities | 13 | 13 | ✅ 100% | 直接复制，不改动 |
| Data Models | 3 | 3 | ✅ 100% | 直接复制 |
| Database Tables | 5 | 5 | ✅ 100% | 只需添加索引 |
| UI Widgets | 23 | 22 | ✅ 96% | 除 message_input 外全用 |
| Pages | 17 | 12 | ⚠️ 71% | 4个超大页面需拆分 |
| **Parser Classes** | 7 | 7 | ✅ 100% | 复用现有解析逻辑 |

### 1.2 需要重写的核心类（仅4个）

1. **StanzaParser** (新建) - 统一消息分类入口
2. **MessagePipeline** (新建) - 处理管道
3. **XmppDataSourceSlim** (精简) - 3552行 → ~500行
4. **SplitProviders** (拆分) - 3612行 → 5个 <300行

---

## 2. 依赖关系图

```
                    ┌─────────────┐
                    │  无依赖层   │  ← 最先实现
                    └─────────────┘
                           │
              ┌────────────┼────────────┐
              ▼            ▼            ▼
         JidHelper    IMEvent    PersistenceAction
         (工具类)     (事件)      (持久化动作)
              │            │            │
              └────────────┼────────────┘
                           ▼
                  ┌─────────────────┐
                  │ ParsedXmppStanza │  ← 类型系统
                  └─────────────────┘
                           │
                           ▼
                    ┌─────────────┐
                    │ StanzaParser │  ← 核心风险点
                    └─────────────┘
                           │
              ┌────────────┼────────────┐
              ▼            ▼            ▼
        ChatProcessor ReceiptProcessor ...其他
              │            │            │
              └────────────┼────────────┘
                           ▼
                   ProcessorRegistry
                           │
              ┌────────────┴────────────┐
              ▼                         ▼
       PersistenceQueue             EventBus
       (数据一致性关键)         (事件分发)
              │                         │
              └────────────┬────────────┘
                           ▼
                    MessagePipeline
                    (整合层)
                           │
                           ▼
                 XmppDataSourceSlim
                 (精简数据源)
                           │
                           ▼
                   SplitProviders
                   (拆分Provider)
```

---

## 3. 实施阶段详解

### Phase 0: 环境准备 (0.5天)

**目标**：创建独立工作空间

**步骤**：
```bash
# 1. 创建新分支
git checkout -b feature/im-v2

# 2. 创建新目录结构
mkdir -p lib/features/im_v2/{core,domain,data,presentation}
mkdir -p lib/features/im_v2/domain/{entities,events}
mkdir -p lib/features/im_v2/data/{parsers,processors,pipeline,persistence,datasources}
mkdir -p lib/features/im_v2/presentation/{providers,pages,widgets}
mkdir -p test/features/im_v2/{unit,integration}
```

**检查点0**：
- [ ] 新分支创建成功
- [ ] 目录结构建立
- [ ] 编译通过（无新代码）

---

### Phase 1: 纯函数工具类 (0.5天)

**目标**：最低风险，100%可测试

**文件**：`lib/features/im_v2/core/jid_helper.dart`

```dart
/// JID 处理工具类 (~50行)
class JidHelper {
  /// user@server/resource → user@server
  static String toBareJid(String fullJid) {
    final slashIndex = fullJid.indexOf('/');
    return slashIndex > 0 ? fullJid.substring(0, slashIndex) : fullJid;
  }

  /// user@server/resource → resource
  static String? getResource(String fullJid) {
    final slashIndex = fullJid.indexOf('/');
    return slashIndex > 0 ? fullJid.substring(slashIndex + 1) : null;
  }

  /// 检查是否是 MUC JID (通常包含 @muc. 或 @conference.)
  static bool isMucJid(String jid) {
    final domain = jid.split('@').last.split('/').first;
    return domain.contains('muc.') || domain.contains('conference.');
  }

  /// 计算会话JID
  /// - 单聊: 对方的 bareJid
  /// - 群聊: 群组的 bareJid
  static String computeConversationJid({
    required String fromJid,
    required String toJid,
    required bool isSentByMe,
    required bool isGroupChat,
  }) {
    if (isGroupChat) {
      return toBareJid(isSentByMe ? toJid : fromJid);
    } else {
      return toBareJid(isSentByMe ? toJid : fromJid);
    }
  }
}
```

**测试用例**：`test/features/im_v2/unit/jid_helper_test.dart`

```dart
void main() {
  group('JidHelper', () {
    group('toBareJid', () {
      test('removes resource from full JID', () {
        expect(JidHelper.toBareJid('user@server/phone'), 'user@server');
      });

      test('returns bare JID unchanged', () {
        expect(JidHelper.toBareJid('user@server'), 'user@server');
      });

      test('handles multiple slashes', () {
        expect(JidHelper.toBareJid('user@server/resource/extra'), 'user@server');
      });
    });

    group('getResource', () {
      test('extracts resource', () {
        expect(JidHelper.getResource('user@server/phone'), 'phone');
      });

      test('returns null for bare JID', () {
        expect(JidHelper.getResource('user@server'), null);
      });
    });

    group('isMucJid', () {
      test('identifies MUC JID', () {
        expect(JidHelper.isMucJid('room@muc.server/nick'), true);
        expect(JidHelper.isMucJid('room@conference.server'), true);
      });

      test('rejects non-MUC JID', () {
        expect(JidHelper.isMucJid('user@server'), false);
      });
    });

    group('computeConversationJid', () {
      test('for direct chat - I send', () {
        final result = JidHelper.computeConversationJid(
          fromJid: 'me@server/phone',
          toJid: 'friend@server/desktop',
          isSentByMe: true,
          isGroupChat: false,
        );
        expect(result, 'friend@server');
      });

      test('for direct chat - I receive', () {
        final result = JidHelper.computeConversationJid(
          fromJid: 'friend@server/desktop',
          toJid: 'me@server/phone',
          isSentByMe: false,
          isGroupChat: false,
        );
        expect(result, 'friend@server');
      });

      test('for group chat', () {
        final result = JidHelper.computeConversationJid(
          fromJid: 'room@muc.server/nick',
          toJid: 'me@server',
          isSentByMe: false,
          isGroupChat: true,
        );
        expect(result, 'room@muc.server');
      });
    });
  });
}
```

**检查点1**：
- [ ] JidHelper 实现完成
- [ ] 测试覆盖率 100%
- [ ] 所有测试通过

---

### Phase 2: 类型定义 (1天)

**目标**：定义核心数据结构

#### 2.1 IMEvent 领域事件

**文件**：`lib/features/im_v2/domain/events/im_event.dart`

```dart
/// 领域事件基类 (~80行)
sealed class IMEvent {
  DateTime get timestamp;
}

/// 新消息接收
class MessageReceived extends IMEvent {
  final ImMessage message;
  MessageReceived(this.message);

  @override
  DateTime get timestamp => message.timestamp;
}

/// 消息状态更新
class MessageStatusUpdated extends IMEvent {
  final String messageId;
  final MessageStatus newStatus;
  final DateTime _timestamp;

  MessageStatusUpdated(this.messageId, this.newStatus)
      : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;
}

/// 会话更新
class ConversationUpdated extends IMEvent {
  final String conversationJid;
  final String? lastMessagePreview;
  final int? unreadDelta;
  final DateTime _timestamp;

  ConversationUpdated(this.conversationJid, {this.lastMessagePreview, this.unreadDelta})
      : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;
}

/// 聊天状态变化
class ChatStateChanged extends IMEvent {
  final String jid;
  final ChatState state;
  final DateTime _timestamp;

  ChatStateChanged(this.jid, this.state)
      : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;
}

/// 在线状态变化
class PresenceChanged extends IMEvent {
  final String jid;
  final ImPresence presence;
  final DateTime _timestamp;

  PresenceChanged(this.jid, this.presence)
      : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;
}

/// 消息编辑
class MessageEdited extends IMEvent {
  final String originalMessageId;
  final String newBody;
  final DateTime _timestamp;

  MessageEdited(this.originalMessageId, this.newBody)
      : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;
}

/// 消息撤回
class MessageRetracted extends IMEvent {
  final String messageId;
  final DateTime _timestamp;

  MessageRetracted(this.messageId)
      : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;
}
```

#### 2.2 PersistenceAction 持久化动作

**文件**：`lib/features/im_v2/data/persistence/persistence_action.dart`

```dart
/// 持久化动作 (~60行)
sealed class PersistenceAction {}

/// 保存消息
class SaveMessage extends PersistenceAction {
  final ImMessage message;
  SaveMessage(this.message);
}

/// 更新会话
class UpdateConversation extends PersistenceAction {
  final String conversationJid;
  final String lastMessagePreview;
  final DateTime lastActivityTime;
  UpdateConversation(this.conversationJid, this.lastMessagePreview, this.lastActivityTime);
}

/// 增加未读数
class IncrementUnread extends PersistenceAction {
  final String conversationJid;
  final int delta;
  IncrementUnread(this.conversationJid, {this.delta = 1});
}

/// 更新消息状态
class UpdateMessageStatus extends PersistenceAction {
  final String messageId;
  final MessageStatus newStatus;
  UpdateMessageStatus(this.messageId, this.newStatus);
}

/// 标记消息已编辑
class MarkMessageEdited extends PersistenceAction {
  final String messageId;
  final String newBody;
  final DateTime editTime;
  MarkMessageEdited(this.messageId, this.newBody, this.editTime);
}

/// 标记消息已撤回
class MarkMessageRetracted extends PersistenceAction {
  final String messageId;
  MarkMessageRetracted(this.messageId);
}

/// 批量插入消息 (MAM)
class BatchInsertMessages extends PersistenceAction {
  final List<ImMessage> messages;
  BatchInsertMessages(this.messages);
}
```

#### 2.3 ParsedXmppStanza 解析后的stanza

**文件**：`lib/features/im_v2/domain/entities/parsed_stanza.dart`

```dart
/// 消息分类枚举 (复用现有)
enum XmppMessageCategory {
  chat,           // 普通聊天消息
  receipt,        // 消息回执
  correction,     // 编辑/撤回
  error,          // 错误消息
  chatState,      // 聊天状态
  groupInvitation,// 群组邀请
  carbon,         // Carbon 转发
  mamResult,      // MAM 历史
  presence,       // 在线状态
  headline,       // 服务器公告
  unknown,        // 未知类型
}

/// 解析后的 Stanza 基类 (~150行)
sealed class ParsedXmppStanza {
  XmppMessageCategory get category;
  DateTime get timestamp;
  String? get rawXml;
}

/// 聊天消息
final class ChatMessageStanza extends ParsedXmppStanza {
  @override
  XmppMessageCategory get category => XmppMessageCategory.chat;

  final String id;
  final String fromJid;       // fullJid
  final String toJid;         // fullJid
  final String conversationJid; // bareJid (计算后)
  final String body;
  final bool isGroupChat;
  final bool isSentByMe;
  final String? senderNickname;
  final MessageContentType contentType;
  final FileInfo? fileInfo;
  final ReplyInfo? replyInfo;
  @override
  final DateTime timestamp;
  @override
  final String? rawXml;

  ChatMessageStanza({
    required this.id,
    required this.fromJid,
    required this.toJid,
    required this.conversationJid,
    required this.body,
    required this.isGroupChat,
    required this.isSentByMe,
    this.senderNickname,
    required this.contentType,
    this.fileInfo,
    this.replyInfo,
    required this.timestamp,
    this.rawXml,
  });

  /// 转换为 ImMessage entity (复用现有)
  ImMessage toImMessage() {
    return ImMessage(
      id: id,
      conversationJid: conversationJid,
      fromJid: fromJid,
      toJid: toJid,
      body: body,
      timestamp: timestamp,
      type: isGroupChat ? MessageType.groupchat : MessageType.direct,
      status: isSentByMe ? MessageStatus.sent : MessageStatus.received,
      contentType: contentType,
      // ... 其他字段
    );
  }
}

/// 回执消息
final class ReceiptStanza extends ParsedXmppStanza {
  @override
  XmppMessageCategory get category => XmppMessageCategory.receipt;

  final String referenceMessageId;
  final ReceiptType receiptType;
  final String fromJid;
  @override
  final DateTime timestamp;
  @override
  final String? rawXml;

  ReceiptStanza({
    required this.referenceMessageId,
    required this.receiptType,
    required this.fromJid,
    required this.timestamp,
    this.rawXml,
  });
}

/// 编辑/撤回消息
final class CorrectionStanza extends ParsedXmppStanza {
  @override
  XmppMessageCategory get category => XmppMessageCategory.correction;

  final String originalMessageId;
  final CorrectionType correctionType; // edit or retract
  final String? newBody;
  @override
  final DateTime timestamp;
  @override
  final String? rawXml;

  CorrectionStanza({
    required this.originalMessageId,
    required this.correctionType,
    this.newBody,
    required this.timestamp,
    this.rawXml,
  });
}

/// 聊天状态
final class ChatStateStanza extends ParsedXmppStanza {
  @override
  XmppMessageCategory get category => XmppMessageCategory.chatState;

  final String jid;
  final ChatState state;
  @override
  final DateTime timestamp;
  @override
  final String? rawXml;

  ChatStateStanza({
    required this.jid,
    required this.state,
    required this.timestamp,
    this.rawXml,
  });
}

/// Carbon 转发
final class CarbonStanza extends ParsedXmppStanza {
  @override
  XmppMessageCategory get category => XmppMessageCategory.carbon;

  final CarbonType carbonType; // sent or received
  final Message forwardedMessage; // 原始 whixp Message
  @override
  final DateTime timestamp;
  @override
  final String? rawXml;

  CarbonStanza({
    required this.carbonType,
    required this.forwardedMessage,
    required this.timestamp,
    this.rawXml,
  });
}

/// MAM 历史结果
final class MamResultStanza extends ParsedXmppStanza {
  @override
  XmppMessageCategory get category => XmppMessageCategory.mamResult;

  final Message forwardedMessage;
  final String? archiveId;
  @override
  final DateTime timestamp;
  @override
  final String? rawXml;

  MamResultStanza({
    required this.forwardedMessage,
    this.archiveId,
    required this.timestamp,
    this.rawXml,
  });
}

/// 错误消息
final class ErrorStanza extends ParsedXmppStanza {
  @override
  XmppMessageCategory get category => XmppMessageCategory.error;

  final String? referenceMessageId;
  final MessageError error;
  @override
  final DateTime timestamp;
  @override
  final String? rawXml;

  ErrorStanza({
    this.referenceMessageId,
    required this.error,
    required this.timestamp,
    this.rawXml,
  });
}

/// 未知消息
final class UnknownStanza extends ParsedXmppStanza {
  @override
  XmppMessageCategory get category => XmppMessageCategory.unknown;

  @override
  final DateTime timestamp;
  @override
  final String? rawXml;

  UnknownStanza({required this.timestamp, this.rawXml});
}
```

**检查点2**：
- [ ] 所有类型定义完成
- [ ] 类型可正确实例化
- [ ] 无编译错误

---

### Phase 3: StanzaParser (2天) ⭐ 核心风险点

**目标**：复用现有Parser，统一分类入口

**文件**：`lib/features/im_v2/data/parsers/stanza_parser.dart`

```dart
/// 统一 Stanza 解析器 (~200行)
class StanzaParser {
  final String myJid;

  StanzaParser({required this.myJid});

  /// 解析 whixp Message 为 ParsedXmppStanza
  ParsedXmppStanza parse(Message message) {
    try {
      // 按优先级检查消息类型

      // 1. Carbon 转发 (最高优先级)
      final carbonsSent = message.get<CarbonsSent>();
      if (carbonsSent.isNotEmpty) {
        return _parseCarbonSent(carbonsSent.first);
      }

      final carbonsReceived = message.get<CarbonsReceived>();
      if (carbonsReceived.isNotEmpty) {
        return _parseCarbonReceived(carbonsReceived.first);
      }

      // 2. MAM 历史结果
      final mamResults = message.get<MAMResult>();
      if (mamResults.isNotEmpty) {
        return _parseMamResult(mamResults.first);
      }

      // 3. 错误消息
      if (message.type == 'error') {
        return _parseError(message);
      }

      // 4. 回执消息 (复用现有 ReceiptParser)
      final receipt = ReceiptParser.parse(message);
      if (receipt != null) {
        return _parseReceipt(receipt, message);
      }

      // 5. 编辑/撤回 (复用现有 CorrectionParser)
      final correction = CorrectionParser.parse(message);
      if (correction != null) {
        return _parseCorrection(correction, message);
      }

      // 6. 聊天状态 (复用现有 ChatStateParser)
      final chatState = ChatStateParser.parse(message);
      if (chatState != null && (message.body?.isEmpty ?? true)) {
        return _parseChatState(chatState, message);
      }

      // 7. 普通聊天消息
      if (message.body?.isNotEmpty ?? false) {
        return _parseChatMessage(message);
      }

      // 8. 未知消息
      return UnknownStanza(
        timestamp: DateTime.now(),
        rawXml: message.toXMLString(),
      );
    } catch (e) {
      // 解析失败，返回未知类型
      return UnknownStanza(
        timestamp: DateTime.now(),
        rawXml: message.toXMLString(),
      );
    }
  }

  ChatMessageStanza _parseChatMessage(Message message) {
    final fromJid = message.from?.toString() ?? '';
    final toJid = message.to?.toString() ?? '';
    final isGroupChat = message.type == 'groupchat';
    final isSentByMe = JidHelper.toBareJid(fromJid) == JidHelper.toBareJid(myJid);

    final conversationJid = JidHelper.computeConversationJid(
      fromJid: fromJid,
      toJid: toJid,
      isSentByMe: isSentByMe,
      isGroupChat: isGroupChat,
    );

    // 获取时间戳 (Delayed Delivery)
    final delays = message.get<DelayStanza>();
    final timestamp = delays.isNotEmpty
        ? delays.first.timestamp ?? DateTime.now()
        : DateTime.now();

    // 解析文件类型 (复用现有 FileMessageParser)
    final contentType = FileMessageParser.detectContentType(message.body ?? '');
    final fileInfo = FileMessageParser.parseFileInfo(message.body ?? '');

    // 解析回复信息
    final replyInfo = _parseReplyInfo(message);

    return ChatMessageStanza(
      id: message.id ?? _generateMessageId(),
      fromJid: fromJid,
      toJid: toJid,
      conversationJid: conversationJid,
      body: message.body ?? '',
      isGroupChat: isGroupChat,
      isSentByMe: isSentByMe,
      senderNickname: isGroupChat ? JidHelper.getResource(fromJid) : null,
      contentType: contentType,
      fileInfo: fileInfo,
      replyInfo: replyInfo,
      timestamp: timestamp,
      rawXml: message.toXMLString(),
    );
  }

  ReceiptStanza _parseReceipt(MessageReceipt receipt, Message message) {
    final delays = message.get<DelayStanza>();
    final timestamp = delays.isNotEmpty
        ? delays.first.timestamp ?? DateTime.now()
        : DateTime.now();

    return ReceiptStanza(
      referenceMessageId: receipt.referenceId,
      receiptType: receipt.type,
      fromJid: message.from?.toString() ?? '',
      timestamp: timestamp,
      rawXml: message.toXMLString(),
    );
  }

  CorrectionStanza _parseCorrection(MessageCorrection correction, Message message) {
    return CorrectionStanza(
      originalMessageId: correction.originalMessageId,
      correctionType: correction.type,
      newBody: correction.type == CorrectionType.edit ? message.body : null,
      timestamp: DateTime.now(),
      rawXml: message.toXMLString(),
    );
  }

  ChatStateStanza _parseChatState(ChatStateEvent chatState, Message message) {
    return ChatStateStanza(
      jid: message.from?.toString() ?? '',
      state: chatState.state,
      timestamp: DateTime.now(),
      rawXml: message.toXMLString(),
    );
  }

  CarbonStanza _parseCarbonSent(CarbonsSent carbon) {
    return CarbonStanza(
      carbonType: CarbonType.sent,
      forwardedMessage: carbon.forwarded.message,
      timestamp: carbon.forwarded.delay?.timestamp ?? DateTime.now(),
      rawXml: null,
    );
  }

  CarbonStanza _parseCarbonReceived(CarbonsReceived carbon) {
    return CarbonStanza(
      carbonType: CarbonType.received,
      forwardedMessage: carbon.forwarded.message,
      timestamp: carbon.forwarded.delay?.timestamp ?? DateTime.now(),
      rawXml: null,
    );
  }

  MamResultStanza _parseMamResult(MAMResult mam) {
    return MamResultStanza(
      forwardedMessage: mam.forwarded.message,
      archiveId: mam.id,
      timestamp: mam.forwarded.delay?.timestamp ?? DateTime.now(),
      rawXml: null,
    );
  }

  ErrorStanza _parseError(Message message) {
    final error = ErrorParser.parse(message);
    return ErrorStanza(
      referenceMessageId: message.id,
      error: error ?? MessageError.unknown(),
      timestamp: DateTime.now(),
      rawXml: message.toXMLString(),
    );
  }

  ReplyInfo? _parseReplyInfo(Message message) {
    // 解析回复信息 (XEP-0461)
    // 复用现有逻辑
    return null; // TODO: 实现
  }

  String _generateMessageId() {
    return 'msg_${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(10000)}';
  }
}
```

**测试策略**：`test/features/im_v2/unit/stanza_parser_test.dart`

```dart
void main() {
  late StanzaParser parser;

  setUp(() {
    parser = StanzaParser(myJid: 'me@server');
  });

  group('StanzaParser', () {
    group('Chat Messages', () {
      test('parses direct chat message', () {
        final message = MockMessage()
          ..when(id).thenReturn('msg1')
          ..when(from).thenReturn(JabberID.parse('alice@server/phone'))
          ..when(to).thenReturn(JabberID.parse('me@server/desktop'))
          ..when(body).thenReturn('Hello')
          ..when(type).thenReturn('chat');

        final result = parser.parse(message);
        expect(result, isA<ChatMessageStanza>());
        final chat = result as ChatMessageStanza;
        expect(chat.body, 'Hello');
        expect(chat.isSentByMe, false);
        expect(chat.conversationJid, 'alice@server');
      });

      test('parses group chat message', () {
        final message = MockMessage()
          ..when(type).thenReturn('groupchat')
          ..when(from).thenReturn(JabberID.parse('room@muc.server/alice'))
          ..when(body).thenReturn('Hi group');

        final result = parser.parse(message);
        expect(result, isA<ChatMessageStanza>());
        final chat = result as ChatMessageStanza;
        expect(chat.isGroupChat, true);
        expect(chat.senderNickname, 'alice');
        expect(chat.conversationJid, 'room@muc.server');
      });

      test('parses file message', () {
        final message = MockMessage()
          ..when(body).thenReturn('https://server/file.jpg');

        final result = parser.parse(message);
        expect(result, isA<ChatMessageStanza>());
        final chat = result as ChatMessageStanza;
        expect(chat.contentType, MessageContentType.image);
      });
    });

    group('Receipt Messages', () {
      test('parses delivery receipt', () {
        // Mock ReceiptParser.parse 返回 receipt
        final result = parser.parse(mockReceiptMessage);
        expect(result, isA<ReceiptStanza>());
      });
    });

    group('Carbon Messages', () {
      test('parses Carbon sent', () {
        final message = MockMessage()
          ..when(get<CarbonsSent>()).thenReturn([mockCarbonSent]);

        final result = parser.parse(message);
        expect(result, isA<CarbonStanza>());
        expect((result as CarbonStanza).carbonType, CarbonType.sent);
      });
    });

    group('MAM Results', () {
      test('parses MAM result', () {
        final message = MockMessage()
          ..when(get<MAMResult>()).thenReturn([mockMamResult]);

        final result = parser.parse(message);
        expect(result, isA<MamResultStanza>());
      });
    });

    group('Error Handling', () {
      test('returns UnknownStanza for invalid message', () {
        final message = MockMessage()
          ..when(body).thenReturn(null);

        final result = parser.parse(message);
        expect(result, isA<UnknownStanza>());
      });
    });
  });
}
```

**检查点3**：
- [ ] 11种消息类型都有对应解析逻辑
- [ ] 每种类型至少3个测试用例
- [ ] 测试覆盖率 > 90%
- [ ] 优先级顺序正确（Carbon > MAM > Error > Receipt > ...）

---

### Phase 4: Processor 实现 (2天)

**目标**：每种消息类型一个处理器

#### 4.1 处理器接口

**文件**：`lib/features/im_v2/domain/processors/message_processor.dart`

```dart
/// 处理结果
class ProcessingResult {
  final bool success;
  final List<IMEvent> events;
  final List<PersistenceAction> persistenceActions;
  final String? errorMessage;

  ProcessingResult({
    required this.success,
    this.events = const [],
    this.persistenceActions = const [],
    this.errorMessage,
  });

  factory ProcessingResult.success({
    List<IMEvent> events = const [],
    List<PersistenceAction> actions = const [],
  }) {
    return ProcessingResult(
      success: true,
      events: events,
      persistenceActions: actions,
    );
  }

  factory ProcessingResult.failure(String error) {
    return ProcessingResult(success: false, errorMessage: error);
  }
}

/// 处理器接口
abstract class MessageProcessor {
  XmppMessageCategory get supportedCategory;
  Future<ProcessingResult> process(ParsedXmppStanza stanza);
}
```

#### 4.2 具体处理器（按复杂度递增实现）

**1. ChatStateProcessor** (最简单)

```dart
// lib/features/im_v2/data/processors/chat_state_processor.dart (~30行)
class ChatStateProcessor implements MessageProcessor {
  @override
  XmppMessageCategory get supportedCategory => XmppMessageCategory.chatState;

  @override
  Future<ProcessingResult> process(ParsedXmppStanza stanza) async {
    final s = stanza as ChatStateStanza;
    return ProcessingResult.success(
      events: [ChatStateChanged(s.jid, s.state)],
      // 聊天状态不持久化
    );
  }
}
```

**2. ReceiptProcessor**

```dart
// lib/features/im_v2/data/processors/receipt_processor.dart (~50行)
class ReceiptProcessor implements MessageProcessor {
  @override
  XmppMessageCategory get supportedCategory => XmppMessageCategory.receipt;

  @override
  Future<ProcessingResult> process(ParsedXmppStanza stanza) async {
    final s = stanza as ReceiptStanza;

    final newStatus = switch (s.receiptType) {
      ReceiptType.received => MessageStatus.delivered,
      ReceiptType.displayed => MessageStatus.read,
      _ => MessageStatus.sent,
    };

    return ProcessingResult.success(
      events: [MessageStatusUpdated(s.referenceMessageId, newStatus)],
      actions: [UpdateMessageStatus(s.referenceMessageId, newStatus)],
    );
  }
}
```

**3. ChatMessageProcessor**

```dart
// lib/features/im_v2/data/processors/chat_message_processor.dart (~100行)
class ChatMessageProcessor implements MessageProcessor {
  @override
  XmppMessageCategory get supportedCategory => XmppMessageCategory.chat;

  @override
  Future<ProcessingResult> process(ParsedXmppStanza stanza) async {
    final s = stanza as ChatMessageStanza;
    final message = s.toImMessage();

    final events = <IMEvent>[
      MessageReceived(message),
      ConversationUpdated(
        s.conversationJid,
        lastMessagePreview: _truncate(s.body, 50),
        unreadDelta: s.isSentByMe ? 0 : 1,
      ),
    ];

    final actions = <PersistenceAction>[
      SaveMessage(message),
      UpdateConversation(s.conversationJid, _truncate(s.body, 50), s.timestamp),
      if (!s.isSentByMe) IncrementUnread(s.conversationJid),
    ];

    return ProcessingResult.success(events: events, actions: actions);
  }

  String _truncate(String text, int maxLength) {
    return text.length > maxLength ? '${text.substring(0, maxLength)}...' : text;
  }
}
```

**4. CorrectionProcessor**

```dart
// lib/features/im_v2/data/processors/correction_processor.dart (~80行)
class CorrectionProcessor implements MessageProcessor {
  @override
  XmppMessageCategory get supportedCategory => XmppMessageCategory.correction;

  @override
  Future<ProcessingResult> process(ParsedXmppStanza stanza) async {
    final s = stanza as CorrectionStanza;

    if (s.correctionType == CorrectionType.edit) {
      return ProcessingResult.success(
        events: [MessageEdited(s.originalMessageId, s.newBody!)],
        actions: [MarkMessageEdited(s.originalMessageId, s.newBody!, DateTime.now())],
      );
    } else {
      return ProcessingResult.success(
        events: [MessageRetracted(s.originalMessageId)],
        actions: [MarkMessageRetracted(s.originalMessageId)],
      );
    }
  }
}
```

**5. CarbonProcessor** (复杂，递归解析)

```dart
// lib/features/im_v2/data/processors/carbon_processor.dart (~120行)
class CarbonProcessor implements MessageProcessor {
  final StanzaParser _parser;
  final ProcessorRegistry _registry;

  CarbonProcessor(this._parser, this._registry);

  @override
  XmppMessageCategory get supportedCategory => XmppMessageCategory.carbon;

  @override
  Future<ProcessingResult> process(ParsedXmppStanza stanza) async {
    final s = stanza as CarbonStanza;

    // 递归解析转发的消息
    final innerStanza = _parser.parse(s.forwardedMessage);

    // 标记为自己发送（Carbon sent）
    if (s.carbonType == CarbonType.sent && innerStanza is ChatMessageStanza) {
      // 修改 isSentByMe 为 true
      final correctedStanza = innerStanza.copyWith(isSentByMe: true);
      return _registry.process(correctedStanza);
    }

    return _registry.process(innerStanza);
  }
}
```

**6. MamResultProcessor** (复杂，批量去重)

```dart
// lib/features/im_v2/data/processors/mam_result_processor.dart (~150行)
class MamResultProcessor implements MessageProcessor {
  final StanzaParser _parser;

  MamResultProcessor(this._parser);

  @override
  XmppMessageCategory get supportedCategory => XmppMessageCategory.mamResult;

  @override
  Future<ProcessingResult> process(ParsedXmppStanza stanza) async {
    final s = stanza as MamResultStanza;

    // 解析转发的历史消息
    final innerStanza = _parser.parse(s.forwardedMessage);

    if (innerStanza is ChatMessageStanza) {
      // 设置 archiveId 用于去重
      final message = innerStanza.toImMessage().copyWith(archiveId: s.archiveId);

      return ProcessingResult.success(
        events: [], // MAM 消息不触发实时事件
        actions: [SaveMessage(message)], // 幂等插入
      );
    }

    return ProcessingResult.failure('Invalid MAM result');
  }
}
```

**检查点4**：
- [ ] 6个处理器全部实现
- [ ] 每个处理器独立测试
- [ ] 不依赖数据库（纯逻辑）

---

### Phase 5: ProcessorRegistry (0.5天)

**文件**：`lib/features/im_v2/data/processors/processor_registry.dart`

```dart
/// 处理器注册表 (~60行)
class ProcessorRegistry {
  final Map<XmppMessageCategory, MessageProcessor> _processors = {};
  final MessageProcessor _unknownProcessor = UnknownProcessor();

  void register(MessageProcessor processor) {
    _processors[processor.supportedCategory] = processor;
  }

  Future<ProcessingResult> process(ParsedXmppStanza stanza) async {
    final processor = _processors[stanza.category] ?? _unknownProcessor;
    return processor.process(stanza);
  }

  bool hasProcessor(XmppMessageCategory category) {
    return _processors.containsKey(category);
  }
}

/// 未知消息处理器
class UnknownProcessor implements MessageProcessor {
  @override
  XmppMessageCategory get supportedCategory => XmppMessageCategory.unknown;

  @override
  Future<ProcessingResult> process(ParsedXmppStanza stanza) async {
    // 记录日志但不处理
    return ProcessingResult.success();
  }
}
```

**检查点5**：
- [ ] 所有消息类型都有对应处理器
- [ ] 路由正确

---

### Phase 6: PersistenceQueue (1天) ⭐ 数据一致性关键

**文件**：`lib/features/im_v2/data/persistence/persistence_queue.dart`

```dart
/// 持久化队列 (~150行)
class PersistenceQueue {
  final AppDatabase _db;
  final Queue<PersistenceAction> _queue = Queue();
  bool _isProcessing = false;

  PersistenceQueue(this._db);

  void enqueue(List<PersistenceAction> actions) {
    _queue.addAll(actions);
    _processQueue();
  }

  Future<void> _processQueue() async {
    if (_isProcessing || _queue.isEmpty) return;
    _isProcessing = true;

    try {
      await _db.transaction(() async {
        while (_queue.isNotEmpty) {
          final action = _queue.removeFirst();
          await _executeAction(action);
        }
      });
    } catch (e) {
      // 事务失败，记录错误
      debugPrint('PersistenceQueue error: $e');
    } finally {
      _isProcessing = false;
    }
  }

  Future<void> _executeAction(PersistenceAction action) async {
    switch (action) {
      case SaveMessage(:final message):
        await _saveMessage(message);
      case UpdateConversation(:final conversationJid, :final lastMessagePreview, :final lastActivityTime):
        await _updateConversation(conversationJid, lastMessagePreview, lastActivityTime);
      case IncrementUnread(:final conversationJid, :final delta):
        await _incrementUnread(conversationJid, delta);
      case UpdateMessageStatus(:final messageId, :final newStatus):
        await _updateMessageStatus(messageId, newStatus);
      case MarkMessageEdited(:final messageId, :final newBody, :final editTime):
        await _markEdited(messageId, newBody, editTime);
      case MarkMessageRetracted(:final messageId):
        await _markRetracted(messageId);
      case BatchInsertMessages(:final messages):
        await _batchInsert(messages);
    }
  }

  Future<void> _saveMessage(ImMessage message) async {
    // 幂等插入：先检查是否存在
    final existing = await _db.messagesDao.getById(message.id);
    if (existing == null) {
      await _db.messagesDao.insert(message.toCompanion());
    }
  }

  Future<void> _updateConversation(String jid, String preview, DateTime time) async {
    await _db.conversationsDao.updateLastMessage(jid, preview, time);
  }

  Future<void> _incrementUnread(String jid, int delta) async {
    await _db.conversationsDao.incrementUnread(jid, delta);
  }

  Future<void> _updateMessageStatus(String id, MessageStatus status) async {
    await _db.messagesDao.updateStatus(id, status);
  }

  Future<void> _markEdited(String id, String body, DateTime time) async {
    await _db.messagesDao.markEdited(id, body, time);
  }

  Future<void> _markRetracted(String id) async {
    await _db.messagesDao.markRetracted(id);
  }

  Future<void> _batchInsert(List<ImMessage> messages) async {
    for (final msg in messages) {
      await _saveMessage(msg);
    }
  }

  Future<void> flush() async {
    while (_queue.isNotEmpty || _isProcessing) {
      await Future.delayed(const Duration(milliseconds: 10));
    }
  }
}
```

**测试**：使用内存数据库

```dart
test('transaction rollback on error', () async {
  final db = AppDatabase.inMemory();
  final queue = PersistenceQueue(db);

  // 插入一个正常消息，一个会导致错误的消息
  queue.enqueue([
    SaveMessage(validMessage),
    SaveMessage(invalidMessage), // 会失败
  ]);

  await queue.flush();

  // 事务回滚，所有操作都不应该生效
  expect(await db.messagesDao.count(), equals(0));
});
```

**检查点6**：
- [ ] 事务正确（全部成功或全部失败）
- [ ] 幂等性保证（重复消息不重复插入）
- [ ] 错误处理（失败不影响后续消息）

---

### Phase 7: EventBus (0.5天)

**文件**：`lib/features/im_v2/core/event_bus.dart`

```dart
/// 统一事件总线 (~40行)
class EventBus {
  final _controller = StreamController<IMEvent>.broadcast();

  Stream<IMEvent> get stream => _controller.stream;

  Stream<T> on<T extends IMEvent>() => stream.whereType<T>();

  void emit(IMEvent event) => _controller.add(event);

  void dispose() => _controller.close();
}
```

**检查点7**：
- [ ] 事件正确分发
- [ ] 类型过滤工作
- [ ] 无内存泄漏

---

### Phase 8: MessagePipeline 集成 (1天) ⭐ 整合点

**文件**：`lib/features/im_v2/data/pipeline/message_pipeline.dart`

```dart
/// 消息处理管道 (~120行)
class MessagePipeline {
  final StanzaParser _parser;
  final ProcessorRegistry _registry;
  final PersistenceQueue _persistenceQueue;
  final EventBus _eventBus;

  final _stanzaController = StreamController<Message>.broadcast();
  StreamSubscription? _subscription;

  MessagePipeline({
    required StanzaParser parser,
    required ProcessorRegistry registry,
    required PersistenceQueue persistenceQueue,
    required EventBus eventBus,
  })  : _parser = parser,
        _registry = registry,
        _persistenceQueue = persistenceQueue,
        _eventBus = eventBus;

  void initialize() {
    _subscription = _stanzaController.stream
        .map(_parseStanza)
        .asyncMap(_processStanza)
        .listen(_handleResult);
  }

  ParsedXmppStanza _parseStanza(Message message) {
    try {
      return _parser.parse(message);
    } catch (e) {
      debugPrint('Parse error: $e');
      return UnknownStanza(timestamp: DateTime.now(), rawXml: message.toXMLString());
    }
  }

  Future<ProcessingResult> _processStanza(ParsedXmppStanza stanza) async {
    try {
      return await _registry.process(stanza);
    } catch (e) {
      debugPrint('Process error: $e');
      return ProcessingResult.failure(e.toString());
    }
  }

  void _handleResult(ProcessingResult result) {
    if (result.success) {
      _persistenceQueue.enqueue(result.persistenceActions);
      for (final event in result.events) {
        _eventBus.emit(event);
      }
    } else {
      debugPrint('Processing failed: ${result.errorMessage}');
    }
  }

  void ingest(Message message) {
    _stanzaController.add(message);
  }

  void dispose() {
    _subscription?.cancel();
    _stanzaController.close();
  }
}
```

**集成测试**：

```dart
test('end-to-end message processing', () async {
  final db = AppDatabase.inMemory();
  final eventBus = EventBus();
  final parser = StanzaParser(myJid: 'me@server');
  final queue = PersistenceQueue(db);
  final registry = ProcessorRegistry()
    ..register(ChatMessageProcessor())
    ..register(ReceiptProcessor())
    ..register(ChatStateProcessor());

  final pipeline = MessagePipeline(
    parser: parser,
    registry: registry,
    persistenceQueue: queue,
    eventBus: eventBus,
  );

  pipeline.initialize();

  // 发送一条消息
  final mockMessage = createMockChatMessage();
  pipeline.ingest(mockMessage);

  // 等待处理完成
  await Future.delayed(Duration(milliseconds: 100));

  // 验证数据库写入
  expect(await db.messagesDao.count(), equals(1));

  // 验证事件发送
  await expectLater(
    eventBus.on<MessageReceived>(),
    emits(isA<MessageReceived>()),
  );
});
```

**检查点8**：
- [ ] 完整流程跑通
- [ ] 错误处理正确
- [ ] 性能可接受

---

### Phase 9: XmppDataSourceSlim (1天)

**文件**：`lib/features/im_v2/data/datasources/xmpp_datasource_slim.dart`

```dart
/// 精简版 XMPP 数据源 (~500行)
class XmppDataSourceSlim {
  final Whixp _whixp;
  final MessagePipeline _pipeline;

  XmppDataSourceSlim(this._whixp, this._pipeline);

  void initialize() {
    // 只监听3个核心事件
    _whixp.addEventHandler<Message>('message', _handleMessage);
    _whixp.addEventHandler<Presence>('presence', _handlePresence);
    _whixp.addEventHandler<IQ>('iq', _handleIQ);
  }

  void _handleMessage(Message? message) {
    if (message == null) return;
    _pipeline.ingest(message);
  }

  void _handlePresence(Presence? presence) {
    // 处理在线状态
  }

  void _handleIQ(IQ? iq) {
    // 处理 IQ 查询
  }

  // 发送消息的方法（复用现有逻辑）
  Future<ImMessage> sendMessage({
    required String to,
    required String body,
    MessageType type = MessageType.direct,
    ReplyInfo? replyTo,
  }) async {
    // 复用现有发送逻辑
  }

  // ... 其他必要方法
}
```

**检查点9**：
- [ ] 连接成功
- [ ] 消息收发正常
- [ ] 代码行数 < 800

---

### Phase 10: 拆分 Provider (2天)

**目标**：按职责拆分，每个 < 300 行

#### 10.1 ConnectionProvider

```dart
// lib/features/im_v2/presentation/providers/connection_provider.dart (~150行)
class ConnectionProvider extends StateNotifier<ConnectionState> {
  final XmppDataSourceSlim _dataSource;

  ConnectionProvider(this._dataSource) : super(ConnectionState.disconnected);

  Future<void> connect(String jid, String password) async {
    state = ConnectionState.connecting;
    try {
      await _dataSource.connect(jid, password);
      state = ConnectionState.connected;
    } catch (e) {
      state = ConnectionState.error(e.toString());
    }
  }

  void disconnect() {
    _dataSource.disconnect();
    state = ConnectionState.disconnected;
  }
}
```

#### 10.2 ConversationListProvider (Database-driven)

```dart
// lib/features/im_v2/presentation/providers/conversation_list_provider.dart (~200行)
class ConversationListProvider extends StateNotifier<AsyncValue<List<Conversation>>> {
  final AppDatabase _db;
  StreamSubscription? _subscription;

  ConversationListProvider(this._db) : super(const AsyncValue.loading()) {
    _initialize();
  }

  void _initialize() {
    // 监听数据库变化（Database-driven）
    _subscription = _db.conversationsDao.watchAll().listen((conversations) {
      state = AsyncValue.data(conversations);
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
```

#### 10.3 MessageProvider

```dart
// lib/features/im_v2/presentation/providers/message_provider.dart (~300行)
class MessageProvider extends StateNotifier<MessageState> {
  final AppDatabase _db;
  final String conversationJid;
  StreamSubscription? _subscription;

  MessageProvider(this._db, this.conversationJid) : super(MessageState.initial()) {
    _initialize();
  }

  void _initialize() {
    // 监听该会话的消息变化
    _subscription = _db.messagesDao.watchByConversation(conversationJid).listen((messages) {
      state = state.copyWith(messages: messages);
    });

    // 标记已读
    _db.conversationsDao.clearUnread(conversationJid);
  }

  Future<void> loadHistory() async {
    // 加载 MAM 历史
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
```

**检查点10**：
- [ ] 所有 Provider < 300 行
- [ ] 职责单一
- [ ] Database-driven（而非 Event-driven）

---

## 4. 风险缓解策略

### 高风险区域

| 风险点 | 缓解策略 |
|--------|----------|
| StanzaParser 分类错误 | 复用现有7个Parser，不重写解析逻辑 |
| PersistenceQueue 数据不一致 | 使用数据库事务，失败全部回滚 |
| Carbon/MAM 递归解析 | 先实现基础类型，逐步添加 |
| Provider 状态同步 | Database-driven，数据库为唯一真相源 |

### 避免弯路的关键原则

1. **不修改现有代码** - 新建 im_v2 目录，完成后替换
2. **复用 entity/widget** - 85% 代码直接复制
3. **TDD 驱动** - 先写测试，再写实现
4. **小步快跑** - 每个 Phase 独立可测试
5. **保持旧系统运行** - 新旧并存，验证无误后切换

---

## 5. 验收检查点总表

| Phase | 交付物 | 验收标准 | 预计时间 | 累计时间 |
|-------|--------|----------|----------|----------|
| 0 | 分支和目录 | 编译通过 | 0.5天 | 0.5天 |
| 1 | JidHelper | 100%测试覆盖 | 0.5天 | 1天 |
| 2 | 类型定义 | 可序列化 | 1天 | 2天 |
| 3 | StanzaParser | 11种类型全覆盖 | 2天 | 4天 |
| 4 | 6个Processor | 单元测试通过 | 2天 | 6天 |
| 5 | Registry | 路由正确 | 0.5天 | 6.5天 |
| 6 | PersistenceQueue | 事务+幂等 | 1天 | 7.5天 |
| 7 | EventBus | 事件分发 | 0.5天 | 8天 |
| 8 | Pipeline | 端到端测试 | 1天 | 9天 |
| 9 | DataSourceSlim | 连接收发 | 1天 | 10天 |
| 10 | 拆分Provider | <300行/个 | 2天 | **12天** |

---

## 6. 实施顺序总结

### 最优实施顺序（按风险递增）

```
Day 1-2:  Phase 0-1-2  ← 低风险，建立基础
Day 3-4:  Phase 3      ← 核心风险，充分测试
Day 5-6:  Phase 4      ← 业务逻辑
Day 7:    Phase 5-6    ← 整合持久化
Day 8:    Phase 7-8    ← 完整管道
Day 9-10: Phase 9      ← 连接 whixp
Day 11-12: Phase 10    ← UI 层
```

### 为什么这个顺序最优？

1. **自底向上** - 从无依赖开始，逐步构建
2. **风险前置** - 最复杂的 StanzaParser 在早期解决
3. **快速验证** - 每天都有可测试的交付物
4. **回滚方便** - 每个 Phase 独立，问题定位容易
5. **持续集成** - 新旧系统并存，随时可比对

---

## 7. 下一步行动

**立即开始**：
1. 创建 `feature/im-v2` 分支
2. 建立目录结构
3. 复制可复用的 13 个 Entity 文件
4. 开始 Phase 1: JidHelper

---

## 修订历史

| 日期 | 版本 | 描述 |
|------|------|------|
| 2025-11-17 | 1.0 | 初稿，完整实施路线图 |
