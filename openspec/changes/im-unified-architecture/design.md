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

### 2.3 Layer 3: Data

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
