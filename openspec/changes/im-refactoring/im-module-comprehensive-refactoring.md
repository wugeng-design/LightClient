# IM 模块统一重构计划

**项目**: AriseEdx IM 模块完整重构
**目标**: 系统性解决架构债务，提升稳定性和可维护性
**产品 Deadline**: 2025-01-15
**规划时间**: 12 周（可分阶段）
**风险等级**: 高（核心模块全面重构）

---

## 一、架构现状评估

### 1.1 代码规模分析

```bash
# 核心代码统计
lib/features/im_v2/
├── domain/        18 个 UseCase（已有）
├── data/
│   ├── coordinators/   ~12 个文件，约 150KB 代码
│   ├── senders/        ~10 个文件
│   ├── processors/     ~6 个文件
│   ├── services/       ~12 个文件
│   └── repositories/   多个实现
└── presentation/
    ├── providers/      ~26 个 Provider 文件
    ├── pages/          多个 UI 页面
    └── widgets/        业务组件
```

**关键指标**:
- 总代码量: ~50,000+ 行
- 现有 UseCase: 18 个（仅覆盖消息和群组操作）
- Coordinator 层: 过度膨胀（单文件 >1000 行）
- Provider 层: 业务逻辑泄漏严重

---

### 1.2 架构问题分类

#### 🔴 **严重问题**（影响稳定性和可维护性）

1. **业务规则分散**
   - **现象**: 会话管理、消息处理、同步管理的规则散布在 Provider/Coordinator/Repository
   - **影响**: 难以定位和修改业务规则，容易引入 Bug
   - **例证**:
     - 新消息未读数计算逻辑在 3 处重复
     - 群组成员管理逻辑在 Provider 直接调用 Repository
     - 上传重试策略混在 MediaMessageSender（30KB 单文件）

2. **Coordinator 过度膨胀**
   - **现象**: `DataSyncCoordinator` (60KB), `MamSyncManager` (45KB), `MediaMessageSender` (30KB)
   - **影响**: 单一职责原则违反，难以测试和维护
   - **例证**:
     - `DataSyncCoordinator`: 混合了 Roster 同步、Bookmarks 同步、MAM 触发、群组加入等待
     - `MamSyncManager`: 包含任务调度、重试管理、Gap检测、网络状态感知
     - `MediaMessageSender`: 图片上传、视频上传、重试、乐观更新、连接检查

3. **缺少统一错误处理**
   - **现象**: 异常处理不一致，部分用 `try-catch`，部分返回 `null`
   - **影响**: UI 层难以统一展示错误，用户体验差
   - **例证**: `SendMessageUseCase` 返回自定义 Result，但其他地方抛异常

4. **测试覆盖不足**
   - **现象**: 业务逻辑混在 Coordinator，单元测试难写
   - **影响**: 回归 Bug 频繁，重构风险极高
   - **例证**: MAM 同步逻辑无独立单元测试（依赖数据库和网络）

---

#### 🟡 **中等问题**（影响开发效率）

1. **UseCase 覆盖不全面**
   - **现状**: 仅 18 个 UseCase，主要覆盖消息和群组操作
   - **缺失**: 会话管理、同步管理、连接管理、上传管理、通知管理
   - **影响**: 业务逻辑无统一入口，新人难以理解

2. **Provider 业务逻辑泄漏**
   - **现象**: `ConnectionProvider` 包含重连逻辑，`ConversationProvider` 直接操作 DAO
   - **影响**: Presentation 层承担了 Domain 层职责

3. **依赖链过长**
   - **现象**: Provider → UseCase → Repository → DAO → Database
   - **影响**: 调试困难，Mock 测试复杂

---

#### 🟢 **轻微问题**（可延后处理）

1. **命名不统一**
   - 部分使用 Coordinator，部分使用 Manager，部分使用 Handler
   - 建议统一为 UseCase + Coordinator（仅 Data 层内部）

