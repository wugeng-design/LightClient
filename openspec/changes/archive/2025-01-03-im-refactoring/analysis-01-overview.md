# IM 模块架构分析 - 总览

> 创建时间: 2025-12-24
> 分析目的: 为 im-refactoring 提供全面的代码现状分析

---

## 1. 模块规模统计

| 层级 | 文件数 | 代码行数 | 占比 |
|------|--------|---------|------|
| **Domain** | ~40 | 6,953 | 10% |
| **Data** | ~120 | 26,648 | 39% |
| **Presentation** | ~140 | 34,963 | 51% |
| **Core** | ~15 | ~2,000 | - |
| **总计** | ~315 | ~70,564 | 100% |

> ⚠️ Data + Presentation 层占 90%，说明业务逻辑分散严重

---

## 2. 各层目录结构

### 2.1 Domain 层 (6,953 行)

```
domain/
├── entities/        # 12 个实体类
│   ├── im_message.dart      (9,719 字节)
│   ├── group.dart           (6,004 字节)
│   ├── contact_info.dart    (3,698 字节)
│   ├── conversation.dart    (2,538 字节)
│   ├── group_member.dart    (4,009 字节)
│   └── ...
├── repositories/    # 6 个仓库接口
│   ├── message_repository.dart     (7,905 字节)
│   ├── connection_repository.dart  (4,283 字节)
│   ├── contact_repository.dart     (4,658 字节)
│   ├── conversation_repository.dart(2,501 字节)
│   ├── group_repository.dart       (4,699 字节)
│   └── presence_repository.dart    (4,751 字节)
├── usecases/        # 18 个用例
│   ├── send_message_usecase.dart   (7,167 字节) ✅
│   ├── connect_usecase.dart        (3,101 字节) ✅
│   ├── retract_message_usecase.dart(5,747 字节)
│   └── ...
├── events/          # 事件定义
├── actions/         # 持久化动作
└── utils/           # 工具类
```

### 2.2 Data 层 (26,648 行) ⚠️ 臃肿

```
data/
├── coordinators/           # 🔴 最需要重构的部分
│   ├── data_sync_coordinator.dart    (60,380 字节 / 1,658 行) 🚨
│   ├── mam_sync_manager.dart         (45,351 字节 / 1,319 行) 🚨
│   ├── send_coordinator.dart         (12,820 字节)
│   ├── receive_coordinator.dart      (10,662 字节)
│   ├── im_lifecycle_coordinator.dart (7,014 字节)
│   └── senders/
│       ├── media_message_sender.dart (30,168 字节 / 975 行) 🚨
│       ├── message_sender.dart       (12,257 字节)
│       ├── sync_sender.dart          (9,209 字节)
│       ├── room_sender.dart          (8,467 字节)
│       └── ...
├── database/
│   ├── app_database.dart (.g.dart 10,586 行)
│   ├── daos/                    # 数据访问对象
│   │   ├── messages_dao.dart    (1,034 行)
│   │   ├── groups_dao.dart      (755 行)
│   │   ├── conversations_dao.dart
│   │   └── ...
│   └── mappers/
├── repositories/        # Repository 实现
├── processors/          # 消息处理器
├── parsers/             # 解析器
├── services/            # 服务类
├── upload/              # 上传相关
├── persistence/         # 持久化队列
├── cache/               # 缓存
└── datasources/         # 数据源
```

### 2.3 Presentation 层 (34,963 行)

```
presentation/
├── providers/              # 🔴 部分需要瘦身
│   ├── coordinator_providers.dart  (34,753 字节 / 892 行) 🚨
│   ├── conversation_provider.dart  (26,640 字节 / 724 行) 🚨
│   ├── connection_provider.dart    (18,902 字节)
│   ├── im_permission_provider.dart (13,711 字节)
│   ├── upload_providers.dart       (12,876 字节)
│   ├── messages_provider.dart      (11,121 字节)
│   ├── contact_list_provider.dart  (11,059 字节)
│   └── ...
├── pages/                  # 页面
│   ├── chat_settings_page.dart     (930 行)
│   ├── group_detail/
│   │   └── group_detail_page.dart  (897 行)
│   ├── mixins/
│   │   └── chat_event_handlers_mixin.dart (753 行)
│   └── ...
├── widgets/                # Widget 组件
├── services/               # UI 服务
├── theme/                  # 主题
└── utils/                  # 工具
```

---

## 3. 红线违规统计

**CLAUDE.md 红线**: 单文件 300 行

