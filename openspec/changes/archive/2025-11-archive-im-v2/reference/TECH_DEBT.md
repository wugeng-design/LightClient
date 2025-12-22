# IM v2 技术债务跟踪

> 记录开发过程中产生的技术债务，便于后续优化和完善

---

## 状态说明

- 🟢 **Low**: 优化项，不影响功能
- 🟡 **Medium**: 影响用户体验，需要在后续版本修复
- 🔴 **High**: 影响核心功能，需要尽快修复

---

## 债务发现

**检查时间**: 2025-11-18
**检查范围**: Phase 0-5 (commit `2201dd0`)
**检查方法**:
- 代码扫描 (TODO/FIXME/XXX/HACK)
- 测试覆盖率分析
- 代码复杂度检查

---

## 当前债务清单

### 代码债务

#### 1. 消息回复原文获取 🟢 Low (设计决策)

**位置**: `lib/features/im_v2/domain/processors/message_processor.dart:299`

**问题描述**:
```dart
/// 提取回复信息
MessageReplyInfo? _extractReplyInfo(ParsedMessage stanza) {
  if (!stanza.isReply || stanza.replyToId == null) {
    return null;
  }

  return MessageReplyInfo(
    replyToId: stanza.replyToId!,
    // TODO: 从数据库获取原消息的内容和发送者
    // 这里暂时只保存 ID，UI 层可以根据 ID 查询
  );
}
```

**影响**:
- UI 显示回复消息时需要额外查询数据库
- 略微增加查询次数，但不影响功能

**解决方案**:
1. **Option A (推荐)**: 保持现状，UI 层根据 ID 查询
   - 优点：Processor 层保持无状态，不依赖 Repository
   - 缺点：UI 层需要多一次查询

2. **Option B**: 在 Processor 中注入 Repository 查询
   - 优点：减少 UI 层查询
   - 缺点：Processor 变为有状态，违反设计原则

**决策**: 采用 Option A，保持 Processor 层的纯函数特性

**优先级**: P3 - 优化项
**预计工作量**: 不修复（设计决策）
**计划时间**: N/A

---

#### 2. no-permanent-store 消息清理 🟢 Low

**位置**: `lib/features/im_v2/domain/processors/message_processor_helpers.dart:128`

**问题描述**:
```dart
// no-permanent-store 暂时允许存储
// TODO: 考虑添加标记，让 MAM 同步时清理这些消息
return false;
```

**影响**:
- XEP-0334 建议 `no-permanent-store` 消息不应永久存储
- 当前实现会存储这些消息，MAM 同步时可能产生重复

**解决方案**:
1. 在 ImMessage 添加 `isPermanent` 字段
2. MAM 同步后清理 `isPermanent = false` 的消息

**优先级**: P3 - 优化项
**预计工作量**: 1 小时
**计划时间**: 未定（低频场景）

---

### ✅ 3. 消息背压处理（已解决）

**解决时间**: 2025-11-19

**解决方案**:
- `PersistenceQueue` 实现 `maxQueueSize = 100` 限制
- 队列满时 `backpressureDelay = 50ms` 等待
- 在 `enqueue()` 中使用 while 循环等待队列空间

**代码位置**: `persistence_queue.dart:62-94`

---

### ✅ 4. EventBus 订阅泄漏（已解决）

**解决时间**: 2025-11-19

**解决方案**:
- 使用 `Map<String, StreamSubscription> _subscriptions` 追踪订阅
- 提供 `subscribe(key, handler)` 和 `unsubscribe(key)` 方法
- `dispose()` 时自动取消所有订阅

**代码位置**: `event_bus.dart:44-133`

---

### ✅ 5. 错误事件已传播到 UI（已解决）

**解决时间**: 2025-11-19

**解决方案**:
- `MessagePipeline` catch 时 emit `SystemError`（lines 173-185, 199-212）
- `PersistenceQueue` catch 时 emit `SystemError`（lines 128-139）
- `XmppDataSourceSlim` 重连失败时 emit `SystemError`
- `TransientStateNotifier` 订阅 `SystemError` 更新 UI 状态

**代码位置**:
- `message_pipeline.dart:173-185`
- `persistence_queue.dart:128-139`
- `transient_state_provider.dart:109-136`

---

