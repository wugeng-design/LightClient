# IM 模块初始化流程分析

> 首次初始化流程、已知问题和优化方向

**创建日期**: 2026-01-01 | **状态**: 待逐项讨论

---

## 1. 当前初始化流程

### 1.1 时序图

```
T+0ms    用户点击登录
         ├─ 验证用户 + 清理旧数据（如果切换用户）
         └─ 预创建数据库 (dbPreCreate)

T+100ms  XMPP 连接建立 (xmppConnect)
         ├─ XmppStreamBridge 初始化（消息管道）
         ├─ ReceiptHandler / SubscriptionHandler / MucRejoinHandler 激活
         └─ 触发 DataSyncCoordinator.startSync()

T+200ms  Phase 1: 首屏优先 (非阻塞)
         └─ 取前 10 个会话的 MAM (firstScreenLimit=10)

T+200ms  Phase 2: 后台同步 (并行)
         ├─ Roster 同步（联系人）→ 10s 超时
         ├─ Bookmarks 同步（群聊）
         ├─ 发现并加入所有 MUC 房间（串行，每个 5s 超时）
         └─ 获取剩余历史 MAM

T+500ms  Phase 3: 新会话 MAM
         └─ 为 Phase 2 发现的新 JID 拉取历史

T+1000ms Phase 4: 后台任务
         ├─ 同步班级群成员 (100ms 间隔)
         └─ 重发失败消息 (200ms 间隔)

T+1500ms 同步完成
         └─ DataSyncCompleted(mamPending=false)
```

### 1.2 关键配置参数

**位置**: `lib/features/im_v2/core/im_config.dart`

| 参数 | 值 | 说明 |
|------|-----|------|
| `mamInitialSyncLimit` | 50 | 每个会话最多拉取消息数 |
| `mamBatchConcurrency` | 5-10 | MAM 并发请求数 |
| `mamBatchDelayMs` | 50 | 批次间延迟 |
| `firstScreenLimit` | 10 | 首屏优先会话数 |
| `memberSyncExpiryDays` | - | 成员列表过期天数 |
| `maxMessageRetryCount` | 3 | 失败消息最大重试次数 |
| `messageRetryExpireHours` | 24 | 重试过期时间 |

### 1.3 性能埋点

**位置**: `lib/features/im_v2/core/im_metrics.dart`

```dart
enum InitPhase {
  dbPreCreate,    // 数据库预创建
  xmppConnect,    // XMPP 连接
  rosterSync,     // 联系人同步
  bookmarksSync,  // 群聊同步
  mamSync,        // 消息历史同步
  total,          // 总体
}
```

---

## 2. 已识别问题

### 2.1 Handler 初始化时序竞争 ⚠️

**位置**: `lib/features/im_v2/presentation/providers/coordinator_providers.dart:290-294`

**问题描述**:
```dart
// 必须在 XmppStreamBridge.connect() 之前初始化
ref.read(receiptHandlerProvider);        // 触发订阅
ref.read(subscriptionHandlerProvider);
ref.read(mucRejoinHandlerProvider);

final bridge = XmppStreamBridge.connect(...);
```

**风险**: 如果消息在 handler 订阅前到达，事件可能被忽略。

**影响**:
- 回执可能丢失
- 订阅请求可能被忽略
- MUC 重新加入事件可能丢失

**优先级**: P0

---

### 2.2 MUC 串行加入性能瓶颈

**位置**: `lib/features/im_v2/data/coordinators/data_sync_coordinator.dart:1141-1191`

**问题描述**:
```dart
// 当前：同步等待每个房间的 self-presence
for (final room in rooms) {
  await _joinSingleRoom(room);  // 每个房间 5s 超时
}
```

**风险**:
- N 个群 = N * 5秒最坏情况
- 未完全加入 MUC 时 MAM 返回 403 Forbidden

**影响**: 群多时初始化非常慢

**优先级**: P1

---

### 2.3 首次同步数据量过大

**问题描述**:
- 50 个群 × 50 条消息 = 2500 条
- 全部同步完成才显示 "同步完成"
- 用户感知等待时间长

**影响**: 首次登录体验差

**优先级**: P1

---

### 2.4 断开连接时数据库访问竞争

**位置**: `lib/features/im_v2/presentation/providers/connection_provider.dart:365-427`

