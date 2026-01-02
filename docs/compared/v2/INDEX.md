# V2 对比分析索引

> 深度分析 arise_edx + whixp 与 Conversations 的实现差距

**最后更新**: 2026-01-01 | **分析状态**: Phase A+B+C 完成

---

## 分析目标

不是简单打分，而是为代码优化提供依据：
- 建立完整 IM 能力基准
- 深入剖析 Conversations 设计决策
- 审计 arise_edx 核心流程
- 识别差距并给出优先级

---

## 文档清单

| # | 文档 | 内容 | 状态 |
|---|------|------|------|
| 00 | [IM_CAPABILITY_BASELINE](./00_IM_CAPABILITY_BASELINE.md) | 175 项能力矩阵，15 维度 | ✅ |
| 01 | [CONVERSATIONS_ARCHITECTURE](./01_CONVERSATIONS_ARCHITECTURE.md) | 36 Manager 模式深度分析 | ✅ |
| 02 | [CONVERSATIONS_CORE_FLOWS](./02_CONVERSATIONS_CORE_FLOWS.md) | 消息发送/接收/MAM 流程 | ✅ |
| 03 | [CONVERSATIONS_DESIGN_DECISIONS](./03_CONVERSATIONS_DESIGN_DECISIONS.md) | 8 大设计决策总结 | ✅ |
| 04 | [ARISE_EDX_AUDIT](./04_ARISE_EDX_AUDIT.md) | arise_edx 核心流程审计 | ✅ |
| 05 | [GAP_ANALYSIS_ROADMAP](./05_GAP_ANALYSIS_ROADMAP.md) | 差距分析与改进路线图 | ✅ |
| 06 | [V1_V2_CONSOLIDATION](./06_V1_V2_CONSOLIDATION.md) | V1 与 V2 分析汇总校验 | ✅ |

---

## 关键发现

### arise_edx 优势

| 特性 | 说明 |
|------|------|
| MessageJourney | 发送链路完整追踪，优于 Conversations |
| 分段同步 | 7天分段，长时间离线友好 |
| 断点续传 | ConversationSyncMeta 记录进度 |
| SM 持久化 | Hive 存储优于内存队列 |
| Circuit Breaker | Gap Detection 防雪崩 |
| Metrics 埋点 | 内置性能监控能力 |

### 待改进项（V1+V2 汇总校验后）

| 优先级 | 问题 | 位置 | 工作量 |
|--------|------|------|--------|
| **P0** | 消息引用跳转不工作 | `chat_detail_page.dart` | ~3h |
| **P0** | 转发消息不更新会话 | `send_coordinator.dart` | ~1h |
| **P0** | 缺少 originId 去重层 | `messages_dao.dart` | ~2h |
| **P1** | Carbons 启用检测 | `data_sync_coordinator.dart` | ~0.5d |
| **P1** | 连接状态 UI 同步延迟 | `connection_provider.dart` | ~2h |
| **P2** | MUC Gap Detection 不支持 | `mam_sync_manager.dart` | ~4h |

> ⚠️ 注意：V1 列出的 "Gap Detection 缺失" 经 V2 审计确认**已实现**，从 P0 移除

---

## 审计评分

| 领域 | 评分 | 说明 |
|------|------|------|
| 消息发送 | **A** | 乐观更新、状态机、重发完整 |
| 消息接收 | **B+** | 去重缺少一层 |
| MAM 同步 | **A+** | 分段同步、断点续传优于 Conversations |
| SM 队列 | **A** | whixp 持久化实现完整 |
| Gap Detection | **B+** | 单聊完整，群聊受限 |

---

## 使用指南

### 查找特定功能实现

1. 查 `00_IM_CAPABILITY_BASELINE.md` 了解功能定义
2. 查 `01_CONVERSATIONS_ARCHITECTURE.md` 找 Conversations 实现位置
3. 查 `04_ARISE_EDX_AUDIT.md` 找 arise_edx 实现位置

### 理解设计决策

1. 查 `03_CONVERSATIONS_DESIGN_DECISIONS.md` 了解 Conversations 的权衡
2. 对照 `04_ARISE_EDX_AUDIT.md` 验证 arise_edx 是否一致

### 规划改进工作

1. 查 `04_ARISE_EDX_AUDIT.md` 的"待改进项"
2. 按优先级规划开发任务

---

## 分析进度

```
Phase A - Conversations 深度分析
├── A1: IM 能力基准 ✅
├── A2: 架构分析 ✅
├── A3: 核心流程 ✅
└── A4: 设计决策 ✅

Phase B - arise_edx 审计
├── B1: 消息发送 ✅
├── B2: 消息接收 ✅
├── B3: MAM/SM ✅
└── B4: 审计报告 ✅

Phase C - 差距分析与改进路线图
├── C1: 能力差距总览 ✅
├── C2: 详细差距清单 ✅
├── C3: Sprint 路线图 ✅
└── C4: 风险评估 ✅

Phase D - V1+V2 汇总校验
├── D1: 差异识别 ✅ (Gap Detection 已实现)
├── D2: 优先级修正 ✅ (引用跳转 → P0)
├── D3: 优势确认 ✅ (6 项独有优势)
└── D4: 最终建议 ✅
```

---

**导航**: [返回 compared/](../) | [旧版分析](../blocks/)
