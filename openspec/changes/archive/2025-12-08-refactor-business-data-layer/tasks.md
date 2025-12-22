# Tasks: 业务模块数据层重构

> 关联提案: [proposal.md](./proposal.md)
> 创建时间: 2025-12-06

---

## 任务清单

### T-001: 页面数据架构重构 + HttpClient 统一

**优先级**: P0 (核心)
**预估**: 1天

#### 子任务

- [ ] **T-001.1**: 检查 HttpClient 使用情况
  - 确认 `core/http/http_client.dart` 是否被引用
  - 统计 DataSource 中 Dio 直接使用的位置
  - 决策：统一使用 HttpClient 或移除

- [ ] **T-001.2**: 梳理 SharedDatabase 依赖
  - 列出业务模块对 SharedDatabase 的依赖
  - 标记哪些是 IM 专用，哪些是业务模块用

- [ ] **T-001.3**: 重构 Home 模块数据流
  - `HomeRepository` 改为直接调 API
  - 移除数据库缓存逻辑
  - 页面传参模式改造

- [ ] **T-001.4**: 重构 Workspace 模块数据流
  - 同上

- [ ] **T-001.5**: 重构 Profile 模块数据流
  - 同上

- [ ] **T-001.6**: 清理 SharedDatabase
  - 移动到 im_v2 内部或添加 "IM 专用" 注释
  - 更新相关文档

---

### T-002: 拆分 create_homework_page.dart

**优先级**: P1
**预估**: 2h
**当前行数**: 721

#### 拆分方案

```
create_homework_page.dart (721行)
├─ create_homework_page.dart (~200行) - 主页面骨架
├─ widgets/
│   ├─ homework_form_section.dart (~200行) - 表单部分
│   ├─ homework_preview_section.dart (~150行) - 预览部分
│   └─ homework_toolbar.dart (~100行) - 工具栏
└─ utils/
    └─ homework_form_utils.dart (~70行) - 表单工具函数
```

#### 子任务

- [ ] 提取表单组件到 `homework_form_section.dart`
- [ ] 提取预览组件到 `homework_preview_section.dart`
- [ ] 提取工具栏到 `homework_toolbar.dart`
- [ ] 提取工具函数到 `homework_form_utils.dart`
- [ ] 验证功能正常

---

### T-003: 拆分 homework_detail_page.dart

**优先级**: P1
**预估**: 1.5h
**当前行数**: 516

#### 拆分方案

```
homework_detail_page.dart (516行)
├─ homework_detail_page.dart (~150行) - 主页面
└─ widgets/
    ├─ homework_info_section.dart (~180行) - 作业信息区
    └─ homework_submission_section.dart (~180行) - 提交区
```

#### 子任务

- [ ] 提取信息区组件
- [ ] 提取提交区组件
- [ ] 验证功能正常

---

### T-004: 拆分 reset_password_page.dart

**优先级**: P1
**预估**: 1.5h
**当前行数**: 563

#### 拆分方案

```
reset_password_page.dart (563行)
├─ reset_password_page.dart (~150行) - 主页面
└─ widgets/
    ├─ password_form_widget.dart (~200行) - 密码表单
    └─ verification_code_widget.dart (~200行) - 验证码组件
```

#### 子任务

- [ ] 提取密码表单组件
- [ ] 提取验证码组件
- [ ] 验证功能正常

---

### T-005: 重命名 draft_service.dart

**优先级**: P2
**预估**: 10min

#### 任务

- [ ] 重命名 `shared/services/draft_service.dart` → `homework_draft_service.dart`
- [ ] 更新所有引用

---

### T-006: 拆分 app_localizations.dart

**优先级**: P2
**预估**: 2h
**当前行数**: 1794

#### 拆分方案

```
core/i18n/
├─ app_localizations.dart (~200行) - 入口 + 基础
├─ l10n/
│   ├─ auth_localizations.dart - 认证相关
│   ├─ home_localizations.dart - 首页相关
│   ├─ workspace_localizations.dart - 工作台相关
│   ├─ profile_localizations.dart - 个人中心相关
│   ├─ im_localizations.dart - IM 相关
│   └─ common_localizations.dart - 通用词汇
```

#### 子任务

- [ ] 分析现有 key 归属模块
- [ ] 按模块拆分文件
- [ ] 保持向后兼容（统一入口）
- [ ] 验证所有翻译正常

---

### T-007: 修复小节详情页 title 显示错误

**优先级**: P1
**预估**: 30min

#### 问题描述

从首页点击进入小节详情页时，AppBar title 显示"首页"而非正确的小节标题。刷新后显示正常。

#### 原因分析

可能是路由参数传递或页面初始化时机问题，title 在首次渲染时取了错误的值。

#### 子任务

- [ ] 定位 title 数据来源（路由参数 vs Provider vs 页面状态）
- [ ] 检查 `lesson_detail_page.dart` 初始化逻辑
- [ ] 修复首次加载时 title 显示
- [ ] 验证：首页 → 小节详情，title 正确显示

---

### T-009: 启用 route_guards.dart (可选)

**优先级**: P3
**预估**: 1h

#### 任务

- [ ] 评估 `route_guards.dart` 当前状态
- [ ] 决定是否启用权限控制
- [ ] 如启用，配置相关路由

---

## 执行顺序建议

1. **第一步**: T-001 (核心架构调整)
2. **第二步**: T-002/003/004/007 (文件拆分 + Bug修复，可并行)
3. **第三步**: T-005/006 (小改动)
4. **可选**: T-009

---

## 进度追踪

| 任务 | 状态 | 开始时间 | 完成时间 |
|------|------|----------|----------|
| T-001 | pending | - | - |
| T-002 | pending | - | - |
| T-003 | pending | - | - |
| T-004 | pending | - | - |
| T-005 | pending | - | - |
| T-006 | pending | - | - |
| T-007 | pending | - | - |
| T-009 | pending | - | - |

---

**最后更新**: 2025-12-06
