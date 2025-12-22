# IM 模块 Repository 架构设计

> 创建时间: 2025-11-26
> 状态: 设计完成，待实施
> 版本: v1.0

---

## 1. 设计背景

### 1.1 当前问题

```
❌ Pipeline 定位不清
   - 有时被当作 Repository 用
   - 有时被当作 DataSource 用
   - UseCase 直接依赖具体类（OutboundPipeline）

❌ MessagingRepository 职责重叠
   - 同时有 sendMessage 和 connect
   - 与 OutboundPipeline 功能重复

❌ 命名混淆
   - "Pipeline" 暗示数据流处理
   - 但实际是"发送/接收协调器"
   - 与其他 Repository 命名不一致
```

### 1.2 设计目标

1. **命名一致**: 所有数据访问抽象都叫 `XxxRepository`
2. **职责清晰**: 每个 Repository 对应一个业务领域
3. **隐藏细节**: Coordinator (原 Pipeline) 作为内部实现
4. **依赖正确**: UseCase → Repository 接口 ← Repository 实现

---

## 2. 业务功能分析

### 2.1 完整 IM 功能清单

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                         IM 完整业务功能                                       │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                             │
│  📨 消息 (Message)                                                          │
│  ├─ 发送消息 (文本/图片/文件/语音)                                            │
│  ├─ 重发失败消息                                                             │
│  ├─ 撤回消息 (2分钟内)                                                       │
│  ├─ 编辑消息                                                                │
│  ├─ 回复消息                                                                │
│  ├─ 转发消息                                                                │
│  ├─ 查询历史消息 (本地 + MAM)                                                │
│  ├─ 搜索消息                                                                │
│  └─ 标记已读                                                                │
│                                                                             │
│  💬 会话 (Conversation)                                                     │
│  ├─ 获取会话列表                                                             │
│  ├─ 创建会话                                                                │
│  ├─ 删除会话                                                                │
│  ├─ 置顶/取消置顶                                                           │
│  ├─ 静音/取消静音                                                           │
│  ├─ 清空聊天记录                                                            │
│  └─ 未读计数管理                                                            │
│                                                                             │
│  👥 联系人 (Contact)                                                        │
│  ├─ 获取联系人列表 (Roster)                                                  │
│  ├─ 添加好友                                                                │
│  ├─ 删除好友                                                                │
│  ├─ 处理好友请求                                                            │
│  └─ 同步用户信息 (从业务 API)                                                │
│                                                                             │
│  👨‍👩‍👧‍👦 群组 (Group)                                                           │
│  ├─ 创建群 (仅管理员)                                                        │
│  ├─ 解散群 (仅群主)                                                          │
│  ├─ 加入群                                                                  │
│  ├─ 退出群                                                                  │
│  ├─ 邀请成员                                                                │
│  ├─ 移除成员 (仅管理员)                                                      │
│  ├─ 获取群成员列表                                                           │
│  ├─ 修改群信息                                                              │
│  └─ 群公告                                                                  │
│                                                                             │
│  🔌 连接 (Connection)                                                       │
│  ├─ 连接服务器                                                              │
│  ├─ 断开连接                                                                │
│  ├─ 自动重连                                                                │
│  └─ 连接状态监听                                                            │
│                                                                             │
│  🟢 在线状态 (Presence)                                                     │
│  ├─ 发布自己状态 (在线/离开/忙碌)                                            │
│  ├─ 订阅他人状态                                                            │
│  └─ 获取他人状态                                                            │
│                                                                             │
└─────────────────────────────────────────────────────────────────────────────┘
```

---

## 3. Repository 接口设计

### 3.1 六个 Repository 接口

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                      Domain 层 - Repository 接口                             │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                             │
│  ┌─────────────────────────────────────────────────────────────────────┐   │
│  │                     MessageRepository                                │   │
│  │                                                                      │   │
│  │  // 写操作 (通过 XMPP 发送)                                           │   │
│  │  Future<void> sendMessage(ImMessage message);                        │   │
│  │  Future<void> resendMessage(ImMessage message);                      │   │
│  │  Future<void> retractMessage(String messageId, String toJid);        │   │
│  │  Future<void> editMessage(String messageId, String newBody);         │   │
│  │  Future<void> markAsRead(String messageId, String fromJid);          │   │
│  │                                                                      │   │
│  │  // 读操作 (从本地 DB)                                                │   │
│  │  Stream<List<ImMessage>> watchMessages(String conversationJid);      │   │
│  │  Future<List<ImMessage>> getMessages(String jid, {int limit});       │   │
│  │  Future<List<ImMessage>> searchMessages(String keyword);             │   │
│  │                                                                      │   │
│  │  // 同步操作 (MAM)                                                    │   │
│  │  Future<void> syncHistory(String jid, {DateTime? since});            │   │
│  └─────────────────────────────────────────────────────────────────────┘   │
│                                                                             │
│  ┌─────────────────────────────────────────────────────────────────────┐   │
│  │                   ConversationRepository                             │   │
│  │                                                                      │   │
│  │  Stream<List<ImConversation>> watchConversations();                  │   │
│  │  Future<ImConversation?> getConversation(String jid);                │   │
│  │  Future<void> createConversation(String jid);                        │   │
│  │  Future<void> deleteConversation(String jid);                        │   │
│  │  Future<void> pinConversation(String jid, bool pinned);              │   │
│  │  Future<void> muteConversation(String jid, bool muted);              │   │
│  │  Future<void> clearMessages(String jid);                             │   │
│  │  Future<void> updateUnreadCount(String jid, int count);              │   │
│  │  Future<void> updateLastMessage(...);                                │   │
│  └─────────────────────────────────────────────────────────────────────┘   │
│                                                                             │
│  ┌─────────────────────────────────────────────────────────────────────┐   │
│  │                     ContactRepository                                │   │
│  │                                                                      │   │
│  │  Stream<List<ImContact>> watchContacts();                            │   │
│  │  Future<ImContact?> getContact(String jid);                          │   │
│  │  Future<void> addContact(String jid);                                │   │
│  │  Future<void> removeContact(String jid);                             │   │
│  │  Future<void> acceptFriendRequest(String jid);                       │   │
│  │  Future<void> rejectFriendRequest(String jid);                       │   │
│  │  Future<void> syncContactInfo(List<String> jids);  // 从业务API      │   │
│  └─────────────────────────────────────────────────────────────────────┘   │
│                                                                             │
│  ┌─────────────────────────────────────────────────────────────────────┐   │
│  │                      GroupRepository                                 │   │
│  │                                                                      │   │
│  │  Future<String> createGroup(String name, List<String> members);      │   │
│  │  Future<void> dissolveGroup(String groupJid);                        │   │
│  │  Future<void> joinGroup(String groupJid);                            │   │
│  │  Future<void> leaveGroup(String groupJid);                           │   │
│  │  Future<void> inviteMember(String groupJid, String memberJid);       │   │
│  │  Future<void> removeMember(String groupJid, String memberJid);       │   │
│  │  Stream<List<ImGroupMember>> watchMembers(String groupJid);          │   │
│  │  Future<void> updateGroupInfo(String groupJid, GroupInfo info);      │   │
│  │  Future<void> postAnnouncement(String groupJid, String content);     │   │
│  └─────────────────────────────────────────────────────────────────────┘   │
│                                                                             │
│  ┌─────────────────────────────────────────────────────────────────────┐   │
│  │                    ConnectionRepository                              │   │
│  │                                                                      │   │
│  │  Future<void> connect({required String jid, required String pwd});   │   │
│  │  Future<void> disconnect();                                          │   │
│  │  bool get isConnected;                                               │   │
│  │  Stream<ConnectionState> get connectionState;                        │   │
│  │  Future<void> reconnect();                                           │   │
│  └─────────────────────────────────────────────────────────────────────┘   │
│                                                                             │
│  ┌─────────────────────────────────────────────────────────────────────┐   │
│  │                     PresenceRepository                               │   │
│  │                                                                      │   │
│  │  Future<void> setMyPresence(PresenceStatus status);                  │   │
│  │  Future<void> subscribePresence(String jid);                         │   │
│  │  Stream<ImPresence> watchPresence(String jid);                       │   │
│  │  Future<ImPresence?> getPresence(String jid);                        │   │
│  └─────────────────────────────────────────────────────────────────────┘   │
│                                                                             │
└─────────────────────────────────────────────────────────────────────────────┘
```

