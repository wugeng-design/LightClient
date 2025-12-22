# IM Capability - Performance Testing

## ADDED Requirements

### Requirement: MessagesDao 性能测试

系统 SHALL 为 MessagesDao 提供全面的性能测试，以验证 Phase 1-6 MAM 去重优化效果。测试 MUST 包含去重查询、批量插入、会话查询、分页查询和索引验证等核心场景。

#### Scenario: 验证去重查询性能

**Given** 数据库中有 1000 条消息，包含完整的 stanzaId 和 stanzaIdBy

**When** 查询重复消息 `findDuplicatesByStanzaId(stanzaId: 'stanza_500', stanzaIdBy: 'server.example.com')`

**Then**:
- 查询耗时 <5ms
- 返回正确的重复消息（如果存在）
- idx_messages_conversation_stanza 索引生效

#### Scenario: 验证批量插入去重性能

**Given** 准备 1000 条消息，其中 100 条唯一，900 条重复（相同 stanzaId）

**When** 调用 `insertBatch()` 批量插入

**Then**:
- 插入耗时 <800ms
- 数据库中只保存 100 条唯一消息
- 去重率达到 90%

#### Scenario: 验证索引效果

**Given** 数据库中有 10000 条消息（大数据量）

**When** 执行 10 次去重查询，取平均值

**Then**:
- 平均查询耗时 <5ms
- P95 查询耗时 <8ms
- 性能稳定，无明显波动

### Requirement: 性能测量工具

系统 SHALL 提供标准化的性能测量工具和结果类。工具 MUST 包含 PerformanceResult 类、measureAndVerify() 函数和 measureMultiple() 函数，用于测量数据库操作性能并自动验证是否达标。

#### Scenario: 测量单次操作性能

**Given** 需要测量一个数据库操作的性能

**When** 使用 `measureAndVerify()` 包装操作

**Then**:
- 返回 PerformanceResult 对象
- 自动验证耗时是否超过目标
- 打印性能日志

#### Scenario: 测量多次操作统计

**Given** 需要测量操作的平均性能和百分位数

**When** 使用 `measureMultiple()` 执行多次操作

**Then**:
- 返回 PerformanceStats 对象
- 包含平均值、最小值、最大值、P50/P95/P99
- 打印统计报告

### Requirement: 测试数据生成器

系统 SHALL 提供多种测试数据生成器以模拟真实场景。生成器 MUST 包含 generateTestMessages()、generateDuplicateMessages() 和 generateMultiConversationMessages()，用于生成符合真实对话特征的测试数据。

#### Scenario: 生成基础测试消息

**Given** 需要生成 1000 条测试消息

**When** 调用 `generateTestMessages(1000, conversationJid: 'alice@example.com')`

**Then**:
- 返回 1000 条 ImMessage
- 消息交替发送（模拟对话）
- 时间戳递增（从旧到新）
- 每条消息包含 stanzaId 和 stanzaIdBy

#### Scenario: 生成重复消息测试去重

**Given** 需要测试去重逻辑

**When** 调用 `generateDuplicateMessages(100, 9)`

**Then**:
- 返回 1000 条消息（100 唯一 + 900 重复）
- 每条唯一消息有 9 个重复
- 重复消息的 stanzaId 相同，message.id 不同

### Requirement: 性能基准文档

系统 SHALL 记录性能测试结果并建立可量化的性能标准。文档 MUST 包含所有测试用例的实际结果、Phase 1 改进前后对比以及性能等级划分。

#### Scenario: 记录测试结果

**Given** 所有性能测试已运行完成

**When** 生成性能基准报告

**Then**:
- 表格记录每个测试用例的实际耗时
- 标注是否达到性能目标
- 对比 Phase 1 改进前后差异（如适用）

---

**Delta类型**: ADDED
**影响范围**: 测试代码（无生产代码变更）
**依赖**: Phase 1-6 MAM 去重优化