**问题描述**:
```
disconnect() 调用
    ├─ 停止 DataSyncCoordinator
    ├─ 断开 XMPP
    ├─ Flush 持久化队列（2秒超时）
    └─ 关闭数据库缓存

危险：后台 MAM 同步可能仍在访问已关闭的 DB
```

**缓解措施**: `_isDisposed` flag 检查（已有但可能不完整）

**优先级**: P2

---

### 2.5 冷启动与热启动无区分

**问题描述**:
- 每次连接都执行完整同步流程
- 热启动（短时间断线重连）无需完整同步
- 浪费带宽和时间

**影响**: 非首次启动仍然很慢

**优先级**: P2

---

## 3. 优化方向

### 3.1 Handler 初始化保证

**方案**: 使用 Completer 确保 handler 就绪

```dart
class XmppStreamBridge {
  final Completer<void> _handlersReady = Completer();

  Future<void> connect() async {
    await _handlersReady.future;  // 等待 handler 就绪
    _subscription = _xmpp.onMessage.listen(...);
  }

  void markHandlersReady() {
    if (!_handlersReady.isCompleted) {
      _handlersReady.complete();
    }
  }
}
```

**工作量**: ~2h
**收益**: 消除消息/事件丢失风险

---

### 3.2 渐进式 MAM 加载

**方案**: 首次只加载少量消息，滚动时再加载更多

```dart
class MamSyncManager {
  Future<void> syncInitial(String jid) async {
    // 首次：只拉 10 条（快速显示）
    await fetchMam(jid, limit: 10);

    // 后台：继续拉取剩余历史（低优先级）
    _scheduleBackgroundFetch(jid, limit: 40);
  }
}
```

**工作量**: ~4h
**收益**: 首屏显示时间减少 60-70%

---

### 3.3 MUC 并行加入

**方案**: 批量并行加入房间

```dart
// 优化后
await Future.wait(
  rooms.map((room) => _joinSingleRoom(room)),
  eagerError: false,
);
```

**工作量**: ~2h
**收益**: N 个群从 N*5秒 → ~5秒

---

### 3.4 冷热启动区分

**方案**: 根据离线时长选择同步策略

```dart
class DataSyncCoordinator {
  Future<void> startSync() async {
    final lastOnline = await _getLastOnlineTime();
    final offlineDuration = DateTime.now().difference(lastOnline);

    if (offlineDuration < const Duration(minutes: 5)) {
      // 热启动：只检查 Gap
      await _gapDetectionOnly();
    } else if (offlineDuration < const Duration(days: 1)) {
      // 温启动：增量同步
      await _incrementalSync();
    } else {
      // 冷启动：完整同步
      await _fullSync();
    }
  }
}
```

**工作量**: ~4h
**收益**: 非首次启动时间减少 80%

---

### 3.5 优雅的断开连接

**方案**: 使用取消令牌确保后台任务停止

```dart
class DataSyncCoordinator {
  CancellationToken? _cancellationToken;

  Future<void> startSync() async {
    _cancellationToken = CancellationToken();

    try {
      await _runSync(_cancellationToken!);
    } on CancelledException {
      // 正常取消，不报错
    }
  }

  void stopSync() {
    _cancellationToken?.cancel();
  }
}
```

**工作量**: ~2h
**收益**: 消除断开时的数据库访问错误

---

## 4. 优化优先级汇总

| 优先级 | 优化项 | 工作量 | 收益 |
|--------|--------|--------|------|
| **P0** | Handler 初始化保证 | ~2h | 消除事件丢失风险 |
| **P1** | 渐进式 MAM 加载 | ~4h | 首屏时间 -60% |
| **P1** | MUC 并行加入 | ~2h | 群多时启动 -80% |
| **P2** | 冷热启动区分 | ~4h | 非首次启动 -80% |
| **P2** | 优雅断开连接 | ~2h | 消除 DB 访问错误 |

---

## 5. 待讨论问题清单

- [ ] Handler 初始化：是否有更简单的方案？
- [ ] MUC 加入：并行加入是否会导致服务器压力？需要限流吗？
- [ ] 渐进式加载：用户滚动到顶部时如何触发加载更多？
- [ ] 冷热区分：离线时长阈值如何确定？
- [ ] 是否需要添加更多性能埋点来监控优化效果？

---

## 6. 相关文件索引

