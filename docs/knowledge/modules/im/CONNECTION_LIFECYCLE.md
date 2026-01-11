# 连接生命周期管理

> 创建时间: 2026-01-11
> 适用范围: XMPP 连接管理、重连策略、心跳检测
> 目标读者: 后端/连接层工程师、性能优化者

---

## 1. 概述

### 1.1 核心组件

```
┌─────────────────────────────────────────────────────────────────┐
│                        XmppConnection                            │
│                                                                  │
│  职责: 管理 whixp 连接生命周期，桥接应用层与 XMPP 库             │
│                                                                  │
│  ┌─────────────────┐  ┌─────────────────┐  ┌─────────────────┐  │
│  │ ReconnectManager│  │ HeartbeatManager│  │ConnectionGuardian│ │
│  │   重连调度      │  │   心跳检测      │  │   连接守护       │ │
│  └─────────────────┘  └─────────────────┘  └─────────────────┘  │
│                                                                  │
│  向上暴露: onMessage / onPresence / onIQ 事件流                  │
│           send(Stanza) 发送方法                                  │
│  向下使用: whixp 库 (TCP/WebSocket)                              │
└─────────────────────────────────────────────────────────────────┘
```

### 1.2 文件位置

| 组件 | 文件 |
|-----|------|
| `XmppConnection` | `data/infrastructure/xmpp/xmpp_connection.dart` |
| `XmppReconnectManager` | `data/infrastructure/xmpp/xmpp_reconnect_manager.dart` |
| `XmppHeartbeatManager` | `data/infrastructure/xmpp/xmpp_heartbeat_manager.dart` |
| `ConnectionGuardian` | `data/infrastructure/xmpp/connection_guardian.dart` |

---

## 2. 连接状态机

### 2.1 状态定义

```dart
enum ConnectionState {
  disconnected,  // 未连接
  connecting,    // 连接中
  connected,     // 已连接（底层 socket）
  authenticated, // 已认证（XMPP session 建立）
  disconnecting, // 断开中
}
```

### 2.2 状态转换图

```
                          ┌─────────────────┐
                          │  disconnected   │
                          └────────┬────────┘
                                   │ connect()
                                   ▼
                          ┌─────────────────┐
                          │   connecting    │
                          └────────┬────────┘
                                   │
              ┌────────────────────┼────────────────────┐
              │ 失败               │ socket 建立        │ 超时
              ▼                    ▼                    ▼
     ┌─────────────────┐  ┌─────────────────┐  ┌─────────────────┐
     │  disconnected   │  │    connected    │  │  disconnected   │
     │  (触发重连)     │  └────────┬────────┘  │  (触发重连)     │
     └─────────────────┘           │           └─────────────────┘
                                   │ SASL 认证 + session_start
                                   ▼
                          ┌─────────────────┐
                          │  authenticated  │◄────────────────┐
                          └────────┬────────┘                 │
                                   │                          │
              ┌────────────────────┼────────────────────┐     │
              │ 网络断开           │ 心跳超时           │     │
              │ 服务器关闭         │ 发送失败           │     │
              ▼                    ▼                    │     │
     ┌─────────────────┐  ┌─────────────────┐          │     │
     │  disconnecting  │  │  disconnected   │──────────┘     │
     └────────┬────────┘  │  (触发重连)     │   重连成功     │
              │           └─────────────────┘                │
              │                                              │
              └──────────────────────────────────────────────┘
                                   手动断开
                                      ↓
                          ┌─────────────────┐
                          │  disconnected   │
                          │  (不触发重连)   │
                          └─────────────────┘
```

### 2.3 关键事件

| 事件 | 来源 | 状态变化 |
|-----|------|---------|
| `session_start` | whixp | connected → authenticated |
| `disconnected` | whixp | any → disconnected |
| `connection_error` | whixp | connecting → disconnected |
| 心跳超时 | HeartbeatManager | authenticated → disconnected |
| 发送失败 | ConnectionGuardian | authenticated → disconnected |

---

## 3. 重连策略

### 3.1 断开原因分类

```dart
enum DisconnectReason {
  manual,              // 用户主动断开 → 不重连
  authenticationFailed,// 认证失败 → 不重连，需用户修正
  networkError,        // 网络问题 → 自动重连（指数退避）
  serverError,         // 服务器问题 → 有限重连（更长间隔）
  appResumed,          // 应用恢复 → 立即重连
  unknown,             // 未知原因 → 根据历史决定
}
```