### ✅ 6. PresenceCache 问题（不再适用）

**原因**: 架构重构

**新架构**:
- 旧: `ImNotifierV2` + `PresenceCache`
- 新: `TransientStateNotifier` 直接管理 presences Map

`TransientStateNotifier` 正确实现了 `dispose()` 取消所有订阅。

**代码位置**: `transient_state_provider.dart:156-162`

---

### ✅ 7. PersistenceQueue 竞态条件（已解决）

**解决时间**: 2025-11-19

**解决方案**:
- 使用 `Completer<void>? _processingCompleter` 作为锁
- `enqueue()` 先等待现有处理完成（line 98-101）
- `_processQueue()` 开始时创建新锁（line 118）

**代码位置**: `persistence_queue.dart:59, 98-101, 114-146`

---

### ✅ 8. 乐观更新无回滚（不再适用）

**原因**: 架构重构

**新架构**: Database-driven Reactive
- 消息先写入数据库
- UI 通过 Drift watch 监听数据库变化
- 无乐观更新，无需回滚机制

**代码位置**: `messages_provider.dart:35-39`

---

### ✅ 9. 自动重连机制（已解决）

**位置**: `lib/features/im_v2/data/datasources/xmpp_datasource_slim.dart`

**问题描述**:
- 断线后需要用户手动重连
- 网络抖动时用户体验差
- 长时间断线可能丢失消息

**解决时间**: 2025-11-20

**解决方案**:
- 实现 `_scheduleReconnect()` 指数退避重连
- 使用 `ImConfig.maxReconnectAttempts` 和 `reconnectBaseDelaySec` 配置
- 首次连接失败不自动重连（可能是配置错误）
- 运行时断线自动重试，达到上限后提示用户手动重试
- 提供 `manualReconnect()` 方法给用户手动触发

---

### ✅ 10. 头像照片 Hash 计算（已解决）

**位置**: `lib/features/im_v2/domain/processors/iq_processor.dart:132`

**问题描述**:
```dart
/// 处理 vCard 响应（用户资料）
ProcessResult _processVCard(ParsedVCardIQ stanza) {
  // ...

  // 2. 如果有头像数据，生成 AvatarUpdated 事件
  // 注意：实际应该计算 photoData 的 SHA-1 hash
  // 这里暂时跳过，因为需要引入 crypto 库
  if (stanza.photoData != null) {
    // TODO: 计算 photoData 的 SHA-1 hash 作为 avatarHash
    // events.add(AvatarUpdated(jid, avatarHash: computedHash));
  }

  return ProcessResult(events: events, actions: const []);
}
```

**影响**:
- vCard 中的头像更新无法触发 AvatarUpdated 事件
- 用户更新头像后，其他客户端可能看不到更新（取决于服务器实现）
- XEP-0153 规定使用 SHA-1 hash 作为头像版本标识

**解决方案**:
1. 添加 `crypto` 库依赖
2. 实现 SHA-1 hash 计算
3. 生成 AvatarUpdated 事件

**实现代码**:
```dart
// pubspec.yaml
dependencies:
  crypto: ^3.0.3

// iq_processor.dart
import 'package:crypto/crypto.dart';
import 'dart:convert';

if (stanza.photoData != null) {
  // 计算 Base64 解码后数据的 SHA-1 hash
  final bytes = base64.decode(stanza.photoData!);
  final hash = sha1.convert(bytes);
  final avatarHash = hash.toString();

  events.add(AvatarUpdated(
    jid,
    avatarHash: avatarHash,
  ));
}
```

**优先级**: P2 - 中优先级
**预计工作量**: 0.5 小时
**计划时间**: Phase 7 之前完成
**依赖**: 需要添加 `crypto` 包依赖

---

### ✅ 3. Entity 类单元测试（技术债务清理）
- **解决时间**: 2025-11-19
- **问题**: Entity 类缺少单元测试
- **解决方案**: 创建完整测试覆盖
- **实现**:
  - `test/features/im_v2/unit/domain/entities/im_message_test.dart` (32 tests)
  - `test/features/im_v2/unit/domain/entities/im_presence_test.dart` (19 tests)

