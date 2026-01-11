# IM 监控与调试指南

> 版本: 2.7
> 更新: 2025-01
> 模块: `lib/features/im_v2/core/logging/`, `lib/features/im_v2/core/monitoring/`

---

## 目录

1. [概述](#1-概述)
2. [日志系统](#2-日志系统)
3. [消息链路追踪](#3-消息链路追踪)
4. [性能指标系统](#4-性能指标系统)
5. [生命周期监控](#5-生命周期监控)
6. [调试设置](#6-调试设置)
7. [调试页面](#7-调试页面)
8. [故障诊断流程](#8-故障诊断流程)
9. [最佳实践](#9-最佳实践)
10. [常见问题](#10-常见问题)

---

## 1. 概述

### 1.1 监控体系架构

```
┌─────────────────────────────────────────────────────────────────┐
│                     IM 监控体系                                  │
├─────────────────────────────────────────────────────────────────┤
│                                                                  │
│   ┌─────────────┐   ┌─────────────┐   ┌─────────────┐           │
│   │  日志系统   │   │  链路追踪   │   │  性能指标   │           │
│   │ ImLogger    │   │ MessageJrny │   │ ImMetrics   │           │
│   └──────┬──────┘   └──────┬──────┘   └──────┬──────┘           │
│          │                 │                 │                   │
│          ▼                 ▼                 ▼                   │
│   ┌─────────────────────────────────────────────────────┐       │
│   │              调试页面 (Debug Panel)                  │       │
│   │  • 事件日志  • 生命周期  • 统计面板  • 连接状态      │       │
│   └─────────────────────────────────────────────────────┘       │
│                                                                  │
│   ┌─────────────────────────────────────────────────────┐       │
│   │              持久化层                                │       │
│   │  • 控制台 (Talker)  • 文件日志 (logs/im/)           │       │
│   └─────────────────────────────────────────────────────┘       │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
```

### 1.2 核心组件

| 组件 | 文件 | 职责 |
|------|------|------|
| **日志系统** | `im_logger.dart` | 双通道日志（控制台 + 文件） |
| **文件日志** | `im_file_logger.dart` | 异步队列写入，按日期滚动 |
| **日志标签** | `im_log_tags.dart` | 分类过滤标签常量 |
| **链路追踪** | `message_journey.dart` | 消息处理全链路追踪 |
| **性能指标** | `im_metrics.dart` | 流量/时延/错误/队列统计 |
| **生命周期** | `im_lifecycle_monitor.dart` | 组件/任务生命周期追踪 |
| **调试设置** | `im_debug_settings.dart` | 调试开关持久化 |

---

## 2. 日志系统

### 2.1 双通道日志

IM 模块使用双通道日志设计：

```
日志调用
    │
    ├─→ 全局 Logger (Talker)
    │       └─→ 控制台输出
    │       └─→ Talker UI（调试页面）
    │
    └─→ ImFileLogger
            └─→ logs/im/im_YYYY-MM-DD.log（文件持久化）
```

### 2.2 日志 API

```dart
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';

// 基础日志
imLog('消息内容');                           // Debug 级别
imLog('消息内容', tag: 'MAM');              // 带标签

// 不同级别
imLogInfo('信息消息', tag: 'Connection');
imLogWarn('警告消息', tag: 'Heartbeat', error: e);
imLogError('错误消息', tag: 'DB', error: e, stackTrace: stack);
imLogSuccess('成功消息');                   // ✅ 前缀
```

### 2.3 日志标签

使用 `ImLogTags` 常量进行分类：

```dart
import 'package:arise_edx/features/im_v2/core/logging/im_log_tags.dart';

// 连接层
ImLogTags.xmpp         // 'XMPP' - 协议层
ImLogTags.connection   // 'Connection' - 连接管理
ImLogTags.heartbeat    // 'Heartbeat' - 心跳检测
ImLogTags.auth         // 'Auth' - 认证

// 消息层
ImLogTags.message      // 'Message' - 消息处理
ImLogTags.parser       // 'Parser' - 消息解析
ImLogTags.mam          // 'MAM' - 历史归档
ImLogTags.carbons      // 'Carbons' - 消息复制

// 会话层
ImLogTags.conversation // 'Conv' - 会话管理
ImLogTags.roster       // 'Roster' - 联系人
ImLogTags.presence     // 'Presence' - 在线状态

// 群组层
ImLogTags.muc          // 'MUC' - 多用户聊天
ImLogTags.room         // 'Room' - 群组房间
ImLogTags.member       // 'Member' - 群成员

// 基础设施
ImLogTags.db           // 'DB' - 数据库
ImLogTags.lifecycle    // 'Lifecycle' - 生命周期
ImLogTags.perf         // 'Perf' - 性能
ImLogTags.media        // 'Media' - 媒体处理

// 调试
ImLogTags.debug        // 'Debug' - 调试信息
ImLogTags.journey      // 'Journey' - 链路追踪
ImLogTags.action       // 'Action' - 操作记录
```

### 2.4 文件日志

```dart
// 文件位置: Documents/logs/im/im_YYYY-MM-DD.log
// 保留天数: 7 天自动清理

// 初始化（IM 模块启动时）
await ImFileLogger.init();

// 获取日志文件列表
final files = await ImFileLogger.getLogFiles();

// 导出日志目录路径
final path = await ImFileLogger.export();

// 关闭日志器（应用退出时）
await ImFileLogger.close();
```

**日志格式**:
```
[2025-01-15 10:30:45.123] [MAM] [DEBUG] 开始同步会话: user@server
[2025-01-15 10:30:45.456] [MAM] [INFO] ✅ 同步完成: 50 条消息
[2025-01-15 10:30:46.789] [Connection] [ERROR] 连接失败
  Error: SocketException: Connection refused
  StackTrace: #0 ...
```

### 2.5 文件日志特性

| 特性 | 说明 |
|------|------|
| **异步队列** | 不阻塞主线程，批量写入 |
| **按日期滚动** | 每天一个文件：`im_2025-01-15.log` |
| **自动清理** | 超过 7 天的日志自动删除 |
| **Error 即刷** | Error 级别立即刷盘 |
| **批量间隔** | 100ms 批量写入 |

---

## 3. 消息链路追踪

### 3.1 设计理念

MessageJourney 采用 **"正常静默，异常详报"** 的设计：

- 消息成功处理时不输出日志
- 发生错误时输出完整的处理步骤链路

### 3.2 基本使用

```dart
import 'package:arise_edx/features/im_v2/core/monitoring/message_journey.dart';

// 创建 Journey
final journey = MessageJourney.receive(messageId: 'msg_123');

// 记录处理步骤
journey.step('parse', data: {'from': 'user@server'});
journey.step('process', data: {'type': 'chat'});
journey.step('persist');
journey.step('dispatch', data: {'events': 2});

// 正常完成（静默，不输出日志）
journey.arrive();

// 或者发生错误（输出完整链路）
journey.crash(error, stackTrace);
```

### 3.3 Journey 类型

```dart
// 接收消息
MessageJourney.receive(messageId: 'msg_123')

// 发送消息
MessageJourney.send(messageId: 'local_456')

// 同步操作
MessageJourney.sync(syncId: 'mam_session_789')

// 自定义操作
MessageJourney.custom(id: 'op_123', operation: 'edit_message')
```

### 3.4 错误输出示例

```
❌ MessageJourney CRASHED [msg_123] receive
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
[0ms] → start
[2ms] → parse | {"from": "user@server"}
[5ms] → process | {"type": "chat"}
[8ms] → persist
[12ms] ❌ CRASH: DatabaseException: UNIQUE constraint failed
Stack trace:
#0 MessageRepository.insert (message_repository.dart:145)
#1 PersistenceQueue._execute (persistence_queue.dart:89)
...
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
```

### 3.5 自动追踪扩展

```dart
// 自动追踪异步操作
final result = await journey.run(() async {
  journey.step('fetch');
  final data = await fetchData();
  journey.step('process');
  return processData(data);
});
// 成功自动调用 arrive()，失败自动调用 crash()
```

---

## 4. 性能指标系统

### 4.1 指标类型

```dart
import 'package:arise_edx/features/im_v2/core/monitoring/im_metrics.dart';

// 获取指标收集器
final metrics = ref.watch(imMetricsProvider);
```

#### 流量统计

| 指标 | 说明 |
|------|------|
| `inboundMessageCount` | 入站消息数 |
| `outboundMessageCount` | 出站消息数 |
| `inboundBytes` | 入站字节数 |
| `outboundBytes` | 出站字节数 |

#### 时延统计

| 指标 | 说明 |
|------|------|
| `avgTotalLatency` | 平均处理时延 |
| `p95TotalLatency` | P95 时延 |
| `p99TotalLatency` | P99 时延 |

#### 错误统计

| 指标 | 说明 |
|------|------|
| `totalErrors` | 总错误数 |
| `errorRate` | 错误率 |
| `errorsByType` | 按类型分组 |
| `errorsBySource` | 按来源分组 |

#### 队列统计

| 指标 | 说明 |
|------|------|
| `maxQueueDepth` | 最大队列深度 |
| `totalEnqueued` | 总入队数 |
| `totalProcessed` | 总处理数 |
| `pendingInQueue` | 待处理数 |

#### 连接统计

| 指标 | 说明 |
|------|------|
| `reconnectAttempts` | 重连尝试次数 |
| `connectionFailures` | 连接失败次数 |

### 4.2 记录指标

```dart
// 记录操作时延
final watch = metrics.startOperation('message_inbound');
// ... 执行操作
metrics.endOperation('message_inbound', watch, bytes: messageSize);

// 记录错误
metrics.recordError('DatabaseException', 'MessageRepository');

// 记录队列深度
metrics.recordQueueDepth(queue.length);

// 记录重连
metrics.recordReconnectAttempt();
metrics.recordConnectionFailure();
```

### 4.3 阈值告警

```dart
// 检查阈值
final warnings = metrics.checkThresholds(config);
// 返回: ['端到端时延过高: 500ms (阈值: 300ms)', ...]

// 配置阈值 (im_config.dart)
warnTotalLatencyMs: 300     // 时延告警阈值
warnQueueDepth: 100         // 队列深度告警阈值
warnErrorRate: 0.05         // 错误率告警阈值 (5%)
```

### 4.4 初始化性能

```dart
// 获取初始化性能收集器
final perfCollector = ref.read(initPerformanceProvider);

// 开始初始化计时
perfCollector.startInit();

// 各阶段计时
perfCollector.startPhase(InitPhase.xmppConnect);
await xmppConnect();
perfCollector.endPhase(InitPhase.xmppConnect);

perfCollector.startPhase(InitPhase.rosterSync);
await syncRoster();
perfCollector.endPhase(InitPhase.rosterSync);

// 结束计时
perfCollector.endInit(success: true);
```

**初始化阶段**:

| 阶段 | 说明 |
|------|------|
| `dbPreCreate` | 数据库预创建 |
| `xmppConnect` | XMPP 连接建立 |
| `rosterSync` | Roster 同步 |
| `bookmarksSync` | Bookmarks 同步 |
| `groupJoinPinned` | 置顶群加入 |
| `groupJoinBackground` | 普通群加入（后台） |
| `mamSync` | MAM 历史同步 |
| `total` | 总耗时 |

**性能报告输出**:

```
╔══════════════════════════════════════════╗
║       IM 初始化性能报告                   ║
╠══════════════════════════════════════════╣
║ 总耗时: 1234ms ✅
╠──────────────────────────────────────────╣
║ dbPreCreate          150ms (12.2%)
║ xmppConnect          350ms (28.4%)
║ rosterSync           120ms (9.7%)
║ bookmarksSync         80ms (6.5%)
║ mamSync              534ms (43.3%)
╚══════════════════════════════════════════╝
```

---

## 5. 生命周期监控

### 5.1 组件生命周期

```dart
import 'package:arise_edx/features/im_v2/core/monitoring/im_lifecycle_monitor.dart';

final monitor = ImLifecycleMonitor.instance;

// 注册组件
monitor.registerComponent('XmppConnection');

// 标记停止中
monitor.markComponentStopping('XmppConnection');

// 注销组件
monitor.unregisterComponent('XmppConnection');
```

**组件状态**:

| 状态 | 说明 |
|------|------|
| `active` | 已创建，正常运行 |
| `stopping` | 正在停止中 |
| `disposed` | 已停止/销毁 |

### 5.2 异步任务追踪

```dart
// 开始任务
final taskId = monitor.startTask(
  'MAM_SYNC',
  'MAM 历史消息同步',
  componentName: 'DataSyncOrchestrator',
);

// 结束任务（成功）
monitor.endTask(taskId);

// 结束任务（失败）
monitor.failTask(taskId, 'Connection lost');

// 取消任务
monitor.cancelTask(taskId);
```

### 5.3 便捷追踪函数

```dart
// 自动追踪任务
await trackTask(
  'MAM_SYNC',
  '同步历史消息',
  componentName: 'DataSyncOrchestrator',
  task: () async {
    await performSync();
  },
);
// 成功自动 endTask，失败自动 failTask

// 可取消的任务
final tracked = trackCancellableTask(
  'LONG_TASK',
  '长时间任务',
  task: () async { ... },
);

// 需要时取消
tracked.cancel();
```

### 5.4 断开操作追踪

```dart
// 开始断开
final record = monitor.startDisconnect();

// 记录步骤
monitor.recordDisconnectStep('停止接收消息');
monitor.recordDisconnectStep('刷新数据库队列');
monitor.recordDisconnectStepDuration('关闭 XMPP', Duration(milliseconds: 150));

// 完成断开
monitor.endDisconnect();
// 或失败
monitor.endDisconnect(error: 'Timeout waiting for stream close');
```

### 5.5 泄漏检测

```dart
// 检查是否有泄漏
if (monitor.hasLeaks) {
  // 已停止但有活跃任务的组件
  // 或长时间运行的任务（>5分钟）
}

// 获取诊断报告
final diagnostics = monitor.getDiagnostics();
```

---

## 6. 调试设置

### 6.1 可用设置

```dart
import 'package:arise_edx/features/im_v2/core/logging/im_debug_settings.dart';

// 初始化（App 启动时）
await ImDebugSettings.initialize();

// 破坏性迁移开关（仅 Debug 模式）
// true: schema 变化时删库重建
// false: 抛异常提示手动处理
ImDebugSettings.destructiveMigrationEnabled

// IM 自动登录开关（仅 Debug 模式可关闭）
// true: Auth 登录后自动连接 IM
// false: 需手动在 Debug 页面连接
ImDebugSettings.autoLoginEnabled

// 设置开关
await ImDebugSettings.setDestructiveMigrationEnabled(true);
await ImDebugSettings.setAutoLoginEnabled(false);
```

### 6.2 使用场景

| 设置 | 场景 |
|------|------|
| `destructiveMigrationEnabled` | 开发时数据库 schema 频繁变化 |
| `autoLoginEnabled = false` | 测试不同账号切换，避免自动连接 |

---

## 7. 调试页面

### 7.1 调试页面组件

| 组件 | 文件 | 功能 |
|------|------|------|
| `DebugMetricsPanel` | `debug_metrics_panel.dart` | 统计信息面板 |
| `DebugInitPerformancePanel` | `debug_metrics_panel.dart` | 初始化性能面板 |
| `DebugLifecyclePanel` | `debug_lifecycle_panel.dart` | 生命周期面板 |
| `DebugEventLog` | `debug_event_log.dart` | 事件日志面板 |
| `DebugConnectionForm` | `debug_connection_form.dart` | 连接表单 |
| `DebugServerCapabilitiesPanel` | `debug_server_capabilities_panel.dart` | 服务器能力面板 |
| `DebugConversationList` | `debug_conversation_list.dart` | 会话列表调试 |
| `DebugChatPanel` | `debug_chat_panel.dart` | 聊天调试面板 |

### 7.2 统计面板

显示实时统计数据：

```
┌────────────────────────────────────────────────┐
│ 统计信息                              ⚠️ 2     │
├────────────────────────────────────────────────┤
│ ⚠️ 端到端时延过高: 450ms (阈值: 300ms)         │
│ ⚠️ 队列深度过高: 120 (阈值: 100)               │
├────────────────────────────────────────────────┤
│ 流量      │ 时延      │ 错误      │ 队列      │
│ 入站: 523 │ 平均: 45ms │ 总数: 3  │ 最大: 120 │
│ 出站: 128 │ P95: 120ms │ 率: 0.5% │ 待处理: 5 │
├────────────────────────────────────────────────┤
│                               [重置统计]       │
└────────────────────────────────────────────────┘
```

### 7.3 初始化性能面板

```
┌────────────────────────────────────────────────┐
│ 初始化性能                          [1234ms]   │
├────────────────────────────────────────────────┤
│ 最近一次 ✅ 成功               总耗时: 1234ms  │
│                                                │
│ [DB预创建:150ms(12%)] [XMPP连接:350ms(28%)]   │
│ [Roster:120ms(10%)] [MAM同步:534ms(43%)]      │
├────────────────────────────────────────────────┤
│ 统计 (8/10 成功)                               │
│ 平均总耗时: 1156ms                             │
│                               [重置记录]       │
└────────────────────────────────────────────────┘
```

### 7.4 生命周期面板

```
┌────────────────────────────────────────────────┐
│ 生命周期                                       │
├────────────────────────────────────────────────┤
│ 活跃组件 (5)                                   │
│ • XmppConnection      [active]    3m 25s       │
│ • MessageReceiver     [active]    3m 24s       │
│ • DataSyncOrchestrator [active]   3m 20s       │
├────────────────────────────────────────────────┤
│ 活跃任务 (2)                                   │
│ ▶️ MAM_SYNC_1        [running]   15s           │
│ ▶️ ROSTER_QUERY_2    [running]   3s            │
├────────────────────────────────────────────────┤
│ 最近完成 (5)                                   │
│ ✅ BOOKMARKS_SYNC    [success]   120ms         │
│ ❌ MAM_SYNC_CONV_3   [failed]    2.5s          │
└────────────────────────────────────────────────┘
```

---

## 8. 故障诊断流程

### 8.1 消息未送达

```
1. 检查 MessageJourney 日志
   - 搜索 "CRASHED" 关键字
   - 查看崩溃位置（parse/process/persist/dispatch）

2. 检查 PersistenceQueue
   - 查看 queue.pending 是否堆积
   - 检查是否有数据库错误

3. 检查网络连接
   - 查看 Connection 状态
   - 检查 reconnectAttempts 计数
```

### 8.2 初始化慢

```
1. 查看初始化性能报告
   - 识别耗时最长的阶段
   - 对比历史记录

2. 常见瓶颈：
   - MAM 同步时间长：检查消息量，考虑限制 catchupLimit
   - XMPP 连接慢：检查网络，考虑使用 WebSocket
   - 群聊加入慢：检查群数量，优先加入置顶群

3. 优化方向：
   - 调整 ImConfig 参数
   - 启用并行同步
   - 增加首屏优先级
```

### 8.3 内存泄漏

```
1. 检查 ImLifecycleMonitor.hasLeaks

2. 查看诊断报告：
   final diagnostics = monitor.getDiagnostics();
   // 检查 disposed 状态但有 activeTaskCount > 0 的组件
   // 检查运行时间 > 5 分钟的任务

3. 常见原因：
   - Stream 未取消订阅
   - Timer 未取消
   - 异步任务未正确取消
```

### 8.4 日志分析

```bash
# 查看今日 IM 日志
cat ~/Documents/logs/im/im_2025-01-15.log

# 搜索错误
grep "ERROR" ~/Documents/logs/im/im_2025-01-15.log

# 搜索特定标签
grep "\[MAM\]" ~/Documents/logs/im/im_2025-01-15.log

# 查看连接相关
grep "\[Connection\]" ~/Documents/logs/im/im_2025-01-15.log

# 查看链路崩溃
grep "CRASHED" ~/Documents/logs/im/im_2025-01-15.log
```

---

## 9. 最佳实践

### 9.1 日志记录

```dart
// ✅ 好：使用标签分类
imLog('连接成功', tag: ImLogTags.connection);

// ❌ 差：无标签，难以过滤
imLog('连接成功');

// ✅ 好：记录关键上下文
imLog('MAM 同步完成', tag: ImLogTags.mam);
imLog('  会话: $conversationJid', tag: ImLogTags.mam);
imLog('  消息数: $count', tag: ImLogTags.mam);

// ❌ 差：信息不完整
imLog('同步完成');
```

### 9.2 链路追踪

```dart
// ✅ 好：每个关键步骤都记录
final journey = MessageJourney.receive(messageId: msg.id);
journey.step('ingest', data: {'from': msg.from});
journey.step('parse');
journey.step('validate', data: {'type': parsed.type});
journey.step('process');
journey.step('persist', data: {'actions': actions.length});
journey.step('dispatch', data: {'events': events.length});
journey.arrive();

// ❌ 差：步骤太少，无法定位问题
final journey = MessageJourney.receive(messageId: msg.id);
// ... 处理
journey.arrive();
```

### 9.3 性能监控

```dart
// ✅ 好：测量关键操作
final watch = metrics.startOperation('mam_sync');
try {
  await performMamSync();
  metrics.endOperation('mam_sync', watch);
} catch (e) {
  metrics.endOperation('mam_sync', watch, success: false, errorType: e.runtimeType.toString());
  rethrow;
}

// ✅ 好：使用初始化阶段
perfCollector.startPhase(InitPhase.mamSync);
await syncMam();
perfCollector.endPhase(InitPhase.mamSync);
```

### 9.4 生命周期管理

```dart
// ✅ 好：完整的生命周期追踪
class MyComponent {
  void init() {
    ImLifecycleMonitor.instance.registerComponent('MyComponent');
  }

  Future<void> dispose() async {
    ImLifecycleMonitor.instance.markComponentStopping('MyComponent');
    await cleanup();
    ImLifecycleMonitor.instance.unregisterComponent('MyComponent');
  }
}

// ✅ 好：使用 trackTask 自动管理
await trackTask(
  'SYNC_DATA',
  '同步数据',
  componentName: 'MyComponent',
  task: () => performSync(),
);
```

---

## 10. 常见问题

### Q1: 日志文件在哪里？

```
位置: Documents/logs/im/
格式: im_YYYY-MM-DD.log
保留: 7 天
```

### Q2: 如何只看某个模块的日志？

```dart
// 使用标签过滤
// 在代码中：
imLog('消息', tag: ImLogTags.mam);

// 在文件中搜索：
grep "\[MAM\]" im_2025-01-15.log
```

### Q3: 性能报告在哪里看？

```dart
// 控制台：自动输出性能报告
// 调试页面：初始化性能面板
// 代码获取：
final stats = perfCollector.getAverageStats();
```

### Q4: 如何检测资源泄漏？

```dart
if (ImLifecycleMonitor.instance.hasLeaks) {
  final report = ImLifecycleMonitor.instance.getDiagnostics();
  // 检查 report['components'] 中的 disposed 但 activeTaskCount > 0 的组件
}
```

### Q5: 如何关闭自动登录进行测试？

```dart
// Debug 页面设置开关
// 或代码中：
await ImDebugSettings.setAutoLoginEnabled(false);
```

### Q6: MessageJourney 正常时不输出日志？

这是设计决策：
- **正常静默**：减少日志噪音
- **异常详报**：出问题时输出完整链路

如需调试正常流程，临时修改 `_shouldLogSuccess` 为 `true`。

---

## 附录

### A. 日志级别对照

| 级别 | API | 文件标记 | 用途 |
|------|-----|----------|------|
| DEBUG | `imLog()` | `[DEBUG]` | 详细调试信息 |
| INFO | `imLogInfo()` | `[INFO]` | 重要状态变化 |
| WARN | `imLogWarn()` | `[WARN]` | 潜在问题 |
| ERROR | `imLogError()` | `[ERROR]` | 错误，需关注 |

### B. 相关文档

- [ARCHITECTURE_OVERVIEW.md](./ARCHITECTURE_OVERVIEW.md) - 架构概述
- [CONNECTION_LIFECYCLE.md](./CONNECTION_LIFECYCLE.md) - 连接生命周期
- [DATA_SYNC_GUIDE.md](./DATA_SYNC_GUIDE.md) - 数据同步指南

### C. 配置参数

参见 `im_config.dart`:
- `warnTotalLatencyMs` - 时延告警阈值
- `warnQueueDepth` - 队列深度告警阈值
- `warnErrorRate` - 错误率告警阈值

---

*最后更新: 2025-01*
