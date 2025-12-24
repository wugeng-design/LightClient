# Change: 统一数据加载状态处理

> 范围: 纯前端
> 优先级: P1 (用户体验)
> 更新: 2025-12-24
> 状态: draft

## Why

当前应用中数据加载相关页面存在状态处理不统一的问题，导致：
- 用户体验不一致
- 错误信息暴露技术细节（安全风险）
- 代码重复，维护成本高

### 当前问题

| 问题 | 严重程度 | 影响范围 |
|------|---------|---------|
| 错误信息暴露技术细节 | 🔴 严重 | 5+ 页面，线上用户可见 |
| `_extractErrorMessage` 重复实现 | 🟡 中等 | 3+ 页面 |
| 未使用统一状态组件 | 🟡 中等 | 大部分页面 |
| IM 模块硬编码中文 | 🟡 中等 | IM 所有页面 |
| 部分页面无重试机制 | 🟡 中等 | 4+ 页面 |

### 已有组件

| 组件 | 位置 | 功能 | 状态 |
|------|------|------|------|
| `LoadingWidget` | `shared/widgets/common/` | 加载中 | ✅ 可用 |
| `AppErrorWidget` | `shared/widgets/common/` | 错误+重试 | ✅ 已改造 |
| `EmptyWidget` | `shared/widgets/common/` | 空状态 | ✅ 可用 |

### 需要处理的页面

#### 整页加载（全屏 Loading/Error/Empty）

| 页面 | Loading | Error | Empty | Retry | 现状 |
|------|---------|-------|-------|-------|------|
| `home_page.dart` | ✅ | ✅ | ✅ | ✅ | 自己实现 |
| `homework_list_page.dart` | ✅ | ✅ | ✅ | ✅ | 自己实现 |
| `course_detail_page.dart` | ✅ | ✅ | ✅ | ✅ | 自己实现 |
| `lesson_detail_page.dart` | ✅ | ✅ | ❌ | ✅ | 无空状态 |
| `agreement_page.dart` | ✅ | ✅ | ❌ | ✅ | ✅ 已改造 |
| `conversation_list_page.dart` | ✅ | ⚠️ | ✅ | ❌ | 暴露错误 |
| `contact_list_page.dart` | ✅ | ⚠️ | ✅ | ❌ | 无重试 |
| `group_members_page.dart` | ✅ | ⚠️ | ✅ | ❌ | 错误处理不完善 |
| `device_management_page.dart` | ✅ | ✅ | ✅ | ✅ | 较完整 |
| `media_list_page.dart` | ✅ | ⚠️ | ✅ | ❌ | 错误处理不完善 |

#### 局部加载（面板、弹窗）

| 组件 | Loading | Error | Empty | 现状 |
|------|---------|-------|-------|------|
| `course_selector_panel.dart` | ✅ | ❌ | ✅ | 无错误处理 |
| `class_selector_panel.dart` | ✅ | ❌ | ✅ | 无错误处理 |
| `forward_message_sheet.dart` | ✅ | ⚠️ | ✅ | 简单处理 |

## What Changes

### Phase 1: 基础设施（P0）

1. **创建统一错误处理工具**
   - `lib/core/utils/error_utils.dart`
   - Release 模式隐藏技术细节
   - 支持业务错误消息提取

2. **改造 IM 模块状态组件**
   - `conversation_list_states.dart` 国际化
   - 隐藏技术错误信息
   - 统一使用 `l10n`

### Phase 2: 页面改造（P1）

1. **全局页面**
   - 使用统一 `AppErrorWidget`
   - 移除重复的 `_extractErrorMessage`
   - 确保所有页面有重试机制

2. **IM 页面**
   - 使用统一组件或继承组件
   - 添加重试机制
   - 国际化

### Phase 3: 高级功能（P2）

1. **创建 AsyncValueBuilder**
   - 简化 Riverpod AsyncValue 处理
   - 统一 loading/error/data 渲染

## 与其他 Changes 的关系

| Change | 关系 | 说明 |
|--------|------|------|
| `im-refactoring` | 协同 | 重构时采用统一状态组件 |

## 实施计划

详见 `tasks.md`

## Dependencies

无外部依赖，纯前端优化。

## Owner

- **负责人**: Daniel (前端)
