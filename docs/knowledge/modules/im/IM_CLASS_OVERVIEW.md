# IM 模块完整类图与功能介绍

> 创建时间: 2025-12-06
> 文件总数: 270 个 (不含生成文件)

---

## 1. 整体架构概览

```
┌─────────────────────────────────────────────────────────────────────────┐
│                           IM v2 模块架构                                 │
├─────────────────────────────────────────────────────────────────────────┤
│                                                                          │
│  ┌─────────────────────────────────────────────────────────────────┐    │
│  │                    PRESENTATION 层 (UI)                         │    │
│  │  Pages (20+) | Widgets (40+) | Providers (18) | Theme | Utils   │    │
│  └─────────────────────────────────────────────────────────────────┘    │
│                                    │                                     │
│                                    ▼                                     │
│  ┌─────────────────────────────────────────────────────────────────┐    │
│  │                      DOMAIN 层 (业务逻辑)                        │    │
│  │  Entities (13) | Repositories (6接口) | UseCases (18) | Events  │    │
│  └─────────────────────────────────────────────────────────────────┘    │
│                                    │                                     │
│                                    ▼                                     │
│  ┌─────────────────────────────────────────────────────────────────┐    │
│  │                       DATA 层 (数据处理)                         │    │
│  │  Coordinators | Parsers | Processors | DAOs | Mappers | Upload  │    │
│  └─────────────────────────────────────────────────────────────────┘    │
│                                    │                                     │
│                                    ▼                                     │
│  ┌─────────────────────────────────────────────────────────────────┐    │
│  │                       CORE 层 (基础设施)                         │    │
│  │  Config | EventBus | Helpers | Logger | Metrics                 │    │
│  └─────────────────────────────────────────────────────────────────┘    │
│                                                                          │
└─────────────────────────────────────────────────────────────────────────┘
```

---

## 2. CORE 层 (11 个文件)

### 功能：提供基础工具和配置，无业务逻辑

| 文件 | 类 | 职责 | 关键方法/属性 |
|------|-----|------|--------------|
| `im_config.dart` | `ImConfig` | IM 全局配置 | xmppDomain, wsUrl, 超时设置 |
| `event_bus.dart` | `EventBus` | 全局事件总线 | emit(), on(), emitAll() |  review: 这个是只有非持久化的放这里吧?
| `event_keys.dart` | `EventKeys` | 事件类型常量 | messageReceived, presenceChanged... |
| `jid_helper.dart` | `JidHelper` | JID 解析/构建 | toBareJid(), normalizeBareJid() |
| `message_id_generator.dart` | `MessageIdGenerator` | UUID 生成 | generate() |
| `timestamp_helper.dart` | `TimestampHelper` | 时间戳处理 | toDateTime(), fromDateTime() |
| `format_utils.dart` | `FormatUtils` | 格式化工具 | formatFileSize(), formatDuration() |
| `file_icon_utils.dart` | `FileIconUtils` | 文件图标 | getIconForMimeType() |
| `im_logger.dart` | `ImLogger` | IM 专用日志 | debug(), info(), error() |
| `im_file_logger.dart` | `ImFileLogger` | 文件日志 | 写入本地文件 |
| `im_metrics.dart` | `ImMetrics` | 性能统计 | recordLatency(), getStats() |
| `auth_im_mapper.dart` | `AuthImMapper` | Auth→IM 映射 | 从 AuthState 获取 JID | 

---

## 3. DOMAIN 层

### 3.1 Entities (13 个) - 业务实体

