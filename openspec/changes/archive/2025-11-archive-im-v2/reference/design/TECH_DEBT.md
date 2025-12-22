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

#### ✅ 3. 消息背压处理 🟡 Medium (已解决)

**解决时间**: 2025-11-20
**解决方案**: Phase 4.2 实现队列限制和背压延迟

**位置**:
- `lib/features/im_v2/data/persistence/persistence_queue.dart:53`
- `lib/features/im_v2/core/event_bus.dart:39`

**问题描述**:
```dart
// PersistenceQueue - 无限制队列
final Queue<PersistenceAction> _queue = Queue();

// EventBus - 无缓冲控制
final _controller = StreamController<IMEvent>.broadcast();
```

**风险场景**:
1. **MAM 同步**: 一次返回数百条历史消息，队列快速增长
2. **群聊活跃**: 多人同时发消息，事件堆积
3. **重连恢复**: 断线重连后大量离线消息涌入

**影响**:
- 内存溢出风险
- UI 卡顿（事件处理不及时）
- 数据库写入瓶颈

**解决方案**:

1. **PersistenceQueue 限流**:
```dart
class PersistenceQueue {
  static const int maxQueueSize = 100;

  Future<void> enqueue(List<PersistenceAction> actions) async {
    // 背压：队列满时等待处理
    while (_queue.length >= maxQueueSize) {
      await Future.delayed(const Duration(milliseconds: 50));
    }
    _queue.addAll(actions);
    await _processQueue();
  }
}
```

2. **EventBus 高频事件控制**:
```dart
// 对 ChatState 使用 debounce
eventBus.on<ChatStateChanged>()
  .debounceTime(const Duration(milliseconds: 300))
  .listen(handleChatState);

// 批量消息使用 buffer
eventBus.on<MessageReceived>()
  .bufferTime(const Duration(milliseconds: 100))
  .listen(handleMessages);
```

**优先级**: P2 - 中优先级
**预计工作量**: 2 小时
**计划时间**: UI 集成前完成
**触发条件**: MAM 同步或群聊压力测试

---

#### ✅ 4. EventBus 订阅泄漏 🔴 High (已解决)

**解决时间**: 2025-11-20
**解决方案**: Phase 1.1 添加订阅追踪 (subscribe/unsubscribe/dispose)

**位置**: `lib/features/im_v2/core/event_bus.dart:39`

**问题描述**:
```dart
final _controller = StreamController<IMEvent>.broadcast();
// 无订阅追踪，订阅者忘记取消会导致内存泄漏
```

**影响**:
- 内存持续增长
- 僵尸监听器继续接收事件
- 难以调试内存问题

**解决方案**:
```dart
class EventBus {
  final _controller = StreamController<IMEvent>.broadcast();
  final Set<StreamSubscription> _subscriptions = {};

  StreamSubscription<T> subscribe<T extends IMEvent>(void Function(T) handler) {
    final sub = on<T>().listen(handler);
    _subscriptions.add(sub);
    return sub;
  }

  void unsubscribe(StreamSubscription sub) {
    sub.cancel();
    _subscriptions.remove(sub);
  }

  void dispose() {
    for (final sub in _subscriptions) {
      sub.cancel();
    }
    _subscriptions.clear();
    _controller.close();
  }
}
```

**优先级**: P0 - 必须立即修复
**预计工作量**: 1 小时
**计划时间**: UI 集成前

---

#### ✅ 5. 错误事件未传播到 UI 🔴 High (已解决)

**解决时间**: 2025-11-20
**解决方案**: Phase 1.2 定义 SystemError 事件，Phase 1.4 在各层 catch 块发送

**位置**:
- `message_pipeline.dart:172-175`
- `persistence_queue.dart:99-105`
- `xmpp_datasource_slim.dart:139-148`

**问题描述**:
```dart
// 多处 catch 只打印日志，UI 无感知
} catch (e, stack) {
  debugPrint('❌ Pipeline error: $e');
  // UI 不知道出错了！
}
```

**影响**:
- 用户以为消息发送成功，实际失败
- 数据静默丢失
- 无法排查线上问题

**解决方案**:
```dart
// 1. 定义错误事件
sealed class IMEvent { ... }
class SystemError extends IMEvent {
  final String source;
  final String message;
  final bool isRecoverable;
}

// 2. 在各层发送错误事件
} catch (e, stack) {
  debugPrint('❌ Pipeline error: $e');
  _eventBus.emit(SystemError(
    source: 'pipeline',
    message: e.toString(),
    isRecoverable: true,
  ));
}

// 3. UI 层订阅并显示
eventBus.on<SystemError>().listen((error) {
  if (!error.isRecoverable) {
    showErrorDialog(error.message);
  }
});
```

**优先级**: P0 - 必须立即修复
**预计工作量**: 2 小时
**计划时间**: UI 集成前

---

#### ✅ 6. PresenceCache 未释放 🔴 High (已解决)

**解决时间**: 2025-11-20
**解决方案**: 删除旧 ImNotifierV2，新 TransientStateProvider 正确管理生命周期

**位置**: `lib/features/im_v2/presentation/providers/im_notifier_v2.dart` (已删除)