---

## 4. 完整架构图

### 4.1 三层架构总览

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                           PRESENTATION 层                                    │
│                                                                             │
│  Pages: ChatDetail | ConversationList | ContactList | GroupDetail | ...     │
│                              │                                              │
│  Providers: message | conversation | contact | group | connection | presence│
│                              │                                              │
└──────────────────────────────┼──────────────────────────────────────────────┘
                               │ ref.watch(useCaseProvider)
                               ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│                             DOMAIN 层                                        │
│                          (纯 Dart，无依赖)                                   │
│                                                                             │
│  ┌───────────────────────────────────────────────────────────────────────┐ │
│  │                           UseCases                                     │ │
│  │                                                                        │ │
│  │  SendMessage | RetractMessage | EditMessage | MarkAsRead | ...         │ │
│  │  GetConversations | PinConversation | MuteConversation | ...           │ │
│  │  AddContact | RemoveContact | AcceptFriendRequest | ...                │ │
│  │  CreateGroup | InviteMember | RemoveMember | LeaveGroup | ...          │ │
│  │  Connect | Disconnect | SetPresence | ...                              │ │
│  │                                                                        │ │
│  └───────────────────────────────┬───────────────────────────────────────┘ │
│                                  │                                         │
│  ┌───────────────────────────────▼───────────────────────────────────────┐ │
│  │                      Repository 接口 (6 个)                            │ │
│  │                                                                        │ │
│  │  ┌──────────────┐ ┌──────────────┐ ┌──────────────┐                   │ │
│  │  │ MessageRepo  │ │ConversationRp│ │ ContactRepo  │                   │ │
│  │  └──────────────┘ └──────────────┘ └──────────────┘                   │ │
│  │  ┌──────────────┐ ┌──────────────┐ ┌──────────────┐                   │ │
│  │  │  GroupRepo   │ │ConnectionRepo│ │ PresenceRepo │                   │ │
│  │  └──────────────┘ └──────────────┘ └──────────────┘                   │ │
│  │                                                                        │ │
│  └────────────────────────────────────────────────────────────────────────┘ │
│                                                                             │
│  ┌────────────────────────────────────────────────────────────────────────┐ │
│  │                           Entities                                     │ │
│  │  ImMessage | ImConversation | ImContact | ImGroup | ImPresence | ...   │ │
│  └────────────────────────────────────────────────────────────────────────┘ │
│                                                                             │
└─────────────────────────────────────────────────────────────────────────────┘
                                    ▲
                                    │ implements
                                    │
