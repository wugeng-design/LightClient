# Flutter工程中whixp的使用方式

> **文档目的**：总结Flutter工程中如何使用whixp库  
> **位置**：`arise_edx/lib/features/im/data/datasources/xmpp_datasource_native.dart`  
> **最后更新**：2025-11-13

---

## 📋 概述

Flutter工程使用whixp库实现XMPP功能，主要用于**Native平台**（Mobile/Desktop）。Web平台使用Strophe.js。

**实现位置**：
- `XmppDataSourceNative` - Native平台实现
- `XmppDataSourceWeb` - Web平台实现（不使用whixp）

---

## 🔌 1. 连接和初始化

### 1.1 创建Whixp实例

```dart
_whixp = Whixp(
  jabberID: jid,                    // 用户JID（格式：user@domain）
  password: password,              // 密码
  host: host,                      // 服务器地址
  port: port,                      // 端口（默认5222）
  useTLS: useTLS,                 // 是否使用TLS（STARTTLS）
  context: securityContext,       // SecurityContext（证书验证）
  onBadCertificateCallback: onBadCertificateCallback, // 证书验证回调
  internalDatabasePath: whixpDatabasePath, // Hive数据库路径（必需）
  logger: Log(...),               // 日志配置
  reconnectionPolicy: null,       // 禁用自动重连（手动处理）
);
```

### 1.2 初始化Hive存储（必需）

whixp内部使用Hive作为持久化存储，**必须在创建Whixp实例前初始化**：

```dart
// 1. 获取存储路径
final storagePath = await _getWhixpStoragePath();

// 2. 验证存储路径
await _verifyStoragePath(storagePath);

// 3. 初始化Hive
Hive.init(storagePath);

// 4. 为每个连接生成独立的数据库路径
final whixpDatabasePath = _generateWhixpDatabasePath(storagePath, jid);
```

### 1.3 连接流程

```dart
// 1. 设置事件监听器（必须在connect()之前）
_whixp!.addEventHandler('streamNegotiated', (event) {
  // 流协商完成
  _isConnected = true;
  _whixp!.sendPresence(); // 发送初始Presence
});

_whixp!.addEventHandler('authSuccess', (event) {
  // 认证成功
  _isConnected = true;
});

// 2. 调用connect()（同步方法，但连接是异步的）
_whixp!.connect();

// 3. 等待连接完成（通过事件监听器）
await connectCompleter.future.timeout(Duration(seconds: 10));
```

---

## 📨 2. 发送消息

### 2.1 发送文本消息

```dart
_whixp!.sendMessage(
  JabberID(to),      // 目标JID
  body: body,        // 消息内容
  type: messageType, // 消息类型（chat、groupchat等）
);
```

**注意**：
- whixp的`sendMessage`方法会自动生成消息ID
- 无法直接获取生成的消息ID
- 需要自己生成ID并监听消息确认

### 2.2 消息发送流程

```dart
// 1. 生成消息ID（UUID）
final messageId = const Uuid().v4();

// 2. 发送消息
_whixp!.sendMessage(JabberID(to), body: body, type: type);

// 3. 监听消息确认（通过message事件）
_whixp!.addEventHandler<Message>('message', (Message? message) {
  // 检查是否是消息确认
  if (message?.id == messageId) {
    // 消息已送达
  }
});
```

---

## 📥 3. 接收消息

### 3.1 监听消息事件

```dart
_whixp!.addEventHandler<Message>('message', (Message? message) {
  if (message == null) return;
  
  final from = message.from?.toString() ?? '';
  final to = message.to?.toString() ?? '';
  final body = message.body ?? '';
  final id = message.id ?? '';
  final type = message.type ?? 'chat';
  
  // 处理消息...
});
```

### 3.2 消息类型判断

```dart
// 检查是否是MAM result消息
final mamResults = message.get<MAMResult>();
if (mamResults.isNotEmpty) {
  // 这是MAM查询返回的历史消息
  for (final payload in mamResults) {
    final forwardedMessage = payload.forwarded?.actual;
    // 解析历史消息...
  }
} else {
  // 这是普通实时消息
  // 处理实时消息...
}
```

---

## 📜 4. MAM查询（历史消息）

### 4.1 当前实现（使用MAM 2.0）