| 文件 | 类 | 职责 | 关键字段 |
|------|-----|------|---------|
| `im_message.dart` | `ImMessage` | 消息实体 | id, content, type, status, from, to, timestamp |
| `conversation.dart` | `Conversation` | 会话实体 | jid, name, lastMessage, unreadCount, isPinned |
| `contact_info.dart` | `ContactInfo` | 联系人信息 | jid, uid, nickname, avatar, role | review: 这个来自业务， 暂无role
| `group.dart` | `Group` | 群组信息 | jid, name, owner, memberCount, announcement |
| `group_member.dart` | `GroupMember` | 群成员 | jid, nickname, role, affiliation |  review： 这里的role是指什么role，业务的，还是im_group的？
| `group_invitation.dart` | `GroupInvitation` | 群邀请 | roomJid, inviter, reason |
| `im_presence.dart` | `ImPresence` | 在线状态 | jid, status, show, priority |
| `chat_state.dart` | `ChatState` | 聊天状态 | composing, paused, active |
| `message_enums.dart` | 多个枚举 | 消息类型/状态 | MessageType, MessageStatus |
| `message_media_info.dart` | `MessageMediaInfo` | 媒体信息 | url, mimeType, size, thumbnail |
| `message_reply_info.dart` | `MessageReplyInfo` | 回复信息 | originalId, originalContent |
| `device_info.dart` | `DeviceInfo` | 设备信息 | deviceId, platform, lastActive | review: 这个暂时不要了，暂时不做多设备管理

### 3.2 Repository 接口 (6 个)

| 文件 | 接口 | 职责 | 关键方法 |
|------|------|------|---------|
| `message_repository.dart` | `MessageRepository` | 消息管理 | sendMessage(), watchMessages() |
| `conversation_repository.dart` | `ConversationRepository` | 会话管理 | watchConversations(), deleteConversation() |
| `contact_repository.dart` | `ContactRepository` | 联系人管理 | watchContacts(), getContactInfo() |
| `group_repository.dart` | `GroupRepository` | 群组管理 | createGroup(), getMembers() |
| `presence_repository.dart` | `PresenceRepository` | 在线状态 | watchPresence(), setPresence() |
| `connection_repository.dart` | `ConnectionRepository` | 连接管理 | connect(), disconnect() |

### 3.3 UseCases (18 个)

| 文件 | 类 | 职责 |
|------|-----|------|
| **消息相关** | | |
| `send_message_usecase.dart` | `SendMessageUseCase` | 发送消息 |
| `get_conversation_messages_usecase.dart` | `GetConversationMessagesUseCase` | 获取会话消息 |
| `mark_message_as_read_usecase.dart` | `MarkMessageAsReadUseCase` | 标记已读 |
| `edit_message_usecase.dart` | `EditMessageUseCase` | 编辑消息 |
| `retract_message_usecase.dart` | `RetractMessageUseCase` | 撤回消息 |
| `search_messages_usecase.dart` | `SearchMessagesUseCase` | 搜索消息 |
| **群组相关** | | |
| `create_group_usecase.dart` | `CreateGroupUseCase` | 创建群组 |
| `join_group_usecase.dart` | `JoinGroupUseCase` | 加入群组 |
| `leave_group_usecase.dart` | `LeaveGroupUseCase` | 离开群组 |
| `disband_group_usecase.dart` | `DisbandGroupUseCase` | 解散群组 |
| `invite_member_usecase.dart` | `InviteMemberUseCase` | 邀请成员 |
| `remove_member_usecase.dart` | `RemoveMemberUseCase` | 移除成员 |
| `set_admin_usecase.dart` | `SetAdminUseCase` | 设置管理员 | review: 这里有是对称的吗？赋邓和移除管理员身份
| `transfer_owner_usecase.dart` | `TransferOwnerUseCase` | 转让群主 |
| `set_announcement_usecase.dart` | `SetAnnouncementUseCase` | 设置公告 |
| `get_group_members_usecase.dart` | `GetGroupMembersUseCase` | 获取群成员 |
| **其他** | | |
| `connect_usecase.dart` | `ConnectUseCase` | XMPP 连接 |
| `get_contact_info_usecase.dart` | `GetContactInfoUseCase` | 获取联系人信息 |  review: 这个和contact_repository有什么区别

### 3.4 Events (12 个文件) - 领域事件

