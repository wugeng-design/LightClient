# IM 模块架构分析 - Domain 层

> 创建时间: 2025-12-24
> 上一文档: analysis-01-overview.md

---

## 1. Domain 层结构图

```
domain/
├── entities/           # 🟢 核心实体 (12 个)
│   ├── im_message.dart           # 消息实体
│   ├── conversation.dart         # 会话实体
│   ├── contact_info.dart         # 联系人信息
│   ├── group.dart                # 群组实体
│   ├── group_member.dart         # 群成员
│   ├── group_invitation.dart     # 群邀请
│   ├── im_presence.dart          # 在线状态
│   ├── chat_state.dart           # 聊天状态
│   ├── device_info.dart          # 设备信息
│   ├── message_enums.dart        # 消息枚举
│   ├── message_media_info.dart   # 媒体信息
│   └── message_reply_info.dart   # 回复信息
│
├── repositories/       # 🟡 仓库接口 (6 个)
│   ├── message_repository.dart       # 消息仓库
│   ├── conversation_repository.dart  # 会话仓库
│   ├── contact_repository.dart       # 联系人仓库
│   ├── group_repository.dart         # 群组仓库
│   ├── connection_repository.dart    # 连接仓库
│   └── presence_repository.dart      # 在线状态仓库
│
├── usecases/           # 🟢 用例 (18 个) - 质量良好
│   ├── connect_usecase.dart              ✅
│   ├── send_message_usecase.dart         ✅
│   ├── create_group_usecase.dart         ✅
│   ├── disband_group_usecase.dart        ✅
│   ├── edit_message_usecase.dart         ✅
│   ├── get_contact_info_usecase.dart     ✅
│   ├── get_conversation_messages_usecase.dart ✅
│   ├── get_group_members_usecase.dart    ✅
│   ├── invite_member_usecase.dart        ✅
│   ├── join_group_usecase.dart           ✅
│   ├── leave_group_usecase.dart          ✅
│   ├── mark_message_as_read_usecase.dart ✅
│   ├── remove_member_usecase.dart        ✅
│   ├── retract_message_usecase.dart      ✅
│   ├── search_messages_usecase.dart      ✅
│   ├── set_admin_usecase.dart            ✅
│   ├── set_announcement_usecase.dart     ✅
│   └── transfer_owner_usecase.dart       ✅
│
├── events/             # 事件定义
│   └── im_event.dart                 # IM 事件基类
│
├── actions/            # 持久化动作
│   └── persistence_action.dart       # 数据库操作封装
│
└── utils/              # 工具类
    └── ...
```

---

## 2. 核心实体关系图

```
┌─────────────────────────────────────────────────────────────────┐
│                         Domain Entities                          │
├─────────────────────────────────────────────────────────────────┤
│                                                                  │
│  ┌─────────────┐         ┌─────────────┐                        │
│  │ Conversation│ 1:N     │  ImMessage  │                        │
│  │             │◄────────│             │                        │
│  │ id          │         │ id          │                        │
│  │ name        │         │ fromJid     │                        │
│  │ avatarUrl   │         │ toJid       │                        │
│  │ lastMessage │         │ body        │                        │
│  │ unreadCount │         │ timestamp   │                        │
│  │ isPinned    │         │ type        │                        │
│  │ isMuted     │         │ status      │                        │
│  │ isGroup     │         │ contentType │                        │
│  │ draft       │         │ media ──────┼──► MessageMediaInfo    │
│  └─────────────┘         │ reply ──────┼──► MessageReplyInfo    │
│         │                └─────────────┘                        │
│         │ 1:1                    │                               │
│         ▼                        │ 1:1 (群聊)                    │
│  ┌─────────────┐                 ▼                               │
│  │ ContactInfo │         ┌─────────────┐                        │
│  │             │         │   Group     │                        │
│  │ bareJid     │         │             │                        │
│  │ name        │         │ roomBareJid │                        │
│  │ avatar      │         │ name        │                        │
│  │ status ─────┼──► ImPresence        │ 1:N                     │
│  └─────────────┘         │ members ────┼──► GroupMember         │
│                          │ announcement│                        │
│                          │ settings    │                        │
│                          └─────────────┘                        │
│                                  │                               │
│                                  │ 1:N                           │
│                                  ▼                               │
│                          ┌─────────────┐                        │
│                          │GroupInvitation│                      │
│                          │             │                        │
│                          │ inviteId    │                        │
│                          │ roomJid     │                        │
│                          │ inviterJid  │                        │
│                          └─────────────┘                        │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
```

---

## 3. 核心实体详解

### 3.1 ImMessage (消息实体)

