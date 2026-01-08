# IM_V2 目录结构及调用关系

## 按目录分组的调用关系图

### 1. Core 层（基础设施）

```mermaid
graph TB
    subgraph Core["core/ - 基础设施层"]
        EventBus[EventBus<br/>全局事件总线]
        EventDispatcher[EventDispatcher<br/>事件分发器]
        TransientStateManager[TransientStateManager<br/>瞬态状态管理]
        ImConfig[ImConfig<br/>配置]
        ImLogger[ImLogger<br/>日志工具]
        CancellationToken[CancellationToken<br/>取消令牌]
        ImLifecycleMonitor[ImLifecycleMonitor<br/>生命周期监控]
    end
    
    EventBus --> EventDispatcher
    EventDispatcher --> TransientStateManager
```

**职责**: 提供基础设施服务，被所有其他层使用

---

### 2. Data/Datasources 层（XMPP 连接）

```mermaid
graph TB
    subgraph Datasources["data/datasources/ - XMPP 连接层"]
        XmppConnection[XmppConnection<br/>XMPP 连接管理]
        XmppReconnectManager[XmppReconnectManager<br/>重连管理]
        XmppHeartbeatManager[XmppHeartbeatManager<br/>心跳管理]
        ConnectionGuardian[ConnectionGuardian<br/>连接守护]
    end
    
    subgraph External["外部依赖"]
        EventBus2[EventBus]
        ImConfig2[ImConfig]
    end
    
    XmppConnection --> XmppReconnectManager
    XmppConnection --> XmppHeartbeatManager
    XmppConnection --> ConnectionGuardian
    XmppConnection --> EventBus2
    XmppConnection --> ImConfig2
```

**职责**: 管理 XMPP 连接、重连、心跳

**调用关系**:
- `XmppConnection` 被 `ImModuleManager` 创建和管理
- `XmppConnection` 发送事件到 `EventBus`
- `XmppConnection` 提供 Stream 给 `Receivers`

---

### 3. Data/Parsers 层（解析器）

```mermaid
graph TB
    subgraph Parsers["data/parsers/ - 解析层"]
        StanzaParser[StanzaParser<br/>抽象基类]
        MessageParser[MessageParser<br/>消息解析器]
        PresenceParser[PresenceParser<br/>状态解析器]
        IQParser[IQParser<br/>IQ 解析器]
    end
    
    subgraph Input["输入"]
        WhixpMessage[whixp.Message]
        WhixpPresence[whixp.Presence]
        WhixpIQ[whixp.IQ]
    end
    
    subgraph Output["输出"]
        ParsedMessage[ParsedMessage]
        ParsedPresence[ParsedPresence]
        ParsedIQ[ParsedIQ]
    end
    
    StanzaParser <|-- MessageParser
    StanzaParser <|-- PresenceParser
    StanzaParser <|-- IQParser
    
    WhixpMessage --> MessageParser
    MessageParser --> ParsedMessage
    
    WhixpPresence --> PresenceParser
    PresenceParser --> ParsedPresence
    
    WhixpIQ --> IQParser
    IQParser --> ParsedIQ
```

**职责**: 将 whixp 库的 Stanza 对象解析为领域层的 ParsedXmppStanza

**调用关系**:
- 被 `Receivers` 调用

---

### 4. Data/Processors 层（处理器）

```mermaid
graph TB
    subgraph Processors["data/processors/ - 处理层"]
        StanzaProcessor[StanzaProcessor<br/>抽象基类]
        MessageProcessor[MessageProcessor<br/>消息处理器]
        PresenceProcessor[PresenceProcessor<br/>状态处理器]
        IQProcessor[IQProcessor<br/>IQ 处理器]
    end

    subgraph Input2["输入"]
        ParsedMessage2[ParsedMessage]
        ParsedPresence2[ParsedPresence]
        ParsedIQ2[ParsedIQ]
    end

    subgraph Output2["输出"]
        ProcessResult[ProcessResult<br/>events + actions]
    end

    StanzaProcessor <|-- MessageProcessor
    StanzaProcessor <|-- PresenceProcessor
    StanzaProcessor <|-- IQProcessor

    ParsedMessage2 --> MessageProcessor
    ParsedPresence2 --> PresenceProcessor
    ParsedIQ2 --> IQProcessor

    MessageProcessor --> ProcessResult
    PresenceProcessor --> ProcessResult
    IQProcessor --> ProcessResult
```

