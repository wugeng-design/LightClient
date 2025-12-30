# whixp 事件定义参考

> 本文档定义了 whixp 库实际发出的所有事件，以及正确的监听方式。
>
> **重要**：在添加新的事件监听前，请先查阅本文档确认事件名称。

---

## 事件速查表

| 事件名 | 数据类型 | 触发时机 | 使用频率 |
|--------|----------|----------|----------|
| `state` | `TransportState` | 连接状态变化 | 高 |
| `streamNegotiated` | `void` | 连接协商完成（可用） | 高 |
| `failedAuthentication` | `String` | SASL 认证失败 | 高 |
| `connectionFailure` | `Object` | TCP/TLS 连接失败 | 高 |
| `streamError` | `StreamError` | XMPP 流错误 | 中 |
| `message` | `Message` | 收到消息 | 高 |
| `presence` | `Presence` | 收到在线状态 | 高 |
| `iq` | `IQ` | 收到 IQ 请求/响应 | 高 |
| `startSession` | `void` | 会话开始 | 中 |
| `endSession` | `void` | 会话结束 | 低 |
| `legacyProtocol` | `void` | 检测到旧协议 | 低 |

---

## 常见错误事件名

以下事件名**不存在**，请使用正确的替代：

| 错误事件名 | 正确事件名 | 说明 |
|------------|------------|------|
| `'disconnected'` | `'state'` + `TransportState.disconnected` | 需监听 state 事件并判断值 |
| `'connected'` | `'state'` + `TransportState.connected` | 同上 |
| `'failed'` | `'connectionFailure'` 或 `'state'` | 根据场景选择 |
| `'authFailed'` | `'failedAuthentication'` | 拼写不同 |

---

## 详细事件说明

### 1. `state` - 连接状态变化

**最重要的事件**，用于跟踪连接生命周期。

```dart
whixp.addEventHandler<TransportState>('state', (state) {
  switch (state) {
    case TransportState.pickingAddress:
      // DNS 解析中
      break;
    case TransportState.connecting:
      // TCP 连接中
      break;
    case TransportState.connected:
      // TCP 已连接（TLS 前）
      break;
    case TransportState.tlsSuccess:
      // TLS 握手成功
      break;
    case TransportState.connectionFailure:
      // 连接失败
      break;
    case TransportState.reconnecting:
      // 正在重连
      break;
    case TransportState.disconnected:
      // 正常断开
      break;
    case TransportState.killed:
      // 强制断开（abort）
      break;
    case TransportState.terminated:
      // 终止（未使用）
      break;
  }
});
```

**TransportState 枚举值**（定义于 `whixp/lib/src/enums.dart`）：

| 状态 | 说明 | 实际触发情况 |
|------|------|-------------|
| `pickingAddress` | DNS 解析阶段 | 正常触发 |
| `connecting` | TCP 连接建立中 | 正常触发 |
| `connected` | TCP 已连接 | 正常触发 |
| `tlsSuccess` | TLS 握手成功 | 正常触发 |
| `connectionFailure` | 连接失败 | **几乎不触发**（见下文） |
| `reconnecting` | 重连中 | **需设置 reconnectionPolicy** |
| `disconnected` | 正常断开 | 正常触发 |
| `killed` | 强制断开 | 正常触发（**连接失败时也用此状态**） |
| `terminated` | 终止（保留） | 未使用 |

### 重要：状态触发的陷阱

**`connectionFailure` 状态几乎不会触发**

由于 whixp 代码逻辑问题：
1. 连接失败时先调用 `handleError()` → `hangup()` → `abort(state=killed)`
2. 然后再调用 `abort(state=connectionFailure)`
3. 但此时 `_connecta` 已被销毁为 null
4. `abort()` 检查 `if (_connecta != null)` 失败，不发出 `connectionFailure` 状态

实际连接失败时的事件序列：
```
connectionFailure 事件（带错误信息）
     ↓
state = killed（不是 connectionFailure！）
```

**`reconnecting` 状态需要配置**

只有设置了 `reconnectionPolicy` 参数时才会触发：
```dart
Whixp(
  // ...
  reconnectionPolicy: RandomBackoffReconnectionPolicy(5, 30),
);
```

如果不设置（或设为 null），whixp 不会自动重连，也不会发出 `reconnecting` 状态。

---

### 2. `streamNegotiated` - 连接就绪

连接完全建立，可以开始收发消息。

```dart
whixp.addEventHandler('streamNegotiated', (_) {
  print('连接就绪，可以收发消息');
});
```

**触发条件**：TCP + TLS + SASL + 资源绑定 + SM 全部完成后。

---

### 3. `failedAuthentication` - 认证失败

SASL 认证失败时触发。

