# IM V2 模块

> Phase 11 - 商用级即时通讯模块

## 文档索引

### 活跃文档 (Phase 11)

| 文档 | 说明 |
|------|------|
| [IM_DEVELOPMENT_GUIDE.md](./IM_DEVELOPMENT_GUIDE.md) | **开发指南** ⭐ 必读 - 流程、质量规则、技术约束 |
| [design/IM_FEATURE_CHECKLIST.md](./design/IM_FEATURE_CHECKLIST.md) | **功能清单** - 260+ 商用级功能，优先级 P0-P5 |
| [design/IM_UI_DESIGN.md](./design/IM_UI_DESIGN.md) | **UI设计** - 页面架构、组件、主题、i18n |
| [design/PHASE_11_DUAL_TRACK_PLAN.md](./design/PHASE_11_DUAL_TRACK_PLAN.md) | **双轨实施计划** - UI轨道 + Repo轨道并行开发 |
| [design/PHASE_11_IMPLEMENTATION_PLAN_V2.md](./design/PHASE_11_IMPLEMENTATION_PLAN_V2.md) | **实施方案** - UseCase + Repository 架构 |
| [design/ARISEEDX_CHAT_PERMISSION_RULES.md](./design/ARISEEDX_CHAT_PERMISSION_RULES.md) | **权限规则** - 学生/教师/管理员角色权限 |

### 项目管理

| 文档 | 说明 |
|------|------|
| [TECH_DEBT.md](./TECH_DEBT.md) | 技术债务跟踪 |

## 快速概览

### Phase 11 目标

- **P0 功能**: ~57 个 MVP 核心功能
- **6 个核心页面**: 会话列表、聊天详情、联系人、群详情、设置、Debug
- **双轨并行**: UI(Mock) + Repository(Real) 独立开发后集成

### 开发策略

```
UI 轨道 (假数据)              Repository 轨道 (真数据)
─────────────────            ─────────────────────
Sprint UI-1~5                Sprint R-1~5
       ↓                            ↓
       └──────── 集成 ────────────┘
```

### 代码位置

```
arise_edx/lib/features/im_v2/
├── core/           # 基础设施 (Config, Metrics)
├── domain/         # 业务层 (Entities, Events)
├── data/           # 数据层 (Pipeline, Database, Parsers)
└── presentation/   # 展示层 (Providers, Pages, Widgets)
```

### 当前状态

- **Phase 0-10**: 已完成 (6100+ 行, 501 测试)
- **Phase 11**: 进行中 - UI + Repository 双轨开发

## 归档文档

历史设计文档和分析已归档至 `archive/` 目录：
- 旧版实施计划
- 架构分析文档
- 重构记录

---

**最后更新**: 2025-11-21
