# IM 模块架构分析 - Presentation 层

> 创建时间: 2025-12-24
> 上一文档: analysis-03-data.md

---

## 1. Presentation 层结构图

```
presentation/
├── providers/              # 🟡 部分需要瘦身
│   ├── coordinator_providers.dart  (892 行) 🚨
│   ├── conversation_provider.dart  (724 行) 🚨
│   ├── connection_provider.dart    (518 行)
│   ├── im_permission_provider.dart (375 行)
│   ├── upload_providers.dart       (350 行)
│   ├── messages_provider.dart      (305 行)
│   ├── contact_list_provider.dart  (305 行)
│   ├── group_invitation_provider.dart (270 行)
│   ├── group_members_provider.dart (240 行)
│   ├── im_auto_login_provider.dart (270 行)
│   ├── im_user_info_provider.dart  (260 行)
│   ├── im_session_provider.dart    (165 行)
│   ├── subscription_provider.dart  (200 行)
│   ├── transient_state_provider.dart (180 行)
│   ├── bookmark_provider.dart      (165 行)
│   ├── class_group_sync_provider.dart (105 行)
│   ├── audio_playback_provider.dart (110 行)
│   ├── presence_providers.dart     (115 行)
│   ├── repository_providers.dart   (115 行)
│   ├── device_management_provider.dart (50 行)
│   ├── group_avatar_provider.dart  (100 行)
│   ├── group_usecase_providers.dart (100 行)
│   ├── message_usecase_providers.dart (90 行)
│   ├── message_search_provider.dart (45 行)
│   └── usecase_providers.dart      (18 行)
│
├── pages/                  # 页面
│   ├── chat_settings_page.dart     (930 行) ⚠️
│   ├── group_detail/
│   │   └── group_detail_page.dart  (897 行) ⚠️
│   ├── mixins/
│   │   └── chat_event_handlers_mixin.dart (753 行) ⚠️
│   ├── conversation_list_page.dart
│   ├── chat_detail_page.dart
│   └── ...
│
├── widgets/                # Widget 组件
│   ├── business/           # 业务组件
│   ├── input/              # 输入组件
│   └── message_widgets/    # 消息组件
│
├── services/               # UI 服务
│   └── im_user_info_service.dart (1,132 行) 🚨
│
├── theme/                  # 主题
└── utils/                  # 工具
```

---

## 2. 关键 Provider 分析

### 2.1 coordinator_providers.dart (892 行) 🚨

**内容**: 创建和管理所有 Coordinator 的 Provider

**问题**:
- 大量复杂的依赖注入逻辑
- Provider 之间依赖关系复杂
- 难以理解和维护

**应该做的**:
- 拆分为多个专门的 provider 文件
- 简化依赖关系

---

### 2.2 conversation_provider.dart (724 行) 🚨

**内容**: 会话列表状态管理

**主要功能**:
```dart
// 当前实现（部分）
class ConversationNotifier extends ... {
  // 数据库相关
  List<Conversation> _conversations = [];

  // 置顶/免打扰 - 直接调用 Repository ❌
  Future<void> pinConversation(String id) async {
    await _conversationRepository.setPinned(id, true);
  }

  // 删除会话 - 直接调用 Repository ❌
  Future<void> deleteConversation(String id) async {
    await _conversationRepository.deleteConversation(id);
  }

  // 未读数更新
  void updateUnreadCount(...) { ... }

  // 排序逻辑
  void _sortConversations() { ... }
}
```

**问题**:
1. 直接调用 Repository，绕过 UseCase
2. 业务逻辑（排序规则）在 Provider 中
3. 文件过长

**重构后**:
```dart
class ConversationNotifier extends ... {
  final PinConversationUseCase _pinUseCase;
  final UnpinConversationUseCase _unpinUseCase;
  final ToggleMuteConversationUseCase _muteUseCase;
  final DeleteConversationUseCase _deleteUseCase;

  Future<void> pinConversation(String id) async {
    final result = await _pinUseCase.execute(id);
    if (result.isSuccess) {
      _refreshList();
    } else {
      showError(result.error);
    }
  }
}
```

---

### 2.3 connection_provider.dart (518 行)

**内容**: XMPP 连接状态管理

**现状**: 相对较好，但仍有改进空间

**主要功能**:
- 连接状态管理
- 重连逻辑
- 生命周期管理

---

## 3. Provider 依赖关系图