**职责**: 处理解析后的 Stanza，生成事件和持久化操作

**调用关系**:
- 被 `Receivers` 调用

---

### 5. Data/Receivers 层（接收器）

```mermaid
graph TB
    subgraph Receivers["data/receivers/ - 接收层"]
        MessageReceiver[MessageReceiver<br/>消息接收器]
        PresenceReceiver[PresenceReceiver<br/>状态接收器]
        IQReceiver[IQReceiver<br/>IQ 接收器]
    end
    
    subgraph Dependencies["依赖"]
        MessageParser3[MessageParser]
        MessageProcessor3[MessageProcessor]
        PresenceParser3[PresenceParser]
        PresenceProcessor3[PresenceProcessor]
        IQParser3[IQParser]
        IQProcessor3[IQProcessor]
        PersistenceQueue[PersistenceQueue]
        EventDispatcher2[EventDispatcher]
        EventBus3[EventBus]
    end
    
    subgraph Input3["输入"]
        XmppConnection2[XmppConnection<br/>onMessage Stream]
        XmppConnection3[XmppConnection<br/>onPresence Stream]
        XmppConnection4[XmppConnection<br/>onIQ Stream]
    end
    
    XmppConnection2 --> MessageReceiver
    MessageReceiver --> MessageParser3
    MessageReceiver --> MessageProcessor3
    MessageReceiver --> PersistenceQueue
    MessageReceiver --> EventDispatcher2
    MessageReceiver --> EventBus3
    
    XmppConnection3 --> PresenceReceiver
    PresenceReceiver --> PresenceParser3
    PresenceReceiver --> PresenceProcessor3
    PresenceReceiver --> PersistenceQueue
    PresenceReceiver --> EventDispatcher2
    
    XmppConnection4 --> IQReceiver
    IQReceiver --> IQParser3
    IQReceiver --> IQProcessor3
    IQReceiver --> PersistenceQueue
    IQReceiver --> EventDispatcher2
```

**职责**: 完整处理入站 Stanza 的流程：解析 → 处理 → 持久化 → 分发

**调用关系**:
- 被 `ImModuleManager` 创建和初始化
- 订阅 `XmppConnection` 的 Stream

---

### 6. Data/Coordinators 层（协调器）

```mermaid
graph TB
    subgraph Coordinators["data/coordinators/ - 协调层"]
        ImModuleManager[ImModuleManager<br/>IM 模块总管理器]
        SendCoordinator[SendCoordinator<br/>发送协调器]
        DataSyncOrchestrator[DataSyncOrchestrator<br/>数据同步编排器]
        ReceiptHandler[ReceiptHandler<br/>回执处理]
        SubscriptionHandler[SubscriptionHandler<br/>订阅处理]
        ImTokenRefreshHandler[ImTokenRefreshHandler<br/>Token 刷新]
    end

    subgraph Managers["Managers"]
        RosterManager[RosterManager]
        MucManager[MucManager]
        MamManager[MamManager]
        ClassSyncManager[ClassSyncManager]
        RetryManager[RetryManager]
    end

    subgraph Senders["Senders"]
        MessageSender[MessageSender]
        RoomSender[RoomSender]
        SyncSender[SyncSender]
        RosterSender[RosterSender]
        BookmarksSender[BookmarksSender]
    end

    ImModuleManager --> SendCoordinator
    ImModuleManager --> ReceiptHandler
    ImModuleManager --> SubscriptionHandler
    ImModuleManager --> ImTokenRefreshHandler
    
    SendCoordinator --> MessageSender
    SendCoordinator --> RoomSender
    SendCoordinator --> SyncSender
    SendCoordinator --> RosterSender
    SendCoordinator --> BookmarksSender
    
    DataSyncOrchestrator --> RosterManager
    DataSyncOrchestrator --> MucManager
    DataSyncOrchestrator --> MamManager
    DataSyncOrchestrator --> ClassSyncManager
    DataSyncOrchestrator --> RetryManager
```