| 文件 | 包含事件 |
|------|---------|
| `im_event.dart` | `IMEvent` 基类 |
| `message_events.dart` | MessageReceived, MessageSent, MessageDelivered, MessageRead, MessageFailed, MessageRetracted |
| `conversation_events.dart` | ConversationCreated, ConversationUpdated, ConversationDeleted |
| `contact_events.dart` | ContactAdded, ContactRemoved, ContactUpdated, SubscriptionRequest |
| `group_events.dart` | GroupCreated, GroupJoined, GroupLeft, MemberInvited, MemberRemoved |
| `presence_events.dart` | PresenceChanged, PresenceUnavailable |
| `connection_events.dart` | Connected, Disconnected, Reconnecting, ConnectionError |
| `media_events.dart` | UploadProgress, UploadCompleted, UploadFailed |
| `discovery_events.dart` | DiscoInfoReceived, DiscoItemsReceived |
| `pubsub_events.dart` | BookmarksReceived, AvatarUpdated |
| `advanced_events.dart` | ReceiptRequested, ChatStateReceived |

### 3.5 Actions (1 个文件)

| 文件 | 类 | 职责 |
|------|-----|------|
| `persistence_action.dart` | `PersistenceAction` | 数据库操作指令（SaveMessage, UpdateStatus, DeleteMessage...） |

---

## 4. DATA 层

### 4.1 DataSources (6 个文件)

| 文件 | 类 | 职责 |
|------|-----|------|
| `xmpp_connection.dart` | `XmppConnection` | XMPP 连接管理（基于 whixp） |
| `xmpp_reconnect_manager.dart` | `XmppReconnectManager` | 断线重连 |
| `xmpp_heartbeat_manager.dart` | `XmppHeartbeatManager` | 心跳保活 |
| `xmpp_utils.dart` | `XmppUtils` | XMPP 工具方法 |
| `contacts_api_datasource.dart` | `ContactsApiDataSource` | 联系人 API 接口 |
| `contacts_api_datasource_http.dart` | `ContactsApiDataSourceHttp` | 联系人 API 实现 |

### 4.2 Database (Drift)

#### 表定义 (`tables.dart`)

| 表名 | 字段 | 用途 |
|------|------|------|
| `Messages` | id, conversationJid, fromJid, toJid, content, type, status, timestamp... | 消息存储 |
| `Conversations` | jid, name, avatar, lastMessage, unreadCount, isPinned, isMuted... | 会话元数据 |
| `Contacts` | jid, uid, nickname, avatar, role... | JID↔UID 映射 |
| `Groups` | jid, name, owner, description, memberCount, announcement... | 群组信息 |
| `GroupMembers` | groupJid, memberJid, nickname, role, affiliation... | 群成员关系 |
| `UploadTasks` | id, messageId, filePath, status, progress... | 上传任务队列 |
| `RetractedOriginals` | messageId, originalContent, retractedAt... | 撤回消息原文（5分钟缓存） |
| `MamSyncTasks` | id, conversationJid, startTime, endTime, status... | MAM 同步任务 |
| `ConversationSyncMeta` | conversationJid, lastSyncTime, mamId... | 同步元数据 |

#### DAOs (8 个)

| 文件 | 类 | 关键方法 |
|------|-----|---------|
| `messages_dao.dart` | `MessagesDao` | insert(), watchByConversation(), updateStatus(), search() |
| `conversations_dao.dart` | `ConversationsDao` | watchAll(), upsert(), updateLastMessage(), pin(), mute() |
| `contacts_dao.dart` | `ContactsDao` | getByJid(), batchUpsert(), watchAll() |
| `groups_dao.dart` | `GroupsDao` | insert(), getMembers(), updateAnnouncement() |
| `upload_tasks_dao.dart` | `UploadTasksDao` | enqueue(), dequeue(), updateProgress() |
| `retracted_originals_dao.dart` | `RetractedOriginalsDao` | save(), getOriginal(), cleanExpired() |
| `mam_sync_tasks_dao.dart` | `MamSyncTasksDao` | enqueue(), markCompleted(), getPending() |
| `conversation_sync_meta_dao.dart` | `ConversationSyncMetaDao` | getLastSync(), updateSync() |

### 4.3 Coordinators (核心协调器) ⭐