### 3.2 重连决策流程

```
┌─────────────────────────────────────────────────────────────────┐
│                    scheduleReconnect(reason)                     │
├─────────────────────────────────────────────────────────────────┤
│                                                                  │
│  1. 检查是否手动断开（isManuallyDisconnected）                   │
│     └─ YES → 不重连                                              │
│                                                                  │
│  2. 检查断开原因                                                 │
│     ├─ manual → 不重连                                           │
│     ├─ authenticationFailed → 不重连（需用户修正凭证）           │
│     ├─ appResumed → 立即重连（重置计数，无延迟）                 │
│     └─ networkError/serverError/unknown → 继续下一步             │
│                                                                  │
│  3. 检查是否曾成功连接（hasConnectedSuccessfully）               │
│     └─ NO && reason == unknown → 不重连                          │
│                                                                  │
│  4. 检查重连次数                                                 │
│     └─ >= maxReconnectAttempts → 停止重连，通知用户              │
│                                                                  │
│  5. 计算延迟时间（指数退避 + 抖动）                              │
│     delay = baseDelay × 2^(attempt-1) × (1 ± 10%)                │
│     └─ 最大 300 秒                                               │
│                                                                  │
│  6. 设置定时器，延迟后执行重连                                   │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
```

### 3.3 指数退避算法

遵循 RFC 6120 (XMPP Core) 推荐策略：

```dart
// 基础延迟 × 2^(尝试次数-1)
final baseDelay = config.reconnectBaseDelaySec * pow(2, attempt - 1);

// 服务器错误使用更长间隔
final adjustedBase = reason == serverError ? baseDelay * 2 : baseDelay;

// 最大 300 秒（5 分钟）
final cappedDelay = min(adjustedBase, 300);

// ±10% 随机抖动，避免惊群效应
final jitter = (Random().nextDouble() - 0.5) * 0.2;
final finalDelay = cappedDelay * (1 + jitter);
```

**重连延迟示例（基础 2 秒）**:

| 尝试次数 | 网络错误延迟 | 服务器错误延迟 |
|---------|-------------|---------------|
| 1 | ~2s | ~4s |
| 2 | ~4s | ~8s |
| 3 | ~8s | ~16s |
| 4 | ~16s | ~32s |
| 5 | ~32s | ~64s |
| 6 | ~64s | ~128s |
| 7 | ~128s | ~256s |
| 8+ | ~256s | ~300s (上限) |

### 3.4 配置参数

| 参数 | 默认值 | 说明 |
|-----|-------|------|
| `maxReconnectAttempts` | 10 | 最大重连次数 |
| `reconnectBaseDelaySec` | 2 | 基础延迟（秒） |
| `connectionTimeoutSec` | 30 | 连接超时（秒） |

---

## 4. 心跳检测 (XEP-0199)

### 4.1 设计目标

- **检测连接存活**: TCP 半开连接无法通过 socket 状态检测
- **动态调整间隔**: UI 活跃时快速检测，后台时节省电量
- **快速失败**: 推送唤醒后快速验证连接

### 4.2 Ping 模式

```
┌─────────────────────────────────────────────────────────────────┐
│                        PingMode                                  │
├─────────────────────────────────────────────────────────────────┤
│                                                                  │
│  ┌───────────────────┐          ┌───────────────────┐           │
│  │    ACTIVE 模式    │          │    IDLE 模式      │           │
│  │                   │          │                   │           │
│  │  间隔: 30 秒      │◄────────►│  间隔: 300 秒     │           │
│  │                   │  切换    │                   │           │
│  │  场景:           │          │  场景:           │           │
│  │  - UI 活跃       │          │  - 后台运行       │           │
│  │  - 用户交互      │          │  - 无用户交互     │           │
│  └───────────────────┘          └───────────────────┘           │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
```

### 4.3 低超时模式

当收到推送通知时，需要快速验证连接是否存活：

