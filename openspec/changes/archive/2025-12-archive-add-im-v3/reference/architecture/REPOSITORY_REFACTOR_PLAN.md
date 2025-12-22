# Repository 架构重构实施计划

> 创建时间: 2025-11-26
> 前置文档: [REPOSITORY_ARCHITECTURE.md](./REPOSITORY_ARCHITECTURE.md)
> 状态: ✅ **已完成** (2025-11-26)

---

## 1. 重构目标

| 目标 | 描述 |
|------|------|
| **统一命名** | Pipeline → Coordinator，都用 XxxRepository |
| **职责清晰** | 6 个 Repository 对应 6 个业务领域 |
| **依赖正确** | UseCase → 接口 ← 实现 |
| **内部隐藏** | Coordinator 作为 Data 层内部实现 |

---

## 2. 实施阶段

### Phase R1: 重命名 Pipeline (2h)

**目标**: 将 Pipeline 重命名为 Coordinator，明确其"协调器"角色

```
任务清单:
├─ R1.1 重命名 outbound_pipeline.dart → send_coordinator.dart
├─ R1.2 重命名 inbound_pipeline.dart → receive_coordinator.dart
├─ R1.3 重命名目录 pipeline/ → coordinators/
├─ R1.4 更新所有 import 语句
├─ R1.5 更新 Provider 名称 (outboundPipelineProvider → sendCoordinatorProvider)
└─ R1.6 更新文档注释
```

**文件变更**:
| 原路径 | 新路径 |
|--------|--------|
| `data/pipeline/outbound_pipeline.dart` | `data/coordinators/send_coordinator.dart` |
| `data/pipeline/inbound_pipeline.dart` | `data/coordinators/receive_coordinator.dart` |

**验收标准**:
- [ ] 编译通过
- [ ] 所有测试通过
- [ ] 无 "pipeline" 字样残留（除注释中的历史说明）

---

### Phase R2: 新建 MessageRepository 接口 (2h)

**目标**: 在 Domain 层定义 MessageRepository 接口

```
任务清单:
├─ R2.1 创建 domain/repositories/message_repository.dart
├─ R2.2 定义发送相关方法 (sendMessage, resendMessage, retractMessage, editMessage, markAsRead)
├─ R2.3 定义读取相关方法 (watchMessages, getMessages, searchMessages, getMessageById)
├─ R2.4 定义同步方法 (syncHistory)
└─ R2.5 添加完整文档注释
```

**接口定义**:
```dart
abstract class MessageRepository {
  // 写操作
  Future<void> sendMessage(ImMessage message);
  Future<void> resendMessage(ImMessage message);
  Future<void> retractMessage({required String messageId, required String toJid});
  Future<void> editMessage({required String messageId, required String newBody});
  Future<void> markAsRead({required String messageId, required String fromJid});

  // 读操作
  Stream<List<ImMessage>> watchMessages(String conversationJid);
  Future<List<ImMessage>> getMessages(String conversationJid, {int limit, String? beforeMessageId});
  Future<List<ImMessage>> searchMessages(String keyword);
  Future<ImMessage?> getMessageById(String messageId);

  // 同步操作
  Future<void> syncHistory(String conversationJid, {DateTime? since, int limit});
}
```

**验收标准**:
- [ ] 接口定义完整
- [ ] 无框架依赖（纯 Dart）
- [ ] 文档注释完整

---

### Phase R3: 新建 ConnectionRepository 和 PresenceRepository 接口 (1.5h)

**目标**: 拆分 MessagingRepository 的职责

```
任务清单:
├─ R3.1 创建 domain/repositories/connection_repository.dart
├─ R3.2 创建 domain/repositories/presence_repository.dart
├─ R3.3 定义各自的方法签名
└─ R3.4 添加文档注释
```

**ConnectionRepository 接口**:
```dart
abstract class ConnectionRepository {
  Future<void> connect({required String jid, required String password, String? resource});
  Future<void> disconnect();
  Future<void> reconnect();
  bool get isConnected;
  Stream<ConnectionState> get connectionStateStream;
}
```

**PresenceRepository 接口**:
```dart
abstract class PresenceRepository {
  Future<void> setMyPresence(PresenceStatus status, {String? statusText});
  Future<void> subscribePresence(String jid);
  Future<void> unsubscribePresence(String jid);
  Stream<ImPresence> watchPresence(String jid);
  Future<ImPresence?> getPresence(String jid);
}
```

**验收标准**:
- [ ] 两个接口定义完整
- [ ] 无框架依赖

---

### Phase R4: 实现 MessageRepositoryImpl (3h)

**目标**: 在 Data 层实现 MessageRepository

```
任务清单:
├─ R4.1 创建 data/repositories/message_repository_impl.dart
├─ R4.2 注入 SendCoordinator (写操作)
├─ R4.3 注入 MessagesDao (读操作)
├─ R4.4 实现所有接口方法
├─ R4.5 创建 messageRepositoryProvider
└─ R4.6 编写单元测试
```