**职责**: 
- `ImModuleManager`: 管理所有组件的生命周期
- `SendCoordinator`: 发送操作的门面
- `DataSyncOrchestrator`: 编排数据同步流程

---

### 7. Data/Coordinators/Senders 层（发送器）

```mermaid
graph TB
    subgraph Senders2["data/coordinators/senders/ - 发送器层"]
        MessageSender2[MessageSender<br/>消息发送]
        RoomSender2[RoomSender<br/>群聊操作]
        SyncSender2[SyncSender<br/>同步操作]
        RosterSender2[RosterSender<br/>好友列表]
        BookmarksSender2[BookmarksSender<br/>收藏夹]
    end
    
    subgraph Dependencies2["依赖"]
        PersistenceQueue2[PersistenceQueue]
        MessageSerializer[MessageSerializer]
        XmppConnection5[XmppConnection]
        EventBus4[EventBus]
    end
    
    MessageSender2 --> PersistenceQueue2
    MessageSender2 --> MessageSerializer
    MessageSender2 --> XmppConnection5
    MessageSender2 --> EventBus4
    
    RoomSender2 --> MessageSerializer
    RoomSender2 --> XmppConnection5
    
    SyncSender2 --> MessageSerializer
    SyncSender2 --> XmppConnection5
    
    RosterSender2 --> XmppConnection5
    
    BookmarksSender2 --> XmppConnection5
```

**职责**: 执行具体的发送操作

**调用关系**:
- 被 `SendCoordinator` 委托调用
- 最终调用 `XmppConnection.sendStanza()`

---

### 8. Data/Managers 层（管理器）

```mermaid
graph TB
    subgraph Managers2["data/managers/ - 管理器层"]
        RosterManager2[RosterManager<br/>好友列表管理]
        MucManager2[MucManager<br/>群聊管理]
        MamManager2[MamManager<br/>MAM 管理]
        ClassSyncManager2[ClassSyncManager<br/>班级同步]
        RetryManager2[RetryManager<br/>重试管理]
    end
    
    subgraph Dependencies3["依赖"]
        SendCoordinator2[SendCoordinator]
        MessagesDao[MessagesDao]
        GroupsDao[GroupsDao]
        RosterDao[RosterDao]
        ConversationsDao[ConversationsDao]
        EventBus5[EventBus]
    end
    
    RosterManager2 --> RosterDao
    RosterManager2 --> SendCoordinator2
    
    MucManager2 --> GroupsDao
    MucManager2 --> SendCoordinator2
    
    MamManager2 --> MessagesDao
    MamManager2 --> ConversationsDao
    MamManager2 --> SendCoordinator2
    
    ClassSyncManager2 --> GroupsDao
    ClassSyncManager2 --> SendCoordinator2
    
    RetryManager2 --> MessagesDao
    RetryManager2 --> SendCoordinator2
```

**职责**: 管理特定业务领域的同步和操作

**调用关系**:
- 被 `DataSyncOrchestrator` 调用
- 调用 `SendCoordinator` 发送请求
- 操作数据库 DAO

---

### 9. Data/Upload 层（上传）

```mermaid
graph TB
    subgraph Upload["data/upload/ - 上传层"]
        MediaUploadQueue[MediaUploadQueue<br/>上传队列]
        MediaUploader[MediaUploader<br/>上传器]
        UploadQueueManager[UploadQueueManager<br/>队列管理器]
        HttpUploadService[HttpUploadService<br/>HTTP 上传]
    end
    
    subgraph Services["Services"]
        ImageProcessor2[ImageProcessor]
        VideoProcessor[VideoProcessor]
    end
    
    MediaUploadQueue --> UploadQueueManager
    MediaUploadQueue --> MediaUploader
    
    MediaUploader --> ImageProcessor2
    MediaUploader --> VideoProcessor
    MediaUploader --> HttpUploadService
```