```
┌─────────────────────────────────────────────────────────────────┐
│                     Presentation Layer                           │
├─────────────────────────────────────────────────────────────────┤
│                                                                  │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │                    State Providers                         │  │
│  │                                                            │  │
│  │  ┌──────────────────┐   ┌──────────────────┐              │  │
│  │  │conversation_     │   │ connection_      │              │  │
│  │  │provider (724行)  │   │ provider (518行) │              │  │
│  │  │                  │   │                  │              │  │
│  │  │ ❌ 直接调用 Repo │   │ ✅ 调用 UseCase  │              │  │
│  │  └────────┬─────────┘   └────────┬─────────┘              │  │
│  │           │                      │                         │  │
│  │  ┌────────┴──────────────────────┴─────────────────────┐  │  │
│  │  │                 Other Providers                      │  │  │
│  │  │                                                      │  │  │
│  │  │  messages_provider    contact_list_provider          │  │  │
│  │  │  upload_providers     group_members_provider         │  │  │
│  │  │  subscription_provider  presence_providers           │  │  │
│  │  └──────────────────────────────────────────────────────┘  │  │
│  └───────────────────────────────────────────────────────────┘  │
│                              ↓                                   │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │                  Coordinator Providers                     │  │
│  │                     (892 行) 🚨                            │  │
│  │                                                            │  │
│  │  dataSyncCoordinatorProvider                              │  │
│  │  mamSyncManagerProvider                                    │  │
│  │  sendCoordinatorProvider                                   │  │
│  │  receiveCoordinatorProvider                                │  │
│  │  mediaMessageSenderProvider                                │  │
│  └───────────────────────────────────────────────────────────┘  │
│                              ↓                                   │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │                  Repository Providers                      │  │
│  │                                                            │  │
│  │  messageRepositoryProvider                                 │  │
│  │  conversationRepositoryProvider                            │  │
│  │  groupRepositoryProvider                                   │  │
│  │  contactRepositoryProvider                                 │  │
│  └───────────────────────────────────────────────────────────┘  │
│                              ↓                                   │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │                     DAO Providers                          │  │
│  │                                                            │  │
│  │  appDatabaseProvider → messagesDaoProvider                │  │
│  │                      → conversationsDaoProvider           │  │
│  │                      → groupsDaoProvider                  │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
```

---

## 4. 页面分析

### 4.1 超标页面

| 页面 | 行数 | 问题 |
|------|------|------|
| `chat_settings_page.dart` | 930 | 应拆分组件 |
| `group_detail_page.dart` | 897 | 应拆分组件 |
| `chat_event_handlers_mixin.dart` | 753 | 逻辑过重 |

### 4.2 chat_event_handlers_mixin 分析

**问题**: 这个 Mixin 包含了大量事件处理逻辑

```dart
mixin ChatEventHandlersMixin {
  // 消息接收处理
  void _handleNewMessage(...) { ... }

  // 消息状态更新
  void _handleMessageStatusChange(...) { ... }

  // 连接状态变化
  void _handleConnectionChange(...) { ... }

  // 群组变化
  void _handleGroupUpdate(...) { ... }

  // ... 更多处理器
}
```

**建议**: 部分逻辑应移到 UseCase

---

## 5. 重构建议

### 5.1 conversation_provider 重构

**当前** (直接调用 Repository):
```dart
Future<void> pinConversation(String id) async {
  await _repo.setPinned(id, true);
  _refreshList();
}
```

**重构后** (通过 UseCase):
```dart
Future<void> pinConversation(String id) async {
  final result = await _pinConversationUseCase.execute(
    PinConversationRequest(conversationId: id),
  );

  switch (result) {
    case Success():
      _refreshList();
    case Failure(:final error):
      _showError(error);
  }
}
```

### 5.2 Provider 拆分建议

| 当前 | 建议拆分为 |
|------|-----------|
| `coordinator_providers.dart` | 按功能拆分多个文件 |
| `conversation_provider.dart` | 引入 UseCase，减少业务逻辑 |

---

## 6. 代码量变化预估

| 组件 | 重构前 | 重构后 | 变化 |
|------|--------|--------|------|
| conversation_provider | 724 | ~400 | -45% |
| coordinator_providers | 892 | ~600 | -33% |
| 新增 UseCase Providers | 0 | ~200 | +200 |

---

**下一文档**: analysis-05-dataflow.md (数据流分析)
