# Tasks: Add MessagesDao Performance Tests

## Phase 1: 测试框架搭建（1h）

- [ ] 创建测试文件 `messages_dao_performance_test.dart`
- [ ] 实现测试数据库环境（setUp/tearDown）
- [ ] 实现 `PerformanceResult` 结果类
- [ ] 实现 `measureAndVerify()` 性能测量函数
- [ ] 实现 `measureMultiple()` 批量测量函数
- [ ] 验证测试框架可正常运行

## Phase 2: 测试数据生成器（1h）

- [ ] 实现 `generateTestMessages()` - 基础消息生成
  - 参数：count, conversationJid, withStanzaId
  - 生成交替发送的对话消息
  - 时间递增（从旧到新）
- [ ] 实现 `generateDuplicateMessages()` - 重复消息生成
  - 参数：uniqueCount, duplicatesPerMessage
  - 用于测试去重逻辑
- [ ] 实现 `generateMultiConversationMessages()` - 多会话消息生成
  - 参数：conversationCount, messagesPerConversation
  - 用于测试会话查询
- [ ] 验证生成的测试数据符合预期格式

## Phase 3: 核心性能测试用例（2-3h）

### Test 1: 去重查询性能 ⭐⭐⭐（优先级最高）
- [ ] 准备：插入 1000 条消息
- [ ] 测试：查询重复消息（stanzaId + stanzaIdBy）
- [ ] 验证：耗时 <5ms（Phase 1 核心目标）
- [ ] 验证：查询结果正确

### Test 2: 批量插入性能
- [ ] 准备：生成 1000 条唯一消息
- [ ] 测试：批量插入 insertBatch()
- [ ] 验证：耗时 <500ms
- [ ] 验证：插入数量正确（1000条）

### Test 3: 批量插入去重性能 ⭐⭐
- [ ] 准备：生成 100 条唯一 + 900 条重复（共 1000 条）
- [ ] 测试：批量插入 insertBatch()
- [ ] 验证：耗时 <800ms
- [ ] 验证：只保存 100 条（去重率 90%）

### Test 4: 会话消息查询性能
- [ ] 准备：10 个会话，每个 100 条消息
- [ ] 测试：查询单个会话消息
- [ ] 验证：耗时 <20ms
- [ ] 验证：返回 100 条消息

### Test 5: 分页查询性能
- [ ] 准备：1000 条消息
- [ ] 测试：分页加载 5 次（每页 50 条）
- [ ] 验证：每页耗时 <15ms
- [ ] 验证：分页连续性正确

### Test 6: 索引效果验证 ⭐⭐
- [ ] 准备：10000 条消息（大数据量）
- [ ] 测试：多次查询取平均值（10 次）
- [ ] 验证：平均耗时 <5ms
- [ ] 验证：P95 耗时 <8ms

## Phase 4: 调试和优化（1-2h）

- [ ] 运行所有测试用例
- [ ] 修复失败的测试
- [ ] 调优性能目标（如需要）
- [ ] 确保测试稳定可重复

## Phase 5: 文档编写（30min）

- [ ] 创建 `docs/knowledge/modules/im/performance-testing/SPEC.md`
  - 完整测试规格说明
  - 测试数据准备方法
  - 性能测量工具使用
  - 6 个核心测试用例详解
- [ ] 创建 `docs/knowledge/modules/im/performance-testing/BENCHMARK.md`
  - 记录实际测试结果
  - 性能基准表格
  - 性能等级划分
- [ ] 更新主文档索引（如需要）

## Phase 6: CI 集成（可选，1h）

- [ ] 创建 GitHub Actions workflow
- [ ] 配置性能测试自动运行
- [ ] 设置性能阈值检查
- [ ] 验证 CI 运行正常

---

**总预估**: 4-6 小时（不含 CI 集成）
**核心路径**: Phase 1 → Phase 2 → Phase 3 (Test 1, 3, 6) → Phase 4 → Phase 5
**依赖**: Phase 1-6 MAM 去重优化已完成
