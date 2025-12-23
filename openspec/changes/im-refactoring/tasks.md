# IM 模块架构重构 - 任务清单

> 更新: 2025-12-23
> 范围: 纯前端
> Deadline: 2025-01-15 (21 天)

---

## 详细计划文档

| 文档 | 用途 | 阅读时间 |
|------|------|---------|
| `im-module-comprehensive-refactoring.md` | 总体方案、32个UseCase清单 | 30分钟 |
| `im-refactoring-parallel-plan.md` | 双人并行策略 | 20分钟 |
| `im-refactoring-task-board.md` | 每日任务清单 | 每天5分钟 |

---

## Phase 1: 基础设施 (Day 1-2)

### 开发者 A
- [ ] 设计 Result<T> 接口
- [ ] 编写 Result<T> 单元测试
- [ ] 创建 UseCase 模板

### 开发者 B
- [ ] 配置 CI/CD (GitHub Actions)
- [ ] 集成覆盖率门禁 (>90%)
- [ ] 编写架构文档

---

## Phase 2: 会话管理 UseCase (Day 3-9)

- [ ] PinConversationUseCase
- [ ] UnpinConversationUseCase
- [ ] ToggleMuteConversationUseCase
- [ ] HandleNewMessageInConversationUseCase ⭐
- [ ] MarkConversationAsReadUseCase
- [ ] DeleteConversationUseCase

---

## Phase 3: 媒体上传 UseCase (Day 3-16)

- [ ] ValidateMediaFileUseCase
- [ ] CompressImageUseCase
- [ ] GenerateThumbnailUseCase
- [ ] UploadMediaWithRetryUseCase ⭐
- [ ] RetryFailedUploadUseCase
- [ ] CancelUploadUseCase

---

## Phase 4: Provider 重构 (Day 10-16)

- [ ] 会话 Provider 瘦身
- [ ] 上传 Provider 瘦身
- [ ] 集成测试

---

## Phase 5: 连接 & 通知 UseCase (Day 17-21)

### 连接管理
- [ ] CheckConnectionStatusUseCase
- [ ] ReconnectUseCase
- [ ] HandleNetworkChangeUseCase
- [ ] HandleAppLifecycleUseCase

### 通知管理
- [ ] ShowLocalNotificationUseCase
- [ ] HandlePushNotificationUseCase
- [ ] UpdateBadgeCountUseCase
- [ ] ToggleNotificationSettingUseCase

---

## Phase 6: Deadline 后 (后续9周)

### 同步管理 (8个)
- [ ] TriggerManualSyncUseCase
- [ ] CheckSyncStatusUseCase
- [ ] RequestConversationHistoryUseCase
- [ ] TriggerMamGapDetectionUseCase ⭐
- [ ] CreateMamSyncTaskUseCase
- [ ] ResumeMamSyncTaskUseCase
- [ ] CancelMamSyncTaskUseCase
- [ ] SyncRosterUseCase

### 用户信息 (4个)
- [ ] GetUserProfileUseCase
- [ ] UpdateUserProfileUseCase
- [ ] GetUserPresenceUseCase
- [ ] SearchUsersUseCase

---

## 验收标准

| 指标 | 目标 |
|------|------|
| 测试覆盖率 | >90% |
| Coordinator 代码量 | ↓50% |
| 开发效率 | ↑30% |
| Bug 率 | ↓40% |

---

## Dependencies (非我方任务)

无外部依赖

---

## Phase 7: 测试覆盖 (必须完成才能归档)

> **重要**: 此 Change 归档前必须完成所有测试任务，确保重构未引入Bug且覆盖率达标。

### 7.1 单元测试 - UseCase 层

- [ ] 7.1.1 测试 Result<T> 类型
  - File: `test/features/im_v2/unit/domain/result_test.dart`
  - Coverage: Success/Failure 状态、数据转换、错误处理

- [ ] 7.1.2 测试会话管理 UseCase
  - File: `test/features/im_v2/unit/domain/usecases/conversation_usecases_test.dart`
  - Coverage:
    - PinConversationUseCase - 置顶逻辑
    - ToggleMuteConversationUseCase - 免打扰逻辑
    - HandleNewMessageInConversationUseCase - 新消息处理
    - MarkConversationAsReadUseCase - 已读标记
    - DeleteConversationUseCase - 删除会话

- [ ] 7.1.3 测试媒体上传 UseCase
  - File: `test/features/im_v2/unit/domain/usecases/media_upload_usecases_test.dart`
  - Coverage:
    - ValidateMediaFileUseCase - 文件验证 (大小、格式)
    - CompressImageUseCase - 图片压缩
    - UploadMediaWithRetryUseCase - 上传重试逻辑
    - CancelUploadUseCase - 取消上传

