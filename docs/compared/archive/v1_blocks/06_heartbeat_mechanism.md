# Block 06: 心跳机制 (XEP-0199 + XEP-0198)

> 对比 Conversations、whixp、arise_edx 的心跳检测实现

---

## 1. 功能概述

心跳机制用于检测 XMPP 连接是否存活。有两种主要方式：

1. **XEP-0199 XMPP Ping**: 发送 `<iq type="get"><ping/></iq>`，等待 `<iq type="result">`
2. **XEP-0198 SM Request**: 发送 `<r/>`，等待 `<a h="..."/>`（更轻量，包含确认机制）

---

## 2. 三方实现对比

### 2.1 Conversations - SM 优先策略

**文件**: `xmpp/manager/PingManager.java` (60 行)

```java
public class PingManager extends AbstractManager {

    // 检测连接存活
    public void ping() {
        // ⭐ 优先使用 SM Request (XEP-0198)
        if (connection.getStreamFeatures().sm()) {
            this.connection.sendRequestStanza();  // 发送 <r/>
        } else {
            // 回退到 XEP-0199 Ping
            this.connection.sendIqPacket(new Iq(Iq.Type.GET, new Ping()));
        }
    }

    // Ping 特定地址
    public ListenableFuture<Iq> ping(final Jid address) {
        final var iq = new Iq(Iq.Type.GET, new Ping());
        iq.setTo(address);
        return this.connection.sendIqPacket(iq);
    }

    // Ping 并执行回调
    public void ping(final Runnable runnable) {
        final var pingFuture = this.connection.sendIqPacket(new Iq(Iq.Type.GET, new Ping()));
        Futures.addCallback(pingFuture, new FutureCallback<>() {
            @Override
            public void onSuccess(Iq result) {
                runnable.run();
            }

            @Override
            public void onFailure(final Throwable t) {
                if (t instanceof TimeoutException) {
                    return;  // 超时不执行
                }
                runnable.run();  // 其他错误也执行
            }
        });
    }

    // 响应 Ping 请求
    public void pong(final Iq packet) {
        this.connection.sendResultFor(packet);
    }
}
```

**关键设计**:
- SM 可用时使用 `<r/>`（更轻量，还能同步消息确认）
- 不可用时回退到 XEP-0199 Ping
- 心跳调度由上层 `XmppConnectionService` 控制

### 2.2 whixp - 双层实现

**Transport 层** (`transport.dart:85-94, 305-315`):

```dart
// 配置项
bool pingKeepAlive = true,  // 是否启用 SM Request 心跳
int pingKeepAliveInterval = 180,  // 间隔（秒）

// 启动 SM Request 心跳
void _startKeepAlive() {
  Log.instance.info('Starting Ping keep alive...');
  if (pingKeepAlive) {
    _keepAliveTimer = Timer.periodic(
      Duration(seconds: pingKeepAliveInterval),
      (_) => send(const SMRequest()),  // 发送 <r/>
    );
  }
}
```

**Ping 插件** (`lib/src/plugins/ping/ping.dart`):

```dart
/// XEP-0199 Ping Stanza
class PingStanza extends IQStanza {
  const PingStanza();

  @override
  XmlElement toXML() {
    final builder = WhixpUtils.makeGenerator();
    builder.element('ping', attributes: {'xmlns': namespace});
    return builder.buildDocument().rootElement;
  }
}

/// Ping 工具类
class PingManager {
  // 创建服务器 Ping
  static IQ createServerPing(String serverDomain) {
    return IQ(generateID: true)
      ..type = 'get'
      ..to = JabberID(serverDomain)
      ..payload = const PingStanza();
  }

  // 创建用户 Ping
  static IQ createUserPing(String userJid) {
    return IQ(generateID: true)
      ..type = 'get'
      ..to = JabberID(userJid)
      ..payload = const PingStanza();
  }
}
```

### 2.3 arise_edx - 完整业务层实现

**文件**: `data/datasources/xmpp_heartbeat_manager.dart` (279 行)

```dart
/// 心跳管理器
class XmppHeartbeatManager {
  final ImConfig _config;
  final void Function(String pingId) _onSendPing;
  final void Function() _onConnectionDead;

  Timer? _pingTimer;
  Timer? _pingTimeoutTimer;
  String? _pendingPingId;
  int _consecutivePingFailures = 0;
  static const int _maxPingFailures = 2;  // 连续失败阈值

  // 最后网络活动时间（用于智能跳过）
  DateTime? _lastActivityTime;

  // 启动心跳
  void start() {
    if (!_config.pingEnabled) return;
    stop();

    final interval = Duration(seconds: _config.pingIntervalSec);
    _pingTimer = Timer.periodic(interval, (_) => _sendPing());
  }

  // 发送 Ping
  void _sendPing() {
    // ⭐ 智能跳过：有未响应的 ping
    if (_pendingPingId != null) {
      return;
    }

    // ⭐ 智能跳过：近期有网络活动
    final lastActivity = _lastActivityTime;
    if (lastActivity != null) {
      final elapsed = DateTime.now().difference(lastActivity);
      if (elapsed < Duration(seconds: _config.pingIntervalSec)) {
        return;  // 连接明显正常，跳过
      }
    }

    // 发送 Ping
    final pingId = 'ping-${DateTime.now().millisecondsSinceEpoch}';
    _pendingPingId = pingId;
    _onSendPing(pingId);

    // 设置超时
    _pingTimeoutTimer = Timer(
      Duration(seconds: _config.pingTimeoutSec),
      () => _onPingTimeout(pingId),
    );
  }

  // 处理 Ping 响应
  bool handlePingResponse(String? id, String? type) {
    if (id == _pendingPingId && (type == 'result' || type == 'error')) {
      _pingTimeoutTimer?.cancel();
      _pendingPingId = null;
      _consecutivePingFailures = 0;  // 重置失败计数
      return true;
    }
    return false;
  }

  // Ping 超时处理
  void _onPingTimeout(String pingId) {
    if (_pendingPingId != pingId) return;

    _consecutivePingFailures++;
    _pendingPingId = null;

    // 连续失败触发断开
    if (_consecutivePingFailures >= _maxPingFailures) {
      stop();
      _onConnectionDead();  // 触发重连
    }
  }

  // ⭐ 立即 Ping（用于验证连接）
  Future<bool> pingNow() async {
    // 发送 ping 并等待响应或超时
  }

  // 通知网络活动（发送消息时调用）
  void notifyActivity() {
    _lastActivityTime = DateTime.now();
    _consecutivePingFailures = 0;
  }
}
```