**实现要点**:
```dart
class MessageRepositoryImpl implements MessageRepository {
  final SendCoordinator _sendCoordinator;
  final MessagesDao _messagesDao;

  MessageRepositoryImpl({
    required SendCoordinator sendCoordinator,
    required MessagesDao messagesDao,
  }) : _sendCoordinator = sendCoordinator,
       _messagesDao = messagesDao;

  @override
  Future<void> sendMessage(ImMessage message) {
    return _sendCoordinator.sendMessage(message);
  }

  @override
  Stream<List<ImMessage>> watchMessages(String conversationJid) {
    return _messagesDao.watchByConversation(conversationJid);
  }

  // ... 其他方法
}
```

**验收标准**:
- [ ] 所有方法实现
- [ ] Provider 创建完成
- [ ] 单元测试覆盖

---

### Phase R5: 实现 ConnectionRepositoryImpl (1.5h)

**目标**: 实现连接管理仓库

```
任务清单:
├─ R5.1 创建 data/repositories/connection_repository_impl.dart
├─ R5.2 注入 XmppConnection
├─ R5.3 实现所有接口方法
├─ R5.4 创建 connectionRepositoryProvider
└─ R5.5 更新 ConnectUseCase 依赖
```

**验收标准**:
- [ ] 实现完成
- [ ] UseCase 迁移完成
- [ ] 编译通过

---

### Phase R6: 实现 PresenceRepositoryImpl (1.5h)

**目标**: 实现在线状态仓库

```
任务清单:
├─ R6.1 创建 data/repositories/presence_repository_impl.dart
├─ R6.2 注入 SendCoordinator + PresenceCache
├─ R6.3 实现所有接口方法
├─ R6.4 创建 presenceRepositoryProvider
└─ R6.5 编写单元测试
```

**验收标准**:
- [ ] 实现完成
- [ ] Provider 创建完成

---

### Phase R7: 迁移 UseCase 依赖 (2h)

**目标**: 将 UseCase 从直接依赖 Pipeline 改为依赖 Repository 接口

```
任务清单:
├─ R7.1 SendMessageUseCase: OutboundPipeline → MessageRepository
├─ R7.2 MarkMessageAsReadUseCase: MessagingRepository → MessageRepository
├─ R7.3 GetConversationMessagesUseCase: MessagesDao → MessageRepository
├─ R7.4 ConnectUseCase: MessagingRepository → ConnectionRepository
├─ R7.5 更新所有 Provider 注入
└─ R7.6 删除 MessagingRepository (不再需要)
```

**SendMessageUseCase 变更**:
```dart
// Before
class SendMessageUseCase {
  final OutboundPipeline _outboundPipeline;  // 具体类
}

// After
class SendMessageUseCase {
  final MessageRepository _messageRepository;  // 接口
}
```

**验收标准**:
- [ ] 所有 UseCase 依赖接口
- [ ] MessagingRepository 已删除
- [ ] 编译通过
- [ ] 所有测试通过

---

### Phase R8: 清理和文档 (1.5h)

**目标**: 清理旧代码和冗余代码，更新文档

```
任务清单:
├─ R8.1 删除 MessagingRepository 及其实现
│   ├─ domain/repositories/messaging_repository.dart
│   └─ data/repositories/messaging_repository_impl.dart
│
├─ R8.2 删除冗余的 UserInfoRepository (已被 Shared.UserRepository 替代)
│   ├─ domain/repositories/user_info_repository.dart
│   ├─ data/repositories/user_info_repository_impl.dart
│   ├─ data/datasources/user_info_remote_datasource.dart
│   └─ data/models/user_info_model.dart
│
├─ R8.3 更新 Provider 文件 (移除相关 Provider)
├─ R8.4 更新 ARCHITECTURE.md
├─ R8.5 更新 LAYER_ANALYSIS.md
├─ R8.6 更新 README.md
└─ R8.7 Git commit
```

**验收标准**:
- [ ] 无废弃文件
- [ ] 无冗余 UserInfoRepository
- [ ] 文档同步更新
- [ ] 编译通过
- [ ] 代码提交

---

## 3. 时间估算

| Phase | 任务 | 预估时间 |
|-------|------|----------|
| R1 | 重命名 Pipeline → Coordinator | 2h |
| R2 | 新建 MessageRepository 接口 | 2h |
| R3 | 新建 Connection/Presence 接口 | 1.5h |
| R4 | 实现 MessageRepositoryImpl | 3h |
| R5 | 实现 ConnectionRepositoryImpl | 1.5h |
| R6 | 实现 PresenceRepositoryImpl | 1.5h |
| R7 | 迁移 UseCase 依赖 | 2h |
| R8 | 清理和文档 | 1.5h |
| **总计** | | **15h** |

---

## 4. 文件变更清单

### 4.1 新建文件