**文件**: `domain/entities/im_message.dart` (~280 行)

```dart
class ImMessage {
  // 基础属性
  final String id;           // 消息 ID (客户端生成)
  final String fromJid;      // 发送者 JID
  final String toJid;        // 接收者 JID
  final String body;         // 消息内容
  final DateTime timestamp;  // 发送时间
  final String type;         // 'chat' | 'groupchat'

  // 状态属性
  final bool isRead;
  final bool isSentByMe;
  final MessageStatus status;  // sending/sent/delivered/read/failed
  final String? errorMessage;

  // 内容类型
  final MessageContentType contentType;  // text/image/video/file/audio
  final MessageMediaInfo? media;         // 媒体信息

  // 编辑和撤回
  final bool isEdited;
  final bool isRetracted;
  final String? originalMessageId;

  // 回复
  final MessageReplyInfo? reply;

  // MAM 相关
  final String? stanzaId;     // 服务器分配的消息 ID
  final String? stanzaIdBy;   // stanza-id 生成者

  // 软删除
  final bool isDeleted;
}
```

**枚举定义** (`message_enums.dart`):

```dart
enum MessageStatus { sending, sent, delivered, read, failed }

enum MessageContentType { text, image, video, file, audio, notice }
```

---

### 3.2 Conversation (会话实体)

**文件**: `domain/entities/conversation.dart` (~98 行)

```dart
class Conversation {
  final String id;              // bareJid (单聊/群聊)
  final String name;            // 显示名称
  final String? avatarUrl;      // 头像 URL
  final String? lastMessage;    // 最后一条消息
  final DateTime lastMessageTime;
  final int unreadCount;        // 未读数
  final bool isPinned;          // 是否置顶
  final bool isMuted;           // 是否免打扰
  final bool isGroup;           // 是否群聊
  final String? draft;          // 草稿
  final DateTime? updatedAt;    // 更新时间
}
```

**特点**:
- 轻量级设计，只包含 UI 必需字段
- 使用 copyWith 模式实现不可变更新
- 重写 == 和 hashCode 基于 id

---

## 4. Repository 接口详解

### 4.1 MessageRepository

**文件**: `domain/repositories/message_repository.dart` (~220 行)

```dart
abstract class MessageRepository {
  // 写操作
  Future<void> sendMessage(ImMessage message);
  Future<void> resendMessage(ImMessage message);
  Future<void> retryMediaMessage(String messageId);
  Future<void> retractMessage(String messageId, String toJid);
  Future<void> editMessage(String messageId, String newBody);
  Future<void> markAsRead(String conversationId, List<String> messageIds);

  // 读操作
  Future<ImMessage?> getMessageById(String id);
  Future<List<ImMessage>> getConversationMessages(
    String conversationBareJid, {
    int limit = 50,
    String? beforeMessageId,
  });
  Future<List<ImMessage>> searchMessages(String query, {int limit = 50});

  // 监听
  Stream<List<ImMessage>> watchConversationMessages(String conversationBareJid);
}
```

### 4.2 ConversationRepository

**文件**: `domain/repositories/conversation_repository.dart` (~70 行)

```dart
abstract class ConversationRepository {
  // 写操作
  Future<void> createOrUpdateConversation(Conversation conversation);
  Future<void> deleteConversation(String conversationBareJid);
  Future<void> updateLastMessage(
    String conversationBareJid,
    String lastMessageBody,
    int lastMessageTimestamp,
  );
  Future<void> setPinned(String conversationBareJid, bool isPinned);
  Future<void> setMuted(String conversationBareJid, bool isMuted);
  Future<void> saveDraft(String conversationBareJid, String? draft);

  // 读操作
  Future<Conversation?> getConversation(String conversationBareJid);
  Future<List<Conversation>> getAllConversations();

  // 监听
  Stream<List<Conversation>> watchAllConversations();
}
```

---

## 5. UseCase 模式分析

### 5.1 标准 UseCase 结构

```dart
// 1. 请求类型
class XxxRequest {
  final String param1;
  final bool param2;
  const XxxRequest({...});
}

// 2. 响应类型 (自定义 Result)
class XxxResult {
  final bool success;
  final T? data;
  final String? errorMessage;

  factory XxxResult.success(T data) => ...
  factory XxxResult.failure(String error) => ...
}

// 3. UseCase 类
class XxxUseCase {
  final Repository1 _repo1;
  final Repository2 _repo2;

  XxxUseCase({
    required Repository1 repo1,
    required Repository2 repo2,
  }) : _repo1 = repo1, _repo2 = repo2;

  Future<XxxResult> execute(XxxRequest request) async {
    // 1. 验证输入
    if (invalid) return XxxResult.failure('xxx');

    try {
      // 2. 业务逻辑
      final result = await _repo1.doSomething();

      // 3. 返回结果
      return XxxResult.success(result);
    } catch (e) {
      // 4. 错误处理
      return XxxResult.failure(e.toString());
    }
  }
}
```

