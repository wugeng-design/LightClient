# Change: IM 模块架构重构

> 范围: 纯前端
> 优先级: P0 (架构基础)
> 更新: 2025-12-23
> Deadline: 2025-01-15

## Why

系统性解决 IM 模块架构债务，提升稳定性和可维护性。

### 当前问题

| 问题 | 严重程度 | 影响 |
|------|---------|------|
| 业务规则分散 | 🔴 严重 | 难以定位和修改，易引入 Bug |
| Coordinator 膨胀 | 🔴 严重 | 单文件 >1000 行，难以测试 |
| 缺少统一错误处理 | 🔴 严重 | UI 难以统一展示错误 |
| UseCase 覆盖不全 | 🟡 中等 | 仅 18 个，缺少会话/同步/上传管理 |
| Provider 业务泄漏 | 🟡 中等 | Presentation 层承担 Domain 职责 |
| 测试覆盖不足 | 🔴 严重 | 回归 Bug 频繁，重构风险高 |

## What Changes (前端)

### 新增 32 个 UseCase

| 模块 | UseCase 数量 | 优先级 |
|------|-------------|--------|
| 会话管理 | 6 个 | P0 |
| 同步管理 | 8 个 | P0 |
| 媒体上传 | 6 个 | P0 |
| 连接管理 | 4 个 | P1 |
| 通知管理 | 4 个 | P1 |
| 用户信息 | 4 个 | P2 |

### 架构改进

- 引入 `Result<T>` 统一错误处理
- 拆分大型 Coordinator
- Provider 瘦身（业务逻辑迁移到 UseCase）
- 测试覆盖率 >90%

## 与其他 Changes 的关系

| Change | 关系 | 说明 |
|--------|------|------|
| `im-connectivity` | 基础 | 重构后的 UseCase 支撑连接稳定性 |
| `im-discovery` | 依赖 | 会话发现需要重构后的会话管理 UseCase |
| `im-community` | 依赖 | 社区功能需要重构后的群组管理 UseCase |
| `im-enhancement` | 依赖 | 媒体增强需要重构后的上传 UseCase |

## 实施计划

详见:
- `im-module-comprehensive-refactoring.md` - 完整方案
- `im-refactoring-parallel-plan.md` - 并行工作方案
- `im-refactoring-task-board.md` - 21 天任务看板

## Dependencies (后端/其他端)

无外部依赖，纯前端架构重构。

## Owner

- **负责人**: Daniel (前端)
