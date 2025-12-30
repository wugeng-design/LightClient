# AriseEdx IM 连接保活机制

> 更新时间: 2025-12-31
> 版本: v2.7.x

---

## 一、整体架构

```
┌─────────────────────────────────────────────────────────────────┐
│                     UI 层                                        │
│   ImConnectionBanner (生命周期监听、网络监听、连接状态展示)          │
└────────────────────────────┬────────────────────────────────────┘
                             │ EventBus
┌────────────────────────────▼────────────────────────────────────┐
│                   XmppConnection                                │
│   ┌─────────────────────┬────────────────────────┐              │
│   │ XmppHeartbeatManager│ XmppReconnectManager   │              │
│   │ (心跳检测 XEP-0199) │ (指数退避重连策略)      │              │
│   └─────────────────────┴────────────────────────┘              │
└────────────────────────────┬────────────────────────────────────┘
                             │
┌────────────────────────────▼────────────────────────────────────┐
│                       whixp 库                                   │
│            (Whitespace Keepalive 60s + SM)                      │
└─────────────────────────────────────────────────────────────────┘
```

---

## 二、保活机制清单

| # | 机制名称 | 位置 | 作用 | 参数 |
|---|---------|------|------|------|
| 1 | **XMPP Ping 心跳** | `XmppHeartbeatManager` | 主动探测连接存活 | 间隔 30s，超时 15s |
| 2 | **Whitespace Keepalive** | `whixp/Whixp()` | 防止 TCP/NAT 空闲断开 | 间隔 60s |
| 3 | **指数退避重连** | `XmppReconnectManager` | 断线后自动恢复 | 最多 5 次，2^n 秒 |
| 4 | **App 前后台检测** | `ImConnectionBanner` | 后台回前台验证/重连 | 阈值 30s |
| 5 | **网络状态监听** | `ImConnectionBanner` | 断网恢复后触发重连 | - |
| 6 | **发送前健康检查** | `XmppConnection.send()` | 避免发送到死连接 | - |
| 7 | **连接后验证** | `_verifyConnectionAfterPresence()` | 确保连接真正可用 | ping 验证 |

---

## 三、各机制详细说明

### 1. XMPP Ping 心跳检测 (XEP-0199)

**文件**: `lib/features/im_v2/data/datasources/xmpp_heartbeat_manager.dart`

**工作原理**:
- 每 **30 秒** 发送一次 `<iq type="get"><ping/></iq>`
- 超时 **15 秒** 无响应计为失败
- 连续 **2 次** 失败 → 判定连接死亡 → 触发 `onConnectionDead`

**智能跳过**:
```dart
// 近期有消息发送活动时，跳过心跳（避免浪费）
if (elapsed < interval) {
  imLog('近期有活动 (${elapsed.inSeconds}s前)，跳过心跳');
  return;
}
```

**手动验证接口**:
```dart
// 发送重要消息前可调用
final isAlive = await heartbeatManager.pingNow();
```

---

### 2. Whitespace Keepalive (whixp 内置)

**文件**: `lib/features/im_v2/data/datasources/xmpp_connection.dart:329-330`

```dart
_whixp = Whixp(
  // ...
  pingKeepAlive: true,
  pingKeepAliveInterval: 60,  // 60 秒
);
```

**作用**:
- 定期发送空格字符 `" "` 保持 TCP 连接活跃
- 防止被 NAT/防火墙断开（运营商通常 60-120s 超时）
- 比 XMPP Ping 更轻量（不需要等待响应）

---

### 3. 指数退避重连策略 (RFC 6120)

**文件**: `lib/features/im_v2/data/datasources/xmpp_reconnect_manager.dart`

**策略**:
```
延迟 = min(baseDelay * 2^(attempt-1), 300) * (1 ± 10% 抖动)
```

| 尝试次数 | 延迟（约） |
|---------|----------|
| 1 | 2s |
| 2 | 4s |
| 3 | 8s |
| 4 | 16s |
| 5 | 32s |
| 超过 5 次 | 停止，提示用户 |

**断开原因分类**:
```dart
enum DisconnectReason {
  manual,              // 用户主动断开 → 不重连
  authenticationFailed, // 认证失败 → 不重连（需用户修正）
  networkError,        // 网络问题 → 自动重连
  serverError,         // 服务器问题 → 延长间隔重连
  appResumed,          // 后台恢复 → 立即重连（重置计数）
  unknown,
}
```

**特殊处理 - `appResumed`**:
```dart
if (reason == DisconnectReason.appResumed) {
  _reconnectAttempts = 0;  // 重置计数，给用户"新体验"
  // 立即重连，无延迟
}
```

---

### 4. App 前后台生命周期检测

**文件**: `lib/features/im_v2/presentation/widgets/business/im_connection_banner.dart`

**监听方式**: `WidgetsBindingObserver.didChangeAppLifecycleState()`

**处理逻辑**:
```dart
case AppLifecycleState.paused:
case AppLifecycleState.inactive:
  _lastPausedTime = DateTime.now();  // 记录进入后台时间

case AppLifecycleState.resumed:
  final elapsed = DateTime.now().difference(_lastPausedTime);
  if (!connectionState.isConnected) {
    // 后台期间已断开 → 触发重连
    _triggerReconnect();
  } else if (elapsed > Duration(seconds: 30)) {
    // 后台超过 30s → 验证连接是否还有效
    _verifyConnectionAfterResume();
  }
```

**验证方式**: 发送 `AppResumedEvent` → `XmppConnection` 收到后执行 ping 验证

---

### 5. 网络状态监听

**文件**: `lib/features/im_v2/presentation/widgets/business/im_connection_banner.dart`

