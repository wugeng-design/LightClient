# Design: IM 统一架构

> 整合自: im-refactoring, im-lifecycle, im-connectivity, refactor-im-messaging, optimize-im-list-performance, add-whixp-websocket

## 1. 跨层关注点

### 1.1 业务驱动的重构策略

> 来源: im-refactoring/analysis-07-business-view.md

**核心洞察**：代码长 ≠ 代码差

| 维度 | 技术视角 | 业务视角 |
|------|----------|----------|
| 关注点 | 行数、职责、架构规范 | 功能是否完整、能否扩展 |
| 判断标准 | 超过 300 行就是问题 | 功能完整 + 可扩展就不是问题 |
| 结论 | 需要拆分 10 个文件 | 只有 ConversationNotifier 建议改 |

**按需重构触发条件**：

| 触发条件 | 重构内容 |
|----------|----------|
| 新增语音消息 | MediaMessageSender 需要抽象 |
| 新增"删除会话保留消息" | ConversationNotifier 需要 UseCase |
| 新增同步进度条 | DataSyncCoordinator 需要暴露进度 |
| 需要给某功能写单元测试 | 该功能应该抽成 UseCase |

### 1.2 三层缓存架构

> 来源: optimize-im-list-performance/design.md

```
┌─────────────────────────────────────────────────────────────────┐
│                    Performance Optimization Layers              │
├─────────────────────────────────────────────────────────────────┤
│  Layer 1: Style Constants (MessageStyles) [应用级缓存]          │
│  ├─ Static const: BorderRadius, EdgeInsets, BoxConstraints     │
│  └─ Dynamic cache: TextStyle, BoxDecoration (by color value)   │
├─────────────────────────────────────────────────────────────────┤
│  Layer 2: Session Cache (ChatSessionCache) [会话级缓存]         │
│  ├─ messages: Map<String, ImMessage> (O(1) 查找)               │
│  ├─ cacheKey: 消息列表变化检测                                  │
│  ├─ imageSizes: 图片尺寸缓存                                    │
│  └─ runGuarded(): 操作防重入保护                               │
├─────────────────────────────────────────────────────────────────┤
│  Layer 3: Message Buffer [传输层缓冲]                           │
│  └─ _maxBufferSize = 1000 (防初始化期丢消息)                    │
└─────────────────────────────────────────────────────────────────┘

缓存生命周期：
┌──────────────────┬──────────────────┬────────────────────────────┐
│ 缓存类型         │ 生命周期         │ 清理时机                    │
├──────────────────┼──────────────────┼────────────────────────────┤
│ MessageStyles    │ 应用级（全局）    │ 主题切换 / 低内存警告       │
│ ChatSessionCache │ 会话级           │ 退出聊天页面 (dispose)      │
│ MessageBuffer    │ 连接级           │ 连接断开 / 初始化完成       │
└──────────────────┴──────────────────┴────────────────────────────┘
```

### 1.3 线程模型

```dart
/// 线程分工
///
/// Main Isolate (UI Thread):
///   - Widget build
///   - 轻量状态更新
///   - 用户交互响应
///
/// Background Isolate:
///   - 消息解析 (compute)
///   - 数据库批量操作
///   - 图片压缩/处理
///
/// Platform Thread:
///   - WebSocket I/O
///   - 网络请求

// 示例: 消息映射隔离
Future<List<ImMessage>> mapMessages(List<db.Message> rows) async {
  if (rows.length > 50) {
    // 大量消息使用 Isolate
    return compute(MessageMapper.toDomainList, rows);
  }
  // 少量消息主线程处理
  return MessageMapper.toDomainList(rows);
}
```

### 1.4 对象复用

```dart
/// 样式缓存 (已实现)
class MessageStyles {
  static final Map<int, TextStyle> _cache = {};
  static TextStyle bodyText(Color color) {
    return _cache.putIfAbsent(color.toARGB32(), () => TextStyle(...));
  }
}

/// 消息缓存
class MessageCache {
  static final Map<String, ImMessage> _cache = {};  // id → message
  static const int _maxSize = 500;

  static ImMessage? get(String id) => _cache[id];
  static void put(ImMessage msg) {
    if (_cache.length >= _maxSize) {
      // LRU 淘汰
      _cache.remove(_cache.keys.first);
    }
    _cache[msg.id] = msg;
  }
}

/// 装饰器缓存
class BoxDecorationCache {
  static final Map<String, BoxDecoration> _cache = {};
  static BoxDecoration bubble(Color color, BorderRadius radius) {
    final key = '${color.toARGB32()}_${radius.hashCode}';
    return _cache.putIfAbsent(key, () => BoxDecoration(...));
  }
}
```

### 1.5 异步生命周期

```dart
/// 订阅管理模式
mixin SubscriptionMixin<T extends StatefulWidget> on State<T> {
  final List<StreamSubscription> _subscriptions = [];

  void addSubscription(StreamSubscription sub) {
    _subscriptions.add(sub);
  }

  @override
  void dispose() {
    for (final sub in _subscriptions) {
      sub.cancel();
    }
    _subscriptions.clear();
    super.dispose();
  }
}

/// Riverpod AutoDispose 配合
@riverpod
class ChatSession extends _$ChatSession {
  StreamSubscription? _messageSub;

  @override
  AsyncValue<List<ImMessage>> build(String conversationId) {
    // 监听消息流
    _messageSub = ref.watch(messageStreamProvider(conversationId)).listen(
      (messages) => state = AsyncValue.data(messages),
    );

    // 自动清理
    ref.onDispose(() {
      _messageSub?.cancel();
    });

    return const AsyncValue.loading();
  }
}
```

### 1.6 错误处理链

```dart
/// 统一错误类型
sealed class ImError {
  String get message;
  bool get isRetryable;
}

class NetworkError extends ImError {
  @override String get message => '网络连接失败';
  @override bool get isRetryable => true;
}

class AuthError extends ImError {
  @override String get message => '认证失败，请重新登录';
  @override bool get isRetryable => false;
}

class XmppError extends ImError {
  final String stanzaError;
  XmppError(this.stanzaError);
  @override String get message => 'XMPP 错误: $stanzaError';
  @override bool get isRetryable => stanzaError != 'forbidden';
}

/// Result 类型
sealed class Result<T> {
  const Result();
}

class Success<T> extends Result<T> {
  final T value;
  const Success(this.value);
}

class Failure<T> extends Result<T> {
  final ImError error;
  const Failure(this.error);
}

/// UseCase 使用
class SendMessageUseCase {
  Future<Result<ImMessage>> call(SendMessageParams params) async {
    try {
      // ...
      return Success(message);
    } on SocketException {
      return Failure(NetworkError());
    } on XmppException catch (e) {
      return Failure(XmppError(e.condition));
    }
  }
}

/// UI 层处理
void handleSendResult(Result<ImMessage> result) {
  switch (result) {
    case Success(:final value):
      // 成功处理
      break;
    case Failure(:final error):
      if (error.isRetryable) {
        showRetryDialog(error.message);
      } else {
        showErrorToast(error.message);
      }
  }
}
```

## 2. 层级详细设计

### 2.1 Layer 1: Transport

```dart
/// 传输适配器接口
abstract class TransportAdapter {
  /// 连接状态流
  Stream<TransportState> get stateStream;

  /// 连接
  Future<void> connect(String host, int port, {bool secure = true});

  /// 断开
  Future<void> disconnect();

  /// 发送原始数据
  void send(String data);

  /// 接收数据流
  Stream<String> get dataStream;
}

/// TCP 传输 (现有)
class TcpTransport implements TransportAdapter {
  final Connecta _connecta;
  // ...
}

/// WebSocket 传输 (新增)
class WebSocketTransport implements TransportAdapter {
  WebSocket? _socket;

  @override
  Future<void> connect(String host, int port, {bool secure = true}) async {
    final scheme = secure ? 'wss' : 'ws';
    final url = '$scheme://$host:$port/ws';
    _socket = await WebSocket.connect(url);
  }

  @override
  void send(String data) {
    // RFC 7395: WebSocket 发送完整 stanza
    _socket?.add(data);
  }
}

/// 协议适配器 (处理 TCP vs WS 格式差异)
abstract class XmppProtocol {
  String formatStreamOpen(String to);
  String formatStreamClose();
  bool isStreamOpen(String data);
  bool isStreamClose(String data);
}

class TcpXmppProtocol implements XmppProtocol {
  @override
  String formatStreamOpen(String to) =>
    "<stream:stream to='$to' xmlns='jabber:client' ...>";

  @override
  String formatStreamClose() => '</stream:stream>';
}

class WebSocketXmppProtocol implements XmppProtocol {
  @override
  String formatStreamOpen(String to) =>
    "<open to='$to' xmlns='urn:ietf:params:xml:ns:xmpp-framing'/>";

  @override
  String formatStreamClose() =>
    "<close xmlns='urn:ietf:params:xml:ns:xmpp-framing'/>";
}
```

#### 2.1.1 消息缓冲区设计

> 来源: refactor-im-messaging/specs/connection-reliability/spec.md

```dart
/// 带缓冲的广播控制器
/// 解决: 初始化期间收到的消息不丢失
class _BufferedBroadcastController<T> {
  static const int _maxBufferSize = 1000;  // ✅ 足够大

  final _buffer = Queue<T>();
  final _controller = StreamController<T>.broadcast();

  void add(T event) {
    if (!hasListeners) {
      // 无监听者时缓冲
      if (_buffer.length >= _maxBufferSize) {
        final dropped = _buffer.removeFirst();
        imLogWarn('缓冲区已满，丢弃消息: $dropped', tag: 'Buffer');
      }
      _buffer.add(event);
    } else {
      _controller.add(event);
    }
  }

  Stream<T> get stream {
    // 首次监听时，先发送缓冲区内容
    return _controller.stream.transform(
      StreamTransformer.fromHandlers(
        handleData: (data, sink) => sink.add(data),
        handleDone: (sink) {
          while (_buffer.isNotEmpty) {
            sink.add(_buffer.removeFirst());
          }
          sink.close();
        },
      ),
    );
  }
}
```

#### 2.1.2 WebSocket 实现详细设计

> 更新: 2025-01-03
> 设计目标: 对上层透明，配置驱动切换

##### 设计目标

```
┌──────────────────────────────────────────────────────────────────────────────┐
│                              设计目标                                         │
├──────────────────────────────────────────────────────────────────────────────┤
│                                                                               │
│  1. 对上层透明: arise_edx 的 XmppConnection 代码零修改                        │
│  2. 配置驱动:   通过 ImConfig.transportType 切换 TCP/WebSocket                │
│  3. 独立分支:   whixp 改动在单独分支，可并行开发                                │
│  4. 向后兼容:   默认 TCP，WebSocket 作为可选项                                 │
│                                                                               │
└──────────────────────────────────────────────────────────────────────────────┘
```

##### 架构分层图