---

## 3. 功能对比矩阵

| 功能 | Conversations | whixp | arise_edx | 状态 |
|------|---------------|-------|-----------|------|
| **XEP-0199 Ping** | ✅ | ✅ | ✅ | 完整 |
| **XEP-0198 SM Request** | ✅ 优先 | ✅ | ❌ 未使用 | 可优化 |
| **定时心跳** | ✅ | ✅ | ✅ | 完整 |
| **超时检测** | ✅ | ❌ | ✅ | arise_edx 更完善 |
| **连续失败断开** | ✅ | ❌ | ✅ (2次) | 完整 |
| **智能跳过（近期活动）** | ❌ | ❌ | ✅ | arise_edx 独有 |
| **立即 Ping** | ✅ | ✅ | ✅ | 完整 |
| **响应 Pong** | ✅ pong() | ❌ | ⚠️ 需验证 | 待检查 |
| **配置化** | ✅ | ✅ | ✅ | 完整 |

---

## 4. 心跳策略对比

### 4.1 优先级策略

| 项目 | 策略 |
|------|------|
| Conversations | SM 可用时用 `<r/>`，否则用 Ping IQ |
| whixp | 默认使用 SM Request，Ping 需手动调用 |
| arise_edx | 仅使用 Ping IQ |

### 4.2 SM Request vs Ping IQ

| 维度 | SM Request `<r/>` | Ping IQ |
|------|-------------------|---------|
| **协议** | XEP-0198 | XEP-0199 |
| **大小** | 4 字节 | ~50 字节 |
| **响应** | `<a h="N"/>` (含确认) | `<iq type="result"/>` |
| **额外价值** | 同步 stanza 确认 | 无 |
| **兼容性** | 需 SM 协商成功 | 所有服务器 |

### 4.3 改进建议

arise_edx 可以采用 Conversations 的策略：

```dart
void sendHeartbeat() {
  if (StreamManagement.isEnabled) {
    // 优先使用 SM Request
    Transport.instance().send(const SMRequest());
  } else {
    // 回退到 Ping IQ
    _sendPingIQ();
  }
}
```

---

## 5. 智能跳过机制

arise_edx 独有的优化：

```
收到/发送消息
    ↓
notifyActivity() → _lastActivityTime = now
    ↓
定时器触发 _sendPing()
    ↓
检查: now - _lastActivityTime < interval?
    │
    ├─ 是 → 跳过心跳（连接明显正常）
    │
    └─ 否 → 发送 Ping
```

**优势**:
- 减少不必要的网络流量
- 降低服务器负载
- 用户活跃时不打扰

---

## 6. 断开判定流程

```
发送 Ping
    ↓ 等待响应
    ├─ 收到响应 → 重置 consecutivePingFailures
    │
    └─ 超时
         ↓
    consecutivePingFailures++
         ↓
    >= maxPingFailures (2)?
         │
         ├─ 是 → onConnectionDead() → 触发重连
         │
         └─ 否 → 等待下次心跳
```

---

## 7. 配置参数

| 参数 | Conversations | whixp | arise_edx | 说明 |
|------|---------------|-------|-----------|------|
| 心跳间隔 | - | 180s | `pingIntervalSec` | 发送间隔 |
| 超时时间 | - | - | `pingTimeoutSec` | 响应超时 |
| 最大失败次数 | - | - | 2 | 触发断开 |
| 启用开关 | - | `pingKeepAlive` | `pingEnabled` | 是否启用 |

---

## 8. 文件索引

| 项目 | 文件 | 职责 |
|------|------|------|
| Conversations | `xmpp/manager/PingManager.java` | Ping 管理 |
| Conversations | `services/XmppConnectionService.java` | 心跳调度 |
| whixp | `lib/src/transport.dart` | SM Request 心跳 |
| whixp | `lib/src/plugins/ping/ping.dart` | XEP-0199 Ping |
| arise_edx | `data/datasources/xmpp_heartbeat_manager.dart` | 心跳管理 |
| arise_edx | `core/im_config.dart` | 心跳配置 |

---

## 9. 总结

| 维度 | 评估 |
|------|------|
| **功能完整性** | ✅ XEP-0199 Ping 完整实现 |
| **超时检测** | ✅ 完善的超时和失败计数 |
| **智能优化** | ✅ 独有的活动感知跳过机制 |
| **可改进点** | SM Request 支持（更轻量） |

**arise_edx 的心跳实现已满足生产需求，可考虑增加 SM Request 支持以优化性能。**

---

**最后更新**: 2026-01-01