```dart
whixp.addEventHandler<String>('failedAuthentication', (reason) {
  print('认证失败: $reason');
  // 常见 reason: "Invalid username or password"
});
```

**注意**：事件名是 `failedAuthentication`，不是 `authFailed`。

---

### 4. `connectionFailure` - 连接失败

TCP/TLS 层连接失败时触发。

```dart
whixp.addEventHandler<Object>('connectionFailure', (error) {
  print('连接失败: $error');
  // 可能是 SocketException, TimeoutException 等
});
```

---

### 5. `streamError` - XMPP 流错误

服务器返回流级别错误。

```dart
whixp.addEventHandler<StreamError>('streamError', (error) {
  print('流错误: ${error.condition}');
  // 常见: conflict, not-authorized, host-unknown
});
```

---

### 6. `message` / `presence` / `iq` - Stanza 事件

收到 XMPP stanza 时触发。

```dart
whixp.addEventHandler<Message>('message', (message) {
  print('收到消息: ${message?.body}');
});

whixp.addEventHandler<Presence>('presence', (presence) {
  print('在线状态: ${presence?.from} - ${presence?.type}');
});

whixp.addEventHandler<IQ>('iq', (iq) {
  print('IQ: ${iq?.type} - ${iq?.id}');
});
```

---

### 7. `startSession` / `endSession` - 会话事件

```dart
whixp.addEventHandler('startSession', (_) {
  print('会话开始');
});

whixp.addEventHandler('endSession', (_) {
  print('会话结束');
});
```

---

## 典型监听模式

### 完整连接监控

```dart
void setupEventHandlers(Whixp whixp) {
  // 状态变化
  whixp.addEventHandler<TransportState>('state', (state) {
    log('Transport 状态: $state');

    if (state == TransportState.disconnected ||
        state == TransportState.killed) {
      // 处理断开
    }
  });

  // 连接就绪
  whixp.addEventHandler('streamNegotiated', (_) {
    log('连接就绪');
  });

  // 认证失败
  whixp.addEventHandler<String>('failedAuthentication', (reason) {
    log('认证失败: $reason');
  });

  // 连接失败
  whixp.addEventHandler<Object>('connectionFailure', (error) {
    log('连接失败: $error');
  });

  // 流错误
  whixp.addEventHandler<StreamError>('streamError', (error) {
    log('流错误: ${error.condition}');
  });
}
```

---

## 源码位置

事件发出位置参考：

| 事件 | 源文件 |
|------|--------|
| `state` | `whixp/lib/src/transport.dart:176` |
| `streamNegotiated` | `whixp/lib/src/client.dart:295` |
| `failedAuthentication` | `whixp/lib/src/plugins/mechanisms/feature.dart:232` |
| `connectionFailure` | `whixp/lib/src/transport.dart:368` |
| `streamError` | `whixp/lib/src/whixp.dart:488` |
| `message` | `whixp/lib/src/whixp.dart:483` |
| `presence` | `whixp/lib/src/whixp.dart:511` |
| `iq` | `whixp/lib/src/whixp.dart:529` |
| `startSession` | `whixp/lib/src/session.dart:37,72,97` |
| `endSession` | `whixp/lib/src/transport.dart:391` |

---

## whixp 内部 Bug 分析

> ⚠️ 以下是 whixp 库本身的潜在问题，可能导致上层应用收不到某些事件或错误。
> 在使用 whixp 时需要了解这些限制，并在应用层做好防护。

### Bug 1: Handler.match() 不 await async callbacks

**位置**: `whixp/lib/src/handler/handler.dart:68`

```dart
bool match(Packet packet) {
  for (final matcher in _matchers) {
    if (matcher.match(packet)) {
      callback.call(packet);  // ❌ 不 await！
      return true;
    }
  }
  return false;
}
```

**影响**:
- 如果 callback 是 async 函数且抛出异常，会变成 **unhandled Future error**
- 上层应用可能收不到某些错误，错误会"静默消失"
- 例如：TLS 握手失败时，异常可能不会正确传递

**应用层防护**:
```dart
// 在 async callback 中显式捕获异常
whixp.registerHandler(
  Handler('my_handler', (packet) async {
    try {
      await processPacket(packet);
    } catch (e, stack) {
      // 必须在这里处理，否则异常会丢失
      log('Handler 异常: $e\n$stack');
    }
  })..packet('some_packet'),
);
```

---

### Bug 2: Eventius.emit() 对返回 Future 的 handler 不 await

**位置**: `whixp/lib/src/handler/eventius.dart:128-137`

```dart
FutureOr<void> emit<B>(String event, [B? data]) async {
  for (final handler in handlerContainer) {
    if (handler is Future) {  // ❌ 错误的检查！handler 是函数，不是 Future
      await synchronized(() => handler.call(data));
    } else {
      handler.call(data);  // ❌ 即使 handler 返回 Future 也不 await
    }
  }
}
```