┌─────────────────────────────────────────────────────────────────────────────┐
│                              DATA 层                                         │
│                          (XMPP 协议实现)                                     │
│                                                                             │
│  ┌────────────────────────────────────────────────────────────────────────┐ │
│  │                    Repository 实现 (6 个)                               │ │
│  │                                                                        │ │
│  │  ┌──────────────────┐ ┌──────────────────┐ ┌──────────────────┐       │ │
│  │  │MessageRepoImpl   │ │ConversationImpl  │ │ContactRepoImpl   │       │ │
│  │  └────────┬─────────┘ └────────┬─────────┘ └────────┬─────────┘       │ │
│  │           │                    │                    │                  │ │
│  │  ┌──────────────────┐ ┌──────────────────┐ ┌──────────────────┐       │ │
│  │  │GroupRepoImpl     │ │ConnectionImpl    │ │PresenceRepoImpl  │       │ │
│  │  └────────┬─────────┘ └────────┬─────────┘ └────────┬─────────┘       │ │
│  │           │                    │                    │                  │ │
│  └───────────┼────────────────────┼────────────────────┼──────────────────┘ │
│              │                    │                    │                    │
│  ┌───────────▼────────────────────▼────────────────────▼──────────────────┐ │
│  │                     内部协调器 (Coordinators)                           │ │
│  │                       不暴露给 Domain 层                                │ │
│  │                                                                        │ │
│  │   ┌────────────────────────┐    ┌────────────────────────┐            │ │
│  │   │    SendCoordinator     │    │   ReceiveCoordinator   │            │ │
│  │   │   (原 OutboundPipeline)│    │   (原 InboundPipeline) │            │ │
│  │   │                        │    │                        │            │ │
│  │   │  协调: 发送 + 持久化    │    │  协调: 解析 + 处理 + 存储│            │ │
│  │   └───────────┬────────────┘    └───────────┬────────────┘            │ │
│  │               │                             │                          │ │
│  └───────────────┼─────────────────────────────┼──────────────────────────┘ │
│                  │                             │                            │
│  ┌───────────────▼─────────────────────────────▼──────────────────────────┐ │
│  │                        底层组件                                         │ │
│  │                                                                        │ │
│  │   ┌──────────────┐  ┌──────────────┐  ┌──────────────┐                │ │
│  │   │  Serializer  │  │   Parsers    │  │  Processors  │                │ │
│  │   │  (Entity→XML)│  │  (XML→DTO)   │  │  (DTO→Event) │                │ │
│  │   └──────────────┘  └──────────────┘  └──────────────┘                │ │
│  │                                                                        │ │
│  │   ┌──────────────┐  ┌──────────────┐  ┌──────────────┐                │ │
│  │   │PersistenceQue│  │   EventBus   │  │PresenceCache │                │ │
│  │   │ (批量写DB)   │  │  (通知UI)    │  │  (内存缓存)  │                │ │
│  │   └──────────────┘  └──────────────┘  └──────────────┘                │ │
│  │                                                                        │ │
│  └────────────────────────────────────────────────────────────────────────┘ │
│                                                                             │
│  ┌────────────────────────────────────────────────────────────────────────┐ │
│  │                        DataSources                                     │ │
│  │                                                                        │ │
│  │   ┌────────────────────────┐    ┌────────────────────────┐            │ │
│  │   │    XmppConnection      │    │      Drift DAOs        │            │ │
│  │   │       (whixp)          │    │ Messages|Conversations │            │ │
│  │   │                        │    │ Contacts|Groups        │            │ │
│  │   │  • connect/disconnect  │    │                        │            │ │
│  │   │  • sendXml             │    │  • CRUD 操作           │            │ │
│  │   │  • onMessage stream    │    │  • watch 流            │            │ │
│  │   └────────────────────────┘    └────────────────────────┘            │ │
│  │                                                                        │ │
│  │   ┌────────────────────────┐                                          │ │
│  │   │   BusinessApiClient    │                                          │ │
│  │   │   (用户信息 API)        │                                          │ │
│  │   └────────────────────────┘                                          │ │
│  │                                                                        │ │
│  └────────────────────────────────────────────────────────────────────────┘ │
│                                                                             │
└─────────────────────────────────────────────────────────────────────────────┘
```

### 4.2 Repository 实现依赖关系

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                    Repository 实现依赖关系                                   │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                             │
│  MessageRepositoryImpl                                                      │
│  ├─ 写操作 → SendCoordinator → Serializer + XmppConnection                 │
│  ├─ 读操作 → MessagesDao                                                    │
│  └─ 同步操作 → SendCoordinator.requestMamHistory()                          │
│                                                                             │
│  ConversationRepositoryImpl                                                 │
│  ├─ 读操作 → ConversationsDao                                               │
│  └─ 写操作 → ConversationsDao (本地操作)                                    │
│                                                                             │
│  ContactRepositoryImpl                                                      │
│  ├─ XMPP操作 → SendCoordinator (roster管理)                                 │
│  ├─ 读操作 → ContactsDao                                                    │
│  └─ 同步操作 → BusinessApiClient (用户信息)                                  │
│                                                                             │
│  GroupRepositoryImpl                                                        │
│  ├─ XMPP操作 → SendCoordinator (MUC协议)                                    │
│  ├─ 读操作 → GroupsDao + GroupMembersDao                                    │
│  └─ 成员信息 → ContactRepository.syncContactInfo()                          │
│                                                                             │
│  ConnectionRepositoryImpl                                                   │
│  └─ 直接操作 → XmppConnection                                               │
│                                                                             │
│  PresenceRepositoryImpl                                                     │
│  ├─ 发送 → SendCoordinator                                                  │
│  └─ 查询 → PresenceCache (内存)                                             │
│                                                                             │
└─────────────────────────────────────────────────────────────────────────────┘
```