2. **注释和文档不足**
   - 部分复杂逻辑缺少注释
   - 缺少架构决策文档（ADR）

---

### 1.3 功能模块问题矩阵

| 模块 | 业务逻辑分散 | Coordinator 膨胀 | 缺少 UseCase | 测试覆盖 | 优先级 | 风险 |
|------|-------------|------------------|--------------|---------|--------|------|
| **会话管理** | 🔴 严重 | 🟡 中等 | 🔴 缺失 6 个 | 🔴 低 | P0 | 高 |
| **消息发送** | 🟡 中等 | 🔴 严重 | 🟢 已有 | 🟡 中等 | P1 | 中 |
| **消息接收** | 🟢 良好 | 🟢 良好 | 🟢 已有 | 🟡 中等 | P2 | 低 |
| **MAM 同步** | 🔴 严重 | 🔴 严重 | 🔴 缺失 3 个 | 🔴 低 | P0 | 高 |
| **群组管理** | 🟡 中等 | 🟡 中等 | 🟢 已有 | 🟡 中等 | P1 | 中 |
| **媒体上传** | 🔴 严重 | 🔴 严重 | 🔴 缺失 2 个 | 🔴 低 | P1 | 高 |
| **连接管理** | 🟡 中等 | 🟢 良好 | 🟡 部分缺失 | 🟡 中等 | P2 | 低 |
| **通知管理** | 🟡 中等 | - | 🔴 缺失 | 🔴 低 | P2 | 低 |
| **用户信息** | 🟢 良好 | - | 🟡 部分缺失 | 🟡 中等 | P3 | 低 |

---

## 二、核心架构决策

### 2.1 保持什么（不变）

✅ **保留贫血模型**：Entity 保持纯数据类（兼容 Riverpod 和 Drift ORM）
✅ **扩展 UseCase 模式**：不引入新的 Service 概念，统一使用 UseCase
✅ **Repository 接口不变**：Domain 层 Repository 接口保持不变
✅ **事件驱动架构**：EventBus 机制保持

### 2.2 改变什么

🔄 **拆分 Coordinator**：将大型 Coordinator 拆分为多个 UseCase
🔄 **引入 Result<T>**：统一错误处理
🔄 **提升测试覆盖**：所有 UseCase 要求 >90% 单元测试覆盖率
🔄 **Provider 瘦身**：业务逻辑迁移到 UseCase，Provider 仅做状态管理

### 2.3 新增什么

🆕 **32 个新 UseCase**（见下文详细清单）
🆕 **Result<T> 类型**：统一成功/失败处理
🆕 **UseCase 测试模板**：提升开发效率
🆕 **架构文档**：ADR（Architecture Decision Record）

---

## 三、新增 UseCase 全景图

### 3.1 会话管理（6 个）✅ 已规划

| UseCase | 职责 | 优先级 | 复杂度 |
|---------|------|--------|--------|
| `PinConversationUseCase` | 置顶会话（带规则验证） | P0 | 简单 |
| `UnpinConversationUseCase` | 取消置顶 | P0 | 简单 |
| `ToggleMuteConversationUseCase` | 切换免打扰 | P0 | 简单 |
| `HandleNewMessageInConversationUseCase` | ⭐ 核心：处理新消息对会话的影响 | P0 | 复杂 |
| `MarkConversationAsReadUseCase` | 标记已读 | P0 | 中等 |
| `DeleteConversationUseCase` | 删除会话（含消息） | P1 | 中等 |

---

### 3.2 同步管理（8 个）🆕

| UseCase | 职责 | 优先级 | 复杂度 |
|---------|------|--------|--------|
| `TriggerManualSyncUseCase` | 手动触发全量同步（下拉刷新） | P0 | 中等 |
| `CheckSyncStatusUseCase` | 查询当前同步状态 | P1 | 简单 |
| `RequestConversationHistoryUseCase` | 请求特定会话历史（上拉加载） | P0 | 中等 |
| `TriggerMamGapDetectionUseCase` | ⭐ 核心：触发 MAM Gap 检测 | P0 | 复杂 |
| `CreateMamSyncTaskUseCase` | 创建 MAM 同步任务 | P1 | 中等 |
| `ResumeMamSyncTaskUseCase` | 恢复中断的 MAM 任务 | P1 | 中等 |
| `CancelMamSyncTaskUseCase` | 取消同步任务 | P2 | 简单 |
| `SyncRosterUseCase` | 同步好友列表 | P1 | 中等 |