```
domain/repositories/
├─ message_repository.dart         # 新建
├─ connection_repository.dart      # 新建
└─ presence_repository.dart        # 新建

data/repositories/
├─ message_repository_impl.dart    # 新建
├─ connection_repository_impl.dart # 新建
└─ presence_repository_impl.dart   # 新建

data/coordinators/                 # 重命名自 pipeline/
├─ send_coordinator.dart           # 重命名
└─ receive_coordinator.dart        # 重命名
```

### 4.2 删除文件

```
domain/repositories/
└─ messaging_repository.dart       # 删除

data/repositories/
└─ messaging_repository_impl.dart  # 删除

data/pipeline/                     # 目录删除（重命名为 coordinators/）
├─ outbound_pipeline.dart          # 重命名
└─ inbound_pipeline.dart           # 重命名
```

### 4.3 修改文件

```
domain/usecases/
├─ send_message_usecase.dart       # 修改依赖
├─ mark_message_as_read_usecase.dart # 修改依赖
├─ get_conversation_messages_usecase.dart # 修改依赖
└─ connect_usecase.dart            # 修改依赖

presentation/providers/
├─ usecase_providers.dart          # 修改 Provider
├─ pipeline_providers.dart         # 重命名 Provider
└─ connection_provider.dart        # 修改依赖
```

---

## 5. 风险和缓解

| 风险 | 影响 | 缓解措施 |
|------|------|----------|
| 大量文件变更 | 可能引入 bug | 每个 Phase 单独提交，及时测试 |
| Provider 依赖链复杂 | 可能循环依赖 | 画依赖图，先理清关系 |
| 测试覆盖不足 | 回归问题 | 重构前补充关键测试 |
| 功能中断 | 影响开发进度 | 可以分支开发，完成后合并 |

---

## 6. 执行顺序建议

```
建议执行顺序:

1. 先完成 R1 (重命名)
   └─ 最小改动，验证工具链

2. 并行: R2 + R3 (接口定义)
   └─ 纯新增，无风险

3. 串行: R4 → R5 → R6 (实现)
   └─ 依次实现，逐个验证

4. R7 (迁移)
   └─ 核心步骤，需要仔细

5. R8 (清理)
   └─ 最后清理
```

---

## 7. 与现有 Phase 的关系

```
┌──────────────────────────────────────────────────┐
│                 实施时机建议                      │
├──────────────────────────────────────────────────┤
│                                                  │
│  Phase 11.3 ✅ (已完成)                          │
│       │                                          │
│       ▼                                          │
│  Phase R1-R8 ← 架构重构 (本计划，14.5h)           │
│       │                                          │
│       ▼                                          │
│  Phase 12 继续 (聊天核心功能)                     │
│       │                                          │
│       ▼                                          │
│  Phase 13+ (后续功能)                            │
│                                                  │
└──────────────────────────────────────────────────┘

理由:
- 先重构再继续开发，避免在错误架构上累积代码
- 重构后的架构更清晰，后续开发更高效
- Phase 13 (群聊) 会新增 GroupRepository，正好符合新架构
```

---

## 8. 验收检查清单

### 架构合规性

- [x] Domain 层无框架依赖
- [x] UseCase 只依赖 Repository 接口
- [x] Data 层实现 Domain 接口
- [x] Coordinator 不暴露给 Domain/Presentation

### 代码质量

- [x] 所有文件 < 300 行
- [x] 命名统一 (XxxRepository)
- [x] 文档注释完整
- [x] 无编译警告 (只有 info 级别提示)

### 功能验证

- [ ] 发送消息正常 (待运行时验证)
- [ ] 接收消息正常 (待运行时验证)
- [ ] 连接/断开正常 (待运行时验证)
- [ ] 已读回执正常 (待运行时验证)

---

## 9. 实施记录

### 完成的 Commits

| Phase | Commit | 说明 |
|-------|--------|------|
| R1 | (之前完成) | Pipeline → Coordinator 重命名 |
| R2-R3 | `e420053` | 创建 Domain Repository 接口 |
| R4 | `d72da9a` | 实现 MessageRepositoryImpl |
| R5-R6 | `b1bc990` | 实现 Connection/PresenceRepositoryImpl |
| R7 | `9fc2506` | 迁移 UseCase 依赖 |
| R8 | (当前) | 清理和文档 |

### 关键变更

1. **MessagingRepository** 已标记为 `@Deprecated`，被 MessageRepository + ConnectionRepository 取代
2. **ConnectionNotifier** 从依赖 MessagingRepository 改为依赖 ConnectionRepository
3. **所有 UseCase** 现在只依赖 Domain 层接口

### 技术债务记录

> 用户观察: ReceiveCoordinator 对上层的数据输出通过 EventBus 和 Drift watch 处理，
> 没有显式的封装层（与 SendCoordinator 提供明确接口不同）。
>
> 可考虑在未来添加 InboundMessageRepository 或类似接口来统一。

---

**文档版本**: v1.1
**最后更新**: 2025-11-26
**完成人**: Claude Code + 开发者
