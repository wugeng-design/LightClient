# IM 模块重构 - 双人并行加速方案

**约束条件**:
- Deadline: 2025-01-15（约 3 周，21 天）
- 团队: 2 名全职开发（开发者 A + 开发者 B）
- 目标: 最大化重构覆盖面 + 按时交付产品功能

---

## 一、并行策略总览

### 1.1 关键原则

✅ **依赖优先**: Result<T> 基础设施先行（Day 1-2，单人完成）
✅ **风险分离**: 高风险任务（HandleNewMessage, MAM）延后到 Deadline 后
✅ **模块解耦**: 会话、上传、队列三个模块可独立并行
✅ **持续集成**: 每天合并代码，避免冲突积累

### 1.2 双轨并行模型

```
Day 1-2: 基础设施（A 单独完成）
         ↓
Day 3-21: 双轨并行
         ┌──────────────────┐
         │                  │
    轨道 A                轨道 B
  会话管理（低风险）      媒体上传 + 消息队列
    ↓                      ↓
  6 个 UseCase           10 个 UseCase

Deadline 后:
    轨道 A: HandleNewMessage（高风险，灰度）
    轨道 B: MAM 同步拆分（高风险，灰度）
```

---

## 二、Deadline 前工作分配（Day 1-21）

### 📅 Day 1-2: 基础设施（开发者 A）

**目标**: 搭建统一错误处理和开发模板

#### 开发者 A 任务
- [ ] 创建 `domain/common/result.dart`
- [ ] 编写 Result<T> 单元测试（覆盖率 100%）
- [ ] 创建 UseCase 开发模板（`templates/usecase_template.dart`）
- [ ] 创建测试模板（`templates/usecase_test_template.dart`）

#### 开发者 B 任务
- [ ] 配置 CI/CD：覆盖率门禁（Codecov/Coveralls）
- [ ] 编写架构文档草稿（`docs/architecture/usecase_guidelines.md`）
- [ ] 调研 Feature Flag 方案（Firebase Remote Config）
- [ ] 准备测试环境和灰度发布渠道

#### 验收标准
- ✅ Result<T> 可用，所有成员理解用法
- ✅ CI/CD 集成完成，覆盖率报告可见
- ✅ 模板可直接复制使用

**时间**: 2 天

---

### 📅 Day 3-9: 第一轮并行（Week 1）

#### 轨道 A（开发者 A）: 会话管理 - 简单操作

**目标**: 完成 5 个低风险 UseCase

##### 任务清单
- [ ] Day 3-4: `PinConversationUseCase` + `UnpinConversationUseCase`
  - [ ] 实现 UseCase
  - [ ] 单元测试（覆盖率 >90%）
  - [ ] 业务规则验证（最多置顶 5 个）
  - [ ] 修改 `conversation_list_page.dart`
  - [ ] 集成测试

- [ ] Day 5-6: `ToggleMuteConversationUseCase`
  - [ ] 实现 UseCase
  - [ ] 单元测试
  - [ ] 修改 `conversation_list_page.dart`（右滑菜单）
  - [ ] 集成测试

- [ ] Day 7-9: `MarkConversationAsReadUseCase` + `DeleteConversationUseCase`
  - [ ] 实现两个 UseCase
  - [ ] 单元测试
  - [ ] 修改 `chat_detail_page.dart` 和 `chat_settings_page.dart`
  - [ ] 端到端测试（删除会话 + 消息）

##### 验收标准
- ✅ 5 个 UseCase 完成，测试覆盖率 >90%
- ✅ UI 集成无 Bug
- ✅ Code Review 通过

---

#### 轨道 B（开发者 B）: 媒体上传 - 预处理

**目标**: 完成文件校验和预处理 UseCase

##### 任务清单
- [ ] Day 3-5: `ValidateMediaFileUseCase`
  - [ ] 实现文件存在性检查
  - [ ] 实现格式校验（Magic Bytes）
  - [ ] 实现大小限制校验
  - [ ] 单元测试（覆盖所有文件类型）
  - [ ] Mock 测试（文件不存在、格式错误、超大文件）

- [ ] Day 6-7: `CompressImageUseCase`
  - [ ] 集成 `ImageProcessor`
  - [ ] 压缩策略实现
  - [ ] 单元测试
  - [ ] 性能测试（压缩时间 <3s）

- [ ] Day 8-9: `GenerateThumbnailUseCase`
  - [ ] 缩略图生成逻辑
  - [ ] 单元测试
  - [ ] 集成测试（图片、视频）