**重点说明**:
- 当前 `MamSyncManager` 承担了太多职责（任务调度、重试、Gap检测、网络感知）
- 拆分策略：
  - **核心 UseCase**: `TriggerMamGapDetectionUseCase` - 封装 Gap 检测逻辑
  - **任务管理 UseCase**: 创建/恢复/取消任务
  - **Coordinator 保留**: 仅负责任务队列调度和 XMPP 通信

---

### 3.3 媒体上传（6 个）🆕

| UseCase | 职责 | 优先级 | 复杂度 |
|---------|------|--------|--------|
| `ValidateMediaFileUseCase` | 校验文件：存在性、格式、Magic Bytes、大小 | P0 | 中等 |
| `CompressImageUseCase` | 压缩图片 | P1 | 中等 |
| `GenerateThumbnailUseCase` | 生成缩略图 | P1 | 中等 |
| `UploadMediaWithRetryUseCase` | ⭐ 核心：带重试的媒体上传 | P0 | 复杂 |
| `RetryFailedUploadUseCase` | 重试失败的上传 | P1 | 中等 |
| `CancelUploadUseCase` | 取消上传任务 | P2 | 简单 |

**重点说明**:
- 当前 `MediaMessageSender` (30KB) 过度膨胀
- 拆分策略：
  - **核心 UseCase**: `UploadMediaWithRetryUseCase` - 封装上传重试逻辑
  - **预处理 UseCase**: 校验、压缩、缩略图生成
  - **MediaUploadQueue 保留**: 仅负责并发控制

---

### 3.4 连接管理（4 个）🆕

| UseCase | 职责 | 优先级 | 复杂度 |
|---------|------|--------|--------|
| `ConnectUseCase` | ✅ 已有 | - | - |
| `DisconnectUseCase` | 主动断开连接 | P2 | 简单 |
| `ReconnectUseCase` | 手动重连 | P1 | 中等 |
| `HandleConnectionLostUseCase` | 处理连接丢失（自动重连策略） | P0 | 复杂 |

**重点说明**:
- 当前重连逻辑混在 `ConnectionProvider` 和 `ImLifecycleCoordinator`
- 拆分后：`HandleConnectionLostUseCase` 封装重连策略（指数退避、最大次数）

---

### 3.5 通知管理（4 个）🆕

| UseCase | 职责 | 优先级 | 复杂度 |
|---------|------|--------|--------|
| `ShouldNotifyForMessageUseCase` | 判断消息是否需要通知（规则：免打扰、当前打开会话） | P1 | 中等 |
| `TriggerLocalNotificationUseCase` | 触发本地通知 | P2 | 简单 |
| `RegisterPushTokenUseCase` | 注册推送 Token | P2 | 简单 |
| `HandleRemoteNotificationUseCase` | 处理远程推送 | P2 | 中等 |

---

### 3.6 消息队列管理（4 个）🆕

| UseCase | 职责 | 优先级 | 复杂度 |
|---------|------|--------|--------|
| `EnqueuePendingSendMessageUseCase` | 将消息加入待发送队列 | P0 | 中等 |
| `RetryPendingSendMessagesUseCase` | 重试待发送消息（连接恢复后） | P0 | 复杂 |
| `CancelPendingSendMessageUseCase` | 取消待发送消息 | P2 | 简单 |
| `CleanupOldPendingMessagesUseCase` | 清理旧的待发送消息（>7天） | P3 | 简单 |