| 组件 | 文件位置 | 关键行 |
|------|----------|--------|
| 连接入口 | `connection_provider.dart` | 243-351 |
| 生命周期 | `im_lifecycle_coordinator.dart` | 137-191 |
| 消息管道 | `xmpp_stream_bridge.dart` | 43-88 |
| 数据同步 | `data_sync_coordinator.dart` | 267-456 |
| Roster 同步 | `data_sync_coordinator.dart` | 500-549 |
| Bookmarks 同步 | `data_sync_coordinator.dart` | 565-606 |
| MAM 同步 | `data_sync_coordinator.dart` | 1337-1437 |
| Provider 配置 | `coordinator_providers.dart` | 572-732 |
| 性能埋点 | `im_metrics.dart` | - |
| 配置参数 | `im_config.dart` | - |

---

## 7. 后台断网处理机制

### 7.1 断网检测的三个层级

```
L1: 网络层 - connectivity_plus
    └─ onConnectivityChanged 流
    └─ 检测 WiFi/Mobile/None

L2: Socket 层 - whixp TransportState
    └─ disconnected / reconnecting / connectionFailure
    └─ 直接感知 TCP 断开

L5: 应用层 - XmppHeartbeatManager
    └─ 30 秒周期 Ping (XEP-0199)
    └─ 5 秒超时
    └─ 连续 2 次失败 → 判定断开
```

### 7.2 断网时的处理流程

```
网络断开检测到
    ├─ 心跳 Ping 超时 × 2
    │   └─ _onConnectionDead()
    │
    ├─ Socket 层事件 (TransportState.disconnected)
    │   └─ 检查是否旧实例事件（竞争条件防护）
    │
    └─ 触发 ReconnectManager.scheduleReconnect()
        ├─ 手动断开 → 不重连
        ├─ 认证失败 → 不重连（需用户修正）
        └─ 网络错误 → 指数退避重连
            ├─ 1s → 2s → 4s → 8s → ... → max 5min
            └─ ±10% 抖动（避免雷鸣羊群）
```

### 7.3 消息发送的健康检查

**位置**: `xmpp_connection.dart:537-563`

```dart
Future<void> send(Stanza stanza, {bool skipHealthCheck = false}) async {
  if (!isConnected) {
    throw StateError('未连接到 XMPP 服务器');
  }

  // 发送前健康检查
  if (!skipHealthCheck && !isConnectionHealthy) {
    throw ConnectionUnhealthyException(
      '连接可能已断开，请稍后重试',
      pendingPing: _heartbeatManager.hasPendingPing,
      failures: _heartbeatManager.consecutiveFailures,
    );
  }

  whixp.send(stanza);
  _heartbeatManager.notifyActivity();  // 通知有网络活动
}
```

### 7.4 后台/前台切换处理

**位置**: `im_connection_banner.dart:80-127`

```
应用进入后台
    └─ 记录 _lastPausedTime

应用回到前台
    ├─ elapsed > 30s
    │   └─ 发送 AppResumedEvent
    │       └─ pingNow() 验证连接
    │           ├─ 成功 → ConnectionVerified
    │           └─ 失败 → 触发重连
    │
    └─ elapsed ≤ 30s
        └─ 无需操作（连接可能仍有效）
```

### 7.5 竞争条件防护

#### 旧 Whixp 实例事件

```dart
// 创建新实例时先清空引用
if (_whixp != null) {
  final oldWhixp = _whixp!;
  _whixp = null;  // 先清空引用
  oldWhixp.disconnect();
}

// 事件处理时检查实例
if (_whixp != whixp) {
  return;  // 忽略旧实例的事件
}
```

#### 重连定时器与连接成功的竞争

```dart
void markConnectionSuccess() {
  cancel();  // 取消 pending 的重连定时器
}
```

### 7.6 已识别问题

| 问题 | 描述 | 优先级 |
|------|------|--------|
| 心跳间隔过长 | 30s 可能无法及时发现断网 | P2 |
| 后台同步完全停止 | 断开时所有同步停止，包括失败消息重试 | P2 |
| 网络恢复事件延迟 | connectivity_plus 可能延迟触发 | P3 |
| 健康检查不一致 | isConnectionHealthy 与实际发送可能不一致 | P3 |

### 7.7 优化方向

#### 自适应心跳间隔