##### 验收标准
- ✅ 3 个 UseCase 完成，测试覆盖率 >90%
- ✅ 文件校验准确率 100%（无误报、无漏报）
- ✅ 压缩和缩略图生成性能达标

---

### 📅 Day 10-16: 第二轮并行（Week 2）

#### 轨道 A（开发者 A）: 会话管理 - Provider 重构

**目标**: 将现有 Provider 改用新 UseCase

##### 任务清单
- [ ] Day 10-12: Provider 层重构
  - [ ] 创建 UseCase Providers（`conversation_provider.dart`）
  - [ ] 修改所有调用点使用新 Provider
  - [ ] 移除旧的直接 Repository 调用
  - [ ] 回归测试（手动测试所有会话操作）

- [ ] Day 13-14: 集成测试和 Bug 修复
  - [ ] 端到端测试：置顶 → 取消 → 免打扰 → 删除
  - [ ] 修复集成过程中发现的 Bug
  - [ ] 性能测试（UseCase 调用开销 <1ms）

- [ ] Day 15-16: 文档和 Code Review
  - [ ] 编写会话管理 UseCase 文档
  - [ ] 准备 Code Review 材料
  - [ ] 团队评审和反馈修正

##### 验收标准
- ✅ 所有会话操作使用 UseCase
- ✅ 无回归 Bug
- ✅ Code Review 通过

---

#### 轨道 B（开发者 B）: 媒体上传 - 核心逻辑 + 消息队列

**目标**: 完成上传重试和消息队列管理

##### 任务清单
- [ ] Day 10-13: `UploadMediaWithRetryUseCase`（核心）
  - [ ] 实现上传逻辑（集成 `HttpUploadService`）
  - [ ] 实现重试策略（指数退避，最多 3 次）
  - [ ] 实现进度回调
  - [ ] 单元测试（Mock 网络请求）
  - [ ] 集成测试（真实上传到测试服务器）

- [ ] Day 14-15: `RetryFailedUploadUseCase` + `CancelUploadUseCase`
  - [ ] 实现重试逻辑
  - [ ] 实现取消逻辑（清理本地状态）
  - [ ] 单元测试

- [ ] Day 16: 消息队列 UseCase（快速实现）
  - [ ] `EnqueuePendingSendMessageUseCase`
  - [ ] `RetryPendingSendMessagesUseCase`
  - [ ] 单元测试

##### 验收标准
- ✅ 上传成功率 >98%（测试 100 次上传）
- ✅ 重试逻辑正确（失败后自动重试）
- ✅ 取消功能正常

---

### 📅 Day 17-21: 第三轮并行（Week 3，冲刺）

#### 轨道 A（开发者 A）: 连接管理 + 通知

**目标**: 完成边缘功能 UseCase

##### 任务清单
- [ ] Day 17-18: 连接管理
  - [ ] `DisconnectUseCase`
  - [ ] `ReconnectUseCase`
  - [ ] 单元测试
  - [ ] 修改 `ConnectionProvider` 使用新 UseCase

- [ ] Day 19-20: 通知管理
  - [ ] `ShouldNotifyForMessageUseCase`（核心规则）
  - [ ] `TriggerLocalNotificationUseCase`
  - [ ] 单元测试

- [ ] Day 21: 总结和文档
  - [ ] 整理重构成果
  - [ ] 更新架构文档
  - [ ] 准备 Deadline 后的高风险任务

##### 验收标准
- ✅ 连接管理功能正常
- ✅ 通知规则准确（免打扰、当前打开会话不通知）

---

#### 轨道 B（开发者 B）: 媒体上传集成 + 测试

**目标**: 拆分 `MediaMessageSender` 并集成新 UseCase

##### 任务清单
- [ ] Day 17-19: 拆分 `MediaMessageSender`
  - [ ] 将上传逻辑迁移到新 UseCase
  - [ ] 保留协调逻辑（调用 UseCase）
  - [ ] 文件大小从 30KB 降到 <10KB
  - [ ] 修改 `upload_providers.dart`

- [ ] Day 20-21: 端到端测试 + Bug 修复
  - [ ] 测试图片上传（压缩、缩略图、上传）
  - [ ] 测试视频上传
  - [ ] 测试文件上传
  - [ ] 测试重试逻辑（手动断网）
  - [ ] 测试取消功能
  - [ ] 修复所有发现的 Bug

##### 验收标准
- ✅ `MediaMessageSender` 代码量减少 >60%
- ✅ 媒体上传端到端流程无 Bug
- ✅ 上传成功率 >98%