```dart
// 1. 创建过滤器
final filter = MAM().createFilter(
  wth: withJid,                    // 与特定JID的对话（可选）
  end: before?.toIso8601String(),  // 结束时间（可选）
);

// 2. 创建分页（RSM）
final rsm = RSMSet(max: limit);

// 3. 发送MAM查询
await MAM.queryArchive(
  filter: filter,
  pagination: rsm,
  callback: (IQ iq) {
    // IQ响应回调
    if (iq.payload is MAMFin) {
      final fin = iq.payload as MAMFin;
      // 处理fin元素...
    }
  },
  failureCallback: (error) {
    // 错误处理
  },
  timeout: 30,
);

// 4. 监听MAM result消息（异步发送）
_whixp!.addEventHandler<Message>('message', (Message? message) {
  final mamResults = message.get<MAMResult>();
  for (final payload in mamResults) {
    // 解析forwarded消息
    final forwardedMessage = payload.forwarded?.actual;
    // 提取消息内容...
  }
});
```

### 4.2 问题

**当前问题**：
- whixp默认使用MAM 2.0（`urn:xmpp:mam:2`）
- 服务器只支持MAM 1.0（`urn:xmpp:mam:1`）
- 导致查询失败

**解决方案**：
1. 升级服务器到ejabberd 18.x+（支持MAM 2.0）
2. 或手动构建MAM 1.0格式的查询

---

## 👤 5. Presence管理

### 5.1 发送Presence

```dart
// 发送初始Presence（上线）
_whixp!.sendPresence();

// 设置状态
_whixp!.sendPresence(
  show: 'away',        // 状态：away、chat、dnd、xa
  status: '忙碌中',    // 状态文本
  priority: 10,        // 优先级
);

// 发送订阅请求
_whixp!.sendPresence(
  to: JabberID(bareJid),
  type: 'subscribe',   // subscribe、subscribed、unsubscribe、unsubscribed
);
```

### 5.2 监听Presence事件

```dart
_whixp!.addEventHandler<Presence>('presence', (Presence? presence) {
  if (presence == null) return;
  
  final from = presence.from?.toString() ?? '';
  final show = presence.show ?? 'available';
  final status = presence.status ?? '';
  final type = presence.type ?? 'available';
  
  // 处理Presence更新...
});
```

---

## 📇 6. Roster管理（联系人）

### 6.1 添加联系人

```dart
// 1. 创建IQ set请求
final iq = IQ(generateID: true);
iq.type = 'set';
iq.to = JabberID(bareJid);

// 2. 创建query节点
final queryNode = Node('query');
queryNode.addAttribute('xmlns', 'jabber:iq:roster');

// 3. 创建item节点
final itemNode = Node('item');
itemNode.addAttribute('jid', bareJid);
if (name != null) {
  itemNode.addAttribute('name', name);
}
queryNode.nodes.add(itemNode);

// 4. 添加到IQ
iq.any = queryNode;

// 5. 发送IQ
await iq.send(
  callback: (IQ result) {
    // 成功
  },
  failureCallback: (error) {
    // 失败
  },
  timeout: 10,
);

// 6. 发送订阅请求
_whixp!.sendPresence(to: JabberID(bareJid), type: 'subscribe');
```

### 6.2 获取Roster

```dart
// 1. 创建IQ get请求
final iq = IQ(generateID: true);
iq.type = 'get';
iq.to = JabberID(_currentJid?.split('@')[1] ?? '');

// 2. 创建query节点
final queryNode = Node('query');
queryNode.addAttribute('xmlns', 'jabber:iq:roster');
iq.any = queryNode;

// 3. 发送并解析响应
await iq.send(
  callback: (IQ result) {
    // 解析roster items
    final query = result.query;
    // 提取联系人列表...
  },
  failureCallback: (error) {
    // 错误处理
  },
  timeout: 10,
);
```

---

## 🔍 7. 事件监听模式

### 7.1 事件类型

whixp使用事件驱动模式，主要事件：

| 事件名 | 类型 | 说明 |
|--------|------|------|
| `connected` | - | TCP层连接建立 |
| `streamNegotiated` | - | XMPP流协商完成 |
| `authSuccess` | - | 认证成功 |
| `authFailed` | - | 认证失败 |
| `message` | `Message` | 收到消息 |
| `presence` | `Presence` | 收到Presence |
| `failure` | - | 连接失败 |
| `error` | - | 连接错误 |
| `socketError` | - | Socket错误 |

### 7.2 事件监听示例

```dart
// 监听连接事件
_whixp!.addEventHandler('streamNegotiated', (event) {
  Logger.info('流协商完成');
  _isConnected = true;
});

// 监听消息事件（带类型）
_whixp!.addEventHandler<Message>('message', (Message? message) {
  if (message == null) return;
  // 处理消息...
});

// 监听Presence事件（带类型）
_whixp!.addEventHandler<Presence>('presence', (Presence? presence) {
  if (presence == null) return;
  // 处理Presence...
});
```