```dart
class AdaptiveHeartbeat {
  Duration _interval = Duration(seconds: 30);

  void adjustForNetworkQuality(NetworkQuality quality) {
    switch (quality) {
      case NetworkQuality.poor:
        _interval = Duration(seconds: 15);  // 网络差时缩短
      case NetworkQuality.good:
        _interval = Duration(seconds: 45);  // 网络好时延长
      default:
        _interval = Duration(seconds: 30);
    }
  }
}
```

**工作量**: ~4h
**收益**: 更及时发现断网，减少不必要的心跳

---

#### 区分可重试和不可重试任务

```dart
void _onDisconnected() {
  // 停止网络相关任务
  _stopNetworkTasks();

  // 保留可离线执行的任务
  // - 失败消息标记
  // - 本地数据整理
}
```

**工作量**: ~2h
**收益**: 更好的断网体验

---

## 9. 架构性设计问题

### 9.1 上帝类问题 - DataSyncCoordinator

**位置**: `data_sync_coordinator.dart` (1678 行)

**问题**:
- 包含 21 个异步方法
- 混合 5 大职责：Roster 同步、Bookmarks 同步、MAM 拉取、群聊加入、后台任务管理
- 构造函数有 22+ 个参数
- 单个方法超过 200 行 (`_runBackgroundSync`)

**影响**:
| 问题 | 后果 |
|------|------|
| 修改成本高 | 改 Roster 逻辑需理解整个 DataSync 流程 |
| 测试困难 | 需要 mock 15+ 个依赖 |
| 可读性差 | 难以定位问题在哪个阶段 |

**建议拆分**:
```
DataSyncCoordinator
├─ RosterSyncManager
├─ BookmarksSyncManager
├─ MamSyncOrchestrator
├─ GroupMemberSyncManager
└─ SyncProgressTracker
```

**优先级**: P0 | **工作量**: ~2-3d

---

### 9.2 Provider 层依赖过深

**位置**: `coordinator_providers.dart` (926 行)

**问题**:
```dart
// 82 个 ref.watch/ref.read 调用！
final dataSyncCoordinatorProvider = Provider((ref) {
  final sendCoordinator = ref.watch(sendCoordinatorProvider);
  final eventBus = ref.watch(eventBusProvider);
  final imRosterDao = ref.watch(imRosterDaoProvider);
  // ... 还有 20+ 个 ref.watch
});
```

**层级混乱**:
```
期望: Domain → Data → Presentation
实际: Presentation ↔ Data (双向依赖)
     Provider 直接依赖 15+ DAO
```

**优先级**: P1 | **工作量**: ~1-2d

---

### 9.3 EventBus 事件丢失风险

**位置**: `data_sync_coordinator.dart:504-549`

**问题场景**:
```dart
// 订阅事件
subscription = _eventBus.on<RosterSyncCompleted>().listen(...);

// 发送请求
await _sendCoordinator.requestRoster();

// 风险：如果 emit() 在 listen() 建立前发生 → 事件丢失
```

**影响**: Roster 同步可能永远等待，直到 10 秒超时

**优先级**: P0 | **工作量**: ~4h

---

### 9.4 Completer 超时处理不完善

**位置**: `data_sync_coordinator.dart:520-525`

**问题**:
```dart
await completer.future.timeout(
  const Duration(seconds: 10),
  onTimeout: () {
    imLogWarn('Roster 同步超时');
    // ❌ 没有 throw，静默继续执行！
  },
);
// 超时后仍继续读数据库，返回过期数据
```

**应该**:
```dart
onTimeout: () {
  completer.completeError(TimeoutException('Roster 同步超时'));
  throw TimeoutException('Roster 同步超时');
}
```

**优先级**: P1 | **工作量**: ~2h

---

### 9.5 异常被吞掉导致 UI 无感知

**位置**: 多处 catch 块

**问题**:
```dart
} catch (e) {
  imLogWarn('Roster 同步失败: $e');
  return {};  // ❌ 吞掉异常，UI 无法感知
}
```

**影响**:
- 用户看不到错误提示
- 无法区分"真的没数据" vs "同步失败"
- 调试困难

**优先级**: P1 | **工作量**: ~2h

---

### 9.6 stopSync() 与 dispose() 不一致

**位置**: `data_sync_coordinator.dart:230-252`