### ✅ 4. XML 工具类单元测试（技术债务清理）
- **解决时间**: 2025-11-19
- **问题**: XmlUtils 缺少单元测试
- **解决方案**: 创建完整测试覆盖（37 tests）
- **实现**: `test/features/im_v2/unit/data/parsers/xml_utils_test.dart`

---

## 已解决债务

### ✅ 1. Processor 事件签名问题（Phase 4）
- **解决时间**: 2025-11-18
- **问题**: 8 个 TODO 事件签名不匹配
- **解决方案**: 修复所有事件签名，添加缺失枚举值
- **提交**: `855ed0d`

### ✅ 2. 头像照片 Hash 计算（技术债务清理）
- **解决时间**: 2025-11-19
- **问题**: vCard 头像数据未计算 SHA-1 hash
- **解决方案**: 使用 crypto 库计算 Base64 解码后数据的 SHA-1 hash
- **实现**: `iq_processor.dart:123-135`

---

## 债务统计

| 类型 | 优先级 | 数量 | 状态 |
|------|--------|------|------|
| 架构风险 | 🔴 High | 0 | ✅ 全部解决 |
| 架构风险 | 🟡 Medium | 0 | ✅ 全部解决/不适用 |
| 代码债务 | 🟢 Low | 2 | 设计决策 + 低频场景 |
| 代码债务 | 🟡 Medium | 2 | ✅ 已解决 (头像Hash/重连) |
| 测试债务 | 🟡 Medium | 2 | ✅ 已解决 |
| **总计** | - | **12** | **10 已解决** |

**当前状态**:
- 🔴 High: 0 ✅
- 🟡 Medium: 0 ✅
- 🟢 Low: 2 (设计决策 + 优化项，不影响功能)

**已实现基础设施**:
- ✅ ImConfig 统一配置 (dev/prod/test)
- ✅ ImMetrics 统计系统 (流量/时延/错误/队列)
- ✅ 错误信息脱敏 (SystemError.userMessage)
- ✅ EventBus 订阅追踪 (key-based)
- ✅ PersistenceQueue 背压 + Completer 锁
- ✅ XmppDataSourceSlim 自动重连
- ✅ Database-driven 架构（无乐观更新）

**测试覆盖**: 464 tests (100% pass)

**剩余工作**: 无高/中优先级债务，仅 2 个 Low 优化项

---

## 债务管理原则

1. **记录优先**: 所有 TODO 必须在此文档中记录
2. **定期评审**: 每个 Phase 结束后评估债务优先级
3. **量化跟踪**: 记录预计工作量和影响范围
4. **及时清理**: High 优先级债务不得超过 3 个
5. **文档同步**: 代码中的 TODO 注释必须引用本文档

---

## 更新日志

| 日期 | 变更 | 操作人 |
|------|------|--------|
| 2025-11-18 | 创建文档，记录 2 个代码债务 | Claude |
| 2025-11-18 | 标记债务 #1 为设计决策，不修复 | Claude |
| 2025-11-18 | 新增 2 个测试债务（Entity 和 XmlUtils） | Claude |
| 2025-11-19 | 清理所有 Medium 优先级债务，新增 88 个测试 | Claude |
| 2025-11-20 | 实现 ImConfig/ImMetrics，解决自动重连机制 | Claude |
| 2025-11-20 | 逐项检查，确认 #3-8 全部已解决或不适用 | Claude |

---

**最后更新**: 2025-11-20
**下次评审**: UI 集成完成后

## 关键设计决策记录

**目的**: 记录设计决策的理由和权衡，避免无理由地反复推翻已有方案

**原则**:
- ✅ 这些是当前上下文下的最佳方案，但不是绝对不可改变
- ✅ 如果发现问题或有更好的方案，欢迎讨论和改进
- ✅ 改之前需要理解：为什么当初这样选择，新方案如何解决当前局限

**决策列表**:

1. **EventBus 订阅追踪**: 使用 `Map<String, Subscription>` 按 key 追踪
2. **PersistenceQueue 并发控制**: 使用 `Completer` 锁实现串行执行
3. **背压机制**: 使用 while 循环等待队列空间
4. **在线状态管理**: 使用 `TransientStateNotifier` 内存 Map
5. **消息显示**: Database-driven Drift watch
6. **重连策略**: 指数退避，首次失败不重连

**详细分析**: 见下方专家评审报告
