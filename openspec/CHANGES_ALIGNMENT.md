# Changes 结构对齐

> 日期: 2025-12-23
> 目标: 1/15 二期前端需求
> 范围: 纯前端
> 状态: ✅ 已完成
> 并行策略: 见 `TEAM_PLAN.md`

---

## 开发轨道 (4 Tracks)

| Track | 名称 | Changes | 负责 |
|-------|------|---------|------|
| **A** | 架构重构 | im-refactoring, im-lifecycle, dev-tools | 架构师 (1人全职) |
| **B** | 非IM功能 | resource-center, admin-features, splash-screen, analytics, course-calendar, release-testing, app-lifecycle (业务) | 功能开发 (1-2人) |
| **C** | IM功能 | im-community, im-discovery, im-enhancement, system-account (特殊IM账号) | 功能+IM (1人) |
| **D** | 推送系统 | push-notification | 可兼顾 |

> **注意**: im-connectivity 的大部分任务已合并到 Track A (im-refactoring)

---

## Changes 清单 (16个)

### IM 架构基础 (2个) ⭐ Track A

| # | Change ID | 描述 | 优先级 | Track | Deadline 前 |
|---|-----------|------|--------|-------|-------------|
| 0 | `im-refactoring` | IM 模块架构重构（32个UseCase） | **P0** | A | Result<T> + 11个核心UseCase |
| 0.1 | `im-lifecycle` | IM 生命周期（前后台/网络/登录登出） | **P0** | A | Phase 1-3 |

> `im-refactoring` 是架构基础，其他 IM Changes 依赖它提供的 UseCase

### IM 功能 (7个) - Track C/D

| # | Change ID | 描述 | 优先级 | Track | Deadline 前 |
|---|-----------|------|--------|-------|-------------|
| 1 | `im-connectivity` | 移动端环境（保活→重连→MAM） | P1⬇️ | A | 合并到 im-refactoring |
| 2 | `im-discovery` | 会话发现（群邀请/班级群/roster） | P1⬇️ | C | Phase 1-2 |
| 3 | `im-community` | 社区功能（群组+公告群） | **P0** | C | Phase 1-3 |
| 4 | `im-enhancement` | IM增强（选择器/显示/加密/撤回） | P1 | C | Phase 1-2 |
| 5 | `push-notification` | 推送系统（APNs/FCM/极光） | **P0** | D | Phase 1-3 |
| 6 | `system-account` | 特殊IM账号（传输助手/公众号） | P1 | C | Deadline 后 |
| 7 | `dev-tools` | 调试开发 + im-debugger Skill | P2 | A | Deadline 后 |

### 非 IM 相关 (7个) - Track B (独立)

| # | Change ID | 描述 | 优先级 | Track | Deadline 前 |
|---|-----------|------|--------|-------|-------------|
| 8 | `resource-center` | 资料中心 | **P0** | B | ✅ 完整 |
| 9 | `analytics` | 数据看板 + 行为上报 | P1 | B | Phase 1-2 |
| 10 | `admin-features` | 管理员课表/反馈 | **P0** | B | ✅ 完整 |
| 11 | `course-calendar` | 课程日历 | P1 | B | ✅ 完整 |
| 12 | `splash-screen` | 宣传视频/开屏 | **P0** | B | ✅ 完整 |
| 13 | `release-testing` | 发布测试流程 | **P0** | B | ✅ 完整 |
| 14 | `app-lifecycle` | App生命周期/多环境 | P1 | B | Phase 1-2 |

---

## 按优先级汇总 (调整后)

| 优先级 | Changes | 数量 | 说明 |
|--------|---------|------|------|
| **P0** | im-refactoring, im-lifecycle, im-community, push-notification, resource-center, admin-features, splash-screen, release-testing | **8** | Deadline 前完成 |
| **P1** | im-connectivity⬇️, im-discovery⬇️, im-enhancement, system-account, analytics, course-calendar, app-lifecycle | **7** | 部分完成 |
| **P2** | dev-tools | **1** | Deadline 后 |