**职责**: 管理媒体文件上传

**调用关系**:
- `MediaUploadQueue` 管理任务调度
- `MediaUploader` 执行实际上传
- `UploadQueueManager` 控制并发

---

### 10. Data/Adapters 层（适配器）

```mermaid
graph TB
    subgraph Adapters["data/adapters/ - 适配器层"]
        MediaUploadQueueAdapter[MediaUploadQueueAdapter]
        ImageProcessorAdapter[ImageProcessorAdapter]
        MediaValidatorAdapter[MediaValidatorAdapter]
    end
    
    subgraph DomainInterfaces["Domain 接口"]
        MediaUploadService[MediaUploadService]
        ImageProcessingService[ImageProcessingService]
        MediaValidationService[MediaValidationService]
    end
    
    subgraph DataImpl["Data 实现"]
        MediaUploadQueue2[MediaUploadQueue]
        ImageProcessor3[ImageProcessor]
        MediaValidator[MediaValidator]
    end
    
    MediaUploadQueueAdapter ..|> MediaUploadService
    MediaUploadQueueAdapter --> MediaUploadQueue2
    
    ImageProcessorAdapter ..|> ImageProcessingService
    ImageProcessorAdapter --> ImageProcessor3
    
    MediaValidatorAdapter ..|> MediaValidationService
    MediaValidatorAdapter --> MediaValidator
```

**职责**: 将 Data 层实现适配为 Domain 层接口

**调用关系**:
- 实现 Domain 层接口
- 委托给 Data 层实现
- 转换返回类型（nullable → Result）

---

### 11. Data/Services 层（业务服务）

```mermaid
graph TB
    subgraph Services2["data/services/ - 业务服务层"]
        ImageProcessor4[ImageProcessor<br/>图片处理]
        VideoProcessor2[VideoProcessor<br/>视频处理]
        AudioProcessor[AudioProcessor<br/>音频处理]
        FileCacheService[FileCacheService<br/>文件缓存]
        RetryUploader[RetryUploader<br/>上传重试工具]
    end
    
    subgraph External2["外部依赖"]
        FlutterImageCompress[flutter_image_compress]
        PathProvider[path_provider]
    end
    
    ImageProcessor4 --> FlutterImageCompress
    ImageProcessor4 --> PathProvider
    
    VideoProcessor2 --> PathProvider
    
    FileCacheService --> PathProvider
```

**职责**: 提供业务服务（媒体处理、文件缓存等）

**调用关系**:
- 被 `MediaUploader` 调用
- 被 `Adapters` 适配

---

### 12. Data/Coordinators/Services 层（同步服务）

```mermaid
graph TB
    subgraph SyncServices["data/coordinators/services/ - 同步服务层"]
        SyncService[SyncService<br/>抽象接口]
        RosterSyncService[RosterSyncService]
        BookmarksSyncService[BookmarksSyncService]
        MamFetchService[MamFetchService]
        FailedMessageRetryService[FailedMessageRetryService]
    end
    
    SyncService <|-- RosterSyncService
    SyncService <|-- BookmarksSyncService
    SyncService <|-- MamFetchService
    SyncService <|-- FailedMessageRetryService
```

**职责**: 提供同步服务（与 Managers 功能重复）

**问题**: `FailedMessageRetryService` 与 `RetryManager` 功能重复

---

### 13. Domain 层（领域层）

```mermaid
graph TB
    subgraph Domain["domain/ - 领域层"]
        subgraph Entities["entities/"]
            ImMessage[ImMessage]
            ImPresence[ImPresence]
            ImConversation[ImConversation]
        end
        
        subgraph Events["events/"]
            MessageReceived[MessageReceived]
            ConnectionStateChanged[ConnectionStateChanged]
        end
        
        subgraph Repositories["repositories/"]
            MessageRepository[MessageRepository<br/>接口]
            ConversationRepository[ConversationRepository<br/>接口]
        end
        
        subgraph UseCases["usecases/"]
            SendMessageUseCase[SendMessageUseCase]
            UploadMediaUseCase[UploadMediaUseCase]
        end
    end
    
    SendMessageUseCase --> MessageRepository
    UploadMediaUseCase --> MediaUploadService
```