```
╔══════════════════════════════════════════════════════════════════════════════╗
║                          修改后的架构分层                                     ║
╠══════════════════════════════════════════════════════════════════════════════╣
║                                                                               ║
║   ┏━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┓   ║
║   ┃ arise_edx/features/im_v2/ (不修改)                                   ┃   ║
║   ┃                                                                      ┃   ║
║   ┃  ┌─────────────────────────────────────────────────────────────┐    ┃   ║
║   ┃  │ XmppConnection                                              │    ┃   ║
║   ┃  │  - connect(fullJid, password, websocketUrl)                 │    ┃   ║
║   ┃  │  - disconnect()                                             │    ┃   ║
║   ┃  │  - send(Stanza)                                             │    ┃   ║
║   ┃  │  - onMessage / onPresence / onIQ                            │    ┃   ║
║   ┃  │                                                             │    ┃   ║
║   ┃  │  使用 Whixp 类，不关心底层是 TCP 还是 WebSocket               │    ┃   ║
║   ┃  └─────────────────────────────────────────────────────────────┘    ┃   ║
║   ┗━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┛   ║
║                                      │                                        ║
║                                      │ 使用                                   ║
║                                      ▼                                        ║
║   ┏━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┓   ║
║   ┃ whixp (修改)                                                         ┃   ║
║   ┃                                                                      ┃   ║
║   ┃  ┌─────────────────────────────────────────────────────────────┐    ┃   ║
║   ┃  │ Whixp (client.dart) - 现有入口                               │    ┃   ║
║   ┃  │  + Whixp.websocket() 构造函数 (新增)                         │    ┃   ║
║   ┃  │  + transportType 参数 (新增)                                 │    ┃   ║
║   ┃  └─────────────────────────────────────────────────────────────┘    ┃   ║
║   ┃                              │                                      ┃   ║
║   ┃                              ▼                                      ┃   ║
║   ┃  ┌─────────────────────────────────────────────────────────────┐    ┃   ║
║   ┃  │ Transport (transport.dart) - 现有                           │    ┃   ║
║   ┃  │  + 注入 TransportAdapter (新增)                              │    ┃   ║
║   ┃  └─────────────────────────────────────────────────────────────┘    ┃   ║
║   ┃                              │                                      ┃   ║
║   ┃            ┌─────────────────┼─────────────────┐                   ┃   ║
║   ┃            ▼                 ▼                 ▼                   ┃   ║
║   ┃  ┌──────────────┐  ┌──────────────────┐  ┌──────────────┐         ┃   ║
║   ┃  │Connection    │  │ TransportAdapter │  │XmppProtocol  │  (新增) ┃   ║
║   ┃  │(现有)        │  │ (新增接口)        │  │(新增接口)    │         ┃   ║
║   ┃  │              │  │                   │  │              │         ┃   ║
║   ┃  │ 重构为       │  │ ┌───────────────┐ │  │ ┌──────────┐ │         ┃   ║
║   ┃  │ TcpTransport │  │ │TcpTransport  │ │  │ │TcpXmpp   │ │         ┃   ║
║   ┃  │              │  │ │(实现)         │ │  │ │Protocol  │ │         ┃   ║
║   ┃  └──────────────┘  │ └───────────────┘ │  │ └──────────┘ │         ┃   ║
║   ┃                    │ ┌───────────────┐ │  │ ┌──────────┐ │         ┃   ║
║   ┃                    │ │WebSocket     │ │  │ │WebSocket │ │         ┃   ║
║   ┃                    │ │Transport ⭐  │ │  │ │XmppProto │ │         ┃   ║
║   ┃                    │ │(新增)         │ │  │ │col ⭐    │ │         ┃   ║
║   ┃                    │ └───────────────┘ │  │ └──────────┘ │         ┃   ║
║   ┃                    └───────────────────┘  └──────────────┘         ┃   ║
║   ┗━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┛   ║
║                                                                               ║
╚══════════════════════════════════════════════════════════════════════════════╝
```

##### 核心接口定义

**TransportAdapter 接口 (新增)**

```dart
// whixp/lib/src/transport/transport_adapter.dart

/// 传输层适配器接口
///
/// 抽象底层网络传输，支持：
/// - TCP Socket (现有)
/// - WebSocket (RFC 7395)
/// - 未来可扩展 BOSH 等
abstract class TransportAdapter {
  /// 连接状态流
  Stream<TransportState> get stateStream;

  /// 数据接收流 (原始字符串)
  Stream<String> get dataStream;

  /// 当前是否已连接
  bool get isConnected;

  /// 是否是安全连接 (TLS/WSS)
  bool get isSecure;

  /// 连接到服务器
  ///
  /// [host] 主机地址
  /// [port] 端口
  /// [secure] 是否使用 TLS/WSS
  Future<void> connect({
    required String host,
    required int port,
    bool secure = true,
  });

  /// 断开连接
  Future<void> disconnect();

  /// 发送原始数据
  void send(String data);

  /// 升级到 TLS (仅 TCP 需要，WebSocket 无需实现)
  Future<void> upgradeToTls() async {}

  /// 释放资源
  void dispose();
}
```

**XmppProtocol 接口 (新增)**

```dart
// whixp/lib/src/transport/xmpp_protocol.dart

/// XMPP 协议适配器
///
/// 处理 TCP 和 WebSocket 的协议差异：
/// - TCP: <stream:stream> ... </stream:stream>
/// - WebSocket (RFC 7395): <open> ... <close>
abstract class XmppProtocol {
  /// 格式化流开始标签
  String formatStreamOpen({
    required String to,
    String? from,
    String version = '1.0',
  });

  /// 格式化流结束标签
  String formatStreamClose();

  /// 检测是否是流开始响应
  bool isStreamOpen(String data);

  /// 检测是否是流结束响应
  bool isStreamClose(String data);

  /// 解析流开始响应，返回 stream id
  String? parseStreamId(String data);
}

/// TCP XMPP 协议实现
class TcpXmppProtocol implements XmppProtocol {
  @override
  String formatStreamOpen({
    required String to,
    String? from,
    String version = '1.0',
  }) {
    final fromAttr = from != null ? " from='$from'" : '';
    return "<stream:stream to='$to'$fromAttr "
           "version='$version' "
           "xmlns='jabber:client' "
           "xmlns:stream='http://etherx.jabber.org/streams'>";
  }

  @override
  String formatStreamClose() => '</stream:stream>';

  @override
  bool isStreamOpen(String data) =>
    data.contains('<stream:stream') || data.contains('<stream:features');

  @override
  bool isStreamClose(String data) =>
    data.contains('</stream:stream>');

  @override
  String? parseStreamId(String data) {
    final match = RegExp(r"id='([^']+)'").firstMatch(data);
    return match?.group(1);
  }
}

/// WebSocket XMPP 协议实现 (RFC 7395)
class WebSocketXmppProtocol implements XmppProtocol {
  @override
  String formatStreamOpen({
    required String to,
    String? from,
    String version = '1.0',
  }) {
    final fromAttr = from != null ? " from='$from'" : '';
    return "<open to='$to'$fromAttr "
           "version='$version' "
           "xmlns='urn:ietf:params:xml:ns:xmpp-framing'/>";
  }

  @override
  String formatStreamClose() =>
    "<close xmlns='urn:ietf:params:xml:ns:xmpp-framing'/>";

  @override
  bool isStreamOpen(String data) =>
    data.contains('<open ') || data.contains('<stream:features');

  @override
  bool isStreamClose(String data) =>
    data.contains('<close ') || data.contains('<close/>');

  @override
  String? parseStreamId(String data) {
    final match = RegExp(r"id='([^']+)'").firstMatch(data);
    return match?.group(1);
  }
}
```

**WebSocketTransport 实现 (新增)**

```dart
// whixp/lib/src/transport/websocket_transport.dart

import 'dart:async';
import 'dart:io';

/// WebSocket 传输层实现 (RFC 7395)
class WebSocketTransport implements TransportAdapter {
  WebSocket? _socket;

  final _stateController = StreamController<TransportState>.broadcast();
  final _dataController = StreamController<String>.broadcast();

  @override
  Stream<TransportState> get stateStream => _stateController.stream;

  @override
  Stream<String> get dataStream => _dataController.stream;

  @override
  bool get isConnected => _socket != null && _socket!.readyState == WebSocket.open;

  @override
  bool get isSecure => _isSecure;
  bool _isSecure = false;

  @override
  Future<void> connect({
    required String host,
    required int port,
    bool secure = true,
  }) async {
    _isSecure = secure;
    final scheme = secure ? 'wss' : 'ws';
    final url = '$scheme://$host:$port/ws';  // 标准 XMPP WebSocket 路径

    _stateController.add(TransportState.connecting);

    try {
      _socket = await WebSocket.connect(
        url,
        protocols: ['xmpp'],  // RFC 7395 要求
      );

      _stateController.add(TransportState.connected);

      // 监听数据
      _socket!.listen(
        (data) {
          if (data is String) {
            _dataController.add(data);
          }
        },
        onError: (error) {
          _stateController.add(TransportState.connectionFailure);
        },
        onDone: () {
          _stateController.add(TransportState.disconnected);
        },
      );
    } catch (e) {
      _stateController.add(TransportState.connectionFailure);
      rethrow;
    }
  }

  @override
  Future<void> disconnect() async {
    await _socket?.close();
    _socket = null;
    _stateController.add(TransportState.disconnected);
  }

  @override
  void send(String data) {
    if (_socket == null || _socket!.readyState != WebSocket.open) {
      throw StateError('WebSocket not connected');
    }
    // RFC 7395: WebSocket 发送完整 stanza，不需要 framing
    _socket!.add(data);
  }

  @override
  Future<void> upgradeToTls() async {
    // WebSocket 无需 STARTTLS，WSS 已经是加密的
    throw UnsupportedError('WebSocket does not support STARTTLS');
  }

  @override
  void dispose() {
    _socket?.close();
    _stateController.close();
    _dataController.close();
  }
}
```

**Whixp 构造函数扩展 (修改)**

```dart
// whixp/lib/src/client.dart (修改)

enum TransportType { tcp, websocket }

class Whixp {
  // 现有构造函数保持不变
  Whixp({
    required String jabberID,
    required String password,
    required String host,
    required int port,
    // ... 其他参数
  }) : _transportType = TransportType.tcp {
    // 现有逻辑
  }

  /// WebSocket 构造函数 (新增)
  ///
  /// 用于通过 WebSocket 连接到 XMPP 服务器
  /// 国内访问海外服务器时，WSS 更可靠（绕过 GFW 对 TCP 的干扰）
  ///
  /// [websocketUrl] WebSocket URL，例如 "wss://xmpp.example.com/ws"
  Whixp.websocket({
    required String jabberID,
    required String password,
    required String websocketUrl,
    // ... 其他参数
  }) : _transportType = TransportType.websocket {
    // 解析 URL 并使用 WebSocketTransport
  }

  final TransportType _transportType;
}
```

##### 配置驱动切换

**arise_edx 侧配置 (最小改动)**

```dart
// arise_edx/lib/features/im_v2/core/im_config.dart

enum TransportType { tcp, websocket }

class ImConfig {
  // 新增配置项
  final TransportType transportType;

  const ImConfig({
    // 现有参数...
    this.transportType = TransportType.tcp,  // 默认 TCP，向后兼容
  });
}
```

**XmppConnection 使用 (约 15 行改动)**

```dart
// arise_edx/lib/features/im_v2/data/datasources/xmpp_connection.dart

Whixp _createWhixp({...}) {
  final params = XmppUtils.parseConnectionParams(websocketUrl, fullJid);

  // 根据配置选择构造函数
  if (_config.transportType == TransportType.websocket) {
    return Whixp.websocket(
      jabberID: fullJid,
      password: password,
      websocketUrl: websocketUrl,
      // ... 其他参数
    );
  } else {
    return Whixp(
      jabberID: fullJid,
      password: password,
      host: params.host,
      port: params.port,
      // ... 其他参数
    );
  }
}
```

##### 分支策略

```
whixp (独立仓库):
────────────────
  main ─────────────────────────────────────────────────────────▶
    │
    └── feature/websocket-transport ─────────────────────────▶
             │
             ├── 1. TransportAdapter 接口
             ├── 2. TcpTransport 重构
             ├── 3. WebSocketTransport 实现
             ├── 4. XmppProtocol 接口
             ├── 5. Whixp.websocket() 构造函数
             └── 6. 单元测试

arise_edx:
──────────
  main ─────────────────────────────────────────────────────────▶
    │
    └── feature/im-websocket-support ────────────────────────▶
             │
             ├── 1. ImConfig 添加 transportType
             ├── 2. XmppConnection 条件判断 (15 行改动)
             └── 3. 集成测试
```

##### 改动影响范围

| 项目 | 文件 | 改动类型 | 估计行数 |
|------|------|---------|---------|
| **whixp** | `lib/src/transport/transport_adapter.dart` | 新增 | ~50 |
| **whixp** | `lib/src/transport/tcp_transport.dart` | 重构 | ~200 |
| **whixp** | `lib/src/transport/websocket_transport.dart` | 新增 | ~150 |
| **whixp** | `lib/src/transport/xmpp_protocol.dart` | 新增 | ~100 |
| **whixp** | `lib/src/client.dart` | 修改 | ~30 |
| **whixp** | `lib/src/transport.dart` | 修改 | ~50 |
| **arise_edx** | `lib/features/im_v2/core/im_config.dart` | 修改 | ~10 |
| **arise_edx** | `lib/features/im_v2/data/datasources/xmpp_connection.dart` | 修改 | ~15 |