**重点说明**:
- 解决 `pendingSend` 状态的消息管理问题
- 当前逻辑混在 `MediaMessageSender` 和 `ConnectionProvider`

---

## 四、实施计划（12 周，分 6 个 Phase）

### Phase 0: 基础设施（Week 1-2）⚙️

**目标**: 降低后续重构风险

#### 任务清单
- [ ] 创建 `domain/common/result.dart`
- [ ] Result<T> 单元测试（覆盖率 100%）
- [ ] 创建 UseCase 开发模板
- [ ] 创建测试模板
- [ ] 编写架构文档：`docs/architecture/usecase_guidelines.md`
- [ ] 配置 CI/CD：单元测试覆盖率门禁（>90%）
- [ ] 团队培训：UseCase 模式和 Result<T> 用法

#### 产出
- ✅ 基础设施就绪
- ✅ 开发流程标准化
- ✅ 团队能力对齐

#### 风险
- 低

---

### Phase 1: 会话管理重构（Week 3-5）📊 **与产品 Deadline 同步**

**目标**: 解决会话管理痛点（用户直接感知的功能）

#### 任务清单（分 3 周）

**Week 3: 简单操作**
- [ ] `PinConversationUseCase` + 测试
- [ ] `UnpinConversationUseCase` + 测试
- [ ] `ToggleMuteConversationUseCase` + 测试
- [ ] 修改 `conversation_list_page.dart` 使用新 UseCase
- [ ] 集成测试：置顶/取消/免打扰

**Week 4: 复杂操作**
- [ ] `MarkConversationAsReadUseCase` + 测试
- [ ] `DeleteConversationUseCase` + 测试
- [ ] 修改 `chat_detail_page.dart` 和 `chat_settings_page.dart`

**Week 5: 核心重构（高风险）⭐**
- [ ] `HandleNewMessageInConversationUseCase` + 测试（覆盖率 >95%）
- [ ] 修改 `receive_coordinator.dart` 使用新 UseCase
- [ ] 充分的集成测试和端到端测试
- [ ] 灰度发布（10% → 50% → 100%）

#### 验收标准
- ✅ 所有 UseCase 单元测试覆盖率 >90%
- ✅ 灰度期间无严重 Bug
- ✅ 未读数异常反馈 <1 个/月

#### 风险
- 🔥 Week 5 高风险（核心流程）

#### 回滚策略
- Feature Flag 控制新逻辑
- 保留旧逻辑注释

---

### Phase 2: 媒体上传优化（Week 6-8）📸

**目标**: 提升媒体消息可靠性（产品路线图 P1）

#### 任务清单

**Week 6: 文件校验和预处理**
- [ ] `ValidateMediaFileUseCase` + 测试
- [ ] `CompressImageUseCase` + 测试
- [ ] `GenerateThumbnailUseCase` + 测试

**Week 7: 上传核心逻辑**
- [ ] `UploadMediaWithRetryUseCase` + 测试
- [ ] `RetryFailedUploadUseCase` + 测试
- [ ] `CancelUploadUseCase` + 测试

**Week 8: 集成和测试**
- [ ] 拆分 `MediaMessageSender`（30KB → <10KB）
- [ ] 修改 `upload_providers.dart`
- [ ] 端到端测试：上传/重试/取消
- [ ] 灰度发布

#### 验收标准
- ✅ 媒体上传成功率 >98%
- ✅ 上传失败可重试
- ✅ 代码复杂度降低（单文件 <500 行）

#### 风险
- 🟡 中风险（核心功能）

---

### Phase 3: MAM 同步拆分（Week 9-11）🔄

**目标**: 解决 MAM 同步的复杂度问题

#### 任务清单

**Week 9: 任务管理 UseCase**
- [ ] `CreateMamSyncTaskUseCase` + 测试
- [ ] `ResumeMamSyncTaskUseCase` + 测试
- [ ] `CancelMamSyncTaskUseCase` + 测试