### 5.2 现有 UseCase 示例

**ConnectUseCase** - 连接示例：
```dart
Future<ConnectResult> execute(ConnectRequest request) async {
  // 1. 验证参数
  if (request.bareJid.isEmpty) {
    return ConnectResult.failure('JID 不能为空');
  }
  if (!request.bareJid.contains('@')) {
    return ConnectResult.failure('JID 格式错误');
  }

  try {
    // 2. 构建凭证
    final credentials = ConnectionCredentials(...);

    // 3. 连接
    await _connectionRepository.connect(credentials);

    return ConnectResult.success();
  } catch (e) {
    // 4. 友好错误信息
    if (e.toString().contains('auth')) {
      return ConnectResult.failure('用户名或密码错误');
    }
    return ConnectResult.failure('连接失败');
  }
}
```

---

## 6. 缺失的 UseCase (待创建)

根据 `ConversationRepository` 接口，以下操作应该有对应的 UseCase：

| 操作 | Repository 方法 | UseCase (待创建) |
|------|----------------|-----------------|
| 置顶会话 | `setPinned()` | `PinConversationUseCase` |
| 取消置顶 | `setPinned(false)` | `UnpinConversationUseCase` |
| 免打扰 | `setMuted()` | `ToggleMuteConversationUseCase` |
| 删除会话 | `deleteConversation()` | `DeleteConversationUseCase` |
| 保存草稿 | `saveDraft()` | `SaveDraftUseCase` |

> **问题**: 这些操作目前直接在 Provider 中调用 Repository，绕过了 UseCase 层

---

## 7. 架构层级依赖

```
┌─────────────────────────────────────────────────────────┐
│                   Presentation Layer                     │
│                                                          │
│  ┌──────────────────┐     ┌──────────────────┐          │
│  │ conversation_    │     │  connection_     │          │
│  │ provider.dart    │     │  provider.dart   │          │
│  │ (724 行) ⚠️      │     │  (518 行)        │          │
│  └────────┬─────────┘     └────────┬─────────┘          │
│           │                        │                     │
│           │ 直接调用 ❌            │ 调用 UseCase ✅     │
│           ▼                        ▼                     │
├───────────┼────────────────────────┼─────────────────────┤
│           │                        │    Domain Layer     │
│           │              ┌─────────┴─────────┐          │
│           │              │  ConnectUseCase   │          │
│           │              │  SendMessageUseCase│          │
│           │              └─────────┬─────────┘          │
│           │                        │                     │
│           ▼                        ▼                     │
│  ┌──────────────────────────────────────────────┐       │
│  │              Repository Interfaces            │       │
│  │  ConversationRepository, MessageRepository    │       │
│  └──────────────────────┬───────────────────────┘       │
│                         │                                │
├─────────────────────────┼────────────────────────────────┤
│                         │          Data Layer            │
│                         ▼                                │
│  ┌──────────────────────────────────────────────┐       │
│  │           Repository Implementations          │       │
│  │  ConversationRepositoryImpl, ...              │       │
│  └──────────────────────┬───────────────────────┘       │
│                         │                                │
│                         ▼                                │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐      │
│  │Coordinators │  │    DAOs     │  │ DataSources │      │
│  │ (臃肿 ⚠️)   │  │             │  │             │      │
│  └─────────────┘  └─────────────┘  └─────────────┘      │
│                                                          │
└─────────────────────────────────────────────────────────┘
```

---

## 8. 重构建议

### 8.1 Domain 层 - 保持不变
- ✅ 实体设计合理
- ✅ Repository 接口清晰
- ✅ 现有 UseCase 质量良好

### 8.2 待补充的 UseCase
从 Provider 中抽取业务逻辑，创建以下 UseCase：

1. **会话管理** (5 个)
   - PinConversationUseCase
   - UnpinConversationUseCase
   - ToggleMuteConversationUseCase
   - MarkConversationAsReadUseCase
   - DeleteConversationUseCase

2. **媒体上传** (6 个) - 从 MediaMessageSender 抽取
   - ValidateMediaFileUseCase
   - CompressImageUseCase
   - GenerateThumbnailUseCase
   - UploadMediaWithRetryUseCase
   - RetryFailedUploadUseCase
   - CancelUploadUseCase

---

**下一文档**: analysis-03-data.md (Data 层详细分析)