```
┌─────────────────────────────────────────────────────────────────────────┐
│                         Coordinators 关系图                             │
├─────────────────────────────────────────────────────────────────────────┤
│                                                                          │
│                        XmppStreamBridge                                  │
│                              │                                           │
│              ┌───────────────┼───────────────┐                          │
│              ▼               ▼               ▼                          │
│      ReceiveCoordinator  (Message/Presence/IQ 分发)                      │
│              │                                                           │
│              ▼                                                           │
│      ┌───────────────────────────────────────────────┐                  │
│      │  Parsers → Processors → PersistenceQueue       │                  │
│      │                    │                           │                  │
│      │                    ▼                           │                  │
│      │                EventBus                        │                  │
│      └───────────────────────────────────────────────┘                  │
│                              │                                           │
│              ┌───────────────┼───────────────┐                          │
│              ▼               ▼               ▼                          │
│      ReceiptHandler  SubscriptionHandler  MucRejoinHandler              │
│      (自动发回执)     (处理好友请求)       (重入房间同步)                │
│              │               │               │                          │
│              └───────────────┼───────────────┘                          │
│                              ▼                                           │
│                      SendCoordinator ◄────────────────┐                 │
│                              │                        │                 │
│              ┌───────────────┼───────────────┐        │                 │
│              ▼               ▼               ▼        │                 │
│        MessageSender    RoomSender     RosterSender   │                 │
│        MediaMsgSender   BookmarksSender SyncSender    │                 │
│                                                       │                 │
│                      DataSyncCoordinator ─────────────┘                 │
│                              │                                           │
│                              ▼                                           │
│                      MamSyncManager                                      │
│                                                                          │
└─────────────────────────────────────────────────────────────────────────┘
```

| 文件 | 类 | 行数 | 职责 |
|------|-----|------|------|
| `send_coordinator.dart` | `SendCoordinator` | 324 | **发送总入口**：协调所有发送操作 |
| `receive_coordinator.dart` | `ReceiveCoordinator` | 350 | **接收总入口**：接收 stanza → 解析 → 处理 → 持久化 → 事件 |
| `data_sync_coordinator.dart` | `DataSyncCoordinator` | **615** | **登录后同步**：Roster + Bookmarks + MAM |
| `mam_sync_manager.dart` | `MamSyncManager` | **819** | **历史消息同步**：MAM 协议实现 |
| `xmpp_stream_bridge.dart` | `XmppStreamBridge` | 120 | 桥接 whixp 事件流到 ReceiveCoordinator |
| `receipt_handler.dart` | `ReceiptHandler` | 80 | 监听事件，自动发送送达回执 |
| `subscription_handler.dart` | `SubscriptionHandler` | 100 | 监听事件，处理好友订阅请求 |
| `muc_rejoin_handler.dart` | `MucRejoinHandler` | 60 | 监听群重入事件，触发 MAM 重同步 |

#### Senders (8 个)

| 文件 | 类 | 职责 |
|------|-----|------|
| `message_sender.dart` | `MessageSender` | 发送文本消息 |
| `media_message_sender.dart` | `MediaMessageSender` | 发送图片/文件消息 |
| `audio_message_sender.dart` | `AudioMessageSender` | 发送语音消息 |
| `room_sender.dart` | `RoomSender` | MUC 操作（加入/离开/创建群） |
| `roster_sender.dart` | `RosterSender` | Roster 操作（好友请求/删除） |
| `bookmarks_sender.dart` | `BookmarksSender` | Bookmarks 操作（收藏群组） |
| `sync_sender.dart` | `SyncSender` | 同步操作（回执/状态/MAM 请求） |
| `sender_types.dart` | - | Sender 相关类型定义 |

### 4.4 Parsers (4 个) - XMPP Stanza 解析

| 文件 | 类 | 输入 | 输出 |
|------|-----|------|------|
| `stanza_parser.dart` | `StanzaParser` | 基类 | - |
| `message_parser.dart` | `MessageParser` | whixp Message | ParsedMessage |
| `presence_parser.dart` | `PresenceParser` | whixp Presence | ParsedPresence |
| `iq_parser.dart` | `IQParser` | whixp IQ | ParsedIQ（多种子类型） |

### 4.5 Processors (6 个) - 业务处理

