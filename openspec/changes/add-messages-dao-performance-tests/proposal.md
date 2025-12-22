# Proposal: Add MessagesDao Performance Tests

## Why

### Context
Phase 1-6 完成了 MAM 消息去重优化，引入了重大性能改进：
- Phase 1: 数据库层优化（stanzaId 索引）- 目标：去重查询从 ~100ms → <5ms
- Phase 2-4: 去重逻辑实现和优化
- Phase 5: 鲁棒性修复
- Phase 6: stanzaIdBy 字段（XEP-0359 规范）

### Problem
当前缺少性能测试验证：
1. ❌ 无法验证 Phase 1 优化目标（去重查询 <5ms）是否达成
2. ❌ 无法验证 stanzaId 索引是否真正生效
3. ❌ 缺少性能基准（benchmark），未来代码变更可能导致性能回归
4. ❌ 缺少批量操作、分页查询等关键场景的性能验证

### Impact
- **用户体验**: 无法保证消息加载、历史同步的流畅性
- **开发质量**: 缺少可量化的性能标准
- **风险**: 未来重构或优化可能破坏已有性能改进

## What Changes

### 新增内容

#### 1. 性能测试文件
**位置**: `arise_edx/test/features/im_v2/data/database/daos/messages_dao_performance_test.dart`

**包含**:
- 6 个核心性能测试用例
- 测试数据生成器（3种）
- 性能测量工具（PerformanceResult、measureAndVerify、measureMultiple）
- 性能基准和验收标准

#### 2. 测试参考文档
**位置**: `docs/knowledge/modules/im/performance-testing/`

**包含**:
- `SPEC.md` - 完整测试规格说明
- `BENCHMARK.md` - 性能基准记录（测试结果）

### 测试覆盖范围

| 测试用例 | 数据量 | 性能目标 | 优先级 | 验证内容 |
|---------|--------|---------|--------|----------|
| 去重查询 | 1000条 | <5ms | 🔥🔥🔥 | Phase 1 核心优化 |
| 批量插入+去重 | 1000条(100唯一) | <800ms | 🔥🔥 | 去重率 90% |
| 批量插入 | 1000条 | <500ms | 🔥🔥 | 吞吐量 |
| 会话消息查询 | 100条 | <20ms | 🔥 | 单会话查询 |
| 分页查询 | 50条/页 | <15ms | 🔥 | 历史分页加载 |
| 索引效果验证 | 10000条 | 平均<5ms | 🔥🔥 | 索引生效确认 |

## How to Validate

### 验收标准
- [ ] 所有 6 个核心测试用例通过
- [ ] 去重查询平均耗时 <5ms（Phase 1 目标）
- [ ] 批量插入去重率正确（90% 重复 → 只保存 10%）
- [ ] 索引效果明显（对比有/无索引性能差异 >20倍）
- [ ] 测试在 CI 中稳定运行（可选）

### 测试命令
```bash
# 运行所有性能测试
flutter test test/features/im_v2/data/database/daos/messages_dao_performance_test.dart --reporter expanded

# 运行单个测试
flutter test --name "去重查询"
```

### 预期输出
```
📊 去重查询 (stanzaId + stanzaIdBy): 4ms total, 4.00ms/item (1 items)
✅ 去重查询应在 5ms 内完成: PASSED

📊 批量插入（含去重）: 650ms total, 0.65ms/item (1000 items)
✅ 去重率: 90.0%
✅ 批量插入时去重不应显著影响性能: PASSED
```

## Impact Analysis

### Risks
- **低风险**: 仅添加测试代码，不影响生产代码

### Dependencies
- ✅ Phase 1-6 MAM 去重优化已完成
- ✅ stanzaId 索引已创建
- ✅ 测试基础设施已就绪（AppDatabase.forTesting）

### Effort Estimate
- **预估**: 4-6 小时
  - 测试框架搭建: 1h
  - 测试用例编写: 2-3h
  - 调试和优化: 1-2h
  - 文档编写: 30min

### Rollback Plan
- 直接删除测试文件即可回滚，无风险

---

**提交者**: Claude Code
**日期**: 2025-12-11
**相关**: Phase 1-6 MAM 去重优化 (commits: 09ee515..fd63a0b)