**总计**: whixp ~580 行，arise_edx ~25 行

##### RFC 7395 关键差异

| 特性 | TCP (XMPP Core) | WebSocket (RFC 7395) |
|------|-----------------|---------------------|
| 流开始标签 | `<stream:stream>` | `<open>` |
| 流结束标签 | `</stream:stream>` | `<close>` |
| 命名空间 | `http://etherx.jabber.org/streams` | `urn:ietf:params:xml:ns:xmpp-framing` |
| TLS 升级 | STARTTLS 握手 | 直接使用 WSS |
| 消息帧 | XML 片段拼接 | 每条消息是完整 stanza |
| 协议子协议 | N/A | `xmpp` (WebSocket subprotocol) |

### 2.2 Layer 2: Lifecycle

```dart
/// 连接状态机
enum ConnectionState {
  disconnected,
  connecting,
  connected,
  reconnecting,
  error,
}

class ConnectionStateMachine {
  final _stateController = BehaviorSubject<ConnectionState>.seeded(
    ConnectionState.disconnected,
  );

  Stream<ConnectionState> get stateStream => _stateController.stream;
  ConnectionState get currentState => _stateController.value;

  /// 状态转换规则
  void transition(ConnectionEvent event) {
    final newState = switch ((currentState, event)) {
      (ConnectionState.disconnected, ConnectionEvent.connect) =>
        ConnectionState.connecting,
      (ConnectionState.connecting, ConnectionEvent.success) =>
        ConnectionState.connected,
      (ConnectionState.connecting, ConnectionEvent.failure) =>
        ConnectionState.error,
      (ConnectionState.connected, ConnectionEvent.disconnect) =>
        ConnectionState.disconnected,
      (ConnectionState.connected, ConnectionEvent.networkLost) =>
        ConnectionState.reconnecting,
      (ConnectionState.reconnecting, ConnectionEvent.success) =>
        ConnectionState.connected,
      (ConnectionState.reconnecting, ConnectionEvent.maxRetries) =>
        ConnectionState.error,
      _ => currentState, // 无效转换忽略
    };

    if (newState != currentState) {
      _stateController.add(newState);
    }
  }
}

/// 生命周期协调器
class LifecycleCoordinator with WidgetsBindingObserver {
  final ConnectionStateMachine _stateMachine;
  final AuthRepository _authRepository;
  final ImRepository _imRepository;

  bool _isInBackground = false;
  Timer? _backgroundTimer;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _onForeground();
      case AppLifecycleState.paused:
        _onBackground();
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        break;
    }
  }

  void _onForeground() {
    _isInBackground = false;
    _backgroundTimer?.cancel();

    // 快速恢复
    if (_stateMachine.currentState == ConnectionState.reconnecting) {
      _reconnect(immediate: true);
    }
  }

  void _onBackground() {
    _isInBackground = true;

    // 30s 后降级
    _backgroundTimer = Timer(Duration(seconds: 30), () {
      _downgradeConnection();
    });
  }
}
```

#### 2.2.1 CSI 状态管理

> 来源: refactor-im-messaging/specs/connection-reliability/spec.md

```dart
/// Client State Indication (XEP-0352)
/// 通知服务器客户端活跃状态，优化消息推送
class CsiManager {
  final Whixp _whixp;
  bool _isActive = true;

  CsiManager(this._whixp);

  /// 应用进入前台
  void setActive() {
    if (_isActive) return;
    _isActive = true;
    _whixp.send(CSIActive());
    imLog('CSI: active', tag: 'CsiManager');
  }

  /// 应用进入后台
  void setInactive() {
    if (!_isActive) return;
    _isActive = false;
    _whixp.send(CSIInactive());
    imLog('CSI: inactive', tag: 'CsiManager');
  }
}
```

#### 2.2.2 僵尸连接检测

> 来源: refactor-im-messaging/specs/connection-reliability/spec.md

```dart
/// 连接健康监控
/// 检测"看似连接但实际断开"的僵尸连接
class ConnectionHealthMonitor {
  final Whixp _whixp;
  int _missedHeartbeats = 0;
  static const int _maxMissedHeartbeats = 2;

  void onHeartbeatTimeout() {
    _missedHeartbeats++;
    imLogWarn('心跳超时 ($_missedHeartbeats/$_maxMissedHeartbeats)',
              tag: 'HealthMonitor');

    if (_missedHeartbeats >= _maxMissedHeartbeats) {
      _triggerReconnect();
    }
  }

  void onHeartbeatSuccess() {
    _missedHeartbeats = 0;
  }

  /// 主动验证连接
  Future<bool> verifyConnection() async {
    try {
      await _whixp.ping().timeout(const Duration(seconds: 10));
      return true;
    } catch (e) {
      imLogWarn('连接验证失败: $e', tag: 'HealthMonitor');
      return false;
    }
  }

  void _triggerReconnect() {
    imLogWarn('检测到僵尸连接，触发重连', tag: 'HealthMonitor');
    _whixp.disconnect();
    // 重连由 ConnectionProvider 自动处理
  }
}
```

#### 2.2.3 Presence Priority 与 Carbons

> 来源: refactor-im-messaging/specs/connection-reliability/spec.md

```dart
/// 会话启动顺序（关键！）
Future<void> _startSession() async {
  // 1. 先启用 Carbons 并等待（多设备同步）
  final carbonsResult = await Carbons.enableSafe()
      .timeout(
        const Duration(seconds: 5),
        onTimeout: () {
          imLogWarn('Carbons 启用超时', tag: 'XmppConnection');
          return CarbonsResult.fail('timeout');
        },
      );

  if (!carbonsResult.success) {
    imLogWarn('Carbons 启用失败，多设备同步可能不可用');
  }

  // 2. 然后发送 Presence（带优先级）
  final presence = Presence()
    ..priority = 20;  // ✅ 确保多设备消息路由正确
  _whixp.send(presence);

  // 3. 启动心跳
  _heartbeatManager.start();
}
```

#### 2.2.4 生命周期链式依赖

> 来源: im-connectivity/proposal.md

```
弱网/前后台 → 保活 → 重连 → 防丢失 → 重发 → 去重 → MAM
     │          │        │          │        │       │       │
     ▼          ▼        ▼          ▼        ▼       ▼       ▼
  检测状态   iOS/Android  指数退避   短时后台   队列管理  ID去重  长离线
            差异策略    最大重试    快速检测   失败判定  幂等    增量同步
```

#### 2.2.5 Phase R27: 架构根本性改进 (2026-01-08) ⭐

> **问题诊断**: Phase R26 的妥协方案导致架构违反原则
> **解决方案**: ImModuleManager 完全自包含 + 响应式架构

##### 问题 1: ImModuleManager 无法完全管理组件

**Phase R26 妥协方案的问题**:
```dart
ImModuleManager.shutdown() {
  closeDatabase: () async {
    // ❌ 空函数，无法关闭数据库（由 Provider 管理）
  }
}
```

**违反原则**: ImModuleManager 失去了完整的生命周期控制，违反"自包含"原则。

##### 问题 2: UI 层赶着底层走（依赖倒置）

**错误的流程**（命令式，Phase R26）:
```
AuthNotifier（上层）
  ↓ 主动命令
ImSession.initialize()
  ↓ 主动命令
ConnectionNotifier.connect()
  ↓ 被迫响应
ImModuleManager.initialize()（底层被赶着走）
  ↓
💥 时序问题频发
```

**正确的流程**（响应式，Phase R27）:
```
AuthNotifier 登录成功 → 更新 AuthState
  ↓ 监听
ImModuleManager 监听 AuthState → 自主决定何时初始化
  ↓
ImModuleManager 初始化完成 → 更新 ImState
  ↓ 监听
UI 监听 ImState → 显示相应界面
```

##### 解决方案: 方案 C (混合方案)

结合两个改进：

1. **ImModuleManager 完全自管理数据库**
   - ImModuleManager 创建并拥有数据库
   - UI 层从 ImModuleManager 获取数据库（通过 `database` getter）
   - `shutdown()` 可以关闭数据库

2. **响应式架构**
   - ImModuleManager 监听 Auth 状态自动初始化
   - Auth 层只负责认证，不命令 IM
   - UI 层监听 IM 状态被动响应

##### 实施修改

**修改 1: DatabaseDependencies 结构**

```dart
// lib/features/im_v2/data/coordinators/im_module_manager.dart
class DatabaseDependencies {
  final PersistenceQueue persistenceQueue;

  // ✅ Phase R27: 新增数据库实例字段
  final dynamic database;

  final Future<void> Function() closeDatabase;

  const DatabaseDependencies({
    required this.persistenceQueue,
    required this.database,  // ✅ 必需字段
    required this.closeDatabase,
  });
}
```

**修改 2: ImModuleManager 暴露 database getter**

```dart
class ImModuleManager {
  // Phase R27: 拥有并管理数据库的完整生命周期
  dynamic _database;

  /// 数据库实例
  ///
  /// - initialize() 时创建（通过 databaseFactory）
  /// - shutdown() 时关闭（通过 _closeDatabase）
  /// - UI 层通过此 getter 访问（而非独立创建）
  dynamic get database => _database;

  Future<void> initialize(ImModuleParams params) async {
    final dbDeps = await _databaseFactory(params.userId);
    _persistenceQueue = dbDeps.persistenceQueue;
    _database = dbDeps.database;  // ✅ 保存数据库引用
    _closeDatabase = dbDeps.closeDatabase;
    // ...
  }

  Future<void> shutdown() async {
    await _closeDatabase?.call();
    _database = null;  // ✅ 清理数据库引用
    _closeDatabase = null;
    // ...
  }
}
```

**修改 3: Provider 工厂统一模式（R27.1）**

```dart
// lib/features/im_v2/presentation/providers/repository_providers.dart

/// 统一模式：13个 DAO Provider
@riverpod
ConversationsDao conversationsDao(ConversationsDaoRef ref) {
  final database = ref.watch(imModuleManagerProvider).database;
  if (database == null) {
    throw StateError('IM database not initialized');
  }
  return database.conversationsDao;
}

@riverpod
MessagesDao messagesDao(MessagesDaoRef ref) {
  final database = ref.watch(imModuleManagerProvider).database;
  if (database == null) {
    throw StateError('IM database not initialized');
  }
  return database.messagesDao;
}

// ... 其他 11 个 DAO Provider 遵循相同模式
```

**修改 4: 响应式监听 AuthState**

```dart
// lib/features/im_v2/presentation/providers/im_module_provider.dart

@riverpod
class ImModuleManager extends _$ImModuleManager {
  @override
  im.ImModuleManager build() {
    final manager = im.ImModuleManager(/* ... */);

    // ✅ Phase R27: 监听 Auth 状态，自主初始化
    ref.listen(authProvider, (previous, next) {
      _handleAuthStateChange(manager, previous, next);
    });

    return manager;
  }

  void _handleAuthStateChange(
    im.ImModuleManager manager,
    AsyncValue? previous,
    AsyncValue next,
  ) {
    next.whenData((authState) {
      if (authState?.isLoggedIn == true) {
        // 登录成功 → 自主初始化
        manager.initialize(/* params */);
      } else if (previous?.value?.isLoggedIn == true) {
        // 登出 → 自主清理
        manager.shutdown();
      }
    });
  }
}
```

##### 依赖方向图 (最终版本)