**监听方式**: `Connectivity().onConnectivityChanged`

**处理逻辑**:
```dart
void _onConnectivityChanged(List<ConnectivityResult> results) {
  final hasConnection = results.any((r) => r != ConnectivityResult.none);

  if (!hasConnection) {
    _wasDisconnected = true;  // 记录断网
    return;
  }

  // 网络恢复
  if (_wasDisconnected) {
    _wasDisconnected = false;
    if (connectionState.isConnected) {
      // 已连接但可能是假连接 → 验证
      _verifyConnectionAfterNetworkRestored();
    } else {
      // 未连接 → 触发重连
      _triggerReconnect();
    }
  }
}
```

---

### 6. 发送前健康检查

**文件**: `lib/features/im_v2/data/datasources/xmpp_connection.dart:492-506`

```dart
Future<void> send(Stanza stanza, {bool skipHealthCheck = false}) async {
  // 健康检查：有待响应的 ping 且有失败记录 → 连接可能断了
  if (!skipHealthCheck && !isConnectionHealthy) {
    throw ConnectionUnhealthyException(
      '连接可能已断开，请稍后重试',
      pendingPing: _heartbeatManager.hasPendingPing,
      failures: _heartbeatManager.consecutiveFailures,
    );
  }
  // ...发送消息
}
```

**`isConnectionHealthy` 条件**:
```dart
bool get isConnectionHealthy {
  if (!isConnected) return false;
  // 有待响应的 ping 且有失败记录 → 不健康
  if (_heartbeatManager.hasPendingPing &&
      _heartbeatManager.consecutiveFailures > 0) {
    return false;
  }
  return true;
}
```

---

### 7. 连接后验证

**文件**: `lib/features/im_v2/data/datasources/xmpp_connection.dart:903-939`

**触发时机**:
- `startSession` 事件后
- `AppResumedEvent` 收到后
- `NetworkRestoredEvent` 收到后

**验证方式**:
```dart
void _verifyConnectionAfterPresence() {
  Future.microtask(() async {
    await Future.delayed(Duration(milliseconds: 500));  // 等待 Presence 到达

    final isAlive = await _heartbeatManager.pingNow();
    if (isAlive) {
      _eventBus.emit(ConnectionVerified(jid: _currentJid));
    } else {
      _eventBus.emit(ConnectionUnstable(reason: '服务器无响应'));
    }
  });
}
```

---

## 四、配置参数汇总

**文件**: `lib/features/im_v2/core/im_config.dart`

| 参数 | 值 | 说明 |
|-----|-----|------|
| `pingEnabled` | `true` | 启用心跳检测 |
| `pingIntervalSec` | **30** | 心跳间隔 |
| `pingTimeoutSec` | 15 | 心跳超时 |
| `maxReconnectAttempts` | 5 | 最大重连次数 |
| `reconnectBaseDelaySec` | 2 | 重连基础延迟 |
| `pingKeepAliveInterval` | 60 | whixp 空格保活间隔 |

---

## 五、事件流向图

```
[App 后台恢复]
      │
      ▼
ImConnectionBanner.didChangeAppLifecycleState()
      │
      ▼ 发送 AppResumedEvent
      │
XmppConnection._onAppResumed()
      │
      ▼ 执行 _verifyConnectionAfterPresence()
      │
      ▼ pingNow()
      │
  ┌───┴───┐
  │       │
成功     超时
  │       │
  ▼       ▼
ConnectionVerified  ConnectionUnstable
      │                    │
      ▼                    ▼
 继续正常使用        UI 显示警告/触发重连
```

---

## 六、已知问题与风险

| 问题 | 风险等级 | 状态 | 说明 |
|-----|---------|------|------|
| whixp bug: connectionFailure 状态几乎不触发 | P1 | 已变通 | 同时监听 killed 状态 |
| whixp bug: async handler 不 await | P2 | 已变通 | 所有 handler 加 try-catch |
| iOS 后台悬挂限制 | - | 系统限制 | 进后台约 30s 后 socket 断开 |
| Android 运营商 NAT 超时 | - | 已处理 | 30s ping + 60s whitespace |

详细 whixp bug 列表见: `docs/knowledge/vendor/whixp/WHIXP_EVENTS.md`

---

## 七、与业界标准对比

| 特性 | AriseEdx | WhatsApp | Telegram | 微信 |
|-----|----------|----------|----------|------|
| 心跳间隔 | 30s | 30-60s | 30s | 30-60s |
| Whitespace Keepalive | 60s | 有 | 有 | 有 |
| 断线重连 | 指数退避 | 指数退避 | 指数退避 | 指数退避 |
| 前后台感知 | 有 | 有 | 有 | 有 |
| 网络状态监听 | 有 | 有 | 有 | 有 |

---

## 八、总结

**做得好的**:
1. 多层保活机制：XMPP Ping + Whitespace Keepalive 双保险
2. 完整的重连策略：指数退避 + 错误分类 + 最大次数限制
3. 生命周期感知：前后台、网络状态变化都有处理
4. 发送前检查：避免发送到"假连接"
5. 连接后验证：确保连接真正可用

**需要关注的**:
1. iOS 后台限制无法完全解决，只能做到"回前台快速恢复"
2. whixp 库有若干 bug，我们通过变通方案规避
3. 后续可考虑增加 Stream Management (XEP-0198) 支持消息可靠性

---

## 相关文档

- [WHIXP_EVENTS.md](../vendor/whixp/WHIXP_EVENTS.md) - whixp 事件定义与 bug 分析
- [ROADMAP.md](../../../openspec/ROADMAP.md) - 技术债务跟踪