---

## 5. 重命名对照表

| 原名称 | 新名称 | 位置 | 理由 |
|--------|--------|------|------|
| OutboundPipeline | SendCoordinator | Data 层内部 | 明确"协调发送"职责 |
| InboundPipeline | ReceiveCoordinator | Data 层内部 | 明确"协调接收"职责 |
| MessagingRepository | **删除** | - | 职责拆分到其他 Repository |
| - | MessageRepository | Domain 接口 | 消息读写操作 |
| - | ConnectionRepository | Domain 接口 | 连接管理 |
| - | PresenceRepository | Domain 接口 | 在线状态 |
| - | GroupRepository | Domain 接口 | 群组管理 |

---

## 6. 设计决策

| 决策 | 说明 |
|------|------|
| **6 个 Repository** | 按业务领域划分，职责清晰 |
| **统一命名** | 都叫 `XxxRepository`，不混用 Gateway/Pipeline |
| **Coordinator 内部化** | SendCoordinator/ReceiveCoordinator 是 Data 层内部实现，不暴露给 Domain |
| **读写分离** | 写操作通过 Coordinator → XMPP，读操作直接访问 DAO |
| **事件驱动** | ReceiveCoordinator → EventBus → UI 订阅 |

---

## 7. 与 Clean Architecture 的符合性

