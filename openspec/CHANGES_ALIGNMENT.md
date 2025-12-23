# Changes 结构对齐

> 日期: 2025-12-23
> 目标: 1/15 二期前端需求
> 范围: 纯前端
> 状态: ✅ 已完成

---

## Changes 清单 (15个)

### IM 架构基础 (1个) ⭐ 新增

| # | Change ID | 描述 | 优先级 | 文件 |
|---|-----------|------|--------|------|
| 0 | `im-refactoring` | IM 模块架构重构（32个UseCase） | **P0** | ✅ |

> `im-refactoring` 是架构基础，其他 IM Changes 依赖它提供的 UseCase

### IM 功能 (7个)

| # | Change ID | 描述 | 优先级 | 依赖 im-refactoring |
|---|-----------|------|--------|---------------------|
| 1 | `im-connectivity` | 移动端环境（保活→重连→MAM） | **P0** | 连接管理 UseCase |
| 2 | `im-discovery` | 会话发现（群邀请/班级群/roster） | **P0** | 会话管理 UseCase |
| 3 | `im-community` | 社区功能（群组+公告群） | **P0** | 群组管理 UseCase |
| 4 | `im-enhancement` | IM增强（选择器/显示/加密/撤回） | P1 | 媒体上传 UseCase |
| 5 | `push-notification` | 推送系统（APNs/FCM/极光） | **P0** | 通知管理 UseCase |
| 6 | `system-account` | 系统通知账号（平台消息/公众号） | P1 | - |
| 7 | `dev-tools` | 调试开发 + im-debugger Skill | P2 | - |

### 非 IM 相关 (7个)

| # | Change ID | 描述 | 优先级 | 文件 |
|---|-----------|------|--------|------|
| 8 | `resource-center` | 资料中心 | **P0** | ✅ |
| 9 | `analytics` | 数据看板 + 行为上报 | P1 | ✅ |
| 10 | `admin-features` | 管理员课表/反馈 | **P0** | ✅ |
| 11 | `course-calendar` | 课程日历 | P1 | ✅ |
| 12 | `splash-screen` | 宣传视频/开屏 | **P0** | ✅ |
| 13 | `release-testing` | 发布测试流程 | **P0** | ✅ |
| 14 | `app-lifecycle` | App生命周期/多环境 | P1 | ✅ |

---

## 按优先级汇总

| 优先级 | Changes | 数量 |
|--------|---------|------|
| **P0** | im-refactoring, im-connectivity, im-discovery, im-community, push-notification, resource-center, admin-features, splash-screen, release-testing | **9** |
| **P1** | im-enhancement, system-account, analytics, course-calendar, app-lifecycle | **5** |
| **P2** | dev-tools | **1** |

---

## 目录结构

```
openspec/changes/
├── im-refactoring/        # ⭐ IM 架构重构（基础）
├── im-connectivity/       # IM 移动端环境
├── im-discovery/          # IM 会话发现
├── im-community/          # IM 社区功能
├── im-enhancement/        # IM 功能增强
├── push-notification/     # 推送系统
├── system-account/        # 系统通知账号
├── dev-tools/             # 调试开发
├── resource-center/       # 资料中心
├── analytics/             # 数据看板
├── admin-features/        # 管理员功能
├── course-calendar/       # 课程日历
├── splash-screen/         # 宣传视频/开屏
├── release-testing/       # 发布测试
└── app-lifecycle/         # App 生命周期
```

---

## im-refactoring 与其他 Changes 关系

```
                    ┌─────────────────┐
                    │  im-refactoring │ ← 架构基础（32个UseCase）
                    │  P0 优先级最高   │
                    └────────┬────────┘
                             │
         ┌───────────────────┼───────────────────┐
         │                   │                   │
         ▼                   ▼                   ▼
┌─────────────────┐ ┌─────────────────┐ ┌─────────────────┐
│ im-connectivity │ │  im-discovery   │ │  im-community   │
│ 连接管理UseCase  │ │ 会话管理UseCase  │ │ 群组管理UseCase  │
└─────────────────┘ └─────────────────┘ └─────────────────┘
         │                   │                   │
         ▼                   ▼                   ▼
┌─────────────────┐ ┌─────────────────┐ ┌─────────────────┐
│ im-enhancement  │ │push-notification│ │   其他 Changes   │
│ 媒体上传UseCase  │ │ 通知管理UseCase  │ │                 │
└─────────────────┘ └─────────────────┘ └─────────────────┘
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

1. 确认优先级排序
2. 评估工作量
3. 制定开发计划
4. 跟踪后端依赖状态
