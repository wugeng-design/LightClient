# 技术规格：MessagesDao 性能测试

## 测试环境

### 数据库配置
```dart
// 使用内存数据库避免磁盘 I/O 影响
database = AppDatabase.forTesting(NativeDatabase.memory());
messagesDao = MessagesDao(database);
```

### 测试数据规模
- 小规模: 100 条（基础功能验证）
- 中规模: 1000 条（性能基准测试）
- 大规模: 10000 条（压力测试、索引验证）

## 核心组件

### 1. 性能测量工具

#### PerformanceResult 类
```dart
class PerformanceResult {
  final String operation;
  final int durationMs;
  final int itemCount;
  double get avgTimePerItem => itemCount > 0 ? durationMs / itemCount : 0;
}
```

#### measureAndVerify 函数
```dart
Future<PerformanceResult> measureAndVerify({
  required String operation,
  required int expectedMaxMs,
  required Future<void> Function() execute,
  int itemCount = 1,
}) async {
  final stopwatch = Stopwatch()..start();
  await execute();
  stopwatch.stop();

  final result = PerformanceResult(
    operation: operation,
    durationMs: stopwatch.elapsedMilliseconds,
    itemCount: itemCount,
  );

  expect(result.durationMs, lessThanOrEqualTo(expectedMaxMs),
    reason: '$operation 耗时超标');

  return result;
}
```

### 2. 测试数据生成器

#### generateTestMessages
生成模拟真实对话的测试消息：
- 交替发送（模拟双方对话）
- 时间递增（从旧到新）
- 包含完整 stanzaId/stanzaIdBy

#### generateDuplicateMessages
生成重复消息用于测试去重：
- uniqueCount: 唯一消息数
- duplicatesPerMessage: 每条消息的重复数
- 相同 stanzaId，不同 message.id

#### generateMultiConversationMessages
生成多个会话的消息用于测试查询隔离

## 测试用例详解

### Test 1: 去重查询性能（最高优先级）

**目标**: 验证 Phase 1 核心优化

**准备**:
```dart
final messages = generateTestMessages(1000);
await messagesDao.insertBatch(messages);
```

**测试**:
```dart
await measureAndVerify(
  operation: '去重查询',
  expectedMaxMs: 5,
  execute: () async {
    await messagesDao.findDuplicatesByStanzaId(
      stanzaId: 'stanza_500',
      stanzaIdBy: 'server.example.com',
    );
  },
);
```

**验证点**:
- ✅ 查询耗时 <5ms
- ✅ idx_messages_conversation_stanza 索引生效
- ✅ 查询结果正确

### Test 3: 批量插入去重性能

**目标**: 验证去重逻辑不影响批量插入性能

**准备**:
```dart
// 100 条唯一 + 900 条重复 = 1000 条
final messages = generateDuplicateMessages(100, 9);
```

**测试**:
```dart
await measureAndVerify(
  operation: '批量插入（含去重）',
  expectedMaxMs: 800,
  itemCount: 1000,
  execute: () async {
    await messagesDao.insertBatch(messages);
  },
);
```

**验证点**:
- ✅ 耗时 <800ms
- ✅ 只保存 100 条（去重率 90%）
- ✅ 去重逻辑正确

### Test 6: 索引效果验证

**目标**: 验证 stanzaId 索引真正生效

**准备**:
```dart
final messages = generateTestMessages(10000);
await messagesDao.insertBatch(messages);
```

**测试**:
```dart
final stats = await measureMultiple(
  operation: 'stanzaId 查询',
  iterations: 10,
  execute: () async {
    await messagesDao.findDuplicatesByStanzaId(...);
  },
);
```

**验证点**:
- ✅ 平均耗时 <5ms
- ✅ P95 耗时 <8ms
- ✅ 索引生效（对比无索引 >20倍提升）

## 性能基准

| 操作 | 数据量 | 目标耗时 | Phase 1 改进前 | Phase 1 改进后 |
|------|--------|---------|---------------|---------------|
| 去重查询 | 1000条 | <5ms | ~100ms | <5ms ✅ |
| 批量插入 | 1000条 | <500ms | - | TBD |
| 批量插入+去重 | 1000条(100唯一) | <800ms | - | TBD |
| 会话查询 | 100条 | <20ms | - | TBD |
| 分页查询 | 50条/页 | <15ms | - | TBD |
| 索引验证 | 10000条 | 平均<5ms | - | TBD |

## 性能等级

| 等级 | 耗时 | 说明 |
|------|------|------|
| 🟢 优秀 | <5ms | 用户无感知 |
| 🟡 良好 | 5-20ms | 基本无感知 |
| 🟠 中等 | 20-50ms | 轻微延迟 |
| 🔴 差 | >50ms | 明显卡顿 |

## 实施要点

1. **测试隔离**: 每个测试独立 setUp/tearDown
2. **数据真实性**: 模拟真实对话场景
3. **性能稳定性**: 多次运行取平均值
4. **清晰输出**: 打印详细的性能指标
5. **验收标准**: 明确的性能目标阈值

## 参考代码

- 测试基础设施: `test/features/im_v2/data/persistence/persistence_queue_test.dart`
- 数据库 DAO: `lib/features/im_v2/data/database/daos/messages_dao.dart`
- MessageMapper: `lib/features/im_v2/data/mappers/message_mapper.dart`