**影响**:
- 所有返回 `Future` 的事件处理器都不会被 await
- 事件处理器中的异常会变成 unhandled Future error
- 事件处理顺序可能不符合预期

**应用层防护**:
```dart
// 在事件处理器中显式捕获异常
whixp.addEventHandler<TransportState>('state', (state) async {
  try {
    await handleState(state);
  } catch (e, stack) {
    log('事件处理异常: $e\n$stack');
  }
});
```

---

### Bug 3: connectionFailure 状态几乎不触发

**位置**: `whixp/lib/src/connection.dart:118-122`

```dart
try {
  // ...连接代码
} catch (exception) {
  handleError(exception);  // 1. 先调用 handleError
  abort(
    callback: onConnectionFailure,
    state: TransportState.connectionFailure,  // 3. 想触发 connectionFailure
  );
}
```

但 `abort()` 检查 `if (_connecta != null)` (connection.dart:374)
而 `handleError()` → `hangup()` → `_connecta?.destroy()` 会清空 `_connecta`

**实际行为**:
```
connectionFailure 事件（带错误信息）  ✅ 触发
     ↓
state = killed                        ✅ 触发（不是 connectionFailure！）
state = connectionFailure             ❌ 不触发（_connecta 已为 null）
```

**应用层防护**:
```dart
// 同时监听 connectionFailure 事件和 killed 状态
whixp.addEventHandler<Object>('connectionFailure', (error) {
  log('连接失败: $error');
  _handleConnectionError(error);
});

whixp.addEventHandler<TransportState>('state', (state) {
  if (state == TransportState.killed) {
    // 连接失败时通常会收到 killed 而不是 connectionFailure
    _handleDisconnect();
  }
});
```

---

### Bug 4: once() 会清掉同事件的所有 handler

**位置**: `whixp/lib/src/handler/eventius.dart:111`

```dart
handlerContainer.add(
  (A? data) async {
    handler.call(data);
    off(event);  // ❌ 删除整个事件的所有 handler！
  },
);
```

**影响**:
- `once()` 注册的一次性 handler 触发后会调用 `off(event)`
- 但 `off()` 删除的是该事件的**所有** handler，不只是这一个
- 如果同一个事件有多个 handler，once 触发后会意外清掉其他 handler

**应用层防护**:
```dart
// 避免对同一事件混用 on() 和 once()
// 或者使用普通 on() + 手动移除的方式模拟 once
late void Function() removeListener;
removeListener = whixp.addEventHandler('someEvent', (data) {
  handleOnce(data);
  removeListener();  // 只移除自己
});
```

---

### Bug 5: Socket error 丢失 stack trace

**位置**: `whixp/lib/src/transport.dart:168`

```dart
onError: (exception, trace) => _handleError(exception),  // trace 被忽略
```

**影响**:
- 调试时会丢失堆栈信息
- 难以定位 socket 层错误的根本原因

**应用层防护**:
- 无法在应用层解决，需要 whixp 修复
- 可以通过日志记录尽可能多的上下文信息

---

## 防护建议总结

### 1. 所有 async 回调必须 try-catch

```dart
whixp.addEventHandler<T>('event', (data) async {
  try {
    await handleEvent(data);
  } catch (e, stack) {
    imLogError('事件处理失败', error: e, stackTrace: stack);
  }
});
```

### 2. 连接失败检测：双重监听

```dart
void setupConnectionMonitoring(Whixp whixp) {
  // 监听 connectionFailure 事件
  whixp.addEventHandler<Object>('connectionFailure', (error) {
    handleConnectionError(error);
  });

  // 同时监听 state = killed（连接失败时更可靠）
  whixp.addEventHandler<TransportState>('state', (state) {
    switch (state) {
      case TransportState.killed:
      case TransportState.disconnected:
      case TransportState.connectionFailure:  // 保留以防未来修复
      case TransportState.terminated:
        handleDisconnect(state);
        break;
      default:
        break;
    }
  });
}
```

### 3. 避免使用 once()

```dart
// ❌ 不推荐：可能影响其他 handler
whixp.addEventHandler('event', handler, once: true);

// ✅ 推荐：手动管理移除
late void Function() removeListener;
removeListener = whixp.addEventHandler('event', (data) {
  handleOnce(data);
  removeListener();
});
```

### 4. 设置全局 Future 错误处理

```dart
// 在 main() 中设置，捕获所有 unhandled Future errors
runZonedGuarded(() {
  runApp(MyApp());
}, (error, stack) {
  log('Unhandled error: $error\n$stack');
  // 上报到错误监控系统
});
```

---

**最后更新**: 2024-12-30