```
┌─────────────────────────────────────────────────────────────────────────┐
│                          依赖方向 (单向)                                 │
├─────────────────────────────────────────────────────────────────────────┤
│                                                                         │
│   Presentation                                                          │
│        │                                                                │
│        │ watch(useCaseProvider)                                         │
│        ▼                                                                │
│   ┌─────────────────────────────────────────────────────────┐          │
│   │                    Domain 层                             │          │
│   │                                                          │          │
│   │   UseCase ──────────────► Repository 接口                │          │
│   │                           (MessageRepository)            │          │
│   │                           (ConversationRepository)       │          │
│   │                           (ContactRepository)            │          │
│   │                           (GroupRepository)              │          │
│   │                           (ConnectionRepository)         │          │
│   │                           (PresenceRepository)           │          │
│   │                                                          │          │
│   └─────────────────────────────▲────────────────────────────┘          │
│                                 │                                       │
│                                 │ implements                            │
│                                 │                                       │
│   ┌─────────────────────────────┴────────────────────────────┐          │
│   │                    Data 层                                │          │
│   │                                                          │          │
│   │   XxxRepositoryImpl ────────► Coordinator (内部)         │          │
│   │                               DAO (内部)                 │          │
│   │                               DataSource (内部)          │          │
│   │                                                          │          │
│   │   ReceiveCoordinator ◄────── XmppConnection.onMessage    │          │
│   │        │                                                 │          │
│   │        ▼                                                 │          │
│   │   EventBus ─────────────────► Presentation (订阅)        │          │
│   │                                                          │          │
│   └──────────────────────────────────────────────────────────┘          │
│                                                                         │
└─────────────────────────────────────────────────────────────────────────┘
```

**符合性检查**:
- ✅ Domain 层无框架依赖 (纯 Dart)
- ✅ UseCase 依赖 Repository 接口 (不依赖实现)
- ✅ Data 层实现 Domain 接口
- ✅ Presentation 通过 Provider 获取 UseCase
- ✅ 依赖方向单向 (外 → 内)

---

## 8. 文件结构