---

## 三、Deadline 前交付清单（1月15日）

### 3.1 代码交付

#### ✅ 基础设施（2 天）
- [x] Result<T> 类型
- [x] UseCase 开发模板
- [x] CI/CD 覆盖率门禁
- [x] 架构文档

#### ✅ 会话管理（15 天，开发者 A）
- [x] 5 个 UseCase（Pin/Unpin/Mute/MarkAsRead/Delete）
- [x] Provider 层重构
- [x] 单元测试覆盖率 >90%
- [x] 集成测试通过

#### ✅ 媒体上传（15 天，开发者 B）
- [x] 6 个 UseCase（Validate/Compress/Thumbnail/Upload/Retry/Cancel）
- [x] `MediaMessageSender` 拆分
- [x] 单元测试覆盖率 >90%
- [x] 端到端测试通过

#### ✅ 消息队列（2 天，开发者 B）
- [x] 2 个 UseCase（Enqueue/Retry）

#### ✅ 连接管理（2 天，开发者 A）
- [x] 2 个 UseCase（Disconnect/Reconnect）

#### ✅ 通知管理（2 天，开发者 A）
- [x] 2 个 UseCase（ShouldNotify/TriggerNotification）

---

### 3.2 质量标准

| 指标 | 目标 | 验收方式 |
|------|------|---------|
| **UseCase 数量** | 17 个 | 代码统计 |
| **单元测试覆盖率** | >90% | CI/CD 报告 |
| **集成测试通过率** | 100% | 测试报告 |
| **Coordinator 代码减少** | >50% | 代码统计 |
| **无 P0 回归 Bug** | 0 个 | 测试和 Code Review |

---

### 3.3 功能交付

#### 用户可见功能（产品路线图 P0）
- ✅ IM 基础功能（会话列表、置顶、免打扰）
- ✅ 消息发送（图片/视频上传优化）
- ✅ 消息防丢失（pendingSend 队列管理）
- ✅ 连接管理（重连优化）

#### 开发者可见改进
- ✅ 业务规则集中在 UseCase
- ✅ Coordinator 代码量减少 >50%
- ✅ 测试覆盖率提升（30% → 90%）
- ✅ 新功能开发效率提升 ~30%

---

## 四、Deadline 后工作（1月16日起）

### 4.1 高风险任务（需灰度）

#### Week 4-5（开发者 A）: `HandleNewMessageInConversationUseCase`

**为什么延后？**
- 核心流程，影响所有会话的未读数计算
- 需要灰度发布（10% → 50% → 100%）
- 需要充分监控（1-2 周）

**任务清单**:
- [ ] 实现 UseCase（封装所有规则）
- [ ] 单元测试（覆盖率 >95%）
- [ ] 修改 `receive_coordinator.dart`
- [ ] Feature Flag 集成
- [ ] 灰度发布 10%（观察 3 天）
- [ ] 灰度发布 50%（观察 3 天）
- [ ] 全量发布 100%

**时间**: 2 周

---

#### Week 4-6（开发者 B）: MAM 同步拆分

**为什么延后？**
- 涉及数据完整性，风险极高
- `MamSyncManager` 逻辑复杂（45KB）
- 需要双写验证和充分测试

**任务清单**:
- [ ] `TriggerMamGapDetectionUseCase`
- [ ] `CreateMamSyncTaskUseCase`
- [ ] `ResumeMamSyncTaskUseCase`
- [ ] `SyncRosterUseCase`
- [ ] 拆分 `MamSyncManager`（45KB → <20KB）
- [ ] 双写验证（新旧逻辑对比）
- [ ] 灰度发布

**时间**: 3 周

---

### 4.2 剩余 UseCase（低优先级）

- `CancelMamSyncTaskUseCase`
- `HandleConnectionLostUseCase`
- `RegisterPushTokenUseCase`
- `HandleRemoteNotificationUseCase`
- `CancelPendingSendMessageUseCase`
- `CleanupOldPendingMessagesUseCase`

**时间**: 1-2 周

---

## 五、并行协作机制

### 5.1 每日同步（必须）

**时间**: 每天早上 10:00（15 分钟）

**议程**:
1. 昨天完成了什么？
2. 今天计划做什么？
3. 有什么阻塞？
4. 代码冲突预警（如果两人修改同一文件）

---

### 5.2 代码合并策略

**原则**: 小步快跑，频繁集成

- **每天至少合并一次**（下午 6 点前）
- **分支命名**:
  - `feature/refactor-conversation-usecases`（开发者 A）
  - `feature/refactor-media-upload-usecases`（开发者 B）