| 文件 | 类 | 职责 | 输出 |
|------|-----|------|------|
| `stanza_processor.dart` | `StanzaProcessor` | 基类 | - |
| `message_processor.dart` | `MessageProcessor` | 处理消息 | IMEvent + PersistenceAction |
| `presence_processor.dart` | `PresenceProcessor` | 处理在线状态 | IMEvent + PersistenceAction |
| `iq_processor.dart` | `IQProcessor` | 处理 IQ 响应 | IMEvent + PersistenceAction |
| `message_processor_helpers.dart` | - | 消息处理辅助函数 | - |
| `processor_registry.dart` | `ProcessorRegistry` | 处理器工厂 | 根据类型返回对应 Processor |

### 4.6 Persistence (1 个)

| 文件 | 类 | 职责 |
|------|-----|------|
| `persistence_queue.dart` | `PersistenceQueue` | 批量执行 PersistenceAction，保证顺序和原子性 |

### 4.7 Outbound/Serializers (5 个) - 消息序列化

| 文件 | 类 | 职责 |
|------|-----|------|
| `message_serializer.dart` | `MessageSerializer` | 主入口：ImMessage → XMPP Stanza |
| `muc_serializer.dart` | `MucSerializer` | MUC 相关序列化 |
| `media_serializer.dart` | `MediaSerializer` | 媒体消息序列化 |
| `sync_serializer.dart` | `SyncSerializer` | 同步相关序列化（回执、MAM） |
| `serializer_utils.dart` | - | 序列化工具函数 |

### 4.8 Mappers (4 个) - 数据转换

| 文件 | 类 | 转换 |
|------|-----|------|
| `message_mapper.dart` | `MessageMapper` | DB Row ↔ ImMessage |
| `conversation_mapper.dart` | `ConversationMapper` | DB Row ↔ Conversation |
| `contact_mapper.dart` | `ContactMapper` | DB Row ↔ ContactInfo |
| `group_mapper.dart` | `GroupMapper` | DB Row ↔ Group |

### 4.9 Repositories 实现 (6 个)

| 文件 | 类 | 依赖 |
|------|-----|------|
| `message_repository_impl.dart` | `MessageRepositoryImpl` | MessagesDao, SendCoordinator |
| `conversation_repository_impl.dart` | `ConversationRepositoryImpl` | ConversationsDao |
| `contact_repository_impl.dart` | `ContactRepositoryImpl` | ContactsDao, ContactsApiDataSource |
| `group_repository_impl.dart` | `GroupRepositoryImpl` | GroupsDao, SendCoordinator |
| `presence_repository_impl.dart` | `PresenceRepositoryImpl` | PresenceCache |
| `connection_repository_impl.dart` | `ConnectionRepositoryImpl` | XmppConnection |

### 4.10 Upload (8 个) - 文件上传

| 文件 | 类 | 职责 |
|------|-----|------|
| `http_upload_service.dart` | `HttpUploadService` | XEP-0363 HTTP Upload |
| `chunked_uploader.dart` | `ChunkedUploader` | 分块上传 |
| `media_uploader.dart` | `MediaUploader` | 媒体上传入口 |
| `media_upload_queue.dart` | `MediaUploadQueue` | 上传队列管理 |
| `upload_queue_manager.dart` | `UploadQueueManager` | 队列调度 |
| `cancellable_upload.dart` | `CancellableUpload` | 可取消上传 |
| `media_validator.dart` | `MediaValidator` | 媒体文件校验 |
| `upload_types.dart` | - | 上传相关类型 |

### 4.11 Services (8 个) - 媒体处理

| 文件 | 类 | 职责 |
|------|-----|------|
| `image_processor.dart` | `ImageProcessor` | 图片压缩、缩略图 |
| `video_processor.dart` | `VideoProcessor` | 视频压缩、缩略图 |
| `audio_processor.dart` | `AudioProcessor` | 音频处理 |
| `exif_processor.dart` | `ExifProcessor` | EXIF 信息处理 |
| `media_metadata.dart` | `MediaMetadata` | 媒体元数据提取 |
| `file_cache_service.dart` | `FileCacheService` | 文件缓存（500MB LRU） |
| `file_magic_bytes.dart` | `FileMagicBytes` | 文件类型检测 |
| `retry_uploader.dart` | `RetryUploader` | 上传重试 |

### 4.12 Cache (1 个)