- [ ] 7.1.4 测试连接管理 UseCase
  - File: `test/features/im_v2/unit/domain/usecases/connection_usecases_test.dart`
  - Coverage:
    - CheckConnectionStatusUseCase - 连接状态检查
    - ReconnectUseCase - 重连逻辑
    - HandleNetworkChangeUseCase - 网络变化处理
    - HandleAppLifecycleUseCase - 应用生命周期

### 7.2 集成测试 - 完整流程

- [ ] 7.2.1 测试消息接收完整流程
  - File: `test/features/im_v2/integration/message_receive_flow_test.dart`
  - Flow: XMPP Stanza → Processor → UseCase → Repository → Database → Provider
  - Coverage: 文本消息、图片消息、群聊消息

- [ ] 7.2.2 测试消息发送完整流程
  - File: `test/features/im_v2/integration/message_send_flow_test.dart`
  - Flow: UI → UseCase → Repository → XMPP → 状态更新 → 重试
  - Coverage: 正常发送、网络失败重试、取消发送

- [ ] 7.2.3 测试媒体上传完整流程
  - File: `test/features/im_v2/integration/media_upload_flow_test.dart`
  - Flow: 文件选择 → 验证 → 压缩 → 上传 → 发送消息
  - Coverage: 图片上传、文件上传、上传失败重试

### 7.3 Provider 测试 - 状态管理

- [ ] 7.3.1 测试重构后的 ConversationProvider
  - File: `test/features/im_v2/unit/presentation/providers/conversation_provider_test.dart`
  - Coverage:
    - 会话列表加载
    - 会话置顶/取消置顶
    - 会话免打扰切换
    - 未读数更新
    - 新消息到达后排序

- [ ] 7.3.2 测试重构后的 UploadProvider
  - File: `test/features/im_v2/unit/presentation/providers/upload_provider_test.dart`
  - Coverage:
    - 上传任务创建
    - 上传进度更新
    - 上传成功/失败处理
    - 取消上传

### 7.4 回归测试 - 确保未破坏现有功能

- [ ] 7.4.1 运行现有 IM 单元测试
  - Run: `flutter test test/features/im_v2/unit/`
  - Expected: 所有现有测试通过
  - Note: 如有失败，检查是否因重构导致

- [ ] 7.4.2 手工测试关键场景
  - 参考: `docs/testing/IM_MANUAL_TEST.md`
  - Scenarios:
    - 发送/接收文本消息
    - 发送/接收图片消息
    - 群聊消息
    - 在线状态显示
    - 断网重连后消息补发

### 7.5 覆盖率验证 - 达标检查

- [ ] 7.5.1 生成 IM 模块覆盖率报告
  - Run: `flutter test --coverage test/features/im_v2/`
  - Generate: `genhtml coverage/lcov.info -o coverage/html`
  - Open: `coverage/html/index.html`

- [ ] 7.5.2 验证覆盖率达标
  - **Domain 层** (UseCase): ≥ 90% (验收标准要求)
  - **Data 层** (Repository): ≥ 85%
  - **Presentation 层** (Provider): ≥ 70%
  - **整体 IM 模块**: ≥ 80%

- [ ] 7.5.3 识别未覆盖代码
  - Review: 覆盖率报告中的红色区域
  - Action: 补充缺失的测试或标记为不可测试 (注释说明原因)

### 7.6 性能测试 - 确保重构未降低性能

- [ ] 7.6.1 测试消息列表滚动性能
  - Scenario: 10,000条消息快速滚动
  - Measure: 帧率 (应 > 55 FPS)
  - Tool: Flutter DevTools Timeline

- [ ] 7.6.2 测试会话列表加载性能
  - Scenario: 1,000个会话列表加载
  - Measure: 加载时间 (应 < 500ms)

- [ ] 7.6.3 测试内存占用
  - Scenario: 长时间运行 (1小时)
  - Measure: 内存占用 (应 < 100MB)
  - Tool: Flutter DevTools Memory

---

## 测试任务进度

**测试任务总数**: 18 个
**已完成**: 0 个
**阻塞**: 需要 `add-test-infrastructure` Change 先完成

**预计测试工时**: 40 人时 (约5个工作日)

---

## 归档前检查清单

在执行 `openspec archive im-refactoring` 前，必须满足：

- [ ] ✅ 所有功能任务 (Phase 1-6) 已完成
- [ ] ✅ 所有测试任务 (Phase 7) 已完成
- [ ] ✅ IM 模块覆盖率 ≥ 80%
- [ ] ✅ 所有单元测试通过
- [ ] ✅ 手工回归测试通过
- [ ] ✅ 性能指标符合要求
- [ ] ✅ 无 @skip 或 @ignore 的测试（除非有合理说明）

**注意**: 测试不达标则不能归档，必须继续补充测试直到达标。