```
┌────────────────────────────────────────────────────────────┐
│                     Presentation Layer                      │
│  ┌───────────────┐  ┌────────────────┐  ┌──────────────┐  │
│  │ AuthNotifier  │  │ ConnectionNotifier│  │ ConversationProviders │  │
│  │ (登录/登出)   │  │ (监听 IM 状态)  │  │ (使用 DAO)   │  │
│  └───────┬───────┘  └────────┬───────┘  └──────┬───────┘  │
│          │                   │                   │           │
│          │ 更新              │ 监听              │ 获取      │
│          │ AuthState         │ ImState           │ Database  │
│          ▼                   ▼                   ▼           │
└──────────┼───────────────────┼───────────────────┼───────────┘
           │                   │                   │
┌──────────┼───────────────────┼───────────────────┼───────────┐
│          │                   │                   │           │
│  ┌───────▼──────┐   ┌────────▼──────────┐  ┌────▼──────┐  │
│  │ authProvider │   │ imModuleManagerProvider │  │ DAOs     │  │
│  └──────────────┘   └────────┬──────────┘  └───────────┘  │
│                              │                              │
│                    监听      │ 自主初始化                   │
│                    AuthState │                              │
│                              ▼                              │
│                    ┌─────────────────┐                     │
│                    │ ImModuleManager │                     │
│                    │  (完全自包含)   │                     │
│                    ├─────────────────┤                     │
│                    │ - 拥有 Database │                     │
│                    │ - 拥有 XmppConn │                     │
│                    │ - 拥有所有组件   │                     │
│                    │ - 监听 Auth 状态 │                     │
│                    │ - 自主初始化/关闭 │                     │
│                    └─────────────────┘                     │
│                       Data/Lifecycle Layer                  │
└────────────────────────────────────────────────────────────┘
```

**关键改进**:
- ✅ **控制反转**: AuthNotifier 不再命令 IM，只负责更新状态
- ✅ **自主管理**: ImModuleManager 监听状态，自主决定何时初始化
- ✅ **完全自包含**: ImModuleManager 拥有并管理数据库的完整生命周期
- ✅ **单向数据流**: 状态向下流动，事件向上冒泡

##### 验证结果

✅ **六大验证点全部通过** (2026-01-08):

1. ✅ **数据库由 ImModuleManager 管理**
   ```bash
   grep -n "database;" im_module_manager.dart
   # 363: dynamic _database;
   # 364: dynamic get database => _database;
   ```

2. ✅ **监听 Auth 状态**
   ```bash
   grep -n "ref.listen(authProvider" im_module_provider.dart
   # 找到监听代码
   ```

3. ✅ **DAO Provider 统一模式**
   ```bash
   grep -c "ref.watch(imModuleManagerProvider).database" repository_providers.dart
   # 13 (所有 DAO Provider)
   ```

4. ✅ **无重复初始化**
   - ConnectionNotifier 不再调用 `ImSession.initialize()`
   - ImModuleManager 自主监听 AuthState

5. ✅ **Provider 工厂无异常**
   - 统一的 null 检查和错误处理
   - 13 个 DAO Provider 模式一致

6. ✅ **编译 0 错误**
   ```bash
   flutter analyze
   # Analyzing arise_edx...  No issues found!
   ```

##### 相关文档

- 完整实施细节: `docs/architecture/im_v2_phase_r27_summary.md` (已归档)
- 架构改进方案对比: `docs/architecture/im_v2_architecture_improvement_proposal.md` (已归档)
- Provider 工厂重构: `docs/architecture/provider_factory_refactor_summary.md` (已归档)

---

### 2.3 Layer 3: Data

#### 2.3.1 Manager 层设计决策 (ADR-003) ⭐

> **决策日期**: 2026-01-03
> **状态**: 已实施
> **背景**: 解决 God Class 问题，在 Repository 和 Infrastructure 之间引入 Manager 层

##### 架构演进历史

IM 模块的数据同步层经历了三个阶段：

| 阶段 | 结构 | 问题 |
|------|------|------|
| **V1** | 单一 `DataSyncCoordinator` | God Class (1691行)，职责过多 |
| **V2** (尝试) | 拆分为多个 `*SyncService` | 服务间边界不清，与 Repository 职责重叠 |
| **V3** (当前) | **Manager 层 + Orchestrator** | 按 XMPP 协议能力划分，清晰的分层 ✅ |

##### 核心矛盾

**Clean Architecture 的理想** vs **IM 业务的现实**

| Clean Architecture 期望 | IM 业务现实 |
|------------------------|-------------|
| Repository 是数据访问抽象 | XMPP 同步涉及复杂的协议交互 |
| UseCase 包含业务逻辑 | IM 的"业务逻辑"大部分是协议状态机 |
| 层间边界清晰 | MAM/Roster/MUC 天然交织 |

##### 解决方案：Manager 层

在 Repository 和 Infrastructure 之间增加 Manager 层：

```
Domain Layer
┌─────────────────────────────────────────┐
│  UseCase → Repository (interface)       │
└─────────────────────────────────────────┘
                    ↓ implements
Data Layer
┌─────────────────────────────────────────┐
│  Repository Impl                        │
│       ↓ uses (optional)                 │
│  DataSyncOrchestrator ←── 编排层        │
│       ↓ delegates                       │
│  Manager Layer ←─────── 能力层          │
│   ├─ RosterManager     (XEP-0144)       │
│   ├─ MucManager        (XEP-0045)       │
│   ├─ MamManager        (XEP-0313)       │
│   ├─ ClassSyncManager  (Business)       │
│   └─ RetryManager      (Local)          │
└─────────────────────────────────────────┘
                    ↓ uses
Infrastructure Layer
┌─────────────────────────────────────────┐
│  DAO, SendCoordinator, EventBus         │
└─────────────────────────────────────────┘
```

##### Manager 的职责边界

按 **XMPP 协议能力** 而非业务功能划分：

| Manager | XMPP 能力 | 核心方法 | 行数 |
|---------|----------|---------|------|
| `RosterManager` | XEP-0144 Roster | `syncRoster()`, `addContact()` | 503 |
| `MucManager` | XEP-0045 MUC + Bookmarks | `syncBookmarks()`, `joinGroups()` | 548 |
| `MamManager` | XEP-0313 MAM | `requestChatMam()`, `fetchForConversations()` | 945 |
| `ClassSyncManager` | 业务 API (班级) | `discoverAndSyncClasses()` | 768 |
| `RetryManager` | 本地重试 | `retryFailedMessages()` | 386 |

**总计**: 5 个 Manager，~3,150 行代码（替代了原 1,691 行的 God Class）

##### Orchestrator 保持轻薄

`DataSyncOrchestrator` (675 行) 只负责：
- ✅ 同步流程编排（阶段顺序）
- ✅ 进度状态管理
- ✅ 取消令牌传递
- ✅ 事件发射

**不负责**：具体的同步逻辑（全部委托给 Manager）

**示例**:
```dart
class DataSyncOrchestrator {
  final RosterManager _rosterManager;
  final MucManager _mucManager;
  final MamManager _mamManager;

  Future<void> performFullSync(CancellationToken token) async {
    try {
      _updateProgress(SyncStage.roster, 0.0);

      // 阶段 1: Roster 同步 (委托给 RosterManager)
      await _rosterManager.syncRoster(token);
      _updateProgress(SyncStage.roster, 1.0);

      // 阶段 2: MUC 同步 (委托给 MucManager)
      await _mucManager.syncBookmarks(token);
      _updateProgress(SyncStage.groups, 1.0);

      // 阶段 3: MAM 同步 (委托给 MamManager)
      await _mamManager.fetchForConversations(token);
      _updateProgress(SyncStage.messages, 1.0);

      _eventBus.emit(DataSyncCompleted());
    } catch (e) {
      _eventBus.emit(DataSyncFailed(e));
    }
  }
}
```

##### 权衡点

**优势**:
- ✅ 职责单一：每个 Manager 对应一个 XMPP 能力
- ✅ 易于测试：可单独 mock 和测试
- ✅ 易于扩展：新增能力只需新增 Manager

**劣势**:
- ⚠️ 增加了一层抽象（但代价可接受）
- ⚠️ Manager 之间可能有依赖（通过 Orchestrator 协调）

##### 相关文档

- 完整 ADR: `docs/architecture/ADR-003-manager-layer-design.md` (已归档)

---

#### 2.3.2 数据源与缓存

```dart
/// 数据源工厂
class DataSourceFactory {
  final ImConfig _config;

  DataSourceFactory(this._config);

  GroupAdminDataSource createGroupAdminDataSource() {
    return switch (_config.dataSourceMode) {
      DataSourceMode.xmpp => XmppGroupAdminDataSource(...),
      DataSourceMode.api => ApiGroupAdminDataSource(...),
      DataSourceMode.hybrid => HybridGroupAdminDataSource(...),
    };
  }
}

/// 缓存仓库包装
class CachedRepository<T> {
  final Repository<T> _delegate;
  final Cache<String, T> _cache;
  final Duration _maxAge;

  Future<T> get(String id, {bool forceRefresh = false}) async {
    if (!forceRefresh) {
      final cached = _cache.get(id);
      if (cached != null && !cached.isExpired(_maxAge)) {
        return cached.value;
      }
    }

    final fresh = await _delegate.get(id);
    _cache.put(id, fresh);
    return fresh;
  }
}

/// 数据库分离
// im_database.dart
@DriftDatabase(tables: [Messages, Conversations, GroupMembers, ...])
class ImDatabase extends _$ImDatabase {
  // IM 专用数据
}

// business_database.dart
@DriftDatabase(tables: [Classes, Courses, Users, ...])
class BusinessDatabase extends _$BusinessDatabase {
  // 业务数据，可跨用户共享
}
```

### 2.4 Layer 4: Business

```dart
/// 消息发送流水线
class MessageSendPipeline {
  final MessageRepository _messageRepo;
  final XmppClient _xmppClient;
  final SendQueue _queue;

  Future<void> send(SendMessageParams params) async {
    // 1. 创建消息 (乐观更新)
    final message = ImMessage(
      id: Uuid().v4(),
      body: params.body,
      status: MessageStatus.pending,
      timestamp: DateTime.now(),
    );

    // 2. 立即入库 (UI 可见)
    await _messageRepo.insert(message);

    // 3. 加入发送队列
    _queue.enqueue(SendTask(
      message: message,
      onSuccess: (serverMessage) async {
        // 更新服务器返回的 ID 和时间戳
        await _messageRepo.update(message.id, serverMessage);
      },
      onFailure: (error) async {
        await _messageRepo.updateStatus(message.id, MessageStatus.failed);
      },
    ));
  }
}

/// 发送队列
class SendQueue {
  final Queue<SendTask> _queue = Queue();
  bool _isProcessing = false;
  bool _isPaused = false;  // 网络断开时暂停

  void enqueue(SendTask task) {
    _queue.add(task);
    _process();
  }

  void pause() => _isPaused = true;

  void resume() {
    _isPaused = false;
    _process();
  }

  Future<void> _process() async {
    if (_isProcessing || _isPaused || _queue.isEmpty) return;
    _isProcessing = true;

    while (_queue.isNotEmpty && !_isPaused) {
      final task = _queue.removeFirst();
      try {
        final result = await _sendWithRetry(task);
        task.onSuccess(result);
      } catch (e) {
        task.onFailure(e);
      }
    }

    _isProcessing = false;
  }

  Future<ImMessage> _sendWithRetry(SendTask task, {int retries = 3}) async {
    for (var i = 0; i < retries; i++) {
      try {
        return await _xmppClient.sendMessage(task.message);
      } catch (e) {
        if (i == retries - 1) rethrow;
        await Future.delayed(Duration(seconds: pow(2, i).toInt()));
      }
    }
    throw StateError('Unreachable');
  }
}
```

### 2.5 Layer 5: UI

```dart
/// 连接状态 Banner
class ImConnectionBanner extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(connectionStateProvider);
    final syncProgress = ref.watch(syncProgressProvider);

    return AnimatedSwitcher(
      duration: Duration(milliseconds: 200),
      child: switch (state) {
        ConnectionState.connecting => _buildBanner(
          icon: Icons.sync,
          text: '正在连接...',
          color: Colors.orange,
        ),
        ConnectionState.reconnecting => _buildBanner(
          icon: Icons.wifi_off,
          text: '正在重连...',
          color: Colors.orange,
        ),
        ConnectionState.connected when syncProgress.isSyncing => _buildBanner(
          icon: Icons.cloud_download,
          text: '正在同步消息...',
          color: Colors.blue,
        ),
        ConnectionState.error => _buildBanner(
          icon: Icons.error,
          text: '连接失败，点击重试',
          color: Colors.red,
          onTap: () => ref.read(connectionProvider.notifier).reconnect(),
        ),
        _ => SizedBox.shrink(),
      },
    );
  }
}

/// 未完成功能标记
void showUnimplementedFeature(String featureName) {
  showToast('$featureName 功能开发中');
  // TODO: [$featureName] 待实现
  debugPrint('TODO: [$featureName] 待实现');
}
```