**问题**:
```dart
void stopSync() {
  _isDisposed = true;
  _conversationsCache = null;  // 清空缓存
  // ❌ 不等待后台任务完成！
}

Future<void> dispose() async {
  _isDisposed = true;
  await _backgroundSyncFuture?.timeout(Duration(seconds: 5));
  // ✅ 等待后台任务
}
```

**风险**: 调用 `stopSync()` 后，后台任务可能仍在访问已清空的缓存 → Crash

**优先级**: P0 | **工作量**: ~1h

---

### 9.7 硬编码时间常量

**问题**:
```dart
// 分散在代码各处，无法统一配置
const Duration(seconds: 10)  // Roster 超时
const Duration(seconds: 5)   // 群聊加入超时
const Duration(seconds: 2)   // 重试延迟
```

**影响**:
- 无法通过配置调整
- 单元测试运行时间长
- 无法适应不同网络环境

**优先级**: P2 | **工作量**: ~2h

---

### 9.8 JID 规范化不一致

**位置**: 多处

**问题**:
```dart
// 有些地方规范化
final normalizedRoomJid = JidHelper.normalizeBareJid(roomBareJid);

// 有些地方直接使用
return !existingJids.contains(bareJid);

// 导致：大小写不一致时对比失败
// "ROOM@conference.example.com" vs "room@conference.example.com"
```

**优先级**: P2 | **工作量**: ~1h

---

## 10. 用户反馈问题分析

### 10.1 问题描述

> 手机一直收不到消息，后台再前台就又可以收到了

### 10.2 根因分析

**核心问题**: XmppStreamBridge 订阅建立延迟

```
T0: 连接成功 → ConnectionStateChanged(connected)
T1: _initializeStreamBridge() 调用 → ❌ 不等待
T2: 服务器推送离线消息（可能数百条）
T3: ❌ 订阅还未建立，消息进入缓冲区（max=100）
T4: 缓冲区满 → 丢弃旧消息
T5: Provider 创建完成 → 只收到剩余消息
```

### 10.3 关键代码位置

| 位置 | 问题 |
|------|------|
| `im_lifecycle_coordinator.dart:148-150` | `_initializeStreamBridge()` 不等待 |
| `xmpp_connection.dart:74` | 缓冲区只有 100 条 |
| `im_connection_banner.dart:64` | 后台 30s 才验证 |

### 10.4 为什么后台→前台就好了

1. 触发 AppResumedEvent
2. ping 验证或重连
3. 重新建立订阅 / UI 刷新读取数据库

### 10.5 其他可能原因

| 原因 | 概率 |
|------|------|
| TCP 半开连接（NAT 超时） | 高 |
| 心跳 30s 太长 | 中 |
| 后台网络限制（iOS/Android） | 中 |
| SM Resume 失败 | 低 |

### 10.6 修复建议

| 优先级 | 修复 | 工作量 |
|--------|------|--------|
| **P0** | `_initializeStreamBridge()` 改为 await | ~1h |
| **P1** | 缓冲区从 100 改为 500 | ~0.5h |
| **P1** | 后台阈值从 30s 改为 10s | ~0.5h |
| **P1** | 心跳从 30s 改为 15s | ~0.5h |

---

## 11. 消息操作问题分析

### 11.1 引用图片显示"两个图片文字"

**根因**: `replyToBody` 对媒体消息为空或占位符

**位置**:
- `persistence_queue.dart:664-680` - 序列化时直接用 `originalMessage.body`
- `reply_message_bubble.dart:96-104` - 显示时无法识别媒体类型

**问题代码**:
```dart
// persistence_queue.dart
final enrichedReplyInfo = MessageReplyInfo(
  replyToBody: originalMessage.body,  // ❌ 图片消息的 body 为空
);
```

**修复方向**:
```dart
// 根据内容类型生成合适的 fallback
String getReplyBodyFallback(ImMessage msg) {
  if (msg.contentType == ContentType.image) return '[图片]';
  if (msg.contentType == ContentType.video) return '[视频]';
  if (msg.contentType == ContentType.audio) return '[语音]';
  if (msg.contentType == ContentType.file) return '[文件]';
  return msg.body ?? '';
}
```

**优先级**: P0 | **工作量**: ~2h

---

### 11.2 转发不成功

**根因**: 媒体消息转发功能未完成（TODO 注释）

**位置**: `chat_event_handlers_mixin.dart:180-188`