**Week 10: 核心同步逻辑**
- [ ] `TriggerMamGapDetectionUseCase` + 测试
- [ ] `RequestConversationHistoryUseCase` + 测试
- [ ] `SyncRosterUseCase` + 测试

**Week 11: Coordinator 拆分**
- [ ] 拆分 `MamSyncManager`（45KB → <20KB）
- [ ] 修改 `DataSyncCoordinator` 使用新 UseCase
- [ ] 端到端测试：Gap 检测、断点续传
- [ ] 灰度发布

#### 验收标准
- ✅ MAM 同步成功率 >95%
- ✅ Gap 检测准确率 >99%
- ✅ 代码可测试性提升

#### 风险
- 🔥 高风险（数据完整性）

#### 回滚策略
- 保留旧 `MamSyncManager` 代码
- Feature Flag 控制

---

### Phase 4: 连接和通知（Week 12）📡

**目标**: 完善边缘功能

#### 任务清单
- [ ] `DisconnectUseCase` + 测试
- [ ] `ReconnectUseCase` + 测试
- [ ] `HandleConnectionLostUseCase` + 测试
- [ ] `ShouldNotifyForMessageUseCase` + 测试
- [ ] 其他通知相关 UseCase
- [ ] UI 集成

#### 验收标准
- ✅ 重连成功率 >90%
- ✅ 通知规则准确

#### 风险
- 🟢 低风险

---

### Phase 5: 消息队列管理（Week 13）📤

**目标**: 解决 `pendingSend` 状态管理

#### 任务清单
- [ ] `EnqueuePendingSendMessageUseCase` + 测试
- [ ] `RetryPendingSendMessagesUseCase` + 测试
- [ ] `CancelPendingSendMessageUseCase` + 测试
- [ ] `CleanupOldPendingMessagesUseCase` + 测试
- [ ] 修改 `MediaMessageSender` 和 `ConnectionProvider`

#### 验收标准
- ✅ 消息不丢失
- ✅ 后台/前台切换正常

#### 风险
- 🟡 中风险

---

### Phase 6: 总结和优化（Week 14）📚

#### 任务清单
- [ ] 代码审查和重构
- [ ] 性能优化（UseCase 调用开销分析）
- [ ] 文档完善
- [ ] 团队复盘
- [ ] 监控和埋点

---

## 五、与产品路线图的对齐

### 5.1 产品 Deadline: 2025-01-15（约 3 周）

**关键约束**: 无法在 Deadline 前完成全部重构

**策略**: 分离"必须做"和"可以延后"

#### ✅ Deadline 前必须完成（P0）

**Week 1-2: Phase 0（基础设施）**
- Result<T> 和模板
- 必须完成，否则后续无法开展

**Week 3-5: Phase 1 的 Week 3-4（会话管理简单操作）**
- Pin/Unpin/Mute/MarkAsRead/Delete
- 用户直接感知的功能
- 风险低，可快速交付

**Week 3-5: 修复 P0 Bug**
- 产品路线图中的紧急 Bug
- 媒体消息丢失、未读数异常等

#### 🔄 Deadline 后进行（P1/P2）

**Phase 1 Week 5: `HandleNewMessageInConversationUseCase`**
- 高风险，需要灰度
- Deadline 后从容进行

**Phase 2-6: 其他重构**
- 按优先级排序
- 每个 Phase 独立交付

---

### 5.2 产品路线图映射

| 产品功能 | 对应 Phase | 优先级 | 说明 |
|---------|-----------|--------|------|
| IM-基础功能 | Phase 0-1 | P0 | 会话管理是基础 |
| IM-社区（三个社区） | 新需求 | P1 | 复用会话管理 UseCase |
| IM-群组（非班级群管理） | Phase 1 | P1 | 群组会话管理 |
| IM-通知公告管理 | Phase 4 | P2 | 通知 UseCase |
| 系统消息推送 | Phase 4 | P2 | 推送 UseCase |
| 消息防丢失 | Phase 5 | P0 | 消息队列 UseCase |
| 会话发现 | Phase 1 | P1 | 会话管理 UseCase |
| 群管理 | 已有 | - | 现有 UseCase 已覆盖 |
| 消息发送（图片/视频并发） | Phase 2 | P1 | 媒体上传 UseCase |
| 加密消息 | 新需求 | P3 | 可复用 SendMessageUseCase |
| 消息撤回 | 已有 | - | RetractMessageUseCase |
| 消息推送（iOS/Android） | Phase 4 | P2 | 推送 UseCase |