**问题描述**:
- ImNotifierV2 使用 PresenceCache 但不管理其生命周期
- PresenceCache 的 StreamController 永远不会关闭

**解决方案**:
```dart
class ImNotifierV2 extends StateNotifier<ImStateV2> {
  final PresenceCache _presenceCache;

  @override
  void dispose() {
    _eventSubscription?.cancel();
    _presenceCache.dispose();  // 添加这行
    super.dispose();
  }
}
```

**优先级**: P0 - 必须立即修复
**预计工作量**: 0.5 小时
**计划时间**: UI 集成前

---

#### ✅ 7. PersistenceQueue 竞态条件 🟡 Medium (已解决)

**解决时间**: 2025-11-20
**解决方案**: Phase 1.3 使用 Completer 替代 boolean 标志实现同步锁

**位置**: `lib/features/im_v2/data/persistence/persistence_queue.dart:88`

**问题描述**:
```dart
if (_isProcessing || _queue.isEmpty) return;
_isProcessing = true;  // 检查和设置不是原子操作
```

**影响**:
- 多个 async 调用可能同时进入 _processQueue
- 队列操作可能交错执行

**解决方案**:
```dart
class PersistenceQueue {
  Completer<void>? _processingLock;

  Future<void> _processQueue() async {
    // 使用 Completer 作为锁
    if (_processingLock != null) {
      await _processingLock!.future;
      return _processQueue();  // 重新检查队列
    }

    if (_queue.isEmpty) return;

    _processingLock = Completer<void>();
    try {
      await _db.transaction(() async {
        while (_queue.isNotEmpty) {
          final action = _queue.removeFirst();
          await _executeAction(action);
        }
      });
    } finally {
      _processingLock!.complete();
      _processingLock = null;
    }
  }
}
```

**优先级**: P1 - 高优先级
**预计工作量**: 1 小时
**计划时间**: UI 集成前

---

#### ✅ 8. 乐观更新无回滚机制 🟡 Medium (已解决)

**解决时间**: 2025-11-20
**解决方案**: Database-driven 架构不需要乐观更新，数据先入库再更新 UI

**位置**: `lib/features/im_v2/presentation/providers/im_notifier_v2.dart:352-368` (已删除)

**问题描述**:
- 发送消息时先添加到 UI 状态（乐观更新）
- 如果数据库写入失败，UI 状态不会回滚
- 重启后消息丢失

**解决方案**:
```dart
// 1. 标记乐观消息
final message = ImMessage(..., isPending: true);
_addMessageToConversation(message);

// 2. 监听持久化结果
eventBus.on<MessagePersisted>().listen((event) {
  _updateMessageStatus(event.messageId, isPending: false);
});

eventBus.on<MessagePersistFailed>().listen((event) {
  _removeMessage(event.messageId);
  _showError('消息发送失败');
});
```

**优先级**: P1 - 高优先级
**预计工作量**: 2 小时
**计划时间**: UI 集成后

---

#### ✅ 9. 无自动重连机制 🟡 Medium (已解决)

**解决时间**: 2025-11-20
**解决方案**: Phase 4.1 实现指数退避重连 (2s, 4s)，最多 2 次

**位置**: `lib/features/im_v2/data/datasources/xmpp_datasource_slim.dart`

**问题描述**:
- 断线后需要用户手动重连
- 网络抖动时用户体验差
- 长时间断线可能丢失消息

**解决方案**:
```dart
class XmppDataSourceSlim {
  int _reconnectAttempts = 0;
  static const maxReconnectAttempts = 5;

  void _setupAutoReconnect() {
    whixp.addEventHandler('disconnected', (_) async {
      if (_reconnectAttempts < maxReconnectAttempts) {
        final delay = Duration(seconds: pow(2, _reconnectAttempts).toInt());
        await Future.delayed(delay);
        _reconnectAttempts++;
        await connect(...);
      } else {
        _eventBus.emit(ConnectionFailed('重连失败，请手动重试'));
      }
    });
  }

  // 连接成功后重置计数
  void _onConnected() {
    _reconnectAttempts = 0;
  }
}
```

**优先级**: P1 - 高优先级
**预计工作量**: 3 小时
**计划时间**: 稳定性优化阶段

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
| 架构风险 | 🔴 High | 3 | ✅ 全部解决 (Phase 1) |
| 架构风险 | 🟡 Medium | 4 | ✅ 全部解决 (Phase 1, 4) |
| 代码债务 | 🟢 Low | 2 | 设计决策 + 低频场景 |
| 代码债务 | 🟡 Medium | 1 | ✅ 已解决 |
| 测试债务 | 🟡 Medium | 2 | ✅ 已解决 |
| **总计** | - | **12** | **10 已解决** |

**当前状态**:
- 🔴 High: 0 ✅
- 🟡 Medium: 0 ✅
- 🟢 Low: 2 (设计决策 + 优化项，不修复)

**测试覆盖**: 450 tests (删除旧 ImNotifierV2 测试后)

**已完成工作量**: ~12 小时 (Phase 0-4)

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
| 2025-11-20 | Phase 0-4 完成，解决 7 个高/中优先级债务 | Claude |

---

**最后更新**: 2025-11-20
**下次评审**: UI 集成完成后
**技术债务状态**: ✅ 所有高/中优先级债务已清零