| 文件 | 类 | 职责 |
|------|-----|------|
| `presence_cache.dart` | `PresenceCache` | 在线状态内存缓存 |

### 4.13 Stanzas (10 个) - 解析后的数据结构

| 文件 | 类 | 用途 |
|------|-----|------|
| `parsed_xmpp_stanza.dart` | `ParsedXmppStanza` | 基类 |
| `parsed_message.dart` | `ParsedMessage` | 解析后的消息 |
| `parsed_presence.dart` | `ParsedPresence` | 解析后的在线状态 |
| `parsed_iq_base.dart` | `ParsedIQ` | IQ 基类 |
| `parsed_iq_roster.dart` | `ParsedIQRoster` | Roster 响应 |
| `parsed_iq_mam.dart` | `ParsedIQMam` | MAM 响应 |
| `parsed_iq_disco.dart` | `ParsedIQDisco` | Service Discovery 响应 |
| `parsed_iq_muc_admin.dart` | `ParsedIQMucAdmin` | MUC Admin 响应 |
| `parsed_iq_vcard.dart` | `ParsedIQVCard` | VCard 响应 |
| `parsed_iq_misc.dart` | - | 其他 IQ 响应 |

### 4.14 Models (2 个)

| 文件 | 类 | 用途 |
|------|-----|------|
| `contacts_api_model.dart` | `ContactApiModel` | API 返回的联系人模型 |
| `user_info_model.dart` | `UserInfoModel` | 用户信息模型 |

---

## 5. PRESENTATION 层

### 5.1 Providers (18 个)

| 文件 | Provider | 职责 |
|------|----------|------|
| **基础设施** | | |
| `connection_provider.dart` | `connectionProvider` | XMPP 连接状态 |
| `coordinator_providers.dart` | 多个 Provider | Coordinator 依赖注入 |
| `conversation_provider.dart` | `conversationProvider` | 会话列表（核心） |
| `messages_provider.dart` | `conversationMessagesProvider` | 消息列表 |
| **功能 Provider** | | |
| `contact_list_provider.dart` | `allContactsProvider`, `filteredContactsProvider` | 联系人列表 |
| `group_members_provider.dart` | `groupMembersProvider` | 群成员列表 |
| `group_invitation_provider.dart` | `groupInvitationProvider` | 群邀请 |
| `subscription_provider.dart` | `subscriptionProvider` | 好友请求 |
| `bookmark_provider.dart` | `bookmarkProvider` | 收藏的群组 |
| `message_search_provider.dart` | `messageSearchProvider` | 消息搜索 |
| `im_permission_provider.dart` | `imPermissionProvider` | 群权限检查 |
| `device_management_provider.dart` | `devicesProvider` | 设备管理 |
| **工具 Provider** | | |
| `usecase_providers.dart` | 多个 Provider | UseCase 依赖注入 |
| `upload_providers.dart` | 多个 Provider | 上传相关 |
| `audio_playback_provider.dart` | `audioPlaybackProvider` | 语音播放 |
| `transient_state_provider.dart` | `transientStateProvider` | 临时 UI 状态 |

### 5.2 Pages (20+ 个)

| 文件 | 页面 | 功能 |
|------|------|------|
| **核心页面** | | |
| `conversation_list_page.dart` | 会话列表 | 显示所有会话，支持置顶/删除 |
| `chat_detail_page.dart` | 聊天详情 | 消息列表 + 输入框 |
| `contact_list_page.dart` | 联系人列表 | 按字母分组的联系人 |
| `contact_detail_page.dart` | 联系人详情 | 头像、昵称、发消息入口 |
| `contact_picker_page.dart` | 联系人选择器 | 创建群/转发消息时选人 |
| **群组相关** | | |
| `create_group_page.dart` | 创建群组 | 选成员、设名称 |
| `group_detail/` | 群详情 | 群信息、成员管理 |
| `group_members_page.dart` | 群成员列表 | 查看/管理成员 |
| `group_invitations_page.dart` | 群邀请列表 | 待处理的群邀请 |
| `announcement_edit_page.dart` | 编辑公告 | 群公告编辑 |
| **媒体相关** | | |
| `media/image_preview_page.dart` | 图片预览 | 大图查看、保存 |
| `media/video_player_page.dart` | 视频播放 | 视频播放器 |
| `media_list_page.dart` | 媒体列表 | 会话内所有媒体 |
| **设置/其他** | | |
| `chat_settings_page.dart` | 聊天设置 | 免打扰、置顶等 |
| `message_search_page.dart` | 消息搜索 | 全局/会话内搜索 |
| `class_contacts_page.dart` | 班级联系人 | 按班级显示联系人 |
| `pending_subscriptions_page.dart` | 待处理订阅 | 好友请求列表 |
| `device_management_page.dart` | 设备管理 | 多设备登录管理 |
| `im_debug_page_v2.dart` | 调试页面 | 开发调试用 |