- **合并前检查**:
  - [ ] 单元测试全部通过
  - [ ] 覆盖率 >90%
  - [ ] 无编译警告
  - [ ] Code Review（快速自查）

---

### 5.3 冲突预防

**可能冲突的文件**:
- `presentation/providers/conversation_provider.dart`
- `presentation/providers/upload_providers.dart`
- `domain/common/result.dart`（Day 1-2 完成后不再修改）

**解决方案**:
- 开发者 A 负责 `conversation_provider.dart`
- 开发者 B 负责 `upload_providers.dart`
- 如需同时修改，提前沟通

---

### 5.4 Code Review 流程

**轻量级 Review**（每天）:
- 自查：合并前自己过一遍代码
- 互查：每天下午 5 点互相 Review 今天的代码（30 分钟）

**正式 Review**（每周）:
- Week 1 结束：Review 会话管理 + 媒体预处理
- Week 2 结束：Review Provider 重构 + 媒体上传核心
- Week 3 结束：Review 所有代码，准备交付

---

## 六、风险管理

### 6.1 进度风险

| 风险 | 概率 | 影响 | 缓解措施 |
|------|------|------|---------|
| 某个 UseCase 开发超时 | 中 | 中 | 每个 UseCase 预留 0.5 天缓冲 |
| 代码冲突频繁 | 低 | 低 | 模块解耦 + 每日同步 |
| 测试覆盖率不达标 | 中 | 高 | CI/CD 门禁强制 >90% |
| 集成测试失败 | 中 | 高 | 预留 Week 2-3 各 2 天修 Bug |

---

### 6.2 技术风险

| 风险 | 概率 | 影响 | 缓解措施 |
|------|------|------|---------|
| Result<T> 设计不合理 | 低 | 高 | Day 1-2 充分测试和团队评审 |
| UseCase 性能问题 | 低 | 中 | 性能测试（调用开销 <1ms） |
| 媒体上传成功率下降 | 低 | 高 | 端到端测试 + 监控埋点 |

---

### 6.3 人员风险

| 风险 | 概率 | 影响 | 缓解措施 |
|------|------|------|---------|
| 某人请假/生病 | 低 | 高 | 关键任务两人都了解，可互相接手 |
| 沟通不畅导致返工 | 中 | 中 | 每日同步 + 频繁 Code Review |

---

## 七、成功标准

### 7.1 Deadline 前（1月15日）

#### 代码指标
- ✅ 新增 17 个 UseCase
- ✅ 单元测试覆盖率从 ~30% 提升到 >90%
- ✅ `MediaMessageSender` 代码量减少 >60%
- ✅ Coordinator 总代码量减少 >30%

#### 质量指标
- ✅ 无 P0 回归 Bug
- ✅ 集成测试全部通过
- ✅ 性能无劣化（UseCase 调用开销 <1ms）

#### 产品指标
- ✅ 所有 P0 功能按时交付
- ✅ 媒体上传成功率 >98%
- ✅ 用户无感知（无体验下降）

---

### 7.2 Deadline 后（1月底）

- ✅ `HandleNewMessageInConversationUseCase` 灰度完成
- ✅ MAM 同步拆分完成
- ✅ 未读数异常反馈 <1 个/月
- ✅ 技术债务偿还 ~70%

---

## 八、工作量评估

### 8.1 总工作量

| 阶段 | 开发者 A | 开发者 B | 总人天 |
|------|---------|---------|--------|
| Day 1-2 基础设施 | 2 天 | 2 天 | 4 人天 |
| Day 3-9 第一轮 | 7 天 | 7 天 | 14 人天 |
| Day 10-16 第二轮 | 7 天 | 7 天 | 14 人天 |
| Day 17-21 第三轮 | 5 天 | 5 天 | 10 人天 |
| **Deadline 前总计** | **21 天** | **21 天** | **42 人天** |

**效率**: 双人并行，实际交付量 = 42 人天 ≈ 单人 8 周

---

### 8.2 任务分布

| 模块 | UseCase 数量 | 负责人 | 人天 |
|------|-------------|--------|------|
| 基础设施 | 1 (Result<T>) | A+B | 4 |
| 会话管理 | 5 | A | 15 |
| 媒体上传 | 6 | B | 13 |
| 消息队列 | 2 | B | 2 |
| 连接管理 | 2 | A | 2 |
| 通知管理 | 2 | A | 2 |
| 集成测试 | - | A+B | 4 |
| **总计** | **18** | - | **42** |