```
┌─────────────────────────────────────────────────────────────────┐
│                    收到推送通知                                  │
│                         │                                        │
│                         ▼                                        │
│            enterLowPingTimeoutMode()                             │
│                         │                                        │
│                         ▼                                        │
│  ┌─────────────────────────────────────────────────────────────┐│
│  │  低超时模式 (lowPingTimeoutSec = 1s)                        ││
│  │                                                              ││
│  │  • 快速验证连接存活                                          ││
│  │  • 1 秒无响应即判定断开                                      ││
│  │  • 触发重连后可以快速恢复接收消息                            ││
│  └─────────────────────────────────────────────────────────────┘│
│                         │                                        │
│                         │ 一个正常周期后                         │
│                         ▼                                        │
│            _exitLowPingTimeoutMode()                             │
│                         │                                        │
│                         ▼                                        │
│            恢复正常超时 (pingTimeoutSec = 30s)                   │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
```

### 4.4 网络恢复延迟

网络切换（如 WiFi → 4G）后不立即 Ping：

```dart
void scheduleDelayedPing() {
  // 延迟 30 秒后再 Ping
  // 等待网络稳定，避免误判
  Timer(Duration(seconds: config.postConnectivityChangePingDelaySec), () {
    _sendPing();
  });
}
```

**为什么需要延迟？**
- 网络切换时连接可能暂时不稳定
- 立即 Ping 可能因暂时的网络抖动而失败
- 延迟后网络稳定，Ping 结果更准确

### 4.5 心跳流程

```
┌─────────────────────────────────────────────────────────────────┐
│                      心跳检测流程                                │
├─────────────────────────────────────────────────────────────────┤
│                                                                  │
│  1. 检查是否有未响应的 Ping                                      │
│     └─ YES → 跳过本次（上次还没回）                              │
│                                                                  │
│  2. 检查最近是否有网络活动                                       │
│     └─ 有活动（发消息等）→ 跳过本次（连接明显正常）              │
│                                                                  │
│  3. 发送 Ping                                                    │
│     <iq type="get" id="ping-xxx">                                │
│       <ping xmlns="urn:xmpp:ping"/>                              │
│     </iq>                                                        │
│                                                                  │
│  4. 设置超时定时器                                               │
│     └─ 超时时间 = lowPingTimeoutMode ? 1s : 30s                  │
│                                                                  │
│  5. 等待响应                                                     │
│     ├─ 收到响应 → 重置失败计数，连接正常                         │
│     └─ 超时 → 失败计数 +1                                        │
│                                                                  │
│  6. 检查连续失败次数                                             │
│     └─ >= 2 次 → 判定连接断开，触发重连                          │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
```

### 4.6 配置参数

| 参数 | 默认值 | 说明 |
|-----|-------|------|
| `pingEnabled` | true | 是否启用心跳 |
| `pingMinIntervalSec` | 30 | 活跃模式间隔 |
| `pingMaxIntervalSec` | 300 | 空闲模式间隔 |
| `pingTimeoutSec` | 30 | 正常超时时间 |
| `lowPingTimeoutSec` | 1 | 低超时模式时间 |
| `postConnectivityChangePingDelaySec` | 30 | 网络恢复延迟 |

---

## 5. 连接守护者

### 5.1 职责

`ConnectionGuardian` 协调心跳检测和重连，提供统一的连接状态管理：

```dart
class ConnectionGuardian {
  /// 连接是否可用（底层连接 + 健康状态）
  bool get isAvailable;

  /// 通知发送失败，可能触发重连
  void notifySendFailure(Object error);

  /// 重置冷却状态
  void resetCooldown();
}
```

### 5.2 发送失败处理

```
┌─────────────────────────────────────────────────────────────────┐
│                    消息发送失败                                  │
│                         │                                        │
│                         ▼                                        │
│            notifySendFailure(error)                              │
│                         │                                        │
│                         ▼                                        │
│  ┌─────────────────────────────────────────────────────────────┐│
│  │  1. 分类错误类型                                            ││
│  │     └─ 非网络错误（如参数错误）→ 不触发重连                  ││
│  │                                                              ││
│  │  2. 检查冷却期（5 秒）                                       ││
│  │     └─ 在冷却期内 → 跳过                                     ││
│  │                                                              ││
│  │  3. 触发重连                                                 ││
│  │     └─ 记录触发时间，调用 ReconnectManager                   ││
│  └─────────────────────────────────────────────────────────────┘│
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
```

