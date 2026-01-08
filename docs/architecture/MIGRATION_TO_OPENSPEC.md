# 架构文档迁移到 OpenSpec 计划

> **日期**: 2026-01-08
> **目标**: 将 docs/architecture/ 下的文档整合到 openspec/changes/im-unified-architecture/
> **原则**: OpenSpec 作为单一真实来源 (Single Source of Truth)

---

## 问题诊断

### 当前状况
- **docs/architecture/**: 29个架构文档，16,243行
- **openspec/changes/im-unified-architecture/**:
  - `design.md` (109KB) - 完整设计文档
  - `proposal.md` (14.7KB) - 变更提案
  - `tasks.md` (16KB) - 任务追踪

### 核心问题
❌ **文档分散**: 架构文档分散在两个位置
❌ **重复内容**: design.md 和 docs/architecture/ 有大量重叠
❌ **同步困难**: Phase R27 等新改进只在 docs/architecture/，未同步到 OpenSpec
❌ **违反原则**: OpenSpec 应是唯一真实来源，但被忽略了

---

## 迁移策略

### 1. 补充到 design.md 的内容

#### 1.1 Phase R27: ImModuleManager 完全自包含 + 响应式架构

**来源文档**:
- `im_v2_phase_r27_summary.md` (613 行)
- `im_v2_architecture_improvement_proposal.md` (446 行)
- `im_v2_phase_r27_验证结果.md` (391 行)

**补充位置**: `design.md § 2.2` (Lifecycle Layer)

**关键内容**:
```markdown
## 2.2.X Phase R27: 架构根本性改进 (2026-01-08)

### 问题诊断

**问题 1: ImModuleManager 无法完全管理组件**
- Phase R26 妥协方案：数据库由 Provider 管理
- 违反"自包含"原则

**问题 2: UI 层赶着底层走（依赖倒置）**
- 错误流程：AuthNotifier → ImSession.initialize() → ConnectionNotifier.connect()
- 正确流程：AuthNotifier 更新状态 → ImModuleManager 监听状态 → 自主初始化

### 解决方案: 方案 C (混合方案)

1. **ImModuleManager 完全自管理数据库**
   - ImModuleManager 创建并拥有数据库
   - UI 层从 ImModuleManager 获取数据库
   - shutdown() 可以关闭数据库

2. **响应式架构**
   - ImModuleManager 监听 Auth 状态自动初始化
   - Auth 层只负责认证，不命令 IM
   - UI 层监听 IM 状态被动响应

### 实施修改

#### 修改 1: DatabaseDependencies 结构
```dart
class DatabaseDependencies {
  final dynamic database;  // Phase R27: ImModuleManager 拥有并管理
  final PersistenceQueue persistenceQueue;
  final Future<void> Function() closeDatabase;
}
```

#### 修改 2: ImModuleManager 暴露 database getter
```dart
class ImModuleManager {
  dynamic get database => _dependencies?.database;
}
```

#### 修改 3: Provider 工厂统一模式 (R27.1)
```dart
// 统一模式：13个 DAO Provider
@riverpod
ConversationsDao conversationsDao(ConversationsDaoRef ref) {
  final database = ref.watch(imModuleManagerProvider).database;
  if (database == null) throw StateError('IM database not initialized');
  return database.conversationsDao;
}
```

### 验证结果

✅ **六大验证点全部通过**:
1. ✅ 数据库由 ImModuleManager 管理
2. ✅ 监听 Auth 状态
3. ✅ DAO Provider 统一模式
4. ✅ 无重复初始化
5. ✅ Provider 工厂无异常
6. ✅ 编译 0 错误

### 依赖方向图 (最终版本)
```
┌────────────────────────────────────────────────────────────┐
│                     Presentation Layer                      │
│  ┌───────────────┐  ┌────────────────┐  ┌──────────────┐  │
│  │ AuthNotifier  │  │ ConnectionNotifier│  │ ConversationProviders │  │
│  │ (登录/登出)   │  │ (监听 IM 状态)  │  │ (使用 DAO)   │  │
│  └───────┬───────┘  └────────┬───────┘  └──────┬───────┘  │
│          │                   │                   │           │
│          │ 更新              │ 监听              │ 获取      │
│          │ AuthState         │ ImState           │ Database  │
│          ▼                   ▼                   ▼           │
└──────────┼───────────────────┼───────────────────┼───────────┘
           │                   │                   │
┌──────────┼───────────────────┼───────────────────┼───────────┐
│          │                   │                   │           │
│  ┌───────▼──────┐   ┌────────▼──────────┐  ┌────▼──────┐  │
│  │ authProvider │   │ imModuleManagerProvider │  │ DAOs     │  │
│  └──────────────┘   └────────┬──────────┘  └───────────┘  │
│                              │                              │
│                    监听      │ 自主初始化                   │
│                    AuthState │                              │
│                              ▼                              │
│                    ┌─────────────────┐                     │
│                    │ ImModuleManager │                     │
│                    │  (完全自包含)   │                     │
│                    ├─────────────────┤                     │
│                    │ - 拥有 Database │                     │
│                    │ - 拥有 XmppConn │                     │
│                    │ - 拥有所有组件   │                     │
│                    └─────────────────┘                     │
│                       Data/Lifecycle Layer                  │
└────────────────────────────────────────────────────────────┘
```
```

---

#### 1.2 Provider 工厂重构 (Phase R27.1)

**来源文档**:
- `provider_factory_refactor_summary.md` (367 行)
- `provider_factory_refactor_plan.md` (376 行)

**补充位置**: `design.md § 5` (Presentation Layer)

**关键内容**:
- 13个 DAO Provider 的统一模式
- 减少代码重复
- 错误处理统一

---

#### 1.3 其他值得保留的架构决策

**来源**: `ADR-003-manager-layer-design.md` (170 行)

**补充位置**: `design.md § 3` (Data Layer - Manager)

**关键内容**: 引入 Manager 层的决策背景和权衡

---

### 2. 整合到 tasks.md 的内容

**来源**: `docs/KNOWN-ISSUES.md` (新创建)

**操作**:
1. 将 KNOWN-ISSUES.md 的 P0-P3 任务追加到 tasks.md
2. 保持 tasks.md 的 Phase 1-4 状态不变
3. 新增 "Phase 5: 技术债务清理" 章节

**新增内容结构**:
```markdown
## Phase 5: 技术债务清理和优化 (后续迭代)

### 5.1 高优先级 (P0)
- [ ] P0-1: 清理废弃代码 (ReceiveCoordinator, ProcessorRegistry)
- [ ] P0-2: 合并重复的重试逻辑
- [ ] P0-3: 整理目录结构

### 5.2 高优先级 (P1)
- [ ] P1-1: 实现 LocalNotificationService
- [ ] P1-2: 替换 IM Token 临时方案
- [ ] P1-3: 实现群组 API 数据源
- [ ] P1-4: 更新生产配置
- [ ] P1-5: FCM/APNs 集成

### 5.3 中优先级 (P2)
- [ ] P2-1: 清理代码警告 (35个 warnings)
- [ ] P2-2: 统一消息会话更新逻辑
- [ ] P2-3: 优化超大文件
- [ ] P2-4: 启用角色变更系统消息

### 5.4 低优先级 (P3)
- [ ] P3-1: 完善测试覆盖率
- [ ] P3-2: 性能优化
- [ ] P3-3: 文档完善
```

---

### 3. 删除的冗余文档清单

#### 3.1 立即删除（内容已整合）

**Checklist 文档** (已删除):
- ✅ im_v2_architecture_checklist.md
- ✅ im_v2_checklist_core.md
- ✅ im_v2_checklist_data.md
- ✅ im_v2_checklist_domain.md
- ✅ im_v2_checklist_presentation.md

**临时分析报告** (已删除):
- ✅ im_v2_phase_r27_验证报告.md
- ✅ im_v2_phase_r27_补充修复.md
- ✅ im_v2_code_cleanup_report.md
- ✅ im_v2_action_criticality.md
- ✅ im_v2_incomplete_implementation_report.md (转换为 KNOWN-ISSUES.md)

**Phase 总结文档** (待删除 - 内容应补充到 design.md):
- ⏳ im_v2_phase_r27_summary.md → 补充到 design.md 后删除
- ⏳ im_v2_phase_r26_summary.md → 补充到 design.md 后删除
- ⏳ im_v2_phase_r24_final.md → 补充到 design.md 后删除
- ⏳ im_v2_architecture_improvement_proposal.md → 补充到 design.md 后删除
- ⏳ im_v2_phase_r27_验证结果.md → 补充到 design.md 后删除

**技术方案文档** (待删除 - 内容已在 design.md):
- ⏳ im_v2_explicit_initialization.md
- ⏳ im_v2_eager_initialization_plan.md
- ⏳ im_v2_graceful_shutdown.md
- ⏳ im_v2_database_unification_plan.md
- ⏳ provider_factory_refactor_plan.md
- ⏳ provider_factory_refactor_summary.md
- ⏳ im_v2_conversation_update_management.md

**流程图文档** (待删除 - 内容已在 design.md):
- ⏳ im_v2_call_flow.md
- ⏳ im_v2_text_message_flow.md

**深度分析文档** (待删除 - 分析结论已融入 design.md):
- ⏳ im_v2_initialization_analysis.md
- ⏳ im_v2_component_access_analysis.md
- ⏳ im_v2_bottom_layer_dependency_analysis.md
- ⏳ im_v2_drift_watch_analysis.md
- ⏳ im_v2_upload_layer_analysis.md

**其他文档** (待删除):
- ⏳ im_authentication_mechanism.md → 内容在 design.md
- ⏳ im_v2_media_optimistic_send.md → 内容在 design.md
- ⏳ ARCHITECTURE-IMPROVEMENTS.md → 对标分析，内容在 design.md
- ⏳ CONVERSATIONS-VS-ARISEEDX-MAPPING.md → 对标分析，内容在 design.md

#### 3.2 保留的快速参考文档 (最小集合)

**核心架构**:
- ✅ **IM-V2-TARGET-ARCHITECTURE.md** (504 行)
  - 原因：快速架构参考，面向新开发者
  - 用途：5分钟了解分层设计、Manager 层职责、whixp 功能边界
  - 与 design.md 关系：简化版，快速参考

- ✅ **im_v2_directory_structure.md** (640 行)
  - 原因：完整目录结构说明
  - 用途：快速定位文件
  - 与 design.md 关系：补充实用信息

- ✅ **ADR-003-manager-layer-design.md** (170 行)
  - 原因：正式的架构决策记录 (ADR 格式)
  - 用途：理解为什么引入 Manager 层
  - 与 design.md 关系：决策背景，补充到 design.md 后可保留作为 ADR

**实用工具**:
- ✅ **im_v2_checklist_quick_reference.md** (381 行)
  - 原因：快速检查清单，实用性强
  - 用途：代码审查、自查
  - 与 design.md 关系：实用工具，不重复

**临时文档**:
- ✅ **CLEANUP_LOG.md** (新建)
  - 原因：记录本次清理过程
  - 用途：追溯清理历史

- ✅ **IM_V2_REFACTOR_STATUS_REPORT.md** (新建)
  - 原因：重构状态摸底报告
  - 用途：快速了解完成度和待办事项
  - 处理：可以移到 openspec/ 作为 status report

---

## 迁移执行计划

### Step 1: 补充 Phase R27 到 design.md ⏳

**操作**:
1. 在 `design.md § 2.2` 补充 "Phase R27: 架构根本性改进"
2. 包含：问题诊断、解决方案、实施修改、验证结果、依赖方向图

**预计耗时**: 30 分钟

---

### Step 2: 补充 Provider 工厂重构到 design.md ⏳

**操作**:
1. 在 `design.md § 5` 补充 "Provider 工厂统一模式 (R27.1)"
2. 包含：统一模式、错误处理、13个 DAO Provider

**预计耗时**: 15 分钟

---

### Step 3: 补充 ADR-003 到 design.md ⏳

**操作**:
1. 在 `design.md § 3` 补充 "Manager 层设计决策 (ADR-003)"
2. 包含：决策背景、权衡点、三个演进阶段

**预计耗时**: 15 分钟

---

### Step 4: 整合 KNOWN-ISSUES 到 tasks.md ⏳

**操作**:
1. 读取 `docs/KNOWN-ISSUES.md`
2. 在 `tasks.md` 追加 "Phase 5: 技术债务清理和优化"
3. 包含：P0-P3 任务列表

**预计耗时**: 20 分钟

---

### Step 5: 删除冗余文档 ⏳

**操作**:
1. 删除 3.1 中列出的所有文档 (22个)
2. 保留 3.2 中列出的文档 (5个)
3. 移动 IM_V2_REFACTOR_STATUS_REPORT.md 到 openspec/

**预计耗时**: 10 分钟

---

### Step 6: 清理空目录和临时文件 ⏳

**操作**:
1. 删除 docs/architecture/CORE-ARCHITECTURE, TECHNICAL-SPECIFICATIONS, REFERENCE 空目录
2. 删除 docs/KNOWN-ISSUES.md (内容已在 tasks.md)

**预计耗时**: 5 分钟

---

## 预期结果

### 文档结构 (After)

```
arise_edx-refactor/
├── openspec/
│   └── changes/
│       └── im-unified-architecture/
│           ├── proposal.md          (14.7KB, 不变)
│           ├── design.md            (109KB → ~120KB, 补充 Phase R27等)
│           └── tasks.md             (16KB → ~20KB, 补充 Phase 5)
│
└── docs/
    └── architecture/
        ├── IM-V2-TARGET-ARCHITECTURE.md    (504行, 快速参考)
        ├── im_v2_directory_structure.md    (640行, 目录结构)
        ├── ADR-003-manager-layer-design.md (170行, ADR)
        ├── im_v2_checklist_quick_reference.md (381行, 实用工具)
        ├── CLEANUP_LOG.md                  (新建, 清理记录)
        └── MIGRATION_TO_OPENSPEC.md        (本文档)
```

### 文档统计

| 项目 | Before | After | 变化 |
|------|--------|-------|------|
| **docs/architecture/** | 29个文档, 16,243行 | 6个文档, ~2,700行 | -23个, -13,500行 |
| **openspec/design.md** | 109KB | ~120KB | +11KB (Phase R27等) |
| **openspec/tasks.md** | 16KB | ~20KB | +4KB (Phase 5) |

### 预期收益

✅ **单一真实来源**: OpenSpec 成为唯一权威文档
✅ **文档同步**: Phase R27 等改进正式记录到 OpenSpec
✅ **减少冗余**: 删除 23 个冗余文档，节省 83% 文档体积
✅ **快速参考**: 保留 5 个精简文档用于日常开发
✅ **遵循规范**: 符合 OpenSpec 工作流

---

**编制日期**: 2026-01-08
**编制人**: Claude Code
**状态**: 待执行