---

## 九、工具和环境准备（Day 0）

### 9.1 开发环境

- [ ] 两台开发机配置一致（Flutter SDK、Dart SDK）
- [ ] 代码仓库权限配置
- [ ] 分支保护策略（main 分支需 Code Review）
- [ ] IDE 插件安装（Dart、Flutter、Coverage Gutters）

---

### 9.2 CI/CD 配置

- [ ] GitHub Actions / GitLab CI 配置
- [ ] 覆盖率工具集成（Codecov）
- [ ] 自动化测试流程（每次 PR 触发）
- [ ] 覆盖率门禁（<90% 不允许合并）

---

### 9.3 监控和灰度

- [ ] Feature Flag 服务（Firebase Remote Config）
- [ ] 埋点系统（记录 UseCase 执行时间）
- [ ] 错误监控（Sentry / Firebase Crashlytics）
- [ ] 灰度发布渠道（TestFlight / Firebase App Distribution）

---

### 9.4 沟通工具

- [ ] 每日同步会议日历提醒
- [ ] 代码冲突预警机制（Git hooks）
- [ ] 文档共享（Notion / Confluence）
- [ ] 任务看板（Jira / Linear / GitHub Projects）

---

## 十、立即行动

### Day 0（今天）: 准备工作

#### 开发者 A
- [ ] 阅读完整重构计划文档
- [ ] 熟悉 Result<T> 设计（参考其他语言实现）
- [ ] 准备 UseCase 模板代码
- [ ] 配置开发环境

#### 开发者 B
- [ ] 阅读完整重构计划文档
- [ ] 调研 Feature Flag 方案
- [ ] 配置 CI/CD 环境
- [ ] 准备测试数据和测试服务器

#### 团队
- [ ] 召开启动会议（1 小时）
  - 对齐重构目标
  - 确认任务分工
  - 确定每日同步时间
  - 确定 Code Review 流程

---

### Day 1（明天）: 正式启动

**开发者 A**: 开始实现 Result<T>
**开发者 B**: 配置 CI/CD 和覆盖率门禁

---

## 十一、常见问题 FAQ

### Q1: 如果某个 UseCase 开发超时怎么办？

**A**: 每个 UseCase 预留 0.5 天缓冲。如果仍超时：
1. 评估是否可简化（降低复杂度）
2. 延后到 Deadline 后
3. 两人协作攻克（临时打破并行）

---

### Q2: 代码冲突如何处理？

**A**:
1. 预防为主：模块解耦，每日同步
2. 冲突发生时：两人当面或视频沟通解决（不要独自猜测）
3. 复杂冲突：回滚到最近的稳定版本，重新开发

---

### Q3: 测试覆盖率不达标怎么办？

**A**: CI/CD 强制门禁，不达标无法合并。建议：
1. 边开发边写测试（TDD）
2. 每天下午检查覆盖率
3. 不要等到最后一天才补测试

---

### Q4: Deadline 前发现严重 Bug 怎么办？

**A**:
1. 评估 Bug 影响范围
2. 如果是新 UseCase 引入：快速回滚到旧逻辑
3. 如果是旧代码 Bug：修复优先级高于重构
4. 调整计划：延后低优先级 UseCase

---

### Q5: 高风险任务（HandleNewMessage, MAM）为什么不在 Deadline 前做？

**A**:
1. 需要灰度发布（至少 1 周观察期）
2. 涉及数据完整性，风险极高
3. Deadline 压力下容易引入 Bug
4. 延后可以更从容地测试和监控

---

## 十二、总结

`★ Insight ─────────────────────────────────────`
**并行加速的关键**:
1. **模块解耦**: 会话、上传、队列三个模块互不依赖
2. **依赖优先**: Result<T> 先完成，后续可并行
3. **风险分离**: 高风险任务延后，Deadline 前只做低风险
4. **频繁集成**: 每天合并，避免冲突积累

**预期效果**:
- 3 周完成 42 人天工作量（≈ 单人 8 周）
- 按时交付产品功能（无体验下降）
- 技术债务偿还 ~70%（Deadline 后达到 ~90%）
- 开发效率提升 ~30%，Bug 率降低 ~40%
`─────────────────────────────────────────────────`

---

**文档版本**: v1.0
**创建时间**: 2025-12-23
**作者**: Claude Code
**相关文档**:
- `/Users/ange/.claude/plans/im-module-comprehensive-refactoring.md`（总体方案）
- `/Users/ange/.claude/plans/eager-wibbling-ladybug.md`（会话管理详细计划）