```
lib/features/im_v2/
├── core/
│   ├── event_bus.dart
│   ├── im_config.dart
│   └── jid_helper.dart
│
├── domain/
│   ├── entities/
│   │   ├── im_message.dart
│   │   ├── im_conversation.dart
│   │   ├── im_contact.dart
│   │   ├── im_group.dart
│   │   └── im_presence.dart
│   │
│   ├── repositories/                    # 6 个接口
│   │   ├── message_repository.dart      # 新建
│   │   ├── conversation_repository.dart # 已有
│   │   ├── contact_repository.dart      # 已有
│   │   ├── group_repository.dart        # 新建 (Phase 13)
│   │   ├── connection_repository.dart   # 新建 (从 MessagingRepo 拆分)
│   │   └── presence_repository.dart     # 新建
│   │
│   ├── usecases/
│   │   ├── send_message_usecase.dart
│   │   ├── mark_message_as_read_usecase.dart
│   │   ├── get_conversation_messages_usecase.dart
│   │   ├── connect_usecase.dart
│   │   └── ...
│   │
│   └── events/
│       └── im_event.dart
│
├── data/
│   ├── repositories/                    # 6 个实现
│   │   ├── message_repository_impl.dart      # 新建
│   │   ├── conversation_repository_impl.dart # 已有
│   │   ├── contact_repository_impl.dart      # 已有 (调整)
│   │   ├── group_repository_impl.dart        # 新建 (Phase 13)
│   │   ├── connection_repository_impl.dart   # 新建
│   │   └── presence_repository_impl.dart     # 新建
│   │
│   ├── coordinators/                    # 重命名自 pipeline/
│   │   ├── send_coordinator.dart        # 原 outbound_pipeline.dart
│   │   └── receive_coordinator.dart     # 原 inbound_pipeline.dart
│   │
│   ├── database/
│   │   └── daos/
│   │       ├── messages_dao.dart
│   │       ├── conversations_dao.dart
│   │       ├── contacts_dao.dart
│   │       └── groups_dao.dart
│   │
│   ├── datasources/
│   │   ├── xmpp_connection.dart
│   │   └── business_api_client.dart
│   │
│   ├── parsers/
│   ├── processors/
│   ├── serializers/
│   └── persistence/
│
└── presentation/
    ├── providers/
    ├── pages/
    └── widgets/
```

---

## 附录：接口定义代码

### A.1 MessageRepository

```dart
/// 消息仓库接口
///
/// 职责：消息的发送、查询、搜索、同步
abstract class MessageRepository {
  // ========== 写操作 (通过 XMPP) ==========

  /// 发送消息
  Future<void> sendMessage(ImMessage message);

  /// 重发失败的消息
  Future<void> resendMessage(ImMessage message);

  /// 撤回消息
  Future<void> retractMessage({
    required String messageId,
    required String toJid,
  });

  /// 编辑消息
  Future<void> editMessage({
    required String messageId,
    required String newBody,
  });

  /// 标记消息已读
  Future<void> markAsRead({
    required String messageId,
    required String fromJid,
  });

  // ========== 读操作 (从本地 DB) ==========

  /// 监听会话消息列表
  Stream<List<ImMessage>> watchMessages(String conversationJid);

  /// 获取会话消息 (分页)
  Future<List<ImMessage>> getMessages(
    String conversationJid, {
    int limit = 50,
    String? beforeMessageId,
  });

  /// 搜索消息
  Future<List<ImMessage>> searchMessages(String keyword);

  /// 根据 ID 获取消息
  Future<ImMessage?> getMessageById(String messageId);

  // ========== 同步操作 (MAM) ==========

  /// 从服务器同步历史消息
  Future<void> syncHistory(
    String conversationJid, {
    DateTime? since,
    int limit = 50,
  });
}
```

### A.2 ConnectionRepository

```dart
/// 连接仓库接口
///
/// 职责：XMPP 连接管理
abstract class ConnectionRepository {
  /// 连接到 XMPP 服务器
  Future<void> connect({
    required String jid,
    required String password,
    String? resource,
  });

  /// 断开连接
  Future<void> disconnect();

  /// 手动重连
  Future<void> reconnect();

  /// 是否已连接
  bool get isConnected;

  /// 连接状态流
  Stream<ConnectionState> get connectionStateStream;
}
```

### A.3 PresenceRepository

```dart
/// 在线状态仓库接口
///
/// 职责：在线状态的发布和订阅
abstract class PresenceRepository {
  /// 设置自己的在线状态
  Future<void> setMyPresence(PresenceStatus status, {String? statusText});

  /// 订阅某人的在线状态
  Future<void> subscribePresence(String jid);

  /// 取消订阅
  Future<void> unsubscribePresence(String jid);

  /// 监听某人的在线状态
  Stream<ImPresence> watchPresence(String jid);

  /// 获取某人的当前在线状态
  Future<ImPresence?> getPresence(String jid);

  /// 获取所有已知的在线状态
  Future<Map<String, ImPresence>> getAllPresences();
}
```

---

**文档版本**: v1.0
**最后更新**: 2025-11-26
**作者**: Claude Code + 用户协作