#### 2.5.1 断线 UI 稳定性

> 来源: refactor-im-messaging/specs/connection-resilience-ui/spec.md

**核心原则**：有缓存就继续显示，不跳错误页

```dart
/// 断线时保持消息列表显示
Widget _buildNormalModeList(...) {
  final messagesAsync = ref.watch(conversationMessagesProvider(jid));

  return messagesAsync.when(
    data: (messages) => _buildMessageList(messages),

    loading: () {
      final cached = messagesAsync.valueOrNull;
      if (cached != null) {
        // ✅ 有缓存：继续显示 + 加载指示器
        return Stack(children: [
          _buildMessageList(cached),
          _ConnectionStatusBanner(status: ConnectionStatus.loading),
        ]);
      }
      return const LoadingIndicator();
    },

    error: (error, stack) {
      final cached = messagesAsync.valueOrNull;
      if (cached != null) {
        // ✅ 有缓存：继续显示 + 错误横幅
        return Stack(children: [
          _buildMessageList(cached),
          _ConnectionStatusBanner(
            status: ConnectionStatus.error,
            onRetry: () => ref.invalidate(conversationMessagesProvider(jid)),
          ),
        ]);
      }
      // ❌ 无缓存：显示错误页
      return ChatErrorState(error: error);
    },
  );
}
```

#### 2.5.2 连接状态横幅

```dart
/// 轻量级状态指示器（非 Toast）
class _ConnectionStatusBanner extends StatelessWidget {
  final ConnectionStatus status;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
        color: status == ConnectionStatus.error
            ? Colors.red.shade50
            : Colors.blue.shade50,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (status == ConnectionStatus.loading)
              const SizedBox(
                width: 16, height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            const SizedBox(width: 8),
            Text(
              status == ConnectionStatus.error
                  ? '连接失败，点击重试'
                  : '正在重新连接...',
              style: const TextStyle(fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }
}
```

## 3. 配置中心

```dart
/// IM 配置
class ImConfig {
  // 连接配置
  final String xmppHost;
  final int xmppPort;
  final bool useTls;
  final TransportType transportType;  // tcp / websocket

  // 重连配置
  final int maxReconnectAttempts;
  final Duration initialReconnectDelay;
  final double reconnectBackoffMultiplier;

  // 同步配置
  final int mamPageSize;
  final Duration mamSyncTimeout;
  final bool enableCarbons;

  // 缓存配置
  final Duration groupListCacheMaxAge;
  final Duration memberListCacheMaxAge;
  final int messageCacheMaxSize;

  // 功能开关
  final bool enableMessageEdit;
  final bool enableMessageRetract;
  final bool enableReadReceipts;
  final bool enableTypingIndicator;

  // 调试开关
  final bool enableDebugPanel;
  final bool enableXmppLogging;
  final bool enablePerformanceOverlay;

  // 从环境变量/配置文件加载
  factory ImConfig.fromEnv() { ... }
}
```

## 4. 迁移策略

### 4.1 渐进式迁移

```
Week 1-2: Layer 1 (Transport)
  - 不影响现有功能
  - 新增 WebSocket 支持
  - 验证协议一致性

Week 3-4: Layer 2 (Lifecycle)
  - 重构连接管理
  - 保持 API 兼容
  - 灰度测试

Week 5-6: Layer 3 (Data)
  - 数据库迁移
  - DataSource 抽象
  - 缓存层

Week 7: Layer 4 (Business)
  - UseCase 补全
  - 发送流水线

Week 8: Layer 5 (UI) + 测试
  - 性能优化收尾
  - 集成测试
  - 文档归档
```

### 4.2 回滚策略

```dart
/// 功能开关控制
class FeatureFlags {
  static bool get useNewConnectionManager =>
    RemoteConfig.getBool('im_new_connection_manager', false);

  static bool get useNewSendPipeline =>
    RemoteConfig.getBool('im_new_send_pipeline', false);
}

/// 条件执行
void sendMessage(params) {
  if (FeatureFlags.useNewSendPipeline) {
    _newPipeline.send(params);
  } else {
    _legacySendMessage(params);  // 保留旧代码
  }
}
```

## 5. UseCase 拆分方案

> 来源: im-refactoring/analysis-06-refactoring-plan.md

### 5.1 超标文件清单

```
┌─────────────────────────────────────────────────────────────────────┐
│                         重构优先级矩阵                                │
├─────────────────────────────────────────────────────────────────────┤
│                                                                      │
│   高影响                                                             │
│      ▲                                                               │
│      │  ┌───────────────────┐    ┌───────────────────┐              │
│      │  │data_sync_         │    │media_message_     │              │
│      │  │coordinator        │    │sender             │              │
│      │  │(1,658 行) P0      │    │(975 行) P0        │              │
│      │  └───────────────────┘    └───────────────────┘              │
│      │                                                               │
│      │  ┌───────────────────┐    ┌───────────────────┐              │
│      │  │mam_sync_manager   │    │conversation_      │              │
│      │  │(1,319 行) P1      │    │provider (724行) P1│              │
│      │  └───────────────────┘    └───────────────────┘              │
│      │                                                               │
│   低影响                                                    高紧急   │
│      └──────────────────────────────────────────────────────►       │
│                                                                      │
└─────────────────────────────────────────────────────────────────────┘
```

### 5.2 DataSyncCoordinator 拆分

**重构前** (1,658 行):
```
data_sync_coordinator.dart
├── 职责 1: Roster 同步 (~300 行)
├── 职责 2: Bookmarks 同步 (~200 行)
├── 职责 3: 会话初始化 (~250 行)
├── 职责 4: 群成员同步 (~200 行)
├── 职责 5: MAM 触发 (~300 行)
├── 职责 6: 连接状态监听 (~150 行)
└── 职责 7: 重连后恢复 (~200 行)
```

**重构后**:
```
domain/usecases/sync/
├── sync_roster_usecase.dart           (~100 行)
├── sync_bookmarks_usecase.dart         (~80 行)
├── init_conversations_usecase.dart    (~120 行)
├── sync_group_members_usecase.dart    (~100 行)
└── trigger_mam_sync_usecase.dart      (~100 行)

data/coordinators/
└── data_sync_coordinator.dart         (~300 行) ← 瘦身版
```

| 指标 | 重构前 | 重构后 | 变化 |
|------|--------|--------|------|
| 主文件行数 | 1,658 | ~300 | **-82%** |
| 总代码行数 | 1,658 | ~800 | -52% |
| 可测试性 | 难 | 易 | ✅ |

### 5.3 MediaMessageSender 拆分

**重构前** (975 行):
```
media_message_sender.dart
├── 校验方法: validateImage/Video/File
├── 乐观发送: sendImageOptimistic/sendVideoOptimistic/sendFileOptimistic
├── 重试方法: retrySendImage/retrySendVideo/retrySendFile
└── 上传处理: _processInBackground, _handleUploadSuccess/Failure
```

**重构后**:
```
domain/usecases/media/
├── validate_media_usecase.dart        (~100 行)
├── send_media_usecase.dart            (~200 行)
├── retry_media_upload_usecase.dart    (~150 行)
└── upload_media_usecase.dart          (~200 行)

data/coordinators/senders/
└── media_message_sender.dart          (~150 行) ← 瘦身版
```

| 指标 | 重构前 | 重构后 | 变化 |
|------|--------|--------|------|
| 主文件行数 | 975 | ~150 | **-85%** |
| UseCase 数量 | 0 | 4 | +4 |

### 5.4 新增 UseCase 清单

| 类别 | UseCase | 行数 | 职责 |
|------|---------|------|------|
| **会话管理** ||||
| | PinConversationUseCase | ~60 | 置顶会话 |
| | UnpinConversationUseCase | ~60 | 取消置顶 |
| | MuteConversationUseCase | ~60 | 免打扰切换 |
| | DeleteConversationUseCase | ~80 | 删除会话 |
| | SaveDraftUseCase | ~50 | 保存草稿 |
| **媒体上传** ||||
| | ValidateMediaUseCase | ~100 | 校验媒体文件 |
| | SendMediaUseCase | ~200 | 乐观发送 |
| | RetryMediaUploadUseCase | ~150 | 重试上传 |
| | UploadMediaUseCase | ~200 | 后台上传处理 |
| **同步管理** ||||
| | SyncRosterUseCase | ~100 | 同步联系人列表 |
| | SyncBookmarksUseCase | ~80 | 同步群书签 |
| | InitConversationsUseCase | ~120 | 初始化会话 |
| | SyncGroupMembersUseCase | ~100 | 同步群成员 |
| | TriggerMamSyncUseCase | ~100 | 触发 MAM 同步 |
| **MAM 历史** ||||
| | FetchChatHistoryUseCase | ~150 | 拉取单聊历史 |
| | FetchGroupHistoryUseCase | ~150 | 拉取群聊历史 |
| | DetectMessageGapUseCase | ~100 | 检测消息缺口 |
| | SyncIncrementalUseCase | ~120 | 增量同步 |

**总计**: 新增 18 个 UseCase，预计代码量减少 **14%**

## 6. 消息操作管理器

> 来源: refactor-im-messaging/specs/message-operation-manager/spec.md

```dart
/// 统一的消息操作管理器
/// 处理: 编辑、撤回、转发、删除
class MessageOperationManager {
  final MessageRepository _messageRepo;
  final ConversationRepository _conversationRepo;
  final XmppOperationSender _xmppSender;
  final EventBus _eventBus;

  /// 编辑消息
  Future<Result<ImMessage>> editMessage({
    required String messageId,
    required String newBody,
  }) async {
    final message = await _messageRepo.get(messageId);

    // 校验: 只能编辑自己的消息
    if (message.authorId != currentUserId) {
      return Failure(NotAuthorizedError());
    }

    // 校验: 10 分钟内可编辑
    if (DateTime.now().difference(message.timestamp) > Duration(minutes: 10)) {
      return Failure(NotAuthorizedError());
    }

    // 发送编辑请求
    await _xmppSender.sendEdit(messageId, newBody);

    // 更新本地
    final updated = message.copyWith(body: newBody, isEdited: true);
    await _messageRepo.update(updated);

    // 更新会话 lastMessage
    await _conversationRepo.updateLastMessage(message.conversationId, updated);

    // 发送事件
    _eventBus.emit(MessageEdited(updated));

    return Success(updated);
  }

  /// 撤回消息
  Future<Result<void>> retractMessage(String messageId) async {
    // ... 类似编辑逻辑
    // 会话 lastMessage 更新为 "[消息已撤回]"
  }

  /// 删除消息
  Future<Result<void>> deleteMessage(String messageId) async {
    final message = await _messageRepo.get(messageId);
    await _messageRepo.delete(messageId);

    // 如果是最后一条消息，回退到上一条
    final isLast = await _conversationRepo.isLastMessage(
      message.conversationId, messageId,
    );
    if (isLast) {
      final previous = await _messageRepo.getPreviousMessage(
        message.conversationId, messageId,
      );
      await _conversationRepo.updateLastMessage(
        message.conversationId, previous,
      );
    }

    return Success(null);
  }

  /// 转发消息
  Future<Result<String>> forwardMessage({
    required String messageId,
    required String targetConversationId,
  }) async {
    final original = await _messageRepo.get(messageId);

    // 创建新消息
    final forwarded = ImMessage(
      id: Uuid().v4(),
      body: original.body,
      conversationId: targetConversationId,
      // ...
    );

    await _messageRepo.insert(forwarded);
    await _xmppSender.sendMessage(forwarded);

    // 返回新消息 ID（用于跳转定位）
    return Success(forwarded.id);
  }
}
```

## 7. 实现细节补充

> 补充自: Phase 3.4 拆分设计讨论

### 7.1 flutter_chat_ui 的借鉴

