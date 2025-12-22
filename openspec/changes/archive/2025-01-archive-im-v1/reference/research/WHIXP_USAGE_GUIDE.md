# Whixp 使用指南

> 更新时间：2025-11-12
> 
> 本文档基于 whixp 2.1.3 版本，整理 whixp 库的实际使用方法
> 
> 参考资源：
> - [GitHub 仓库](https://github.com/vsevex/whixp)
> - [pub.dev 文档](https://pub.dev/documentation/whixp/latest/whixp/)
> - [pub.dev 包页面](https://pub.dev/packages/whixp)

---

## 📚 目录

1. [基础连接](#基础连接)
2. [发送消息](#发送消息)
3. [发送 Presence](#发送-presence)
4. [发送 IQ](#发送-iq)
5. [Roster 管理](#roster-管理)
6. [事件监听](#事件监听)
7. [常见问题](#常见问题)

---

## 基础连接

### 创建 Whixp 实例

```dart
import 'package:whixp/whixp.dart';

final whixp = Whixp(
  jabberID: 'user@domain.com/resource',
  password: 'password',
  host: 'xmpp.domain.com',
  port: 5222,
  useTLS: true, // 是否使用 TLS/SSL
  logger: Log(
    enableWarning: true,
    enableError: true,
    enableDebug: true,
    includeTimestamp: true,
  ),
  reconnectionPolicy: RandomBackoffReconnectionPolicy(0, 5),
);
```

### 连接服务器

```dart
import 'package:arise_edx/core/logging/logger.dart';

// 设置事件监听器
whixp.addEventHandler('streamNegotiated', (_) {
  Logger.info('连接成功');
  // 连接成功后发送初始 Presence
  whixp.sendPresence();
});

// 开始连接
whixp.connect();
```

**注意**：`connect()` 方法是同步的，返回 `void`。连接状态通过事件监听器处理。

---

## 发送消息

### 基本用法

```dart
// 发送文本消息
whixp.sendMessage(
  JabberID('user@domain.com'),
  body: 'Hello, World!',
  type: MessageType.chat,
);
```

### MessageType 枚举

```dart
enum MessageType {
  chat,        // 一对一聊天
  groupchat,   // 群聊
  headline,    // 头条消息
  normal,      // 普通消息
}
```

### 监听接收消息

```dart
whixp.addEventHandler<Message>('message', (Message? message) {
  if (message == null) return;
  
  final from = message.from?.toString() ?? '';
  final body = message.body ?? '';
  final type = message.type ?? 'chat';
  
  Logger.info('收到消息: $from -> $body');
});
```

---

## 发送 Presence

### 基本用法

```dart
// 发送在线状态（无参数）
whixp.sendPresence();

// 发送带状态信息的 Presence
whixp.sendPresence(
  show: 'away',
  status: '在开会',
  priority: 10,
);
```

### show 参数值

- `'available'` - 在线（默认）
- `'away'` - 离开
- `'chat'` - 空闲/可聊天
- `'dnd'` - 请勿打扰
- `'xa'` - 长时间离开

### 发送 Presence Subscribe/Unsubscribe

whixp 的 `sendPresence` 方法支持 `to` 和 `type` 参数。

```dart
// 发送订阅请求
whixp.sendPresence(
  to: JabberID('user@domain.com'),
  type: 'subscribe',
);

// 发送取消订阅请求
whixp.sendPresence(
  to: JabberID('user@domain.com'),
  type: 'unsubscribe',
);

// 同意订阅请求
whixp.sendPresence(
  to: JabberID('user@domain.com'),
  type: 'subscribed',
);

// 拒绝订阅请求
whixp.sendPresence(
  to: JabberID('user@domain.com'),
  type: 'unsubscribed',
);
```

---

## 发送 IQ

### 基本用法

whixp 提供了 `IQ` 类来处理 IQ stanza。使用 `IQ.send()` 方法发送 IQ 并等待响应。

```dart
// 创建 IQ stanza
final iq = IQ(generateID: true);
iq.type = 'get'; // 或 'set'
iq.to = JabberID('user@domain.com'); // 可选

// 添加 query 节点（使用 Node 类）
final queryNode = Node('query');
queryNode.addAttribute('xmlns', 'jabber:iq:roster');
iq.any = queryNode;

// 发送 IQ 并等待响应
await iq.send(
  callback: (IQ result) {
    // 处理成功响应
    Logger.info('收到响应: ${result.id}');
  },
  failureCallback: (error) {
    // 处理错误
    Logger.error('错误: ${error.text}');
  },
  timeout: 10, // 超时时间（秒）
);
```

### 使用 Node 类构建 XML 节点

```dart
// 创建节点
final node = Node('item');
node.addAttribute('jid', 'user@domain.com');
node.addAttribute('name', 'User Name');

// 添加子节点
final childNode = Node('group');
childNode.content = 'Friends';
node.nodes.add(childNode);

// 将节点添加到 IQ
iq.any = node;
```

### 监听 IQ 响应

```dart
whixp.addEventHandler<IQ>('iq', (IQ? iq) {
  if (iq == null) return;
  
  final id = iq.id;
  final type = iq.type;
  
  Logger.debug('收到 IQ 响应: id=$id, type=$type');
  
  // 解析 IQ 内容
  // 需要查看 whixp 的 IQ 对象结构
});
```

---

## Roster 管理

### 获取 Roster

使用 `IQ` 类发送 IQ get 请求获取 roster。

```dart
// 创建 IQ get 请求
final iq = IQ(generateID: true);
iq.type = 'get';

// 创建 query 节点
final queryNode = Node('query');
queryNode.addAttribute('xmlns', 'jabber:iq:roster');
iq.any = queryNode;

// 发送并等待响应
final contacts = <Contact>[];
await iq.send(
  callback: (IQ resultIQ) {
    // 解析 roster 响应
    if (resultIQ.any != null) {
      final query = resultIQ.any!;
      
      // 遍历 item 节点
      for (final node in query.nodes) {
        if (node.name == 'item') {
          final jid = node.attributes['jid'] ?? '';
          final name = node.attributes['name'] ?? '';
          final subscription = node.attributes['subscription'];
          
          // 解析 groups
          final groups = <String>[];
          for (final groupNode in node.nodes) {
            if (groupNode.name == 'group' && groupNode.content != null) {
              groups.add(groupNode.content!);
            }
          }
          
          // 创建联系人对象
          contacts.add(Contact(jid: jid, name: name, subscription: subscription));
        }
      }
    }
  },
  failureCallback: (error) {
    Logger.error('获取roster失败: ${error.text}');
  },
  timeout: 10,
);
```

### 添加联系人到 Roster

**XMPP 协议**：

```xml
<!-- 步骤1：添加 roster item -->
<iq type="set" id="add1">
  <query xmlns="jabber:iq:roster">
    <item jid="user@domain.com" name="User Name"/>
  </query>
</iq>

<!-- 步骤2：发送订阅请求 -->
<presence to="user@domain.com" type="subscribe"/>
```

**实现步骤**（待确认 whixp API）：

1. 发送 IQ set 请求添加 roster item
2. 发送 presence subscribe 请求

### 删除联系人

**XMPP 协议**：

```xml
<!-- 从 roster 删除 -->
<iq type="set" id="remove1">
  <query xmlns="jabber:iq:roster">
    <item jid="user@domain.com" subscription="remove"/>
  </query>
</iq>

<!-- 取消订阅（可选） -->
<presence to="user@domain.com" type="unsubscribe"/>
```

---

## 事件监听

### 连接事件

```dart
import 'package:arise_edx/core/logging/logger.dart';

// TCP 连接建立
whixp.addEventHandler('connected', (event) {
  Logger.info('TCP 连接已建立');
});

// 流协商完成（连接成功）
whixp.addEventHandler('streamNegotiated', (event) {
  Logger.info('XMPP 流协商完成');
  whixp.sendPresence();
});

// 认证成功
whixp.addEventHandler('authSuccess', (event) {
  Logger.info('认证成功');
});

// 认证失败
whixp.addEventHandler('authFailed', (event) {
  Logger.error('认证失败');
});

// 连接断开
whixp.addEventHandler('disconnected', (event) {
  Logger.info('连接已断开');
});
```

### 消息事件

```dart
whixp.addEventHandler<Message>('message', (Message? message) {
  // 处理消息
});
```

### Presence 事件

```dart
whixp.addEventHandler<Presence>('presence', (Presence? presence) {
  // 处理 Presence 更新
});
```

### IQ 事件

```dart
whixp.addEventHandler<IQ>('iq', (IQ? iq) {
  // 处理 IQ 响应
});
```

---

## 常见问题

### Q1: 如何发送 IQ stanza？

**A**: 待确认。需要查看 whixp 源码中的 `Whixp` 类方法。

**可能的方法**：
- `sendIQ(IQStanza iq)`
- `sendStanza(String xml)`
- 其他底层方法

### Q2: 如何发送 Presence Subscribe？

**A**: 待确认。whixp 的 `sendPresence` 方法可能不支持 `to` 和 `type` 参数。

**可能的方法**：
- 使用 `Presence` 类构造后传入
- 使用底层方法发送原始 XML

### Q3: 如何解析 IQ 响应中的 XML？

**A**: 待确认。需要查看 whixp 的 `IQ` 对象结构。

**可能的方法**：
- `iq.xml` - 获取原始 XML 字符串
- `iq.query` - 获取 query 元素
- 其他属性

### Q4: 如何获取 Roster？

**A**: 待确认。需要：
1. 发送 IQ get 请求
2. 监听 IQ 响应
3. 解析 roster items

---

## MAM (Message Archive Management) 查询

whixp 提供了 `MAM` 类来查询历史消息。

### 基本用法

```dart
// 1. 创建过滤器
final filter = MAM().createFilter(
  wth: 'user@domain.com', // 指定与哪个JID的对话
  start: '2024-01-01T00:00:00Z', // 开始时间（可选）
  end: '2024-12-31T23:59:59Z', // 结束时间（可选）
);

// 2. 创建分页（RSM）
final rsm = RSMSet(max: 50); // 限制返回50条消息

// 3. 发送 MAM 查询
await MAM.queryArchive(
  filter: filter,
  pagination: rsm,
  callback: (IQ iq) {
    // 查询完成，检查 fin 元素
    if (iq.payload is MAMFin) {
      final fin = iq.payload as MAMFin;
      Logger.info('查询完成: complete=${fin.complete}');
    }
  },
  failureCallback: (error) {
    Logger.error('MAM查询失败: ${error.text}');
  },
  timeout: 30,
);

// 4. 监听 MAM result 消息
whixp.addEventHandler<Message>('message', (Message? message) {
  if (message == null) return;
  
  // 检查是否是 MAM result 消息
  final mamResults = message.get<MAMResult>();
  for (final result in mamResults) {
    if (result.forwarded != null && result.forwarded!.actual != null) {
      final forwardedMessage = result.forwarded!.actual!;
      final body = forwardedMessage.body ?? '';
      final from = forwardedMessage.from?.toString() ?? '';
      
      // 解析时间戳
      final delayParser = Delay();
      DateTime timestamp = DateTime.now();
      if (result.forwarded!.delay != null) {
        final parsedTimestamp = delayParser.getStamp(result.forwarded!.delay!);
        if (parsedTimestamp != null) {
          timestamp = parsedTimestamp;
        }
      }
      
      Logger.debug('历史消息: $from -> $body (${timestamp})');
    }
  }
});
```

---

## 📝 下一步行动

1. **查看 whixp 源码**：
   - 查看 `lib/whixp.dart` 中的 `Whixp` 类
   - 查看 `lib/stanza/` 目录中的 stanza 类
   - 查看 `example/` 目录中的示例代码

2. **测试 API**：
   - 尝试不同的方法调用
   - 查看错误信息
   - 验证功能

3. **更新文档**：
   - 根据实际测试结果更新本文档
   - 添加代码示例
   - 记录常见问题和解决方案

---

## 🔗 相关资源

- [whixp GitHub 仓库](https://github.com/vsevex/whixp)
- [whixp pub.dev 包页面](https://pub.dev/packages/whixp)
- [whixp API 文档](https://pub.dev/documentation/whixp/latest/whixp/)
- [XMPP RFC 6120](https://datatracker.ietf.org/doc/rfc6120/) - XMPP 核心协议
- [XMPP RFC 6121](https://datatracker.ietf.org/doc/rfc6121/) - XMPP 即时消息和 Presence

---

## 📌 注意事项

1. **版本兼容性**：本文档基于 whixp 2.1.3，不同版本可能有 API 差异
2. **待确认内容**：标记为 "⚠️ 待确认" 的内容需要进一步验证
3. **示例代码**：示例代码可能需要根据实际 API 调整
4. **错误处理**：实际使用时需要添加适当的错误处理

---

**最后更新**：2025-01-XX  
**维护者**：项目团队  
**反馈**：如有问题或建议，请提交 Issue 或 PR