> ⬇️ 表示从 P0 降级: `im-connectivity` 和 `im-discovery` 的复杂度高，大部分任务合并到 im-refactoring 的 Deadline 后阶段

---

## 目录结构

```
openspec/changes/
├── im-refactoring/        # ⭐ IM 架构重构（基础）
├── im-lifecycle/          # ⭐ IM 生命周期管理
├── im-connectivity/       # IM 移动端环境
├── im-discovery/          # IM 会话发现
├── im-community/          # IM 社区功能
├── im-enhancement/        # IM 功能增强
├── push-notification/     # 推送系统
├── system-account/        # 特殊 IM 账号
├── dev-tools/             # 调试开发
├── resource-center/       # 资料中心
├── analytics/             # 数据看板
├── admin-features/        # 管理员功能
├── course-calendar/       # 课程日历
├── splash-screen/         # 宣传视频/开屏
├── release-testing/       # 发布测试
└── app-lifecycle/         # App 业务生命周期
```

---

## Track A 架构层与其他 Changes 关系

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                           Track A: 架构层                                    │
├─────────────────────────────────────┬───────────────────────────────────────┤
│         im-refactoring              │           im-lifecycle                 │
│  32个UseCase | 架构基础              │  前后台/网络/登录登出                   │
├─────────────────────────────────────┼───────────────────────────────────────┤
│  Deadline 前: Result<T> + 11个核心   │  Deadline 前: Phase 1-3               │
│  Deadline 后: 剩余21个UseCase        │  im-connectivity 的依赖               │
└──────────────────┬──────────────────┴───────────────────┬───────────────────┘
                   │                                      │
                   └──────────────────┬───────────────────┘
                                      │
         ┌────────────────────────────┼────────────────────────────┐
         │                            │                            │
         ▼                            ▼                            ▼
┌─────────────────────┐   ┌─────────────────────┐   ┌─────────────────────┐
│    Track C: IM功能   │   │  Track D: 推送系统   │   │  Track B: 独立功能   │
├─────────────────────┤   ├─────────────────────┤   ├─────────────────────┤
│ • im-community      │   │ • push-notification │   │ • resource-center   │
│ • im-discovery      │   │                     │   │ • admin-features    │
│ • im-enhancement    │   │                     │   │ • splash-screen     │
│ • system-account    │   │                     │   │ • analytics         │
│   (特殊IM账号)       │   │                     │   │ • app-lifecycle     │
│                     │   │ 依赖: 通知管理UseCase│   │   (业务生命周期)     │
│ 依赖: 会话/同步/媒体  │   │                     │   │ • 等7个独立Changes   │
│ UseCase             │   │                     │   │ ✅ 无依赖，可并行    │
└─────────────────────┘   └─────────────────────┘   └─────────────────────┘

※ im-connectivity 已合并到 Track A (im-refactoring + im-lifecycle)
```

---

## 已归档的旧 Changes

移至 `openspec/archive/deprecated-changes/`:
- im-infrastructure (合并到 im-connectivity)
- system-notification-infra (拆分到 push-notification + system-account)
- im-notification (合并到其他)
- presence-online-status (合并到 im-enhancement)
- add-server-side-message-deletion
- chat-navigation-stack
- ios-review-checklist

---

## 每个 Change 包含文件

```
<change-id>/
├── proposal.md    # 变更提案（Why/What/Dependencies）
└── tasks.md       # 任务清单（分 Phase，含测试）
```

---

## 下一步

1. ✅ 优先级排序 - 已完成
2. ✅ 评估工作量 - 见 TEAM_PLAN.md
3. ✅ 制定开发计划 - 见 TEAM_PLAN.md
4. 🔄 确认团队人数 (3 or 4)
5. 🔄 分配 Track 负责人
6. 🔄 确认后端 API 时间线
7. 🔄 建立每日站会机制

详细计划见: `openspec/TEAM_PLAN.md`