### 5.3 Widgets (40+ 个)

#### 基础组件 (`widgets/base/`)

| 文件 | 组件 | 功能 |
|------|------|------|
| `im_avatar.dart` | `ImAvatar` | 头像（支持在线状态） |
| `im_badge.dart` | `ImBadge` | 未读角标 |
| `im_time_label.dart` | `ImTimeLabel` | 时间显示 |
| `im_empty_state.dart` | `ImEmptyState` | 空状态 |
| `im_error_state.dart` | `ImErrorState` | 错误状态 |

#### 业务组件 (`widgets/business/`)

| 文件 | 组件 | 功能 |
|------|------|------|
| `conversation_tile.dart` | `ConversationTile` | 会话列表项 |
| `contact_tile.dart` | `ContactTile` | 联系人列表项 |
| `group_member_tile.dart` | `GroupMemberTile` | 群成员列表项 |

#### 消息组件 (`widgets/message/`)

| 文件 | 组件 | 功能 |
|------|------|------|
| `message_bubble.dart` | `MessageBubble` | 消息气泡 |
| `text_message_widget.dart` | `TextMessageWidget` | 文本消息 |
| `image_message_widget.dart` | `ImageMessageWidget` | 图片消息 |
| `audio_message_widget.dart` | `AudioMessageWidget` | 语音消息 |
| `file_message_widget.dart` | `FileMessageWidget` | 文件消息 |
| `video_message_widget.dart` | `VideoMessageWidget` | 视频消息 |
| `system_message_widget.dart` | `SystemMessageWidget` | 系统消息 |
| `message_status_icon.dart` | `MessageStatusIcon` | 发送状态图标 |

#### 输入组件 (`widgets/input/`)

| 文件 | 组件 | 功能 |
|------|------|------|
| `message_input_area.dart` | `MessageInputArea` | 输入区域主组件 |
| `input_controller.dart` | `InputController` | 输入控制器 |
| `attachment_picker.dart` | `AttachmentPicker` | 附件选择器 |
| `mention_overlay.dart` | `MentionOverlay` | @提及选择 |
| `emoji_picker.dart` | `EmojiPicker` | 表情选择 |
| `keyboard_manager.dart` | `KeyboardManager` | 键盘管理 |
| `voice_recorder.dart` | `VoiceRecorder` | 语音录制 |

### 5.4 Theme (1 个)

| 文件 | 类 | 内容 |
|------|-----|------|
| `im_design_tokens.dart` | `ImDesignTokens` | 颜色、尺寸、字体、间距常量 |

### 5.5 Utils (3 个)

| 文件 | 类/函数 | 功能 |
|------|---------|------|
| `time_formatter.dart` | `TimeFormatter` | 时间格式化（今天/昨天/星期） |
| `date_separator_helper.dart` | `DateSeparatorHelper` | 日期分隔符插入 |
| `message_text_renderer.dart` | `MessageTextRenderer` | 消息文本渲染（链接、@、表情） |

### 5.6 Mappers (1 个)

| 文件 | 类 | 功能 |
|------|-----|------|
| `message_mapper.dart` | `UIMessageMapper` | ImMessage → flutter_chat_core.Message |

---

## 6. 数据流图

### 6.1 消息发送流程

