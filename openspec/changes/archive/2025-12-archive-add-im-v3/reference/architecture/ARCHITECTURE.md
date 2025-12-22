# IM v3 架构说明

> 基于2025-11-25实际代码

---

## 目录结构

```
arise_edx/lib/features/im_v2/
├── core/                    # 核心工具 ✅
│   ├── jid_helper.dart
│   ├── message_id_generator.dart
│   ├── timestamp_helper.dart
│   ├── event_bus.dart
│   ├── im_config.dart
│   └── im_metrics.dart
│
├── domain/                  # 领域层 (100% 协议无关) ✅
│   ├── entities/
│   │   ├── im_message.dart
│   │   ├── im_presence.dart
│   │   ├── conversation.dart
│   │   └── contact_info.dart
│   ├── events/              # 领域事件
│   │   └── im_event.dart    # sealed class
│   ├── actions/
│   │   └── persistence_action.dart
│   ├── repositories/        # 接口
│   │   └── messaging_repository.dart
│   └── usecases/            # ✅ 已完成
│       ├── send_message_usecase.dart
│       ├── connect_usecase.dart
│       ├── mark_message_as_read_usecase.dart
│       └── get_conversation_messages_usecase.dart
│
├── data/                    # 数据层 (协议相关) ✅
│   ├── stanzas/             # XMPP DTO
│   │   ├── parsed_message.dart
│   │   ├── parsed_presence.dart
│   │   └── parsed_iq.dart
│   ├── parsers/             # XML解析
│   ├── processors/          # 协议适配器 ✅ (已在Data层)
│   │   ├── message_processor.dart
│   │   ├── presence_processor.dart
│   │   └── iq_processor.dart
│   ├── pipeline/
│   │   ├── inbound_pipeline.dart
│   │   └── outbound_pipeline.dart
│   ├── persistence/
│   │   └── persistence_queue.dart
│   ├── database/            # Drift
│   ├── repositories/        # 实现
│   └── datasources/
│       └── xmpp_connection.dart
│
└── presentation/            # 展示层 🚧 进行中
    ├── providers/
    │   ├── usecase_providers.dart   # ✅ UseCase注入
    │   ├── messages_provider.dart
    │   └── connection_provider.dart
    ├── theme/
    │   └── im_design_tokens.dart    # ✅
    ├── widgets/
    │   ├── base/                    # ✅ ImAvatar,ImBadge,ImTimeLabel
    │   └── business/                # ✅ ConversationTile
    └── pages/
        ├── conversation_list_page.dart  # 🚧
        └── _dev/                        # Demo页面
```

---

## 数据流

```
[XMPP Server]
     ↓ stanza
[XmppConnection]
     ↓
[InboundPipeline]
     ├→ [Parser] → ParsedStanza
     ├→ [Processor] → IMEvent + PersistenceAction
     ├→ [PersistenceQueue] → Drift DB
     └→ [EventBus] → IMEvent
          ↓
[Provider] ← watch(DB) / listen(EventBus)
     ↓
[UI Widget]
```

---

## 关键设计决策

| 决策 | 选择 | 理由 |
|------|------|------|
| Processor位置 | Data层 | 理解XMPP协议(XEP)，协议切换需重写 |
| 消息显示 | Database-driven | Drift watch，数据库为真相源 |
| 重连策略 | 指数退避 | 首次失败不重连，运行时断线重试2次 |
| EventBus | Key追踪订阅 | 防止订阅泄漏 |
| 背压 | while等待+队列限制 | maxQueueSize=100, delay=50ms |