**为什么需要冷却期？**
- 避免短时间内多次发送失败导致频繁重连
- 5 秒冷却期内只触发一次重连

---

## 6. 传输层选择

### 6.1 TCP vs WebSocket

```dart
enum XmppTransport {
  tcp,       // 原生 TCP + STARTTLS
  websocket, // WebSocket (wss://)
}
```

| 特性 | TCP | WebSocket |
|-----|-----|-----------|
| 适用场景 | 原生应用 | Web 应用、防火墙限制环境 |
| 连接建立 | 较慢（STARTTLS 握手） | 较快（HTTP 升级） |
| 兼容性 | 需要端口开放 | 可穿越代理 |
| 性能 | 略优 | 略差（帧开销） |

### 6.2 配置示例

```dart
// im_config.dart
final String xmppTcpUrl;       // host:port
final String xmppWebsocketUrl; // wss://domain:port/path
```

---

## 7. 前后台切换

### 7.1 前台 → 后台

```
┌─────────────────────────────────────────────────────────────────┐
│                      应用进入后台                                │
│                         │                                        │
│                         ▼                                        │
│  ┌─────────────────────────────────────────────────────────────┐│
│  │  1. HeartbeatManager.setIdleMode()                          ││
│  │     └─ Ping 间隔从 30s 改为 300s                             ││
│  │                                                              ││
│  │  2. 保持连接（不断开）                                       ││
│  │     └─ 可以继续接收消息                                      ││
│  │                                                              ││
│  │  3. 依赖推送通知唤醒                                         ││
│  │     └─ 收到推送 → enterLowPingTimeoutMode()                  ││
│  └─────────────────────────────────────────────────────────────┘│
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
```

### 7.2 后台 → 前台

```
┌─────────────────────────────────────────────────────────────────┐
│                      应用恢复前台                                │
│                         │                                        │
│                         ▼                                        │
│  ┌─────────────────────────────────────────────────────────────┐│
│  │  1. EventBus.emit(AppResumedEvent)                          ││
│  │                                                              ││
│  │  2. 检查连接状态                                             ││
│  │     ├─ 已连接 → setActiveMode()                              ││
│  │     └─ 已断开 → 触发重连（appResumed 原因，立即执行）        ││
│  │                                                              ││
│  │  3. HeartbeatManager.setActiveMode()                         ││
│  │     └─ Ping 间隔从 300s 改为 30s                             ││
│  │                                                              ││
│  │  4. 同步离线消息                                             ││
│  │     └─ DataSyncOrchestrator.startSync()                      ││
│  └─────────────────────────────────────────────────────────────┘│
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
```

---

## 8. 异常处理

### 8.1 ConnectionUnhealthyException

当发送消息时检测到连接可能不稳定：

```dart
class ConnectionUnhealthyException implements Exception {
  final String message;
  final bool pendingPing;   // 是否有未响应的 Ping
  final int failures;       // 连续失败次数
}
```

**触发条件**:
- 有未响应的 Ping（说明连接可能断了）
- 连续 Ping 失败次数 > 0

**处理方式**:
- 上层捕获后可以：显示警告、触发重连、稍后重试

### 8.2 认证失败

认证失败不会自动重连，需要用户修正凭证：

```dart
if (reason == DisconnectReason.authenticationFailed) {
  _hasConnectedSuccessfully = false; // 重置，防止后续误重连
  return; // 不调度重连
}
```

---

## 9. 日志追踪

### 9.1 日志标签

| 标签 | 内容 |
|-----|------|
| `Reconnect` | 重连决策和执行 |
| `Heartbeat` | 心跳发送和响应 |
| `Guardian` | 连接守护状态 |
| `XMPP` | 底层连接事件 |

### 9.2 日志示例

**重连决策**:
```
┌─────────────────────────────────────────────────────────────
│ [L5:ReconnectManager] scheduleReconnect() | reason=networkError |
│ attempts=2/10 | hasConnectedBefore=true | isManuallyDisconnected=false
│ ✅ 决策: 延迟重连 | delay=8s | 尝试 2/10 | baseDelay=4s | reason=networkError
└─────────────────────────────────────────────────────────────
```

