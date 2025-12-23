# 团队并行开发计划

> 日期: 2025-12-23
> Deadline: 2025-01-15 (21 个工作日)
> 团队规模: 3-4 人
> 目标: 整合架构重构与新功能开发

---

## 一、重叠分析

### 1.1 im-refactoring 的 32 个 UseCase 与现有 Changes 的关系

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                       im-refactoring (32 UseCase)                          │
├─────────────────┬─────────────────┬─────────────────┬─────────────────────┤
│   会话管理 (6)   │   同步管理 (8)   │   媒体上传 (6)   │  连接/通知/队列 (12) │
└────────┬────────┴────────┬────────┴────────┬────────┴──────────┬──────────┘
         │                 │                 │                   │
         ▼                 ▼                 ▼                   ▼
┌─────────────────┐ ┌─────────────────┐ ┌─────────────────┐ ┌─────────────────┐
│  im-community   │ │  im-discovery   │ │  im-enhancement │ │  im-connectivity│
│  im-discovery   │ │  im-connectivity│ │                 │ │push-notification│
└─────────────────┘ └─────────────────┘ └─────────────────┘ └─────────────────┘
```

### 1.2 详细重叠矩阵

| UseCase 模块 | 数量 | 关联 Change | 重叠度 | 建议 |
|-------------|------|-------------|--------|------|
| **会话管理** | 6 | im-community, im-discovery | 🔴 高 | 先重构，再做功能 |
| **同步管理** | 8 | im-connectivity (MAM), im-discovery | 🔴 高 | MAM UseCase 是 connectivity 的基础 |
| **媒体上传** | 6 | im-enhancement (图片/视频) | 🟡 中 | 可并行，重构提供更好基础 |
| **连接管理** | 4 | im-connectivity | 🔴 高 | 直接包含在 connectivity 中 |
| **通知管理** | 4 | push-notification | 🔴 高 | 直接包含在 push 中 |
| **消息队列** | 4 | im-connectivity (重发) | 🟡 中 | 属于 connectivity 的子功能 |

### 1.3 结论

**高重叠 (无法独立):**
- `im-connectivity` = 重构的「连接管理 + 同步管理 + 消息队列」UseCase
- `push-notification` = 重构的「通知管理」UseCase
- `im-community` / `im-discovery` 依赖重构的「会话管理」UseCase

**低重叠 (可独立):**
- `resource-center` - 完全独立，无 IM 依赖
- `admin-features` - 完全独立
- `splash-screen` - 完全独立
- `analytics` - 完全独立
- `dev-tools` - 独立

---

## 二、任务合并建议

### 2.1 合并后的任务结构

原来 15 个 Changes → 合并为 **4 个开发轨道**

```
┌────────────────────────────────────────────────────────────────────────────┐
│                            开发轨道 (Tracks)                                │
├────────────────────┬────────────────────┬──────────────────┬──────────────────┤
│    Track A: 架构    │   Track B: 非IM    │   Track C: IM    │   Track D: 推送   │
│    (im-refactoring)│   (独立功能)        │   (IM功能)       │   (推送系统)      │
├────────────────────┼────────────────────┼──────────────────┼──────────────────┤
│ - Result<T>        │ - resource-center  │ - im-community   │ - push-notification│
│ - 会话管理 UseCase  │ - admin-features   │ - im-discovery   │                  │
│ - 同步管理 UseCase  │ - splash-screen    │ - im-enhancement │                  │
│ - 媒体上传 UseCase  │ - analytics        │ - system-account │                  │
│ - 连接管理 UseCase  │ - course-calendar  │   (特殊IM账号)   │                  │
│ - 通知管理 UseCase  │ - release-testing  │                  │                  │
│ - 消息队列 UseCase  │ - app-lifecycle    │                  │                  │
│ - im-lifecycle     │   (业务生命周期)    │                  │                  │
│   (IM生命周期)      │                    │                  │                  │
├────────────────────┼────────────────────┼──────────────────┼──────────────────┤
│   🔴 高优先级       │   🔴 高优先级       │  🟡 依赖A        │   🟡 依赖A        │
│   1人全职          │   1-2人            │  1人            │   可兼顾          │
└────────────────────┴────────────────────┴──────────────────┴──────────────────┘
```

### 2.2 合并理由

| 原 Change | 归入 | 理由 |
|-----------|------|------|
| im-refactoring | Track A | 架构基础 |
| im-connectivity | Track A | 实质是「连接管理 + 同步管理」UseCase |
| im-lifecycle | Track A | IM 生命周期管理，im-connectivity 的依赖 |
| push-notification | Track D | 推送系统 |
| im-community | Track C | 依赖会话管理 UseCase |
| im-discovery | Track C | 依赖同步管理 UseCase |
| im-enhancement | Track C | 依赖媒体上传 UseCase |
| system-account | Track C | 特殊IM账号(传输助手/公众号) |
| resource-center | Track B | 独立 |
| admin-features | Track B | 独立 |
| splash-screen | Track B | 独立 |
| release-testing | Track B | 独立 |
| analytics | Track B | 独立 |
| course-calendar | Track B | 独立 |
| app-lifecycle | Track B | 业务生命周期（已拆分出 IM 部分） |
| dev-tools | Track A | 调试工具 |

---

## 三、人员分配建议 (3-4 人)

### 3.1 角色分配

| 角色 | 负责 | 技能要求 | 工作量 |
|------|------|---------|--------|
| **架构师** | Track A (架构重构) | 深入理解 IM 模块 | 100% 全职 |
| **功能开发 1** | Track B (非IM功能) | UI + API 对接 | 100% 全职 |
| **功能开发 2** | Track B + Track C | UI + IM 理解 | 80% + 20% |
| **推送专家** (可选) | Track D | 推送 SDK 经验 | 按需投入 |

> **注意**: system-account (特殊IM账号) 属于 Track C，由功能开发 2 负责

### 3.2 3人团队方案

```
┌─────────────┬─────────────────────────────────────────────────────────────┐
│   成员       │   Week 1-2    │   Week 3-4    │   Week 5 (buffer)         │
├─────────────┼───────────────┼───────────────┼───────────────────────────┤
│ 成员 A      │ Track A:      │ Track A:      │ Track A:                  │
│ (架构)      │ 基础设施      │ 会话管理UseCase│ 连接管理UseCase           │
│             │ Result<T>     │ 媒体上传UseCase│ 集成测试                  │
├─────────────┼───────────────┼───────────────┼───────────────────────────┤
│ 成员 B      │ Track B:      │ Track B:      │ Track B:                  │
│ (功能)      │ resource-center│ admin-features│ 收尾+测试                 │
│             │ splash-screen │ analytics     │                           │
├─────────────┼───────────────┼───────────────┼───────────────────────────┤
│ 成员 C      │ Track B:      │ Track C:      │ Track C + D:              │
│ (功能+IM)   │ course-calendar│ im-community │ im-discovery              │
│             │ app-lifecycle │ im-enhancement│ push-notification         │
└─────────────┴───────────────┴───────────────┴───────────────────────────┘
```

### 3.3 4人团队方案

```
┌─────────────┬─────────────────────────────────────────────────────────────┐
│   成员       │   Week 1-2    │   Week 3-4    │   Week 5 (buffer)         │
├─────────────┼───────────────┼───────────────┼───────────────────────────┤
│ 成员 A      │ Track A:      │ Track A:      │ Track A:                  │
│ (架构)      │ 基础设施      │ 会话/同步UseCase│ 连接管理UseCase           │
├─────────────┼───────────────┼───────────────┼───────────────────────────┤
│ 成员 B      │ Track A:      │ Track A:      │ Track A:                  │
│ (架构协助)  │ 测试模板      │ 媒体上传UseCase│ 消息队列UseCase           │
├─────────────┼───────────────┼───────────────┼───────────────────────────┤
│ 成员 C      │ Track B:      │ Track B+C:    │ Track C:                  │
│ (功能)      │ resource-center│ im-community │ im-discovery              │
│             │ splash-screen │              │                           │
├─────────────┼───────────────┼───────────────┼───────────────────────────┤
│ 成员 D      │ Track B:      │ Track B+D:    │ Track D:                  │
│ (功能+通知) │ admin-features│ push-notification│ system-account          │
│             │ analytics     │              │                           │
└─────────────┴───────────────┴───────────────┴───────────────────────────┘
```

---

## 四、21 天时间线

### 4.1 里程碑

| 日期 | 里程碑 | 交付物 | 验收标准 |
|------|--------|--------|---------|
| Day 5 | M1: 基础设施完成 | Result<T>, UseCase 模板, CI/CD | 测试通过 |
| Day 10 | M2: 独立功能完成 | resource-center, splash-screen | 可演示 |
| Day 15 | M3: 核心功能完成 | 会话管理 UseCase, im-community | 功能可用 |
| Day 21 | M4: 全部交付 | 所有 P0 Changes | 测试通过 |

### 4.2 详细时间线

```
Week 1 (Day 1-5): 基础设施 + 独立功能启动
├── Track A: Result<T>, UseCase 模板, CI/CD 配置
├── Track B: resource-center Phase 1-2, splash-screen
└── 里程碑 M1

