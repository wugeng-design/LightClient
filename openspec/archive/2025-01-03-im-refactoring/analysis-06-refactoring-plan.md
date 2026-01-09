# IM 模块架构分析 - 重构计划

> 创建时间: 2025-12-24
> 上一文档: analysis-05-dataflow.md

---

## 1. 重构总览

### 1.1 重构目标

| 目标 | 指标 | 当前 | 目标 |
|------|------|------|------|
| **文件规模** | 单文件行数 | 最大 1,658 行 | ≤ 300 行 |
| **架构一致性** | UseCase 覆盖率 | ~60% | 100% |
| **代码复用** | 重复代码率 | ~15% | < 5% |
| **可测试性** | UseCase 可独立测试 | 部分 | 全部 |

### 1.2 重构范围

```
需要重构的文件 (10 个超标文件):

┌─────────────────────────────────────────────────────────────────────┐
│                         重构优先级矩阵                                │
├─────────────────────────────────────────────────────────────────────┤
│                                                                      │
│   高影响                                                             │
│      ▲                                                               │
│      │  ┌───────────────────┐    ┌───────────────────┐              │
│      │  │data_sync_         │    │media_message_     │              │
│      │  │coordinator        │    │sender             │              │
│      │  │(1,658 行) P0      │    │(975 行) P0        │              │
│      │  └───────────────────┘    └───────────────────┘              │
│      │                                                               │
│      │  ┌───────────────────┐    ┌───────────────────┐              │
│      │  │mam_sync_manager   │    │conversation_      │              │
│      │  │(1,319 行) P1      │    │provider (724行) P1│              │
│      │  └───────────────────┘    └───────────────────┘              │
│      │                                                               │
│      │  ┌───────────────────┐    ┌───────────────────┐              │
│      │  │coordinator_       │    │persistence_queue  │              │
│      │  │providers (892行)  │    │(897 行) P2        │              │
│      │  │P1                 │    └───────────────────┘              │
│      │  └───────────────────┘                                       │
│      │                                                               │
│   低影响                                                    高紧急   │
│      └──────────────────────────────────────────────────────►       │
│                                                                      │
└─────────────────────────────────────────────────────────────────────┘
```

---

## 2. 重构前后对比

### 2.1 DataSyncCoordinator (P0)

#### 重构前

```
data_sync_coordinator.dart (1,658 行)
├── 职责 1: Roster 同步 (~300 行)
├── 职责 2: Bookmarks 同步 (~200 行)
├── 职责 3: 会话初始化 (~250 行)
├── 职责 4: 群成员同步 (~200 行)
├── 职责 5: MAM 触发 (~300 行)
├── 职责 6: 连接状态监听 (~150 行)
├── 职责 7: 重连后恢复 (~200 行)
└── 内部工具方法 (~58 行)
```

#### 重构后

```
domain/usecases/sync/
├── sync_roster_usecase.dart           (~100 行)
├── sync_bookmarks_usecase.dart         (~80 行)
├── init_conversations_usecase.dart    (~120 行)
├── sync_group_members_usecase.dart    (~100 行)
└── trigger_mam_sync_usecase.dart      (~100 行)

data/coordinators/
└── data_sync_coordinator.dart         (~300 行) ← 瘦身版
    - 只负责监听连接状态
    - 委托给 UseCase 执行具体逻辑
```

| 指标 | 重构前 | 重构后 | 变化 |
|------|--------|--------|------|
| 主文件行数 | 1,658 | ~300 | **-82%** |
| 总代码行数 | 1,658 | ~800 | -52% |
| 职责数量 | 7 | 1 | -86% |
| 可测试性 | 难 | 易 | ✅ |

---

### 2.2 MediaMessageSender (P0)

#### 重构前

```
media_message_sender.dart (975 行)
├── 校验方法 (3 个): validateImage/Video/File
├── 乐观发送 (3 个): sendImageOptimistic/sendVideoOptimistic/sendFileOptimistic
├── 重试方法 (3 个): retrySendImage/retrySendVideo/retrySendFile
├── 上传处理: _processInBackground, _handleUploadSuccess, _handleUploadFailure
└── 工具方法: _calculatePreviewSize, _getMimeType, _getMessagePreview
```

#### 重构后

```
domain/usecases/media/
├── validate_media_usecase.dart        (~100 行)
│   - validateImage(), validateVideo(), validateFile()
│   - 返回 MediaValidationResult
│
├── send_media_usecase.dart            (~200 行)
│   - sendImageOptimistic()
│   - sendVideoOptimistic()
│   - sendFileOptimistic()
│   - 乐观更新 + 启动后台上传
│
├── retry_media_upload_usecase.dart    (~150 行)
│   - retryImage(), retryVideo(), retryFile()
│   - 检查文件存在 + 重置状态
│
└── upload_media_usecase.dart          (~200 行)
    - processUpload()
    - handleSuccess(), handleFailure()

data/coordinators/senders/
└── media_message_sender.dart          (~150 行) ← 瘦身版
    - 委托给 UseCase
    - 保留工具方法
```