---

## 🔐 8. 证书验证配置

### 8.1 自签名证书支持

```dart
// 创建自定义SecurityContext
SecurityContext? securityContext;
try {
  securityContext = SecurityContext(withTrustedRoots: false);
} catch (e) {
  Logger.warning('无法创建SecurityContext: $e');
}

// 设置证书验证回调（接受所有证书）
bool Function(X509Certificate)? onBadCertificateCallback;
onBadCertificateCallback = (X509Certificate certificate) {
  Logger.debug('证书验证失败，但已设置为接受所有证书');
  Logger.debug('证书信息: ${certificate.subject}');
  return true; // 接受证书
};

// 在Whixp构造函数中传入
_whixp = Whixp(
  // ...
  context: securityContext,
  onBadCertificateCallback: onBadCertificateCallback,
  // ...
);
```

---

## 📊 9. 关键API总结

### 9.1 Whixp类

| 方法/属性 | 说明 | 示例 |
|----------|------|------|
| `Whixp()` | 构造函数 | `Whixp(jabberID: jid, ...)` |
| `connect()` | 连接（同步） | `whixp.connect()` |
| `disconnect()` | 断开连接 | `await whixp.disconnect()` |
| `sendMessage()` | 发送消息 | `whixp.sendMessage(JabberID(to), body: body)` |
| `sendPresence()` | 发送Presence | `whixp.sendPresence()` |
| `addEventHandler()` | 添加事件监听 | `whixp.addEventHandler('message', ...)` |

### 9.2 MAM类

| 方法 | 说明 | 示例 |
|------|------|------|
| `MAM().createFilter()` | 创建过滤器 | `MAM().createFilter(wth: jid)` |
| `MAM.queryArchive()` | 查询归档 | `await MAM.queryArchive(...)` |

### 9.3 辅助类

| 类 | 说明 | 示例 |
|----|------|------|
| `JabberID` | JID对象 | `JabberID('user@domain.com')` |
| `IQ` | IQ stanza | `IQ(generateID: true)` |
| `Message` | 消息对象 | `message.get<MAMResult>()` |
| `Presence` | Presence对象 | `presence.show` |
| `Node` | XML节点 | `Node('query')` |
| `RSMSet` | RSM分页 | `RSMSet(max: 50)` |
| `Delay` | 延迟解析器 | `Delay().getStamp(delayStanza)` |

---

## ⚠️ 10. 注意事项

### 10.1 Hive初始化

- **必须在创建Whixp实例前初始化Hive**
- 每个连接需要独立的数据库路径
- 避免多实例冲突

### 10.2 连接是异步的

- `connect()`是同步方法，但连接过程是异步的
- 需要通过事件监听器判断连接状态
- 使用Completer将事件转换为Future

### 10.3 MAM查询流程

1. 发送MAM查询IQ（`MAM.queryArchive`）
2. 收到IQ响应（包含fin元素）
3. 服务器异步发送MAM result消息
4. 需要等待所有消息到达（通常500ms）

### 10.4 消息ID管理

- whixp的`sendMessage`会自动生成ID
- 但无法直接获取生成的ID
- 需要自己生成UUID并管理

### 10.5 事件监听器顺序

- **必须在`connect()`之前设置事件监听器**
- 否则可能错过连接事件

---

## 🔄 11. 与测试脚本的对比

### 测试脚本（`test_mam_query.dart`）

```dart
// 简化版本，直接使用whixp
final filter = MAM().createFilter(wth: withJid);
final rsm = RSMSet(max: limit);
await MAM.queryArchive(filter: filter, pagination: rsm, ...);
```

### Flutter工程（`xmpp_datasource_native.dart`）

```dart
// 完整版本，包含错误处理、日志、状态管理
final filter = MAM().createFilter(wth: withJid);
final rsm = RSMSet(max: limit);
// 添加了详细的日志和错误处理
await MAM.queryArchive(...);
```

**区别**：
- Flutter工程有更完善的错误处理
- Flutter工程有详细的状态管理
- Flutter工程有日志记录
- 但**核心API使用方式相同**

---

## 📚 参考

- [whixp官方文档](https://pub.dev/packages/whixp)
- [XEP-0313: MAM](https://xmpp.org/extensions/xep-0313.html)
- Flutter工程实现：`arise_edx/lib/features/im/data/datasources/xmpp_datasource_native.dart`

---

**最后更新**：2025-11-13  
**维护者**：项目团队