Week 2 (Day 6-10): UseCase 开发 + 功能继续
├── Track A: 会话管理 UseCase (Pin/Unpin/Mute/MarkAsRead/Delete)
├── Track B: resource-center Phase 3-4, admin-features
├── Track C: im-community Phase 1 (社区列表)
└── 里程碑 M2

Week 3 (Day 11-15): 核心功能 + IM 功能
├── Track A: 媒体上传 UseCase, 同步管理 UseCase (部分)
├── Track B: analytics, course-calendar
├── Track C: im-community Phase 2-3, im-enhancement Phase 1-2
├── Track D: push-notification Phase 1-2
└── 里程碑 M3

Week 4 (Day 16-21): 收尾 + 测试 + Buffer
├── Track A: 连接管理 UseCase, 通知管理 UseCase
├── Track C: im-discovery, im-enhancement 收尾
├── Track D: push-notification Phase 3-4
├── 全部 Track: 集成测试, Bug 修复
└── 里程碑 M4
```

---

## 五、优先级调整

### 5.1 Deadline 前必须完成 (P0)

| Track | 任务 | 工作量 | 负责 |
|-------|------|--------|------|
| A | Result<T> + UseCase 模板 | 2 天 | 架构师 |
| A | 会话管理 UseCase (5个简单) | 3 天 | 架构师 |
| A | 媒体上传 UseCase (Validate, Upload) | 3 天 | 架构师 |
| B | resource-center | 5 天 | 功能开发 |
| B | splash-screen | 2 天 | 功能开发 |
| B | admin-features | 3 天 | 功能开发 |
| C | im-community Phase 1-2 | 4 天 | 功能+IM |
| D | push-notification Phase 1-2 | 3 天 | 功能+通知 |

### 5.2 Deadline 后继续 (P1/P2)

| Track | 任务 | 说明 |
|-------|------|------|
| A | `HandleNewMessageInConversationUseCase` | 高风险，需灰度 |
| A | MAM 同步 UseCase (8个) | 复杂，需充分测试 |
| A | 消息队列 UseCase (4个) | 依赖连接管理 |
| C | im-discovery 完整实现 | 依赖同步管理 UseCase |
| C | im-enhancement Phase 3-4 | 加密/撤回，后端依赖 |
| D | system-account | 后端依赖 |

### 5.3 调整后的 P0 清单

原 P0 Changes (9个) → 调整后 P0 任务:

| 原 Change | 调整 | 理由 |
|-----------|------|------|
| im-refactoring | **保留 P0** | 架构基础 |
| im-connectivity | **降为 P1** | 大部分是 UseCase 重构，复杂度高 |
| im-discovery | **降为 P1** | 依赖同步管理 UseCase |
| im-community | **保留 P0** | 用户可见功能 |
| push-notification | **保留 P0** | 核心功能 |
| resource-center | **保留 P0** | 用户可见功能 |
| admin-features | **保留 P0** | 用户可见功能 |
| splash-screen | **保留 P0** | 上线必需 |
| release-testing | **保留 P0** | 发布流程 |

---

## 六、风险与缓解

### 6.1 风险矩阵

| 风险 | 概率 | 影响 | 缓解措施 |
|------|------|------|---------|
| 架构重构阻塞功能开发 | 高 | 高 | Track B 完全独立，不受影响 |
| 后端 API 延迟 | 高 | 中 | 使用 Mock 数据先开发 UI |
| 团队并行协调困难 | 中 | 中 | 每日站会 + 明确接口 |
| 重构引入新 Bug | 中 | 高 | 单元测试 >90% + 灰度发布 |
| Deadline 前完不成 | 中 | 高 | Buffer 周 + 优先级裁剪 |

### 6.2 备选方案 (如果资源不足)

**方案 A: 最小交付 (2人)**
- 放弃 Track A 重构
- 仅完成 Track B (非IM功能)
- IM 功能维持现状

**方案 B: 重点交付 (3人)**
- Track A 简化为仅 Result<T> + 5个会话管理 UseCase
- Track B 全部完成
- Track C 仅 im-community Phase 1-2
- Track D 仅 push-notification Phase 1-2

---

## 七、与 im-refactoring 的关系明确

### 7.1 重构任务分阶段

| 阶段 | 任务 | 时间 | 归属 |
|------|------|------|------|
| Deadline 前 | Result<T>, 会话管理简单 UseCase, 媒体上传核心 | 10 天 | 本次迭代 |
| Deadline 后 Phase 1 | HandleNewMessage, 同步管理 UseCase | 2 周 | 后续迭代 |
| Deadline 后 Phase 2 | MAM 拆分, Coordinator 瘦身 | 3 周 | 后续迭代 |
| Deadline 后 Phase 3 | 连接管理, 通知管理, 消息队列 | 2 周 | 后续迭代 |

### 7.2 im-connectivity 实质是重构任务

`im-connectivity` 的 8 个 Phase 与 im-refactoring 的对应:

| im-connectivity Phase | im-refactoring UseCase | 建议 |
|----------------------|----------------------|------|
| Phase 1: 网络与前后台 | HandleAppLifecycleUseCase | Deadline 后 |
| Phase 2: 保活机制 | 属于 whixp 层 | 独立处理 |
| Phase 3: 断线重连 | ReconnectUseCase, HandleConnectionLostUseCase | Deadline 后 |
| Phase 4: 消息防丢失 | EnqueuePendingSendMessageUseCase | Deadline 后 |
| Phase 5: 消息重发 | RetryPendingSendMessagesUseCase | Deadline 后 |
| Phase 6: 消息去重 | 已有逻辑 | 已实现 |
| Phase 7: MAM 消息补齐 | TriggerMamGapDetectionUseCase | Deadline 后 |

**结论**: `im-connectivity` 大部分任务应合并到 im-refactoring 的 Deadline 后阶段。

---

## 八、执行检查清单

### Day 1 启动会
- [ ] 确认团队人数 (3 or 4)
- [ ] 分配 Track 负责人
- [ ] 确认后端 API 时间线
- [ ] 建立每日站会机制

### Week 1 结束
- [ ] M1: Result<T> 完成
- [ ] M1: CI/CD 测试覆盖率门禁就绪
- [ ] Track B: resource-center Phase 1-2 完成

### Week 2 结束
- [ ] M2: 会话管理 UseCase 完成
- [ ] Track B: resource-center 完成
- [ ] Track C: im-community Phase 1 完成

### Week 3 结束
- [ ] M3: 媒体上传 UseCase 核心完成
- [ ] Track B: admin-features 完成
- [ ] Track C: im-community Phase 2-3 完成
- [ ] Track D: push-notification Phase 1-2 完成

### Deadline (Day 21)
- [ ] M4: 所有 P0 任务完成
- [ ] 集成测试通过
- [ ] 发布准备就绪

---

## 九、总结

### 核心决策

1. **合并而非分离**: im-connectivity + push-notification 本质是 im-refactoring 的 UseCase
2. **分轨道并行**: 4 个 Track 可以独立开发，减少阻塞
3. **分阶段交付**: Deadline 前完成低风险任务，高风险任务 Deadline 后做
4. **架构优先**: Track A 是其他 Track 的基础，但 Track B 可完全独立

### 资源建议

| 团队规模 | 建议 |
|---------|------|
| 3 人 | 采用 3.2 方案，成员 A 专注架构 |
| 4 人 | 采用 3.3 方案，2 人架构 + 2 人功能 |

### 后续迭代规划

Deadline 后 9 周继续完成:
- im-refactoring Phase 2-6 (高风险重构)
- im-connectivity 完整实现
- im-enhancement 加密/撤回
- system-account 完整实现

---

**文档版本**: v1.0
**创建时间**: 2025-12-23
**作者**: Claude Code