---

## 六、风险管理

### 6.1 技术风险

| 风险 | 概率 | 影响 | 缓解措施 | 责任人 |
|------|------|------|---------|--------|
| Phase 1 Week 5 引入未读数 Bug | 中 | 高 | 灰度发布 + Feature Flag + 充分测试 | - |
| Phase 3 MAM 同步数据丢失 | 低 | 极高 | 保留旧代码 + 双写验证 + 灰度 | - |
| Phase 2 媒体上传失败率上升 | 低 | 高 | 充分测试 + 监控 + 快速回滚 | - |
| Deadline 压力导致代码质量下降 | 高 | 中 | 拆分 P0/P1，Deadline 前只做低风险任务 | - |
| 团队人手不足 | 中 | 高 | 简化 Phase 4-6，延后非核心功能 | - |

---

### 6.2 进度风险

| 风险 | 概率 | 影响 | 缓解措施 |
|------|------|------|---------|
| Phase 1 Week 5 延期 | 中 | 高 | 预留缓冲时间，必要时跳过 Phase 3 |
| 测试不充分导致回归 Bug | 高 | 极高 | 强制单元测试覆盖率门禁 >90% |
| 紧急 Bug 修复占用重构时间 | 高 | 中 | 每周预留 20% 时间应对紧急任务 |

---

### 6.3 业务风险

| 风险 | 概率 | 影响 | 缓解措施 |
|------|------|------|---------|
| 产品需求频繁变更 | 高 | 中 | 优先完成基础 UseCase，新需求可复用 |
| 用户反馈未读数/消息丢失 | 中 | 高 | 灰度发布 + 监控告警 + 快速回滚 |

---

## 七、成功标准

### 7.1 定量指标

| 指标 | 当前 | 目标 | 测量方式 |
|------|------|------|---------|
| UseCase 单元测试覆盖率 | ~30% | >90% | `flutter test --coverage` |
| Coordinator 平均文件大小 | ~20KB | <10KB | `wc -l lib/features/im_v2/data/coordinators/*.dart` |
| 未读数异常 Bug | 2-3 个/月 | <1 个/月 | Issue Tracker |
| 媒体上传成功率 | ~95% | >98% | 埋点统计 |
| MAM 同步成功率 | ~92% | >95% | 埋点统计 |
| 消息丢失率 | <0.1% | <0.01% | 埋点统计 |

---

### 7.2 定性指标

- ✅ 新功能开发时可复用现有 UseCase（避免重复造轮子）
- ✅ 新人能快速定位业务规则（查看对应 UseCase）
- ✅ Code Review 时规则验证更容易（UseCase 单一职责）
- ✅ 线上 Bug 定位时间缩短 50%（清晰的调用链）

---

## 八、资源需求

### 8.1 人力需求

**全职开发**: 至少 1 名（理想 2 名）
**Code Review**: 所有团队成员（Phase 1 Week 5 和 Phase 3 必须全员评审）

### 8.2 工具需求

- **CI/CD**: 集成覆盖率门禁（Codecov/Coveralls）
- **Feature Flag**: 远程配置服务（Firebase Remote Config）
- **监控**: 埋点系统（记录 UseCase 执行时间和成功率）
- **灰度发布**: App 分发平台（TestFlight/Firebase App Distribution）

---

## 九、退出策略（如果不做全部重构）

### 9.1 最小可行方案（Deadline 前完成）

**仅做 Phase 0 + Phase 1 Week 3-4**