```
用户点击发送
    │
    ▼
MessageInputArea.onSend()
    │
    ▼
SendMessageUseCase.execute(ImMessage)
    │
    ▼
MessageRepository.sendMessage()
    │
    ▼
SendCoordinator.sendMessage()
    │
    ├─► MessageSender.send()
    │       │
    │       ├─► PersistenceQueue.enqueue(SaveMessage)
    │       │       │
    │       │       └─► MessagesDao.insert() → 本地数据库
    │       │
    │       ├─► MessageSerializer.serialize() → XMPP Stanza
    │       │
    │       └─► XmppConnection.send() → 服务器
    │
    └─► EventBus.emit(MessageSent)
            │
            └─► UI 更新（乐观更新）
```

### 6.2 消息接收流程

```
XMPP 服务器推送消息
    │
    ▼
XmppConnection (whixp)
    │
    ▼
XmppStreamBridge.onMessage()
    │
    ▼
ReceiveCoordinator.ingestMessage()
    │
    ├─► MessageParser.parse() → ParsedMessage
    │
    ├─► MessageProcessor.process()
    │       │
    │       ├─► 生成 PersistenceAction (SaveMessage, UpsertConversation)
    │       │
    │       └─► 生成 IMEvent (MessageReceived, ReceiptRequested)
    │
    ├─► PersistenceQueue.enqueueAll(actions)
    │       │
    │       └─► DAOs → 本地数据库
    │
    └─► EventBus.emitAll(events)
            │
            ├─► ReceiptHandler (如果需要回执)
            │       │
            │       └─► SendCoordinator → 发送回执
            │
            └─► conversationMessagesProvider
                    │
                    └─► UI 更新
```

### 6.3 登录后同步流程

```
XMPP 连接成功
    │
    ▼
DataSyncCoordinator.startSync()
    │
    ├─► 1. RosterSender.requestRoster()
    │       │
    │       └─► 获取好友列表 → ContactsDao
    │
    ├─► 2. BookmarksSender.requestBookmarks()
    │       │
    │       └─► 获取收藏群组 → GroupsDao
    │
    └─► 3. MamSyncManager.startInitialSync()
            │
            ├─► 对每个会话发送 MAM 请求
            │
            ├─► 接收历史消息 → MessagesDao
            │
            └─► 更新同步进度 → ConversationSyncMetaDao
```

---

## 7. 问题类标注

### 超过 300 行红线的类

| 类 | 行数 | 建议 |
|----|------|------|
| `MamSyncManager` | **819** | 拆分为 TaskQueue + StateMachine + Executor |
| `DataSyncCoordinator` | **615** | 拆分为独立的 SyncTask 类 |
| `ReceiveCoordinator` | 350 | 可接受，但可考虑提取 BufferManager |
| `IQProcessor` | 332 | 可按 IQ 类型拆分 |
| `MessageProcessor` | 324 | 可接受 |

### 命名不一致的类

| 当前名称 | 实际职责 | 建议名称 |
|---------|---------|---------|
| `MamSyncManager` | 协调 MAM 同步 | `MamSyncCoordinator` |
| `ReceiptHandler` | 监听事件自动发送回执 | `ReceiptAutoResponder` |
| `SubscriptionHandler` | 处理好友请求 | `SubscriptionProcessor` |
| `MucRejoinHandler` | 监听重入事件触发同步 | `RoomRejoinEventListener` |

### 生命周期不受管理的类

- `ReceiptHandler` - 独立监听 EventBus，无统一管理
- `SubscriptionHandler` - 同上
- `MucRejoinHandler` - 同上

---

## 8. 快速定位表

| 我想要... | 找这个类 |
|----------|---------|
| 发送消息 | `SendCoordinator` → `MessageSender` |
| 接收消息处理 | `ReceiveCoordinator` → `MessageProcessor` |
| 消息存储 | `MessagesDao` |
| 会话列表 | `ConversationsDao` + `conversationProvider` |
| 联系人信息 | `ContactsDao` + `GetContactInfoUseCase` |
| 群组操作 | `RoomSender` + 相关 UseCase |
| 历史消息同步 | `MamSyncManager` + `DataSyncCoordinator` |
| 文件上传 | `MediaUploader` + `HttpUploadService` |
| UI 组件 | `presentation/widgets/` |
| 配置修改 | `ImConfig` |

---

**文档生成时间**: 2025-12-06