| 文件 | 行数 | 超标倍数 | 优先级 |
|------|------|---------|--------|
| `data_sync_coordinator.dart` | 1,658 | **5.5x** | P0 |
| `mam_sync_manager.dart` | 1,319 | 4.4x | P1 |
| `media_message_sender.dart` | 975 | 3.2x | P0 |
| `coordinator_providers.dart` | 892 | 3.0x | P1 |
| `group_detail_page.dart` | 897 | 3.0x | P2 |
| `persistence_queue.dart` | 897 | 3.0x | P2 |
| `chat_settings_page.dart` | 930 | 3.1x | P2 |
| `chat_event_handlers_mixin.dart` | 753 | 2.5x | P2 |
| `groups_dao.dart` | 755 | 2.5x | P2 |
| `conversation_provider.dart` | 724 | 2.4x | P1 |

**共计 10 个文件超过红线**

---

## 4. 现有 UseCase 清单 (18 个)

| UseCase | 行数 | 质量 | 备注 |
|---------|------|------|------|
| `connect_usecase.dart` | 117 | ✅ 优秀 | 有自定义 Result 类型 |
| `send_message_usecase.dart` | 203 | ✅ 优秀 | 完整的发送逻辑 |
| `create_group_usecase.dart` | ~95 | ✅ | - |
| `disband_group_usecase.dart` | ~70 | ✅ | - |
| `edit_message_usecase.dart` | ~140 | ✅ | - |
| `get_contact_info_usecase.dart` | ~130 | ✅ | - |
| `get_conversation_messages_usecase.dart` | ~80 | ✅ | - |
| `get_group_members_usecase.dart` | ~50 | ✅ | - |
| `invite_member_usecase.dart` | ~85 | ✅ | - |
| `join_group_usecase.dart` | ~95 | ✅ | - |
| `leave_group_usecase.dart` | ~70 | ✅ | - |
| `mark_message_as_read_usecase.dart` | ~100 | ✅ | - |
| `remove_member_usecase.dart` | ~105 | ✅ | - |
| `retract_message_usecase.dart` | ~175 | ✅ | 撤回逻辑 |
| `search_messages_usecase.dart` | ~100 | ✅ | - |
| `set_admin_usecase.dart` | ~110 | ✅ | - |
| `set_announcement_usecase.dart` | ~80 | ✅ | - |
| `transfer_owner_usecase.dart` | ~115 | ✅ | - |

> ✅ 现有 UseCase 质量良好，无需改动

---

## 5. 待创建 UseCase 清单 (im-refactoring 目标)

根据 tasks.md 和代码分析，以下 UseCase 应该从 Coordinator 中抽取：

### 5.1 会话管理 (从 conversation_provider 抽取)

| UseCase | 来源 | 优先级 |
|---------|------|--------|
| PinConversationUseCase | conversation_provider | P1 |
| UnpinConversationUseCase | conversation_provider | P1 |
| ToggleMuteConversationUseCase | conversation_provider | P1 |
| MarkConversationAsReadUseCase | conversation_provider | P1 |
| DeleteConversationUseCase | conversation_provider | P1 |

### 5.2 媒体上传 (从 media_message_sender 抽取)

| UseCase | 来源 | 优先级 |
|---------|------|--------|
| ValidateMediaFileUseCase | media_message_sender | P0 |
| CompressImageUseCase | media_message_sender | P1 |
| GenerateThumbnailUseCase | media_message_sender | P1 |
| UploadMediaWithRetryUseCase | media_message_sender | P0 |  //review: 这中间如果需要生成缩略图，允许调用GenerateThumbnailUseCase吗?
| RetryFailedUploadUseCase | media_message_sender | P1 |
| CancelUploadUseCase | media_message_sender | P1 |

### 5.3 同步管理 (从 data_sync_coordinator 抽取)

| UseCase | 来源 | 优先级 |
|---------|------|--------|
| SyncRosterUseCase | data_sync_coordinator | P1 |
| SyncBookmarksUseCase | data_sync_coordinator | P1 |
| SyncConversationsUseCase | data_sync_coordinator | P1 |
| TriggerMamSyncUseCase | mam_sync_manager | P2 |

### 5.4 连接管理 (从 connection_provider 抽取)

| UseCase | 来源 | 优先级 |
|---------|------|--------|
| DisconnectUseCase | connection_provider | P1 |
| ReconnectUseCase | connection_provider | P1 |  
| HandleNetworkChangeUseCase | connection_provider | P2 |

### 5.5 通知管理 (新功能)

| UseCase | 来源 | 优先级 |
|---------|------|--------|
| ShouldNotifyForMessageUseCase | 新实现 | P2 |
| TriggerLocalNotificationUseCase | 新实现 | P2 |

---

## 6. 下一步

1. **analysis-02-domain.md** - Domain 层详细类图
2. **analysis-03-data.md** - Data 层详细类图（重点：Coordinator）
3. **analysis-04-presentation.md** - Presentation 层详细类图
4. **analysis-05-dataflow.md** - 数据流分析
5. **analysis-06-refactoring-plan.md** - 重构前后对比

---

**文档版本**: v1.0
**最后更新**: 2025-12-24
