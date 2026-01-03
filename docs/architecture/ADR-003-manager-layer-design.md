# ADR-003: Manager 层设计与 Orchestrator 模式

## 状态
已实施 (2026-01-03)

## 背景

### 架构演进历史

IM 模块的数据同步层经历了两次主要的架构摇摆：

| 阶段 | 结构 | 问题 |
|------|------|------|
| V1 | 单一 `DataSyncCoordinator` | God Class (1691行)，职责过多 |
| V2 (尝试) | 拆分为多个 `*SyncService` | 服务间边界不清，与 Repository 职责重叠 |
| V3 (当前) | Manager 层 + Orchestrator | 按 XMPP 协议能力划分，清晰的分层 |

### 核心矛盾

**Clean Architecture 的理想** vs **IM 业务的现实**

| Clean Architecture 期望 | IM 业务现实 |
|------------------------|-------------|
| Repository 是数据访问抽象 | XMPP 同步涉及复杂的协议交互 |
| UseCase 包含业务逻辑 | IM 的"业务逻辑"大部分是协议状态机 |
| 层间边界清晰 | MAM/Roster/MUC 天然交织 |

## 决策

### 1. 引入 Manager 层

在 Repository 和 Infrastructure 之间增加 Manager 层：

```
Domain Layer
┌─────────────────────────────────────────┐
│  UseCase → Repository (interface)       │
└─────────────────────────────────────────┘
                    ↓ implements
Data Layer
┌─────────────────────────────────────────┐
│  Repository Impl                        │
│       ↓ uses (optional)                 │
│  DataSyncOrchestrator ←── 编排层        │
│       ↓ delegates                       │
│  Manager Layer ←─────── 能力层          │
│   ├─ RosterManager     (XEP-0144)       │
│   ├─ MucManager        (XEP-0045)       │
│   ├─ MamManager        (XEP-0313)       │
│   ├─ ClassSyncManager  (Business)       │
│   └─ RetryManager      (Local)          │
└─────────────────────────────────────────┘
                    ↓ uses
Infrastructure Layer
┌─────────────────────────────────────────┐
│  DAO, SendCoordinator, EventBus         │
└─────────────────────────────────────────┘
```

### 2. Manager 的职责边界

按 **XMPP 协议能力** 而非业务功能划分：

| Manager | XMPP 能力 | 核心方法 |
|---------|----------|---------|
| `RosterManager` | XEP-0144 Roster | `syncRoster()`, `addContact()` |
| `MucManager` | XEP-0045 MUC + Bookmarks | `syncBookmarks()`, `joinGroups()` |
| `MamManager` | XEP-0313 MAM | `requestChatMam()`, `fetchForConversations()` |
| `ClassSyncManager` | 业务 API (班级) | `discoverAndSyncClasses()` |
| `RetryManager` | 本地重试 | `retryFailedMessages()` |

### 3. Orchestrator 保持轻薄

`DataSyncOrchestrator` 只负责：
- 同步流程编排（阶段顺序）
- 进度状态管理
- 取消令牌传递
- 事件发射

**不负责**：具体的同步逻辑（全部委托给 Manager）

### 4. 接口优先

每个 Manager 都有抽象接口：

```dart
// 抽象接口（用于测试 mock）
abstract class RosterManager {
  Future<RosterSyncResult> syncRoster(CancellationToken token);
  // ...
}

// 具体实现
class RosterManagerImpl implements RosterManager {
  // ...
}
```

## 权衡与教训

### 为什么不是纯 Clean Architecture

1. **XMPP 协议的复杂性**
   - MAM 需要先加入 MUC 房间才能查询
   - Roster 变更会触发 Presence 订阅
   - 这些交互不适合放在 UseCase 层

2. **避免过度抽象**
   - IM 功能的用户较少（相比其他模块）
   - 过度分层会增加认知负担
   - Manager 层是"刚刚好"的抽象

3. **Repository 的角色**
   - 保持简单：数据访问 + 基本转换
   - 复杂同步逻辑下沉到 Manager 层
   - 避免 Repository 膨胀

### 避免再次摇摆的原则

1. **按协议能力划分，不按业务功能划分**
   - ✅ `MamManager`（处理 MAM 协议）
   - ❌ `MessageSyncManager`（功能导向，边界模糊）

2. **Orchestrator 只编排，不实现**
   - 如果 Orchestrator 超过 500 行，说明逻辑应该下沉

3. **Manager 间保持独立**
   - Manager 之间不直接调用
   - 需要协作时通过 Orchestrator 或 EventBus

4. **新增能力时的决策流程**
   ```
   是 XMPP 协议能力？
     ├─ 是 → 新建或扩展 Manager
     └─ 否 → 是否与现有 Manager 紧密相关？
              ├─ 是 → 扩展现有 Manager
              └─ 否 → 考虑放在 Repository 层
   ```

## 文件清单

### 新增（Manager 层）
- `lib/features/im_v2/data/managers/managers.dart` (barrel)
- `lib/features/im_v2/data/managers/retry_manager.dart`
- `lib/features/im_v2/data/managers/roster_manager.dart`
- `lib/features/im_v2/data/managers/mam_manager.dart`
- `lib/features/im_v2/data/managers/class_sync_manager.dart`
- `lib/features/im_v2/data/managers/muc_manager.dart`

### 新增（Orchestrator）
- `lib/features/im_v2/data/coordinators/data_sync_orchestrator.dart`

### 保留（待迁移调用方）
- `lib/features/im_v2/data/coordinators/data_sync_coordinator.dart` (原 God Class)

### 服务层（可逐步废弃）
- `lib/features/im_v2/data/coordinators/services/*.dart`

## 后续工作

1. **迁移调用方**：将 `DataSyncCoordinator` 的调用方迁移到 `DataSyncOrchestrator`
2. **废弃旧代码**：确认无调用后删除 `DataSyncCoordinator`
3. **服务层整合**：将 `services/` 下的服务合并到对应 Manager 或废弃

## 参考

- [XEP-0045: Multi-User Chat](https://xmpp.org/extensions/xep-0045.html)
- [XEP-0313: Message Archive Management](https://xmpp.org/extensions/xep-0313.html)
- [XEP-0144: Roster Item Exchange](https://xmpp.org/extensions/xep-0144.html)
- [Clean Architecture by Robert C. Martin](https://blog.cleancoder.com/uncle-bob/2012/08/13/the-clean-architecture.html)
