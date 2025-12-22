# IM V2 重构执行计划

> 创建日期: 2025-11-20
> 状态: 待执行
> 方法: 全面分析后的任务排列

---

## 1. 核心问题分析

### 1.1 当前状态

**已完成**:
- Phase 0-9: Pipeline 架构 (44 文件, 8656 行)
- 464 个单元测试通过

**问题**:
- `im_provider_v2.dart`: 376 行，超标
- 使用 StateNotifier (应该是 AsyncNotifier)
- Event-driven (应该是 Database-driven)
- 双重数据源 (内存 + 数据库)

### 1.2 架构目标

```
当前: Event-driven
XMPP → Pipeline → EventBus → ImNotifierV2(内存状态) → UI

目标: Database-driven
XMPP → Pipeline → Database → Drift watch → Provider → UI
                          (瞬态事件) → EventBus → TransientState → UI
```

### 1.3 关键矛盾

**技术债务修复 vs 架构重构 的冲突**:

如果先修复当前 ImNotifierV2 的技术债务，然后再重构成 Database-driven，修复的代码可能被删除或大改。

**解决方案**: 架构优先，在新架构中直接正确实现。

---

## 2. 前置条件检查

### 2.1 DAO watch 方法 ❌ 缺失

Database-driven 架构需要 DAO 提供 watch 方法，当前状态：

| DAO | watch 方法 | 状态 |
|-----|-----------|------|
| GroupsDao | watchJoinedGroups(), watchGroupMembers() | ✅ 有 |
| MessagesDao | - | ❌ 需要添加 |
| ConversationsDao | - | ❌ 需要添加 |
| ContactsDao | - | ❌ 需要添加 |

**必须先补充**:
```dart
// MessagesDao
Stream<List<ImMessageData>> watchConversationMessages(String convJid);

// ConversationsDao (或组合查询)
Stream<List<ConversationData>> watchConversations();

// ContactsDao
Stream<List<ContactData>> watchContacts();
```

### 2.2 Pipeline 持久化 ✅ 已完成

PersistenceQueue 已实现，消息会正确入库。

---

## 3. 任务依赖图

```
                    ┌─────────────────────┐
                    │  Phase 0: 前置条件  │
                    │  - DAO watch 方法   │
                    │  - 验证持久化正确   │
                    └──────────┬──────────┘
                               │
            ┌──────────────────┼──────────────────┐
            ▼                  ▼                  ▼
     ┌─────────────┐    ┌─────────────┐    ┌─────────────┐
     │ EventBus    │    │ SystemError │    │ PersistQueue│
     │ 订阅追踪    │    │ 事件类型    │    │ 同步锁     │
     └──────┬──────┘    └──────┬──────┘    └──────┬──────┘
            │                  │                  │
            └──────────────────┼──────────────────┘
                               ▼
                    ┌─────────────────────┐
                    │  Phase 2: 新Provider │
                    │  - ConnectionProvider│
                    │  - ConversationsProvider (DB)│
                    │  - MessagesProvider (DB)    │
                    │  - TransientStateNotifier   │
                    └──────────┬──────────┘
                               │
                    ┌──────────┴──────────┐
                    ▼                     ▼
             ┌─────────────┐       ┌─────────────┐
             │ UI 集成     │       │ 稳定性优化  │
             │ Debug 页面  │       │ 重连/背压   │
             └─────────────┘       └─────────────┘
```

---

## 4. 执行阶段

### Phase 0: 前置条件 (3h)

| 任务 | 说明 | 时间 |
|------|------|------|
| 0.1 | MessagesDao.watchConversationMessages() | 1h |
| 0.2 | ContactsDao.watchContacts() | 0.5h |
| 0.3 | 组合查询：watchConversations() | 1h |
| 0.4 | 验证 Pipeline 持久化正确 | 0.5h |

**产出**: DAO 支持 Drift watch，可以实现 Database-driven

---

### Phase 1: 基础设施 (3.5h)

| 任务 | 来源 | 时间 |
|------|------|------|
| 1.1 | EventBus 订阅追踪 + dispose | TECH_DEBT #4 | 1h |
| 1.2 | SystemError 事件类型 | TECH_DEBT #5 | 0.5h |
| 1.3 | PersistenceQueue 同步锁 | TECH_DEBT #7 | 1h |
| 1.4 | 各层添加错误传播 | STABILITY 3.1.2 | 1h |

**产出**: 基础设施稳定，无内存泄漏，错误可见

---

### Phase 2: 新 Provider 架构 (6h)

**核心改动**: 实现 Database-driven + AsyncNotifier

| 任务 | 说明 | 时间 |
|------|------|------|
| 2.1 | ConnectionProvider | 连接状态管理 | 1h |
| 2.2 | ConversationsProvider | Drift watch 会话列表 | 1.5h |
| 2.3 | ConversationMessagesProvider | Drift watch 消息列表 | 1.5h |
| 2.4 | ImTransientStateNotifier | 瞬态状态（ChatState、Presence、Error） | 1h |
| 2.5 | Provider 互联测试 | 单元测试 | 1h |