flutter_chat_ui 使用了清晰的操作流模式，值得借鉴：

```dart
/// 操作类型枚举
enum ChatOperationType { insert, insertAll, update, remove, set }

/// 操作事件（用于通知 UI）
class ChatOperation {
  final ChatOperationType type;
  final Message? oldMessage;  // update 时使用
  final Message? message;
  final int? index;
  final List<Message>? messages;  // insertAll/set 时使用
  final bool animated;

  // 工厂方法
  factory ChatOperation.insert(Message message, int index, {bool animated = true});
  factory ChatOperation.update(Message oldMessage, Message newMessage, int index);
  factory ChatOperation.remove(Message message, int index, {bool animated = true});
  factory ChatOperation.set(List<Message> messages, {bool animated = true});
}

/// 控制器接口
abstract class ChatController {
  Future<void> insertMessage(Message message, {int? index});
  Future<void> updateMessage(Message oldMessage, Message newMessage);
  Future<void> removeMessage(Message message);
  Future<void> setMessages(List<Message> messages);

  List<Message> get messages;
  Stream<ChatOperation> get operationsStream;  // 关键：操作流

  void dispose();
}
```

**核心思想**：
- **操作流** 而非状态流，UI 收到具体操作类型可以做精确动画
- **index 信息** 帮助 UI 定位变化位置
- **oldMessage** 支持 diff 计算

### 7.2 异步任务管理基础设施

#### 7.2.1 取消令牌 (CancellationToken)

用于优雅中断长时间循环，避免 `_isDisposed` 检查散落各处：

```dart
/// 可取消的异步操作令牌
class CancellationToken {
  bool _isCancelled = false;
  final _completer = Completer<void>();

  /// 是否已取消
  bool get isCancelled => _isCancelled;

  /// 取消时 complete 的 Future（用于 Future.any 竞争）
  Future<void> get cancelled => _completer.future;

  /// 执行取消
  void cancel() {
    if (!_isCancelled) {
      _isCancelled = true;
      _completer.complete();
    }
  }

  /// 检查并抛出异常（用于循环中）
  void throwIfCancelled() {
    if (_isCancelled) {
      throw CancelledException();
    }
  }
}

/// 取消异常
class CancelledException implements Exception {
  @override
  String toString() => 'Operation was cancelled';
}

// 使用示例
Future<void> _executeTasks(List<Task> tasks, CancellationToken token) async {
  for (final task in tasks) {
    token.throwIfCancelled(); // 每次迭代前检查
    await _executeTask(task);
  }
}

// 或用于超时竞争
Future<T> withCancellation<T>(Future<T> future, CancellationToken token) {
  return Future.any([
    future,
    token.cancelled.then((_) => throw CancelledException()),
  ]);
}
```

#### 7.2.2 Completer 注册表 (CompleterRegistry)

用于 dispose 时统一清理等待中的 Completer，防止调用方永久阻塞：

```dart
/// Completer 注册表
class CompleterRegistry<T> {
  final _completers = <String, Completer<T>>{};

  /// 注册一个 Completer
  Completer<T> register(String id) {
    final completer = Completer<T>();
    _completers[id] = completer;
    return completer;
  }

  /// 完成指定 Completer
  void complete(String id, T value) {
    final completer = _completers.remove(id);
    if (completer != null && !completer.isCompleted) {
      completer.complete(value);
    }
  }

  /// 错误完成指定 Completer
  void completeError(String id, Object error) {
    final completer = _completers.remove(id);
    if (completer != null && !completer.isCompleted) {
      completer.completeError(error);
    }
  }

  /// dispose 时取消所有等待中的 Completer
  void cancelAll([Object? error]) {
    final err = error ?? StateError('Registry disposed');
    for (final completer in _completers.values) {
      if (!completer.isCompleted) {
        completer.completeError(err);
      }
    }
    _completers.clear();
  }

  /// 当前等待中的数量
  int get pendingCount => _completers.length;
}

// 使用示例（MamSyncManager 中）
class MamSyncManager {
  final _mamResponseRegistry = CompleterRegistry<MamPageResult>();

  Future<MamPageResult> _queryMamPage(...) async {
    final queryId = 'mam_${DateTime.now().millisecondsSinceEpoch}';
    final completer = _mamResponseRegistry.register(queryId);

    try {
      await _sendCoordinator.requestMamHistory(...);
      return await completer.future.timeout(Duration(seconds: 30));
    } finally {
      // 确保清理（超时或成功都需要）
      _mamResponseRegistry.complete(queryId, /* 不会重复完成 */);
    }
  }

  void dispose() {
    _mamResponseRegistry.cancelAll(); // 一行清理所有等待者
  }
}
```

#### 7.2.3 后台任务追踪器 (BackgroundTaskTracker)

用于追踪后台任务，dispose/stop 时可等待完成：

```dart
/// 后台任务追踪器
class BackgroundTaskTracker {
  Future<void>? _currentTask;
  bool _isDisposed = false;

  /// 运行后台任务（替换当前任务）
  void run(Future<void> Function() task) {
    if (_isDisposed) return;
    _currentTask = Future(() async {
      try {
        await task();
      } catch (e) {
        // 后台任务错误不抛出，仅记录
        imLogWarn('后台任务失败: $e');
      }
    });
  }

  /// 等待当前任务完成
  Future<void> waitForCompletion({
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final task = _currentTask;
    if (task != null) {
      try {
        await task.timeout(timeout);
      } on TimeoutException {
        imLogWarn('后台任务等待超时');
      }
    }
  }

  /// 标记为已销毁
  void dispose() {
    _isDisposed = true;
  }
}

// 使用示例（DataSyncCoordinator 中）
class DataSyncCoordinator {
  final _bgTracker = BackgroundTaskTracker();

  void startSync() {
    _bgTracker.run(() async {
      await _syncRoster();
      await _syncBookmarks();
      await _syncMam();
    });
  }

  Future<void> stopSync() async {
    await _bgTracker.waitForCompletion(); // 等待后台任务
    _bgTracker.dispose();
  }
}
```

### 7.3 Drift 数据库集成模式

#### 7.3.1 DAO 与 Service 分离

```dart
/// DAO 层：纯数据库操作，无业务逻辑
@DriftAccessor(tables: [Messages])
class MessagesDao extends DatabaseAccessor<ImDatabase>
    with _$MessagesDaoMixin {

  Future<void> insert(MessagesCompanion message) =>
      into(messages).insert(message);

  Future<void> updateById(String id, MessagesCompanion updates) =>
      (update(messages)..where((m) => m.id.equals(id))).write(updates);

  Stream<List<Message>> watchByConversation(String bareJid) =>
      (select(messages)..where((m) => m.conversationBareJid.equals(bareJid)))
          .watch();
}

/// Service 层：业务逻辑，调用 DAO
class MessageService {
  final MessagesDao _dao;
  final EventBus _eventBus;

  Future<void> insertMessage(ImMessage message) async {
    // 1. 转换为数据库模型
    final companion = MessageMapper.toCompanion(message);

    // 2. 写入数据库
    await _dao.insert(companion);

    // 3. 发送业务事件
    _eventBus.emit(MessageInserted(message));
  }
}
```

#### 7.3.2 事务边界

```dart
/// 涉及多表操作时使用事务
class ConversationService {
  final ImDatabase _db;

  Future<void> deleteConversation(String bareJid) async {
    await _db.transaction(() async {
      // 1. 删除消息
      await _db.messagesDao.deleteByConversation(bareJid);

      // 2. 删除同步元数据
      await _db.syncMetaDao.delete(bareJid);

      // 3. 删除会话
      await _db.conversationsDao.delete(bareJid);

      // 4. 如果是群聊，删除成员
      if (JidHelper.isGroupJid(bareJid)) {
        await _db.groupMembersDao.deleteByRoom(bareJid);
      }
    });
  }
}
```

#### 7.3.3 批量写入优化

```dart
/// 批量插入（避免 N 次单独 insert）
class MessagesDao {
  Future<void> insertBatch(List<MessagesCompanion> messages) async {
    await batch((batch) {
      batch.insertAll(this.messages, messages, mode: InsertMode.insertOrIgnore);
    });
  }
}

/// 分批写入（避免单次写入过大）
Future<void> insertLargeBatch(List<Message> messages) async {
  const batchSize = 100;
  for (var i = 0; i < messages.length; i += batchSize) {
    final batch = messages.skip(i).take(batchSize).toList();
    await _dao.insertBatch(batch.map(MessageMapper.toCompanion).toList());

    // 让出 UI 线程
    await Future.delayed(Duration.zero);
  }
}
```

### 7.4 IM 场景具体实施

#### 7.4.1 MamSyncManager 拆分后结构

```
lib/features/im_v2/data/coordinators/mam_sync/
├── mam_sync_manager.dart          # Facade (200行) - 对外入口
├── mam_task_scheduler.dart        # 任务调度 - 创建/管理 MamSyncTask
├── mam_pagination_executor.dart   # 分页执行 - 正向/反向分页
├── mam_gap_detector.dart          # Gap检测 - 定期检查消息空洞
├── mam_sync_state.dart            # 状态定义 - SyncState 枚举
└── mam_query_handler.dart         # 查询处理 - MAM IQ 请求/响应
```

**对象所有权**：
```
MamSyncManager (owner)
├── owns: MamTaskScheduler
├── owns: MamPaginationExecutor
├── owns: MamGapDetector
├── owns: CompleterRegistry<MamPageResult>
├── owns: CancellationToken
└── uses: MamSyncTasksDao (injected)
      uses: ConversationSyncMetaDao (injected)
      uses: SendCoordinator (injected)
```

#### 7.4.2 DataSyncCoordinator 拆分后结构

```
lib/features/im_v2/data/coordinators/sync/
├── data_sync_coordinator.dart     # Orchestrator (250行) - 对外入口
├── services/
│   ├── roster_sync_service.dart         # Roster同步
│   ├── bookmarks_sync_service.dart      # Bookmarks同步 + 班级发现
│   ├── muc_join_service.dart            # 群聊加入
│   ├── mam_fetch_service.dart           # MAM拉取调度
│   ├── class_member_sync_service.dart   # 班级成员同步
│   └── failed_message_retry_service.dart # 失败消息重试
├── sync_progress_tracker.dart     # 进度追踪
└── sync_operation.dart            # 操作事件（借鉴 ChatOperation）
```

**SyncOperation 设计**（借鉴 flutter_chat_ui）：
```dart
enum SyncOperationType {
  rosterStarted,
  rosterCompleted,
  bookmarksStarted,
  bookmarksCompleted,
  mamStarted,
  mamProgress,
  mamCompleted,
  error,
}

class SyncOperation {
  final SyncOperationType type;
  final String? step;       // 当前步骤描述
  final int? progress;      // 进度 (0-100)
  final int? total;         // 总数
  final Object? error;      // 错误信息

  factory SyncOperation.rosterCompleted(int contactCount);
  factory SyncOperation.mamProgress(int synced, int total);
  factory SyncOperation.error(Object error, {bool recoverable = true});
}

abstract class SyncCoordinator {
  Stream<SyncOperation> get operationsStream; // 关键：操作流
  SyncProgress get currentProgress;
  Future<void> startSync();
  Future<void> stopSync();
  void dispose();
}
```

#### 7.4.3 生命周期链路

```
XmppConnection.connect()
       ↓
   session_start 事件
       ↓
DataSyncCoordinator.startSync()
       ↓
┌──────┴──────┐
↓             ↓
RosterSync    BookmarksSync → MucJoinService
       ↓             ↓
       └──────┬──────┘
              ↓
       MamFetchService → MamSyncManager
              ↓
       ClassMemberSync (后台)
              ↓
       FailedMessageRetry (后台)
              ↓
       DataSyncCompleted 事件
```

**停止链路**（逆序）：
```
XmppConnection.disconnect() 或 用户登出
       ↓
DataSyncCoordinator.stopSync()
       ↓
   等待后台任务完成 (BackgroundTaskTracker)
       ↓
   取消所有等待中的请求 (CompleterRegistry)
       ↓
   MamSyncManager.stopGapDetection()
       ↓
   清理状态，准备下次连接
```