**问题代码**:
```dart
if (message is chat_core.TextMessage) {
  await ref.read(messageActionsProvider).sendMessage(...);
}
// TODO: 支持转发图片、文件等媒体消息  // ❌ 功能未实现
```

**修复方向**:
1. 媒体消息需要重新上传文件获取新 URL
2. 或者直接引用原 URL（如果服务器支持）
3. 添加错误提示让用户知道转发失败原因

**优先级**: P0 | **工作量**: ~4h

---

### 11.3 删除消息后最近消息没变化

**根因**: `DeleteMessage` 缺少会话更新逻辑

**位置**: `persistence_queue.dart:380-381`

**问题代码**:
```dart
case DeleteMessage(:final messageId):
  await _messagesDao.deleteMessage(messageId);
  // ❌ 缺少: await _updateConversationLastMessageIfNeeded(messageId);
```

**对比**（撤回消息有正确逻辑）:
```dart
case RetractMessage(:final messageId):
  await _messagesDao.markMessageAsRetracted(messageId);
  await _updateConversationLastMessageIfNeeded(messageId);  // ✅
```

**修复**:
```dart
case DeleteMessage(:final messageId):
  await _messagesDao.deleteMessage(messageId);
  await _updateConversationLastMessageIfNeeded(messageId);  // 加上这行
```

**优先级**: P0 | **工作量**: ~0.5h

---

### 11.4 可以编辑别人的消息

**根因**: UI 菜单可能未正确隐藏编辑选项

**位置**:
- `edit_message_usecase.dart:123-130` - Domain 层有正确验证
- `message_long_press_menu.dart` - UI 菜单需检查

**Domain 层验证**（正确）:
```dart
if (messageFromBare != currentUserBare) {
  return const EditFailure(EditFailureReason.notSentByMe);  // ✅
}
```

**UI 层可能问题**:
```dart
case MessageMenuAction.edit:
  onStartEditing(message);  // ❌ 没有先检查 isSentByMe
  break;
```

**修复方向**:
1. 检查 `MessageLongPressMenu` 是否根据 `isSentByMe` 隐藏编辑选项
2. 如果显示了，确认隐藏逻辑
3. 在 `onStartEditing` 前加双重检查

**优先级**: P0 | **工作量**: ~1h

---

### 11.5 消息操作问题汇总

| 问题 | 位置 | 根因 | 工作量 |
|------|------|------|--------|
| 引用图片显示错误 | persistence_queue.dart:664 | replyToBody 对媒体为空 | ~2h |
| 转发不成功 | chat_event_handlers_mixin.dart:180 | 媒体转发未实现 | ~4h |
| 删除不更新最近消息 | persistence_queue.dart:380 | 缺少更新调用 | ~0.5h |
| 可编辑别人消息 | message_long_press_menu.dart | 菜单未隐藏编辑选项 | ~1h |

---

## 12. 架构问题优先级汇总

| 优先级 | 问题 | 影响 | 工作量 |
|--------|------|------|--------|
| **P0** | DataSyncCoordinator 上帝类 | 所有数据同步 | ~2-3d |
| **P0** | EventBus 事件丢失风险 | Roster/群聊加入 | ~4h |
| **P0** | stopSync() 不等待后台任务 | 可能 Crash | ~1h |
| **P1** | Completer 超时不中止 | 返回过期数据 | ~2h |
| **P1** | 异常被吞掉 | UI 无感知 | ~2h |
| **P1** | Provider 依赖过深 | 测试困难 | ~1-2d |
| **P2** | 硬编码时间常量 | 不可配置 | ~2h |
| **P2** | JID 规范化不一致 | 对比失败 | ~1h |

---

## 11. 相关文件索引（补充）

| 组件 | 文件位置 | 说明 |
|------|----------|------|
| 网络状态 | `lib/core/http/network_info.dart` | 基础网络检测 |
| 应用生命周期 | `im_connection_banner.dart:80-127` | 前后台切换 |
| 心跳检测 | `xmpp_heartbeat_manager.dart` | Ping 机制 |
| 重连管理 | `xmpp_reconnect_manager.dart` | 指数退避 |
| 连接守护 | `connection_guardian.dart` | 发送失败处理 |
| 连接事件 | `connection_events.dart` | 事件定义 |

---

**导航**: [返回 IM 模块](.) | [对比分析](../../../compared/v2/)