| 指标 | 重构前 | 重构后 | 变化 |
|------|--------|--------|------|
| 主文件行数 | 975 | ~150 | **-85%** |
| 总代码行数 | 975 | ~800 | -18% |
| UseCase 数量 | 0 | 4 | +4 |
| 可测试性 | 难 | 易 | ✅ |

---

### 2.3 MamSyncManager (P1)

#### 重构前

```
mam_sync_manager.dart (1,319 行)
├── 状态管理: 同步状态追踪
├── 单聊 MAM: 拉取历史消息
├── 群聊 MAM: MUC 历史同步
├── Gap Detection: 消息缺口检测
├── 增量同步: 基于 stanzaId
└── 重试逻辑: 失败重试机制
```

#### 重构后

```
domain/usecases/mam/
├── fetch_chat_history_usecase.dart    (~150 行)
│   - 单聊 MAM 历史拉取
│
├── fetch_group_history_usecase.dart   (~150 行)
│   - 群聊 MUC MAM 历史拉取
│
├── detect_message_gap_usecase.dart    (~100 行)
│   - Gap Detection 逻辑
│
└── sync_incremental_usecase.dart      (~120 行)
    - 增量同步

data/coordinators/
└── mam_sync_manager.dart              (~300 行) ← 瘦身版
    - 状态管理
    - 委托给 UseCase
    - 重试调度
```

| 指标 | 重构前 | 重构后 | 变化 |
|------|--------|--------|------|
| 主文件行数 | 1,319 | ~300 | **-77%** |
| 总代码行数 | 1,319 | ~820 | -38% |
| UseCase 数量 | 0 | 4 | +4 |

---

### 2.4 conversation_provider (P1)

#### 重构前 (问题：直接调用 Repository)

```dart
// conversation_provider.dart (724 行)

class ConversationNotifier extends ... {
  final ConversationRepository _repo;  // ❌ 直接依赖 Repository

  Future<void> pinConversation(String id) async {
    await _repo.setPinned(id, true);  // ❌ 绕过 UseCase
    _refreshList();
  }

  Future<void> deleteConversation(String id) async {
    await _repo.deleteConversation(id);  // ❌ 绕过 UseCase
    _conversations.removeWhere((c) => c.id == id);
    notifyListeners();
  }
}
```

#### 重构后 (通过 UseCase)

```dart
// conversation_provider.dart (~400 行)

class ConversationNotifier extends ... {
  final PinConversationUseCase _pinUseCase;
  final DeleteConversationUseCase _deleteUseCase;
  // ... 其他 UseCase

  Future<void> pinConversation(String id) async {
    final result = await _pinUseCase.execute(
      PinConversationRequest(conversationId: id),
    );

    switch (result) {
      case Success():
        _refreshList();
      case Failure(:final error):
        _showError(error);
    }
  }

  Future<void> deleteConversation(String id) async {
    final result = await _deleteUseCase.execute(
      DeleteConversationRequest(conversationId: id),
    );

    if (result.isSuccess) {
      _conversations.removeWhere((c) => c.id == id);
      notifyListeners();
    }
  }
}
```

```
新增 UseCase:
domain/usecases/conversation/
├── pin_conversation_usecase.dart       (~60 行)
├── unpin_conversation_usecase.dart     (~60 行)
├── mute_conversation_usecase.dart      (~60 行)
├── delete_conversation_usecase.dart    (~80 行)
└── save_draft_usecase.dart             (~50 行)
```

| 指标 | 重构前 | 重构后 | 变化 |
|------|--------|--------|------|
| Provider 行数 | 724 | ~400 | **-45%** |
| UseCase 覆盖 | 0% | 100% | ✅ |
| 架构一致性 | ❌ | ✅ | ✅ |

---

## 3. 新增 UseCase 清单

### 3.1 会话管理 UseCase (5 个)

| UseCase | 来源 | 行数 | 职责 |
|---------|------|------|------|
| `PinConversationUseCase` | conversation_provider | ~60 | 置顶会话 |
| `UnpinConversationUseCase` | conversation_provider | ~60 | 取消置顶 |
| `MuteConversationUseCase` | conversation_provider | ~60 | 免打扰切换 |
| `DeleteConversationUseCase` | conversation_provider | ~80 | 删除会话 |
| `SaveDraftUseCase` | conversation_provider | ~50 | 保存草稿 |

### 3.2 媒体上传 UseCase (4 个)

| UseCase | 来源 | 行数 | 职责 |
|---------|------|------|------|
| `ValidateMediaUseCase` | media_message_sender | ~100 | 校验媒体文件 |
| `SendMediaUseCase` | media_message_sender | ~200 | 乐观发送 |
| `RetryMediaUploadUseCase` | media_message_sender | ~150 | 重试上传 |
| `UploadMediaUseCase` | media_message_sender | ~200 | 后台上传处理 |

### 3.3 同步管理 UseCase (5 个)