### 7.5 实施顺序建议

| 阶段 | 内容 | 风险 | 产出 |
|------|------|------|------|
| **Phase 1** | 添加基础设施 | 低 | `CancellationToken`, `CompleterRegistry`, `BackgroundTaskTracker` |
| **Phase 2** | 创建 SyncOperation | 低 | 借鉴 ChatOperation 的事件模式 |
| **Phase 3** | 拆分 MamSyncManager | 中 | 5个文件，Facade 保持接口兼容 |
| **Phase 4** | 拆分 DataSyncCoordinator | 中 | 7个文件，Orchestrator 保持接口兼容 |
| **Phase 5** | 集成测试 | 低 | 确保拆分后功能一致 |

**每个阶段的验证标准**：
- [ ] 运行现有单元测试通过
- [ ] 手动测试：登录 → 同步 → 发消息 → 断线重连
- [ ] 检查日志无异常

---

## 8. MAM 实现对比分析（参考 Conversations）

> 参考项目：[Conversations](https://github.com/siacs/Conversations) - 成熟的 Android XMPP 客户端
>
> 分析目的：当前 MAM 实现存在"首次拉不到数据"和"历史数据报错"问题，
> 对比 Conversations 成熟实现，记录差异，待结构调整完成后进行内部逻辑改造。

### 8.1 架构对比 UML

#### 8.1.1 Conversations MAM 架构（目标参考）

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                      Conversations MAM Architecture                          │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                              │
│  ┌──────────────────────┐                                                   │
│  │ MessageArchiveManager │ ◄─────── 单一入口，管理所有 MAM 操作              │
│  └──────────┬───────────┘                                                   │
│             │                                                                │
│             │ 持有                                                           │
│             ▼                                                                │
│  ┌──────────────────────┐                                                   │
│  │  Set<Query> queries  │ ◄─────── 活跃查询集合（synchronized 保护）         │
│  └──────────┬───────────┘                                                   │
│             │                                                                │
│             │ 创建/管理                                                       │
│             ▼                                                                │
│  ┌──────────────────────────────────────────────────────────────────────┐   │
│  │                            Query (内部类)                             │   │
│  ├──────────────────────────────────────────────────────────────────────┤   │
│  │  - id: String (queryId)           ─── 唯一标识，用于匹配响应           │   │
│  │  - start: long (timestamp)        ─── 起始时间戳                      │   │
│  │  - end: long (timestamp)          ─── 结束时间戳                      │   │
│  │  - reference: String              ─── RSM 分页游标                    │   │
│  │  - conversation: Conversation     ─── 关联会话（null=全账户）          │   │
│  │  - pagingOrder: PagingOrder       ─── NORMAL(正序) / REVERSE(逆序)    │   │
│  │  - catchup: boolean               ─── 是否为 catchup 模式             │   │
│  │  ─────────────────────────────────────────────────────────────────── │   │
│  │  - totalCount: int                ─── RSM 返回的 count                │   │
│  │  - actualCount: int               ─── 累计接收消息数                   │   │
│  │  - actualInThisQuery: int         ─── 本批次接收数                     │   │
│  │  ─────────────────────────────────────────────────────────────────── │   │
│  │  + next(lastId): Query            ─── 创建下一页查询（正序）           │   │
│  │  + prev(firstId): Query           ─── 创建上一页查询（逆序）           │   │
│  │  + incrementMessageCount()        ─── 接收消息时调用                   │   │
│  └──────────────────────────────────────────────────────────────────────┘   │
│                                                                              │
│  ┌──────────────────────────────────────────────────────────────────────┐   │
│  │                         MamReference (值对象)                         │   │
│  ├──────────────────────────────────────────────────────────────────────┤   │
│  │  - timestamp: long                ─── 毫秒时间戳                       │   │
│  │  - reference: String              ─── stanza ID（可选）               │   │
│  │  ─────────────────────────────────────────────────────────────────── │   │
│  │  + max(a, b): MamReference        ─── 取较新的参考点                   │   │
│  │  + timeOnly(): MamReference       ─── 仅保留时间戳（回退用）            │   │
│  └──────────────────────────────────────────────────────────────────────┘   │
│                                                                              │
│  ┌──────────────────────────────────────────────────────────────────────┐   │
│  │                          RSM Set (分页请求)                           │   │
│  ├──────────────────────────────────────────────────────────────────────┤   │
│  │  使用方式：                                                            │   │
│  │  ┌────────────────────────────────────────────────────────────────┐  │   │
│  │  │ <set xmlns='http://jabber.org/protocol/rsm'>                   │  │   │
│  │  │   <after>stanza-id-123</after>  ← 正序分页                      │  │   │
│  │  │   <max>50</max>                                                │  │   │
│  │  │ </set>                                                         │  │   │
│  │  └────────────────────────────────────────────────────────────────┘  │   │
│  │  或：                                                                 │   │
│  │  ┌────────────────────────────────────────────────────────────────┐  │   │
│  │  │ <set xmlns='http://jabber.org/protocol/rsm'>                   │  │   │
│  │  │   <before>stanza-id-456</before>  ← 逆序分页                    │  │   │
│  │  │   <max>50</max>                                                │  │   │
│  │  │ </set>                                                         │  │   │
│  │  └────────────────────────────────────────────────────────────────┘  │   │
│  │  或（从最新开始）：                                                    │   │
│  │  ┌────────────────────────────────────────────────────────────────┐  │   │
│  │  │ <set xmlns='http://jabber.org/protocol/rsm'>                   │  │   │
│  │  │   <before/>  ← 空元素（不是空字符串！）                          │  │   │
│  │  │   <max>50</max>                                                │  │   │
│  │  │ </set>                                                         │  │   │
│  │  └────────────────────────────────────────────────────────────────┘  │   │
│  └──────────────────────────────────────────────────────────────────────┘   │
│                                                                              │
└─────────────────────────────────────────────────────────────────────────────┘
```

#### 8.1.2 当前实现架构（问题所在）

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                      Current MAM Architecture (Problems)                     │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                              │
│  ┌────────────────────────┐    ┌─────────────────────────┐                  │
│  │ DataSyncCoordinator    │    │    MamSyncManager       │                  │
│  │ (首次同步 MAM 请求)     │    │ (Gap Detection + 分页)   │                  │
│  └───────────┬────────────┘    └───────────┬─────────────┘                  │
│              │                              │                                │
│              │ ❌ 两处发 MAM 请求，逻辑分散                                   │
│              ▼                              ▼                                │
│  ┌──────────────────────────────────────────────────────────────────────┐   │
│  │                      SendCoordinator (发送层)                         │   │
│  │  requestMamHistory() / requestMucMamHistory()                        │   │
│  └──────────────────────────────────────────────────────────────────────┘   │
│                                                                              │
│  ❌ 问题 1: 无 Query 对象                                                    │
│  ┌──────────────────────────────────────────────────────────────────────┐   │
│  │  当前：直接调用 sendCoordinator，无状态追踪                            │   │
│  │  ─────────────────────────────────────────────────────────────────── │   │
│  │  await _sendCoordinator.requestMamHistory(                           │   │
│  │    with_: bareJid,                                                   │   │
│  │    max: 20,                                                          │   │
│  │    beforeId: '',  ← ❌ 空字符串不是有效的 RSM 分页                     │   │
│  │  );                                                                  │   │
│  │  // Fire-and-forget，无法追踪响应                                      │   │
│  └──────────────────────────────────────────────────────────────────────┘   │
│                                                                              │
│  ❌ 问题 2: 无 MamReference                                                  │
│  ┌──────────────────────────────────────────────────────────────────────┐   │
│  │  当前：仅用 lastOnlineStanzaId 或空字符串                             │   │
│  │  ─────────────────────────────────────────────────────────────────── │   │
│  │  final lastStanzaId = meta?.lastOnlineStanzaId;                      │   │
│  │  if (lastStanzaId != null) {                                         │   │
│  │    afterId: lastStanzaId                                             │   │
│  │  } else {                                                            │   │
│  │    beforeId: ''  ← ❌ 无时间戳回退机制                                 │   │
│  │  }                                                                   │   │
│  └──────────────────────────────────────────────────────────────────────┘   │
│                                                                              │
│  ❌ 问题 3: 时间范围 + RSM 混用                                              │
│  ┌──────────────────────────────────────────────────────────────────────┐   │
│  │  MamSyncManager._queryMamPage():                                     │   │
│  │  ─────────────────────────────────────────────────────────────────── │   │
│  │  await _sendCoordinator.requestMamHistory(                           │   │
│  │    with_: conversationBareJid,                                       │   │
│  │    after: rangeStart,    ← 时间过滤                                   │   │
│  │    before: rangeEnd,     ← 时间过滤                                   │   │
│  │    max: 20,                                                          │   │
│  │    beforeId: beforeId ?? '',  ← ❌ RSM 分页（与时间冲突）              │   │
│  │    afterId: afterId,          ← ❌ RSM 分页（与时间冲突）              │   │
│  │  );                                                                  │   │
│  └──────────────────────────────────────────────────────────────────────┘   │
│                                                                              │
└─────────────────────────────────────────────────────────────────────────────┘
```

### 8.2 核心流程对比

#### 8.2.1 Catchup（首次/重连同步）流程

```
┌─────────────────────────────────────────────────────────────────────────────┐
│               Conversations catchup() 流程（正确）                           │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                              │
│  1. 确定起始点                                                               │
│  ┌─────────────────────────────────────────────────────────────────────┐    │
│  │  MamReference start = MamReference.max(                             │    │
│  │      db.getLastMessageReceived(account),    // 最后收到的消息        │    │
│  │      db.getLastClearDate(account)           // 用户清除历史的时间    │    │
│  │  );                                                                 │    │
│  │  start = MamReference.max(start,                                    │    │
│  │      getAutomaticMessageDeletionDate()      // 自动删除策略时间      │    │
│  │  );                                                                 │    │
│  └─────────────────────────────────────────────────────────────────────┘    │
│                           ↓                                                  │
│  2. 判断时间跨度                                                             │
│  ┌─────────────────────────────────────────────────────────────────────┐    │
│  │  long endCatchup = connection.getLastSessionEstablished();          │    │
│  │                                                                     │    │
│  │  if (endCatchup - start.timestamp >= MAM_MAX_CATCHUP) {             │    │
│  │      // 超过 5 天 → 分段处理                                         │    │
│  │      long startCatchup = endCatchup - MAM_MAX_CATCHUP;              │    │
│  │                                                                     │    │
│  │      // 对每个需要单独查询的单聊发起独立查询                           │    │
│  │      for (Conversation c : conversations) {                         │    │
│  │          if (c.isSingleChat() && needsSeparateQuery(c)) {           │    │
│  │              query(c, startCatchup, true);                          │    │
│  │          }                                                          │    │
│  │      }                                                              │    │
│  │      // 主查询使用分段起点                                            │    │
│  │      query = new Query(new MamReference(startCatchup), 0);          │    │
│  │  } else {                                                           │    │
│  │      // 5 天内 → 直接查询                                            │    │
│  │      query = new Query(start, 0);                                   │    │
│  │  }                                                                  │    │
│  └─────────────────────────────────────────────────────────────────────┘    │
│                           ↓                                                  │
│  3. 执行查询（带状态追踪）                                                    │
│  ┌─────────────────────────────────────────────────────────────────────┐    │
│  │  synchronized (queries) {                                           │    │
│  │      queries.add(query);   // 加入活跃查询集合                        │    │
│  │  }                                                                  │    │
│  │  execute(query);           // 发送 IQ，等待响应                       │    │
│  └─────────────────────────────────────────────────────────────────────┘    │
│                                                                              │
└─────────────────────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────────────────────┐
│               当前实现 startSync() 流程（问题）                              │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                              │
│  1. DataSyncCoordinator._requestSingleMam()                                  │
│  ┌─────────────────────────────────────────────────────────────────────┐    │
│  │  final meta = await _syncMetaDao.get(bareJid);                      │    │
│  │  final lastStanzaId = meta?.lastOnlineStanzaId;                     │    │
│  │                                                                     │    │
│  │  if (lastStanzaId != null) {                                        │    │
│  │      // ✅ 增量同步（正确）                                          │    │
│  │      await sendCoordinator.requestMamHistory(                       │    │
│  │          afterId: lastStanzaId                                      │    │
│  │      );                                                             │    │
│  │  } else {                                                           │    │
│  │      // ❌ 首次同步（问题）                                          │    │
│  │      await sendCoordinator.requestMamHistory(                       │    │
│  │          beforeId: ''   // 空字符串 ≠ 空元素 <before/>              │    │
│  │      );                                                             │    │
│  │  }                                                                  │    │
│  │  // ❌ Fire-and-forget，不等待响应                                   │    │
│  └─────────────────────────────────────────────────────────────────────┘    │
│                                                                              │
│  问题链：                                                                    │
│  ┌─────────────────────────────────────────────────────────────────────┐    │
│  │  beforeId: '' (空字符串)                                             │    │
│  │       ↓                                                              │    │
│  │  可能被序列化为 <before></before> 或被忽略                            │    │
│  │       ↓                                                              │    │
│  │  服务器行为不可预测（可能返回空结果或错误）                            │    │
│  │       ↓                                                              │    │
│  │  "首次拉不到数据"                                                    │    │
│  └─────────────────────────────────────────────────────────────────────┘    │
│                                                                              │
└─────────────────────────────────────────────────────────────────────────────┘
```

#### 8.2.2 分页处理流程

```
┌─────────────────────────────────────────────────────────────────────────────┐
│               Conversations processFin() 分页逻辑（正确）                    │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                              │
│  收到 <fin> 响应                                                             │
│       ↓                                                                      │
│  ┌─────────────────────────────────────────────────────────────────────┐    │
│  │  1. 解析响应                                                         │    │
│  │  boolean complete = fin.getAttributeAsBoolean("complete");          │    │
│  │  Element set = fin.findChild("set", RSM_NS);                        │    │
│  │  String last = set.findChildContent("last");    // 最后一条的 ID     │    │
│  │  String first = set.findChildContent("first");  // 第一条的 ID       │    │
│  │  String count = set.findChildContent("count");  // 服务器总消息数    │    │
│  └─────────────────────────────────────────────────────────────────────┘    │
│       ↓                                                                      │
│  ┌─────────────────────────────────────────────────────────────────────┐    │
│  │  2. 判断是否继续分页                                                  │    │
│  │                                                                     │    │
│  │  // 根据分页方向选择参考点                                            │    │
│  │  String relevant = (pagingOrder == NORMAL) ? last : first;          │    │
│  │                                                                     │    │
│  │  // 检查停止条件                                                      │    │
│  │  boolean abort = (!catchup && totalCount >= PAGE_SIZE)              │    │
│  │               || totalCount >= MAM_MAX_MESSAGES;  // 750 条上限     │    │
│  │                                                                     │    │
│  │  if (complete || relevant == null || abort) {                       │    │
│  │      // 同步完成                                                     │    │
│  │      finalizeQuery(query, done);                                    │    │
│  │  } else {                                                           │    │
│  │      // 继续分页                                                     │    │
│  │      Query nextQuery = (pagingOrder == NORMAL)                      │    │
│  │          ? query.next(last)                                         │    │
│  │          : query.prev(first);                                       │    │
│  │      execute(nextQuery);                                            │    │
│  │  }                                                                  │    │
│  └─────────────────────────────────────────────────────────────────────┘    │
│       ↓                                                                      │
│  ┌─────────────────────────────────────────────────────────────────────┐    │
│  │  3. 完成判断逻辑                                                      │    │
│  │                                                                     │    │
│  │  boolean done;                                                      │    │
│  │  if (catchup) {                                                     │    │
│  │      done = false;  // catchup 永远返回 false（可能有更多历史）      │    │
│  │  } else {                                                           │    │
│  │      if (count != null) {                                           │    │
│  │          done = Integer.parseInt(count) <= totalCount;              │    │
│  │      } else {                                                       │    │
│  │          done = totalCount == 0;                                    │    │
│  │      }                                                              │    │
│  │  }                                                                  │    │
│  │  // 额外检查：本批返回 0 条且不是 catchup → done                      │    │
│  │  done = done || (actualInThisQuery == 0 && !catchup);               │    │
│  │                                                                     │    │
│  │  conversation.setHasMessagesLeftOnServer(!done);                    │    │
│  └─────────────────────────────────────────────────────────────────────┘    │
│                                                                              │
└─────────────────────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────────────────────┐
│               当前实现分页逻辑（问题）                                        │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                              │
│  MamSyncManager._executeTask() 分页逻辑                                      │
│  ┌─────────────────────────────────────────────────────────────────────┐    │
│  │  while (!complete) {                                                │    │
│  │      final result = await _queryMamPage(...);  // 带超时             │    │
│  │                                                                     │    │
│  │      if (result.complete) {                                         │    │
│  │          complete = true;                                           │    │
│  │      } else {                                                       │    │
│  │          cursor = result.firstStanzaId;  // ❌ 用 firstStanzaId     │    │
│  │      }                                                              │    │
│  │  }                                                                  │    │
│  └─────────────────────────────────────────────────────────────────────┘    │
│                                                                              │
│  问题：                                                                      │
│  ┌─────────────────────────────────────────────────────────────────────┐    │
│  │  1. 无 count 对比校验                                                │    │
│  │     - Conversations: count vs totalCount 验证完整性                  │    │
│  │     - 当前: 仅依赖 complete flag                                     │    │
│  │                                                                     │    │
│  │  2. 无消息上限保护                                                    │    │
│  │     - Conversations: MAM_MAX_MESSAGES = 750                         │    │
│  │     - 当前: 无限制，可能拉取过多                                      │    │
│  │                                                                     │    │
│  │  3. 超时处理差异                                                      │    │
│  │     - Conversations: Timeout 移除查询，其他异常 finalizeQuery        │    │
│  │     - 当前: 超时抛异常，触发重试                                      │    │
│  └─────────────────────────────────────────────────────────────────────┘    │
│                                                                              │
└─────────────────────────────────────────────────────────────────────────────┘
```

### 8.3 关键差异总结表

| 维度 | Conversations（参考） | 当前实现（问题） | 影响 |
|------|----------------------|-----------------|------|
| **起点标识** | `MamReference(timestamp, stanzaId)` 双重保障 | 仅 `lastOnlineStanzaId` 或空字符串 | 首次同步无有效起点 |
| **空分页** | `<before/>` 空元素 | `beforeId: ''` 空字符串 | 服务器可能无法识别 |
| **查询状态** | `Query` 对象追踪生命周期 | 无状态 fire-and-forget | 无法取消、无法追踪 |
| **响应匹配** | `queryId` 匹配响应 | 依赖事件总线广播 | 可能错配响应 |
| **分页参数** | 纯 RSM（after/before ID） | 时间范围 + RSM ID 混用 | 语义冲突 |
| **完成判断** | `complete` + `count` + `actualCount` | 仅 `complete` flag | 可能遗漏消息 |
| **消息上限** | `MAM_MAX_MESSAGES = 750` | 无上限 | 可能拉取过多 |
| **时间上限** | `MAM_MAX_CATCHUP = 5天` | 7天分段 | 单次压力大 |
| **错误处理** | 区分 Timeout vs 其他异常 | 统一重试 | 可能无限重试 |
| **查询取消** | `kill(query)` 优雅终止 | 无取消机制 | 资源浪费 |

### 8.4 改进方案（待实施）

#### 8.4.1 引入 MamReference

```dart
/// MAM 参考点（时间戳 + stanzaId 双重标识）
///
/// 借鉴 Conversations 的设计：
/// - timestamp: 始终有值，作为时间过滤条件
/// - stanzaId: 可选，优先用于精确的 RSM 分页
class MamReference {
  final int timestamp;      // 毫秒时间戳
  final String? stanzaId;   // 可选的 stanza ID

  const MamReference(this.timestamp, [this.stanzaId]);

  /// 比较两个参考点，取较新的
  static MamReference max(MamReference a, MamReference b) {
    return a.timestamp > b.timestamp ? a : b;
  }

  /// 移除 stanzaId，仅保留时间戳（用于回退）
  MamReference timeOnly() => MamReference(timestamp);

  /// 是否有效
  bool get isValid => timestamp > 0;
}
```

#### 8.4.2 引入 MamQuery

```dart
/// MAM 查询状态追踪
///
/// 借鉴 Conversations 的 Query 内部类
class MamQuery {
  final String id;
  final MamReference start;
  final String? conversationBareJid;  // null = 全账户查询
  final PagingOrder pagingOrder;
  final bool isCatchup;

  // 状态追踪
  int totalCount = 0;      // RSM 返回的 count
  int actualCount = 0;     // 累计接收消息数
  int actualInThisQuery = 0; // 本批次接收数
  String? currentCursor;   // 当前分页游标

  // 完成回调
  void Function(bool done)? callback;

  /// 创建下一页查询（正序）
  MamQuery next(String lastId) {
    return MamQuery(
      id: '${id}_next',
      start: start,
      conversationBareJid: conversationBareJid,
      pagingOrder: PagingOrder.normal,
      isCatchup: isCatchup,
    )..currentCursor = lastId;
  }

  /// 创建上一页查询（逆序）
  MamQuery prev(String firstId) {
    return MamQuery(
      id: '${id}_prev',
      start: start,
      conversationBareJid: conversationBareJid,
      pagingOrder: PagingOrder.reverse,
      isCatchup: isCatchup,
    )..currentCursor = firstId;
  }
}

enum PagingOrder { normal, reverse }
```

#### 8.4.3 修复 RSM 分页请求

```dart
/// 正确的 RSM 分页构造
///
/// XEP-0059 规范：
/// - <before/> 空元素 = 从最新开始（逆序）
/// - <after>id</after> = 该 ID 之后（正序）
/// - <before>id</before> = 该 ID 之前（逆序）
class RsmSet {
  final String? after;   // 正序分页游标
  final String? before;  // 逆序分页游标（null = 最新）
  final int max;         // 页面大小

  /// 从最新开始（用于首次同步）
  factory RsmSet.fromLatest({required int max}) {
    return RsmSet(after: null, before: null, max: max);
    // 生成: <set><before/><max>50</max></set>
  }

  /// 正序分页
  factory RsmSet.after(String id, {required int max}) {
    return RsmSet(after: id, before: null, max: max);
    // 生成: <set><after>id</after><max>50</max></set>
  }

  /// 逆序分页
  factory RsmSet.before(String id, {required int max}) {
    return RsmSet(after: null, before: id, max: max);
    // 生成: <set><before>id</before><max>50</max></set>
  }
}
```

### 8.5 实施计划

| 阶段 | 内容 | 依赖 | 产出 |
|------|------|------|------|
| **Phase A** | 结构调整（当前进行中） | - | 拆分 MamSyncManager/DataSyncCoordinator |
| **Phase B** | 引入 MamReference | Phase A | `mam_reference.dart` |
| **Phase C** | 引入 MamQuery | Phase A, B | `mam_query.dart` |
| **Phase D** | 修复 RSM 分页 | Phase A | 修改 whixp 的 MAM 请求构造 |
| **Phase E** | 统一 MAM 入口 | Phase A, B, C, D | 合并两处 MAM 请求逻辑到 MamSyncManager |
| **Phase F** | 添加完成判断逻辑 | Phase E | count 对比 + 消息上限 |

### 8.6 参考文件

Conversations 源码位置：
```
/Users/ange/workspace/shine/ariseEdxWorkplace/github codes/conversations/
├── src/main/java/eu/siacs/conversations/xmpp/manager/
│   └── MessageArchiveManager.java    # 核心 MAM 管理器
├── src/main/java/eu/siacs/conversations/xmpp/mam/
│   └── MamReference.java             # 参考点值对象
├── src/main/java/im/conversations/android/xmpp/model/mam/
│   ├── Query.java                    # MAM 查询 stanza
│   ├── Fin.java                      # 完成响应
│   └── Result.java                   # 消息结果
└── src/main/java/im/conversations/android/xmpp/model/rsm/
    └── Set.java                      # RSM 分页集合
```