**关键设计**:
```dart
// ConversationsProvider - Database-driven
@Riverpod(keepAlive: true)
class Conversations extends _$Conversations {
  @override
  Stream<List<Conversation>> build() {
    // 直接 watch 数据库，自动响应变化
    final dao = ref.watch(conversationsDaoProvider);
    return dao.watchConversations();
  }

  Future<void> pin(String convId, bool isPinned) async {
    // 只更新数据库，UI 自动刷新
    await dao.updatePinned(convId, isPinned);
  }
}

// ImTransientStateNotifier - 只处理瞬态事件
@Riverpod(keepAlive: true)
class ImTransientState extends _$ImTransientState {
  @override
  ImTransientState build() {
    // 订阅 EventBus 的瞬态事件
    final eventBus = ref.watch(eventBusProvider);

    eventBus.subscribe<ChatStateChanged>(_handleChatState);
    eventBus.subscribe<PresenceChanged>(_handlePresence);
    eventBus.subscribe<SystemError>(_handleError);

    return ImTransientState.initial();
  }
}
```

**产出**: 新的 Provider 层，每个 < 300 行，Database-driven

---

### Phase 3: 迁移与验证 (2h)

| 任务 | 说明 | 时间 |
|------|------|------|
| 3.1 | 更新 Debug 页面使用新 Provider | 0.5h |
| 3.2 | 运行所有测试 | 0.5h |
| 3.3 | 端到端功能验证 | 0.5h |
| 3.4 | 删除旧 ImNotifierV2 | 0.5h |

**产出**: 新架构完全替代旧架构

---

### Phase 4: 稳定性优化 (4h)

| 任务 | 来源 | 时间 |
|------|------|------|
| 4.1 | 自动重连机制 | TECH_DEBT #9 | 3h |
| 4.2 | 背压处理 | TECH_DEBT #3 | 1h |

**产出**: 生产环境就绪

---

## 5. 为什么这个顺序？

### 5.1 Phase 0 必须先做

没有 DAO watch 方法，Database-driven 架构无法实现。这是硬性前置条件。

### 5.2 Phase 1 在架构重构前

EventBus 订阅追踪和错误传播是基础设施，新 Provider 会用到。在新代码中直接正确使用，避免重复工作。

### 5.3 Phase 2 架构优先

**自动解决的问题**:
- 乐观更新回滚 → Database-driven 不需要回滚
- 内存/数据库不一致 → 单一数据源
- PresenceCache 释放 → TransientStateNotifier 统一管理

### 5.4 Phase 3-4 后置

迁移和稳定性优化依赖新架构完成。

---

## 6. 检查清单

### Phase 0 完成标准
- [x] MessagesDao.watchConversationMessages() 可用
- [x] ContactsDao.watchContacts() 可用
- [x] ConversationsDao.watchConversations() 可用
- [x] ImMessage 导入更新为 im_v2 路径

> **注意**: drift_mappers.dart 有预存错误（ImContact/ImGroup 实体缺失），
> 将在 Phase 2 实现新 Provider 时修复。

### Phase 1 完成标准
- [x] EventBus 有 subscribe/unsubscribe/dispose
- [x] SystemError 事件定义（含 ErrorSeverity 枚举）
- [x] PersistenceQueue 使用 Completer 锁
- [x] 关键 catch 块发送 SystemError（Pipeline、PersistenceQueue）

### Phase 2 完成标准
- [x] 4 个新 Provider 实现
  - ConnectionProvider (137 行)
  - ConversationsProvider (87 行)
  - MessagesProvider (83 行)
  - TransientStateProvider (185 行)
- [x] 每个 Provider < 300 行
- [x] Database-driven（不依赖 EventBus 更新消息/会话）
- [x] 单元测试（50 个 Provider 测试）

### Phase 3 完成标准
- [x] Debug 页面使用新 Provider (im_debug_page_v2.dart)
- [x] 500+ 个单元测试通过
- [x] 目录隔离完成 (im/ → im_v1/)
- [x] 旧 ImNotifierV2 删除（-1642 行）
- [ ] 端到端功能验证（需手动测试）

### Phase 4 完成标准
- [x] 断线自动重连（最多 2 次，指数退避 2s/4s）
- [x] 背压处理（队列限制 100 + 延迟 50ms）
- [x] ConnectionStateChanged 支持 reconnectAttempt/maxAttempts
- [x] XmppDataSourceSlim.manualReconnect() 方法
- [x] MockPersistenceQueue 更新

---

## 7. 风险评估

| 风险 | 可能性 | 影响 | 缓解措施 |
|------|--------|------|----------|
| Drift watch 性能问题 | 低 | 高 | 先在 Debug 页面验证 |
| 新 Provider 设计缺陷 | 中 | 中 | 先写测试，TDD |
| 迁移遗漏 | 中 | 低 | 检查清单验证 |

---

## 8. 时间估算

| Phase | 时间 | 累计 |
|-------|------|------|
| Phase 0: 前置条件 | 3h | 3h |
| Phase 1: 基础设施 | 3.5h | 6.5h |
| Phase 2: 新 Provider | 6h | 12.5h |
| Phase 3: 迁移验证 | 2h | 14.5h |
| Phase 4: 稳定性 | 4h | 18.5h |
| **总计** | **18.5h** | |

---

## 9. 开始执行

**下一步**: Phase 0.1 - 为 MessagesDao 添加 watchConversationMessages() 方法

需要先检查现有 MessagesDao 的结构，了解如何添加 watch 方法。