**职责**: 定义业务领域模型和用例

**调用关系**:
- UseCases 调用 Repository 接口
- Data 层实现 Repository 接口

---

### 14. Presentation 层（表现层）

```mermaid
graph TB
    subgraph Presentation["presentation/ - 表现层"]
        subgraph Providers["providers/"]
            ImModuleProvider[ImModuleProvider]
            CoordinatorProviders[CoordinatorProviders]
        end
        
        subgraph Pages["pages/"]
            ConversationListPage[ConversationListPage]
            ChatPage[ChatPage]
        end
        
        subgraph Widgets["widgets/"]
            MessageWidget[MessageWidget]
            ChatInput[ChatInput]
        end
    end
    
    subgraph Data2["Data 层"]
        ImModuleManager2[ImModuleManager]
        SendCoordinator3[SendCoordinator]
        DataSyncOrchestrator2[DataSyncOrchestrator]
    end
    
    ImModuleProvider --> ImModuleManager2
    CoordinatorProviders --> SendCoordinator3
    CoordinatorProviders --> DataSyncOrchestrator2
    
    ConversationListPage --> ImModuleProvider
    ChatPage --> CoordinatorProviders
```

**职责**: UI 层，通过 Provider 访问 Data 层

---

## 完整调用链示例

### 消息接收完整流程

```
XMPP Server
    ↓
XmppConnection.onMessage Stream
    ↓
MessageReceiver.handle(Message)
    ├─ MessageParser.parse(Message)
    │   └─ → ParsedMessage
    ├─ MessageProcessor.process(ParsedMessage)
    │   ├─ → List<IMEvent>
    │   └─ → List<PersistenceAction>
    ├─ PersistenceQueue.enqueueAsync(actions)
    │   └─ → 批量写入数据库
    └─ EventDispatcher.dispatchAll(events)
        ├─ TransientStateManager.updateState() (瞬态事件)
        └─ EventBus.emit() (控制信号)
            └─ → UI 监听更新
```

### 消息发送完整流程

```
UI (ChatPage)
    ↓
UseCase.sendMessage()
    ↓
MessageRepository.sendMessage()
    ↓
MessageRepositoryImpl.sendMessage()
    ↓
SendCoordinator.sendMessage(ImMessage)
    ↓
MessageSender.send(ImMessage)
    ├─ MessagesDao.insert() (status=sending)
    ├─ MessageSerializer.serialize(ImMessage)
    │   └─ → XMPP Stanza
    ├─ XmppConnection.sendStanza(stanza)
    │   └─ → XMPP Server
    └─ MessagesDao.update() (status=sent)
```

### 数据同步完整流程

```
XmppConnection.onConnected
    ↓
ImModuleManager.onConnectedCallback()
    ↓
DataSyncOrchestrator.startSync()
    ├─ RosterManager.syncRoster()
    │   └─ RosterSender.requestRoster()
    │       └─ XmppConnection.sendStanza()
    │
    ├─ MucManager.syncBookmarks()
    │   └─ BookmarksSender.requestBookmarks()
    │       └─ XmppConnection.sendStanza()
    │
    ├─ MamManager.fetchHistory()
    │   └─ SyncSender.requestMamHistory()
    │       └─ XmppConnection.sendStanza()
    │
    └─ RetryManager.retryFailedMessages()
        └─ SendCoordinator.resendMessage()
            └─ MessageSender.resend()
```

## 总结

1. **分层清晰**: Core → Data → Domain → Presentation
2. **职责明确**: 每个目录有明确的职责
3. **依赖方向**: 外层依赖内层，Domain 层不依赖 Data 层
4. **问题点**: 
   - `RetryManager` 和 `FailedMessageRetryService` 功能重复
   - `data/services/` 和 `data/coordinators/services/` 职责边界不清

