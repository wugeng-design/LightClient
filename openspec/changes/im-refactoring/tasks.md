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