**心跳检测**:
```
[L5:Heartbeat] 🫀 启动心跳检测 | mode=active | interval=30s | timeout=30s | maxFailures=2
[L5:Heartbeat] 🏓 发送 Ping | id=ping-1234567890 | timeout=30s | mode=active
[L5:Heartbeat] ✓ Ping 响应 | id=ping-1234567890 | type=result | failures重置为0
```

---

## 10. 最佳实践

### 10.1 发送消息前检查

```dart
// 检查连接是否可用
if (!guardian.isAvailable) {
  throw StateError('连接不可用，请稍后重试');
}

// 或者使用 shouldPingBeforeSend
if (heartbeatManager.shouldPingBeforeSend) {
  final alive = await heartbeatManager.pingNow();
  if (!alive) {
    throw ConnectionUnhealthyException('连接不稳定');
  }
}
```

### 10.2 处理发送失败

```dart
try {
  await sendMessage(stanza);
} catch (e) {
  // 通知守护者，可能触发重连
  guardian.notifySendFailure(e);

  // 消息状态改为 failed
  await updateMessageStatus(messageId, MessageStatus.failed);
}
```

### 10.3 监听连接状态

```dart
// 订阅连接状态事件
eventBus.on<ConnectionStateChanged>((event) {
  if (event.state == ConnectionState.authenticated) {
    // 连接成功，开始同步
    syncOrchestrator.startSync();
  } else if (event.state == ConnectionState.disconnected) {
    // 连接断开，显示提示
    showConnectionLostBanner();
  }
});
```

---

## 11. 配置参数汇总

### 11.1 连接相关

| 参数 | 默认值 | 说明 |
|-----|-------|------|
| `xmppTcpUrl` | 环境配置 | TCP 连接地址 |
| `xmppWebsocketUrl` | 环境配置 | WebSocket 连接地址 |
| `connectionTimeoutSec` | 30 | 连接超时 |

### 11.2 重连相关

| 参数 | 默认值 | 说明 |
|-----|-------|------|
| `maxReconnectAttempts` | 10 | 最大重连次数 |
| `reconnectBaseDelaySec` | 2 | 基础延迟 |

### 11.3 心跳相关

| 参数 | 默认值 | 说明 |
|-----|-------|------|
| `pingEnabled` | true | 是否启用 |
| `pingMinIntervalSec` | 30 | 活跃模式间隔 |
| `pingMaxIntervalSec` | 300 | 空闲模式间隔 |
| `pingTimeoutSec` | 30 | 正常超时 |
| `lowPingTimeoutSec` | 1 | 低超时模式 |
| `postConnectivityChangePingDelaySec` | 30 | 网络恢复延迟 |

---

## 12. 相关文档

| 文档 | 说明 |
|-----|------|
| `ARCHITECTURE_OVERVIEW.md` | 整体架构 |
| `DATA_SYNC_GUIDE.md` | 数据同步（包含登录后同步流程） |
| RFC 6120 | XMPP Core 规范 |
| XEP-0199 | XMPP Ping |

---

## 13. FAQ

### Q1: 为什么需要心跳检测？TCP keepalive 不够吗？

TCP keepalive 默认间隔很长（通常 2 小时），且检测到断开后无法立即通知应用层。XMPP Ping 可以：
- 使用更短的间隔（30 秒）
- 立即通知应用层断开
- 触发应用层重连逻辑

### Q2: 为什么 appResumed 立即重连而不是延迟？

用户从后台恢复前台时，期望立即看到最新消息。如果使用延迟重连，用户体验会很差。因此：
- 重置重连计数（这是"新的开始"）
- 立即执行重连（无延迟）

### Q3: 为什么网络恢复后要延迟 30 秒再 Ping？

网络切换（如 WiFi → 4G）时：
- 连接可能暂时不稳定
- 立即 Ping 可能因暂时的网络抖动而失败
- 延迟后网络稳定，Ping 结果更准确

### Q4: 连续多少次 Ping 失败才判定断开？

默认 2 次。因为：
- 1 次可能是偶发的网络抖动
- 2 次连续失败说明连接确实有问题
- 更多次数会导致检测太慢

### Q5: 如何调试连接问题？

1. 查看日志标签 `Reconnect`、`Heartbeat`、`Guardian`
2. 使用调试页面查看当前连接状态
3. 检查 ImConfig 配置参数是否合理

---

**最后更新**: 2026-01-11
