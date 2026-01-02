# IM 对比分析与重构文档

> arise_edx 与 Conversations 的对比分析，以及 IM 重构方案

**最后更新**: 2026-01-02 | **状态**: 审计通过，待执行

---

## 快速入口

| 文档 | 说明 | 优先级 |
|------|------|--------|
| [AUDIT_REPORT.md](./AUDIT_REPORT.md) | **审计报告** - 文档质量评估和执行建议 | 必读 |
| [v2/05_GAP_ANALYSIS_ROADMAP.md](./v2/05_GAP_ANALYSIS_ROADMAP.md) | **差距路线图** - P0-P3 优先级排序 | 必读 |
| [../knowledge/modules/im/](../knowledge/modules/im/) | **IM 知识库** - 架构和约定 | 参考 |

---

## 主要文档 (V2 - 推荐)

V2 分析基于源码审计，比 V1 更准确。

| 文档 | 说明 |
|------|------|
| [v2/INDEX.md](./v2/INDEX.md) | V2 文档索引 |
| [v2/04_ARISE_EDX_AUDIT.md](./v2/04_ARISE_EDX_AUDIT.md) | arise_edx 能力审计 (175项) |
| [v2/05_GAP_ANALYSIS_ROADMAP.md](./v2/05_GAP_ANALYSIS_ROADMAP.md) | 差距分析路线图 |
| [v2/06_V1_V2_CONSOLIDATION.md](./v2/06_V1_V2_CONSOLIDATION.md) | V1/V2 对比校验 |

---

## 概览文档

| 文档 | 说明 |
|------|------|
| [GAP_ANALYSIS_OVERVIEW.md](./GAP_ANALYSIS_OVERVIEW.md) | 功能差距总览 |
| [IMPROVEMENT_RECOMMENDATIONS.md](./IMPROVEMENT_RECOMMENDATIONS.md) | 30 项改进建议 |
| [MODULE_MAPPING.md](./MODULE_MAPPING.md) | 模块映射对照表 |

---

## 归档文档 (V1)

V1 分析已被 V2 取代，保留供历史参考。

```
archive/v1_blocks/
├── 00_analysis_checklist.md     # 进度清单
├── 01-14_*.md                   # 协议层分析 (14 个)
└── 20-22_*.md                   # 数据层分析 (3 个)
```

---

## 相关文档

### OpenSpec 重构提案

| 文档 | 说明 |
|------|------|
| [/openspec/changes/refactor-im-messaging/OVERVIEW.md](/openspec/changes/refactor-im-messaging/OVERVIEW.md) | 重构总览 |
| [/openspec/changes/refactor-im-messaging/proposal.md](/openspec/changes/refactor-im-messaging/proposal.md) | 变更提案 |
| [/openspec/changes/refactor-im-messaging/tasks.md](/openspec/changes/refactor-im-messaging/tasks.md) | 任务拆分 |

### IM 知识库

| 文档 | 说明 |
|------|------|
| [../knowledge/modules/im/IM_ARCHITECTURE.md](../knowledge/modules/im/IM_ARCHITECTURE.md) | IM 架构设计 |
| [../knowledge/modules/im/JID_CONVENTION.md](../knowledge/modules/im/JID_CONVENTION.md) | JID 命名规范 |
| [../knowledge/modules/im/INITIALIZATION_ANALYSIS.md](../knowledge/modules/im/INITIALIZATION_ANALYSIS.md) | 初始化流程分析 |

---

## 文档结构

```
docs/compared/
├── INDEX.md                      # 本文件（入口）
├── AUDIT_REPORT.md               # 审计报告 ⭐
├── v2/                           # V2 分析（主要参考）
│   ├── INDEX.md
│   ├── 04_ARISE_EDX_AUDIT.md     # 能力审计
│   ├── 05_GAP_ANALYSIS_ROADMAP.md # 差距路线图 ⭐
│   └── 06_V1_V2_CONSOLIDATION.md # V1/V2 对比
├── GAP_ANALYSIS_OVERVIEW.md      # 差距总览
├── IMPROVEMENT_RECOMMENDATIONS.md # 改进建议
├── MODULE_MAPPING.md             # 模块映射
└── archive/v1_blocks/            # V1 分析（已归档）
    └── (18 个历史文档)

openspec/changes/refactor-im-messaging/
├── OVERVIEW.md                   # 重构总览 ⭐
├── proposal.md                   # 变更提案
├── design.md                     # 详细设计
├── tasks.md                      # 任务拆分
└── specs/                        # 功能规格 (7 个)
```

---

**导航**: [审计报告](./AUDIT_REPORT.md) | [V2 分析](./v2/INDEX.md) | [重构总览](/openspec/changes/refactor-im-messaging/OVERVIEW.md)