| UseCase | 来源 | 行数 | 职责 |
|---------|------|------|------|
| `SyncRosterUseCase` | data_sync_coordinator | ~100 | 同步联系人列表 |
| `SyncBookmarksUseCase` | data_sync_coordinator | ~80 | 同步群书签 |
| `InitConversationsUseCase` | data_sync_coordinator | ~120 | 初始化会话 |
| `SyncGroupMembersUseCase` | data_sync_coordinator | ~100 | 同步群成员 |
| `TriggerMamSyncUseCase` | data_sync_coordinator | ~100 | 触发 MAM 同步 |

### 3.4 MAM 历史 UseCase (4 个)

| UseCase | 来源 | 行数 | 职责 |
|---------|------|------|------|
| `FetchChatHistoryUseCase` | mam_sync_manager | ~150 | 拉取单聊历史 |
| `FetchGroupHistoryUseCase` | mam_sync_manager | ~150 | 拉取群聊历史 |
| `DetectMessageGapUseCase` | mam_sync_manager | ~100 | 检测消息缺口 |
| `SyncIncrementalUseCase` | mam_sync_manager | ~120 | 增量同步 |

---

## 4. 代码量变化预估

### 4.1 整体变化

| 层级 | 重构前 | 重构后 | 变化 |
|------|--------|--------|------|
| **Domain (UseCase)** | 2,800 行 | 5,000 行 | +78% |
| **Data (Coordinator)** | 5,500 行 | 2,500 行 | **-55%** |
| **Presentation (Provider)** | 4,500 行 | 3,500 行 | -22% |
| **总计** | ~12,800 行 | ~11,000 行 | **-14%** |

### 4.2 文件数量变化

| 类别 | 重构前 | 重构后 | 变化 |
|------|--------|--------|------|
| UseCase 文件 | 18 | 36 | +18 |
| 超标文件 (>300行) | 10 | 0 | **-10** |
| 平均文件行数 | ~220 | ~160 | -27% |

---

## 5. 重构步骤

### Phase 1: MediaMessageSender (P0)

```
Week 1:
├── 创建 ValidateMediaUseCase
├── 创建 SendMediaUseCase
├── 创建 RetryMediaUploadUseCase
├── 创建 UploadMediaUseCase
├── 瘦身 MediaMessageSender (委托给 UseCase)
└── 编写单元测试
```

### Phase 2: DataSyncCoordinator (P0)

```
Week 2:
├── 创建 SyncRosterUseCase
├── 创建 SyncBookmarksUseCase
├── 创建 InitConversationsUseCase
├── 创建 SyncGroupMembersUseCase
├── 创建 TriggerMamSyncUseCase
├── 瘦身 DataSyncCoordinator
└── 编写单元测试
```

### Phase 3: conversation_provider (P1)

```
Week 3:
├── 创建 PinConversationUseCase
├── 创建 UnpinConversationUseCase
├── 创建 MuteConversationUseCase
├── 创建 DeleteConversationUseCase
├── 创建 SaveDraftUseCase
├── 重构 ConversationNotifier (使用 UseCase)
└── 编写单元测试
```

### Phase 4: MamSyncManager (P1)

```
Week 4:
├── 创建 FetchChatHistoryUseCase
├── 创建 FetchGroupHistoryUseCase
├── 创建 DetectMessageGapUseCase
├── 创建 SyncIncrementalUseCase
├── 瘦身 MamSyncManager
└── 编写单元测试
```

---

## 6. 风险评估

| 风险 | 概率 | 影响 | 缓解措施 |
|------|------|------|----------|
| 重构引入 Bug | 中 | 高 | 每个 UseCase 编写单元测试 |
| 性能下降 | 低 | 中 | 保持异步/批量处理模式 |
| 依赖注入复杂化 | 中 | 低 | 使用 Riverpod Provider 组织 |
| 工期延长 | 中 | 中 | 分 Phase 执行，可中断 |

---

## 7. 成功标准

- [ ] 所有超标文件 ≤ 300 行
- [ ] 所有业务操作通过 UseCase
- [ ] UseCase 单元测试覆盖率 ≥ 80%
- [ ] 无功能回退
- [ ] 代码审查通过

---

## 附录：分析文档索引

| 文档 | 内容 |
|------|------|
| [analysis-01-overview.md](./analysis-01-overview.md) | 模块规模统计、红线违规统计 |
| [analysis-02-domain.md](./analysis-02-domain.md) | Domain 层实体和 UseCase 分析 |
| [analysis-03-data.md](./analysis-03-data.md) | Data 层 Coordinator 问题分析 |
| [analysis-04-presentation.md](./analysis-04-presentation.md) | Presentation 层 Provider 分析 |
| [analysis-05-dataflow.md](./analysis-05-dataflow.md) | 消息接收/发送/上传数据流 |
| **analysis-06-refactoring-plan.md** | 重构前后对比（本文档）|
| [analysis-07-business-view.md](./analysis-07-business-view.md) | 业务视角分析 |
| [analysis-08-hybrid-architecture.md](./analysis-08-hybrid-architecture.md) | 混合架构需求（二期）|

---

**文档版本**: v1.0
**最后更新**: 2025-12-24