- ✅ 交付 Result<T> 和基础设施
- ✅ 完成 5 个会话管理 UseCase（不包括 `HandleNewMessageInConversationUseCase`）
- ✅ 降低风险，稳定交付
- ✅ 为后续重构打好基础

**效果**:
- 会话管理规则集中
- 开发效率提升 ~20%
- 风险可控

---

### 9.2 中等方案（3 个月完成）

**Phase 0-1 + Phase 2**

- ✅ 完成会话管理和媒体上传
- ✅ 解决用户最痛的两个问题（未读数、媒体丢失）
- ✅ 代码质量显著提升

**效果**:
- 用户满意度提升 ~30%
- Bug 率降低 ~40%

---

### 9.3 完整方案（3-4 个月完成）

**Phase 0-6 全部完成**

- ✅ 系统性解决所有架构问题
- ✅ 技术债务清零
- ✅ 为未来 2 年扩展打好基础

**效果**:
- 开发效率提升 ~50%
- Bug 率降低 ~60%
- 新功能开发周期缩短 ~40%

---

## 十、关键决策点

### 10.1 是否全面重构？

**如果选择"是"**:
- 投入 3-4 个月，系统性解决问题
- 需要团队全力支持
- 产品 Deadline 可能需要协商延期或缩减范围

**如果选择"否"**:
- 采用"最小可行方案"或"中等方案"
- Deadline 可达成
- 技术债务部分偿还，但仍有遗留问题

**建议**: 采用"中等方案"（Phase 0-2），在 Deadline 后继续 Phase 3-6

---

### 10.2 是否保留旧代码？

**建议**: 是

- Phase 1 Week 5、Phase 2、Phase 3 的重构必须保留旧代码
- 使用 Feature Flag 控制新旧逻辑
- 灰度期间随时可回滚

---

### 10.3 是否强制测试覆盖率？

**建议**: 是

- CI/CD 集成覆盖率门禁
- 低于 90% 不允许合并
- 提升代码质量，降低回归风险

---

## 十一、总结

### 为什么需要统一重构？

1. **架构债务沉重**: Coordinator 膨胀、业务逻辑分散、测试困难
2. **用户痛点明确**: 未读数异常、媒体丢失、消息防丢失
3. **产品扩展受限**: 新需求难以在旧架构上实现

### 收益是什么？

1. **短期**（3 个月）:
   - 会话管理和媒体上传稳定性提升
   - 开发效率提升 ~20%
   - Bug 率降低 ~40%

2. **长期**（1 年）:
   - 技术债务清零
   - 新功能开发周期缩短 ~40%
   - 团队幸福感提升（代码可维护）

### 风险如何控制？

1. **分阶段交付**: 每个 Phase 独立，风险隔离
2. **灰度发布**: 高风险重构必须灰度
3. **快速回滚**: Feature Flag + 保留旧代码

### 与产品 Deadline 如何平衡？

1. **Deadline 前**: 仅做 P0 低风险任务（Phase 0 + Phase 1 Week 3-4）
2. **Deadline 后**: 从容进行高风险重构（Phase 1 Week 5 + Phase 2-6）
3. **灵活调整**: 可选择"最小/中等/完整"方案

---

## 十二、下一步行动

### 立即决策（需要产品和技术负责人确认）

1. **选择方案**: 最小/中等/完整？
2. **Deadline 协商**: 是否需要调整产品路线图？
3. **资源投入**: 是否有 1-2 名全职开发？

### 开始执行（如果批准）

1. **Week 1**: 进入 Phase 0，创建 Result<T>
2. **Week 2**: 编写 UseCase 开发规范，配置 CI/CD
3. **Week 3**: 开始 Phase 1

---

**文档版本**: v1.0
**创建时间**: 2025-12-23
**作者**: Claude Code
**审核人**: 待定
**相关文档**: `/Users/ange/.claude/plans/eager-wibbling-ladybug.md` (会话管理重构计划)
