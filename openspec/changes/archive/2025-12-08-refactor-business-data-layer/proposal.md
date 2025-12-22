# Proposal: 业务模块数据层重构

## 概述

重构业务模块（Home/Workspace/Profile）的数据获取策略，从共享数据库缓存改为 API 驱动 + 页面栈传参模式。

## 背景

### 当前架构问题

1. **数据流复杂**: 业务模块通过 SharedDatabase 缓存数据，但实际策略是"进页面就请求 API"
2. **SharedDatabase 定位模糊**: 同时服务 IM 和业务模块，职责不清
3. **HttpClient 未使用**: 定义了但 DataSource 直接用 Dio
4. **缓存失效问题**: 页面刷新和数据刷新时机不一致

### 目标架构

```
业务模块（Home/Workspace/Profile）
├─ 数据策略: 进页面就请求 API
├─ 页面间传参: 上游有就用，没有就请求
├─ 无持久缓存: 页面栈 = 数据缓存栈
└─ HttpClient: 统一使用或移除

SharedDatabase
└─ 只服务 IM 模块 (UserProfiles/Classes/ClassMemberships)
```

## 变更内容

### 1. 页面数据架构重构 (T-001)

**改动**:
- 业务模块 Repository 改为直接调 API，不走数据库缓存
- 页面间通过参数传递数据对象
- SharedDatabase 相关代码移到 im_v2 内部或标记为 IM 专用

**数据流示例**:
```dart
// CourseListPage
initState → API 请求课程列表 → setState

// 点击课程
Navigator.push(CourseDetailPage(course: course))  // 直接传对象

// CourseDetailPage
// 如果传入了 course，直接用
// 如果只有 courseId，请求 API
```

### 2. HttpClient 使用规范 (T-008)

**检查项**:
- 确认 HttpClient 是否被使用
- 如果未使用，决定：统一使用 或 移除
- 统一 DataSource 的 HTTP 调用方式

### 3. 代码文件拆分

| 文件 | 当前行数 | 拆分方案 |
|------|---------|---------|
| `create_homework_page.dart` | 721 | 表单 + 预览 + 工具 |
| `homework_detail_page.dart` | 516 | 信息区 + 提交区 |
| `reset_password_page.dart` | 563 | 表单 + 验证码 |
| `app_localizations.dart` | 1794 | 按模块拆分 |

### 4. 小改动

- 重命名 `draft_service.dart` → `homework_draft_service.dart`
- 启用 `route_guards.dart` 权限控制（可选）

## 影响范围

### 涉及模块

| 模块 | 影响 |
|------|------|
| `shared/data/repositories/` | 移除数据库缓存逻辑 |
| `shared/data/database/` | 标记为 IM 专用 |
| `features/home/` | 调整数据获取方式 |
| `features/workspace/` | 调整数据获取方式 |
| `features/profile/` | 调整数据获取方式 |
| `core/http/` | 统一 HttpClient 使用 |

### 不涉及

- `features/im_v2/` - IM 模块保持现有架构
- `features/auth/` - 认证模块已是完整 Clean Architecture

## 风险评估

| 风险 | 级别 | 缓解措施 |
|------|------|---------|
| 页面间数据丢失 | 中 | 确保必要数据通过参数传递 |
| API 请求增加 | 低 | 可接受，数据更实时 |
| 重构范围大 | 中 | 分步骤实施，逐模块重构 |

## 验收标准

- [ ] 业务模块不再依赖 SharedDatabase 缓存
- [ ] 页面间数据通过参数传递
- [ ] HttpClient 使用方式统一
- [ ] 超大文件已拆分（<300行）
- [ ] 所有功能正常工作

## 时间估算

| 阶段 | 工作量 |
|------|--------|
| T-001 页面数据架构 | 1天 |
| T-008 HttpClient 检查 | 0.5h |
| T-002/003/004 文件拆分 | 0.5天 |
| T-005/006 小改动 | 2h |
| 测试验证 | 0.5天 |
| **总计** | **~2.5天** |

---

**创建时间**: 2025-12-06
**状态**: 待审批
