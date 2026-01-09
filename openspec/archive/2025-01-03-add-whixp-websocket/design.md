# Design: whixp WebSocket 支持

> **Change ID**: add-whixp-websocket
> **Version**: 1.0
> **Last Updated**: 2025-01-03

## Architecture Overview

### 当前架构

```
Whixp Client (client.dart)
       │
       ▼
   Transport (transport.dart)
       │
       ├── Connection (connection.dart) ──► Connecta (TCP/TLS)
       │
       ├── StreamParser (stream.dart) ──► 解析 <stream:stream> 格式
       │
       └── 事件系统、Stanza 路由
```

**问题**:
- `Connection` 类紧密耦合 `Connecta` 和 `dart:io`
- `StreamParser` 硬编码解析 `<stream:stream>` 格式
- 无法支持 WebSocket 传输

### 目标架构

```
                      Whixp Client
                          │
                Whixp() / Whixp.websocket()
                          │
          ┌───────────────┴───────────────┐
          │                               │
    XmppProtocol                   TransportAdapter
       (接口)                          (接口)
          │                               │
   ┌──────┴──────┐                 ┌──────┴──────┐
   │             │                 │             │
TcpProtocol  WsProtocol       TcpAdapter   WsAdapter
   │             │                 │             │
   │             │                 │             │
(现有逻辑)   (RFC 7395)        (Connecta)   (WebSocket)
```

## Core Interfaces

### 1. TransportAdapter

传输层抽象，负责底层网络连接。

```dart
/// lib/src/adapter/transport_adapter.dart

/// 传输适配器状态
enum AdapterState {
  disconnected,
  connecting,
  connected,
  reconnecting,
  error,
}

/// 传输层适配器接口
abstract class TransportAdapter {
  /// 数据接收流（原始字节）
  Stream<List<int>> get dataStream;

  /// 连接状态流
  Stream<AdapterState> get stateStream;

  /// 建立连接
  Future<void> connect();

  /// 发送原始字符串数据
  void send(String data);

  /// 优雅关闭连接
  Future<void> close();

  /// 强制断开连接
  void abort();

  /// 是否已连接
  bool get isConnected;

  /// 是否安全连接（TLS/WSS）
  bool get isSecure;

  /// 升级到 TLS（仅 TCP 需要）
  /// 返回 false 表示不支持或已是安全连接
  Future<bool> upgradeTls();
}
```

### 2. XmppProtocol

协议层抽象，处理 XMPP 流格式差异。

```dart
/// lib/src/protocol/xmpp_protocol.dart

/// XMPP 协议适配器接口
abstract class XmppProtocol {
  /// 构建 stream 开始元素
  String buildStreamOpen({
    required String to,
    String? from,
    String language = 'en',
    String version = '1.0',
  });

  /// Stream 关闭元素
  String get streamClose;

  /// 创建对应的 StreamParser
  StreamTransformerBase<String, List<StreamObject>> createParser();

  /// 是否支持 STARTTLS（WebSocket 使用 wss:// 不需要）
  bool get supportsStartTls;

  /// 包装 stanza 发送（如有需要）
  String wrapStanza(String stanza) => stanza;

  /// 协议标识
  String get protocolName;
}
```

## Implementation Details

### 3. TcpTransportAdapter

封装现有 Connecta 逻辑。

```dart
/// lib/src/adapter/tcp_transport_adapter.dart

class TcpTransportAdapter implements TransportAdapter {
  TcpTransportAdapter({
    required this.host,
    required this.port,
    this.useTls = false,
    this.disableStartTls = false,
    this.securityContext,
    this.onBadCertificate,
    this.connectionTimeout = 2000,
    this.dnsService,
  });

  final String host;
  final int port;
  final bool useTls;
  final bool disableStartTls;
  final io.SecurityContext? securityContext;
  final bool Function(io.X509Certificate)? onBadCertificate;
  final int connectionTimeout;
  final String? dnsService;

  Connecta? _connecta;
  final _dataController = StreamController<List<int>>.broadcast();
  final _stateController = StreamController<AdapterState>.broadcast();

  @override
  Future<void> connect() async {
    _stateController.add(AdapterState.connecting);

    // 复用现有 DNS SRV 解析逻辑
    final address = await _resolveDns();

    _connecta = Connecta(ConnectaToolkit(
      hostname: address.host,
      port: address.port,
      connectionType: useTls
          ? ConnectionType.tls
          : ConnectionType.upgradableTcp,
      context: securityContext,
      timeout: connectionTimeout,
      onBadCertificateCallback: onBadCertificate,
    ));

    await _connecta!.connect(ConnectaListener(
      onData: (data) => _dataController.add(data),
      onDone: () => _stateController.add(AdapterState.disconnected),
      onError: (e, _) => _stateController.add(AdapterState.error),
    ));

    _stateController.add(AdapterState.connected);
  }

  @override
  Future<bool> upgradeTls() async {
    if (disableStartTls || _connecta == null) return false;
    await _connecta!.upgradeConnection();
    return true;
  }

  // ... 其他实现
}
```

### 4. WebSocketTransportAdapter

参考 Strophe.js 实现。

```dart
/// lib/src/adapter/websocket_transport_adapter.dart

class WebSocketTransportAdapter implements TransportAdapter {
  WebSocketTransportAdapter({
    required this.url,
    this.protocols = const ['xmpp'],
    this.connectionTimeout = 5000,
  });

  /// WebSocket URL (ws:// 或 wss://)
  final String url;

  /// 子协议列表，RFC 7395 要求包含 'xmpp'
  final List<String> protocols;

  final int connectionTimeout;

  io.WebSocket? _socket;
  final _dataController = StreamController<List<int>>.broadcast();
  final _stateController = StreamController<AdapterState>.broadcast();

  @override
  Future<void> connect() async {
    _stateController.add(AdapterState.connecting);

    try {
      // RFC 7395: 必须包含 'xmpp' 子协议
      _socket = await io.WebSocket.connect(
        url,
        protocols: protocols,
      ).timeout(Duration(milliseconds: connectionTimeout));

      _socket!.listen(
        _onMessage,
        onDone: () => _stateController.add(AdapterState.disconnected),
        onError: (e) => _stateController.add(AdapterState.error),
      );

      _stateController.add(AdapterState.connected);
    } catch (e) {
      _stateController.add(AdapterState.error);
      rethrow;
    }
  }

  /// 参考 Strophe.js _onMessage 实现
  void _onMessage(dynamic data) {
    if (data is String) {
      _dataController.add(utf8.encode(data));
    } else if (data is List<int>) {
      _dataController.add(data);
    }
  }

  @override
  void send(String data) {
    // RFC 7395: 每个消息必须是独立的 XML 文档
    _socket?.add(data);
  }

  @override
  bool get isSecure => url.startsWith('wss://');

  @override
  Future<bool> upgradeTls() async => false; // WebSocket 不需要 STARTTLS

  // ... 其他实现
}
```

### 5. TcpXmppProtocol

```dart
/// lib/src/protocol/tcp_xmpp_protocol.dart

class TcpXmppProtocol implements XmppProtocol {
  @override
  String buildStreamOpen({
    required String to,
    String? from,
    String language = 'en',
    String version = '1.0',
  }) {
    final fromAttr = from != null ? "from='$from' " : '';
    return "<stream:stream "
           "xmlns='jabber:client' "
           "xmlns:stream='http://etherx.jabber.org/streams' "
           "${fromAttr}to='$to' "
           "version='$version' "
           "xml:lang='$language'>";
  }

  @override
  String get streamClose => '</stream:stream>';

  @override
  bool get supportsStartTls => true;

  @override
  StreamTransformerBase<String, List<StreamObject>> createParser() {
    return StreamParser(); // 现有解析器
  }

  @override
  String get protocolName => 'TCP';
}
```

### 6. WebSocketXmppProtocol (RFC 7395)

参考 Strophe.js `_buildStream()` 实现。

```dart
/// lib/src/protocol/websocket_xmpp_protocol.dart

class WebSocketXmppProtocol implements XmppProtocol {
  /// RFC 7395 定义的 WebSocket framing 命名空间
  static const _framingNs = 'urn:ietf:params:xml:ns:xmpp-framing';

  @override
  String buildStreamOpen({
    required String to,
    String? from,
    String language = 'en',
    String version = '1.0',
  }) {
    final fromAttr = from != null ? "from='$from' " : '';
    // RFC 7395: 使用 <open/> 自闭合标签
    return "<open xmlns='$_framingNs' "
           "${fromAttr}to='$to' "
           "version='$version' "
           "xml:lang='$language'/>";
  }

  @override
  String get streamClose => "<close xmlns='$_framingNs'/>";

  @override
  bool get supportsStartTls => false; // 使用 wss:// 代替

  @override
  StreamTransformerBase<String, List<StreamObject>> createParser() {
    return WebSocketStreamParser(); // 新的 WebSocket 解析器
  }

  @override
  String get protocolName => 'WebSocket';
}
```

### 7. WebSocketStreamParser

```dart
/// lib/src/stream_websocket.dart

/// RFC 7395 兼容的 WebSocket Stream 解析器
class WebSocketStreamParser
    extends StreamTransformerBase<String, List<StreamObject>> {

  final _streamController = StreamController<List<StreamObject>>();

  @override
  Stream<List<StreamObject>> bind(Stream<String> stream) {
    stream.listen((input) {
      final objects = <StreamObject>[];
      final trimmed = input.trim();

      if (trimmed.isEmpty) return;

      try {
        // RFC 7395: 每个 WebSocket 消息是独立 XML 文档
        final document = xml.XmlDocument.parse(trimmed);
        final root = document.rootElement;

        if (root.localName == 'open') {
          // <open xmlns='urn:ietf:params:xml:ns:xmpp-framing' .../>
          objects.add(StreamHeader(_extractAttributes(root)));
        } else if (root.localName == 'close') {
          // <close xmlns='urn:ietf:params:xml:ns:xmpp-framing'/>
          objects.add(StreamFooter());
        } else {
          // 普通 stanza (message, presence, iq, etc.)
          objects.add(StreamElement(root));
        }
      } catch (e) {
        Log.instance.error('WebSocket XML parse error: $e');
      }

      if (objects.isNotEmpty) {
        _streamController.add(objects);
      }
    });

    return _streamController.stream;
  }

  Map<String, String> _extractAttributes(xml.XmlElement element) {
    return Map.fromEntries(
      element.attributes.map((a) => MapEntry(a.localName, a.value)),
    );
  }
}
```

## Transport Integration

### 8. Transport 类改造

```dart
/// lib/src/transport.dart (改造后)

class Transport {
  /// TCP 连接（默认，现有行为）
  factory Transport({
    required String host,
    int port = 5222,
    // ... 现有参数
  }) {
    return Transport._internal(
      adapter: TcpTransportAdapter(host: host, port: port, ...),
      protocol: TcpXmppProtocol(),
      ...
    );
  }

  /// WebSocket 连接（新增）
  factory Transport.websocket({
    required String url,
    List<String> protocols = const ['xmpp'],
    // ... 其他参数
  }) {
    return Transport._internal(
      adapter: WebSocketTransportAdapter(url: url, protocols: protocols),
      protocol: WebSocketXmppProtocol(),
      ...
    );
  }

  Transport._internal({
    required this.adapter,
    required this.protocol,
    // ...
  }) {
    // 使用协议适配器创建解析器
    _parser = protocol.createParser();

    // stream header/footer 由协议适配器提供
    // 延迟构建，等待 domain 确定
    _setup();
  }

  final TransportAdapter adapter;
  final XmppProtocol protocol;

  void connect() {
    adapter.connect();

    // 监听适配器数据流
    adapter.dataStream.listen(_dataReceived);
    adapter.stateStream.listen(_handleStateChange);
  }

  void sendRaw(String data) {
    adapter.send(protocol.wrapStanza(data));
  }

  // ... 其余代码保持不变
}
```

## Client Integration

### 9. Whixp Client 改造

```dart
/// lib/src/client.dart

class Whixp extends WhixpBase {
  /// TCP 连接（现有方式，完全兼容）
  Whixp({
    super.jabberID,
    String? password,
    super.host,
    super.port,
    // ... 现有参数
  }) {
    // 现有逻辑保持不变
  }

  /// WebSocket 连接（新增）
  Whixp.websocket({
    required String jabberID,
    String? password,
    required String websocketUrl,
    // ... 其他参数
  }) : super.websocket(
    jabberID: JabberID(jabberID),
    websocketUrl: websocketUrl,
    // ...
  ) {
    if (password?.isNotEmpty ?? false) {
      credentials.addAll({'password': password});
    }
  }
}
```

## arise_edx Integration

### 10. XmppConnection 改造

```dart
/// arise_edx/lib/features/im_v2/data/datasources/xmpp_connection.dart

class XmppConnection {
  Future<void> connect() async {
    final isWeb = kIsWeb;
    final config = ref.read(imConfigProvider);

    if (isWeb) {
      // Web 平台自动使用 WebSocket
      _client = Whixp.websocket(
        jabberID: config.jid,
        password: config.password,
        websocketUrl: config.websocketUrl, // ws://domain:5280/ws
      );
    } else {
      // Native 平台使用 TCP
      _client = Whixp(
        jabberID: config.jid,
        password: config.password,
        host: config.host,
        port: config.port,
      );
    }

    await _client.connect();
  }
}
```

## File Changes Summary

### 新增文件 (whixp)

| 文件 | 行数估算 | 说明 |
|------|----------|------|
| `lib/src/adapter/transport_adapter.dart` | ~50 | 传输层接口 |
| `lib/src/adapter/tcp_adapter.dart` | ~200 | TCP 实现 |
| `lib/src/adapter/websocket_adapter.dart` | ~150 | WebSocket 实现 |
| `lib/src/protocol/xmpp_protocol.dart` | ~40 | 协议层接口 |
| `lib/src/protocol/tcp_protocol.dart` | ~50 | TCP XMPP 协议 |
| `lib/src/protocol/websocket_protocol.dart` | ~60 | WebSocket XMPP 协议 |
| `lib/src/stream_websocket.dart` | ~80 | WebSocket 流解析器 |

### 修改文件 (whixp)

| 文件 | 改动量 | 说明 |
|------|--------|------|
| `lib/src/transport.dart` | ~100 行 | 添加适配器支持 |
| `lib/src/client.dart` | ~50 行 | 添加 websocket 工厂 |
| `lib/src/whixp.dart` | ~30 行 | 添加 websocket 基类支持 |

### 修改文件 (arise_edx)

| 文件 | 改动量 | 说明 |
|------|--------|------|
| `lib/features/im_v2/data/datasources/xmpp_connection.dart` | ~20 行 | 平台自动选择 |
| `lib/core/config/environment_config.dart` | ~10 行 | 添加 websocketUrl 配置 |

## Testing Strategy

### 单元测试

1. **适配器测试**
   - TCP 适配器连接/断开/发送
   - WebSocket 适配器连接/断开/发送

2. **协议测试**
   - Stream open/close 格式验证
   - 与 Strophe.js 输出对比

3. **解析器测试**
   - TCP StreamParser 回归测试
   - WebSocket StreamParser 新测试

### 集成测试

1. **完整会话测试**
   - WebSocket 连接 → 认证 → 发消息 → 收消息 → 断开

2. **协议一致性测试**
   - whixp 输出 vs Strophe.js 输出对比

### 对比测试脚本

```dart
/// test/protocol_conformance/strophe_comparison_test.dart

void main() {
  group('Stream 格式对比', () {
    test('WebSocket stream open 匹配 Strophe.js', () {
      final whixpOpen = WebSocketXmppProtocol().buildStreamOpen(
        to: 'example.com',
      );

      // 必须匹配 Strophe.js _buildStream() 输出
      expect(whixpOpen, contains("xmlns='urn:ietf:params:xml:ns:xmpp-framing'"));
      expect(whixpOpen, contains("version='1.0'"));
      expect(whixpOpen, endsWith('/>'));
    });
  });
}
```

## Migration Notes

### 向后兼容性

- **TCP 连接**: 完全不变，`Whixp()` 构造函数保持原有行为
- **现有 arise_edx 代码**: 无破坏性变更，可渐进式迁移
- **API 兼容**: 所有公开 API 保持不变

### 迁移步骤

1. **Phase 1**: 在 whixp 中添加适配器接口和实现
2. **Phase 2**: 在 whixp 中添加 `Whixp.websocket()` 工厂
3. **Phase 3**: 在 arise_edx 中集成，Web 平台自动使用 WebSocket
4. **Phase 4**: 移除 Strophe.js 依赖（可选，后续阶段）

## Implementation Dependency Graph

任务间的依赖关系（实现顺序约束）：

```
Phase 1 (传输层)                 Phase 2 (协议层)
    ┌─────┐                         ┌─────┐
    │ 1.1 │ TransportAdapter        │ 2.1 │ XmppProtocol
    └──┬──┘                         └──┬──┘
       │                               │
   ┌───┴───┐                       ┌───┴───┐
   ↓       ↓                       ↓       ↓
┌─────┐ ┌─────┐                 ┌─────┐ ┌─────┐
│ 1.2 │ │ 1.3 │                 │ 2.2 │ │ 2.3 │
│ TCP │ │ WS  │                 │ TCP │ │ WS  │
└──┬──┘ └──┬──┘                 └──┬──┘ └──┬──┘
   │       │                       │       │
   └───┬───┘                       │    ┌──┴──┐
       ↓                           │    │ 2.4 │ WebSocketStreamParser
    ┌─────┐                        │    └──┬──┘
    │ 1.4 │ Connection 重构        │       │
    └──┬──┘                        └───┬───┘
       │                               ↓
       │                            ┌─────┐
       │                            │ 2.5 │ Transport 重构
       │                            └──┬──┘
       │                               │
       └───────────────┬───────────────┘
                       ↓
                    ┌─────┐
                    │ 3.x │ Client API
                    └──┬──┘
                       ↓
                    ┌─────┐
                    │ 4.x │ arise_edx 集成
                    └──┬──┘
                       ↓
                    ┌─────┐
                    │ 5.x │ 测试与验证
                    └─────┘
```

### 可并行任务

- **1.2 和 1.3** 可并行：两者仅依赖 1.1 接口定义
- **2.2 和 2.3** 可并行：两者仅依赖 2.1 接口定义
- **Phase 1 和 Phase 2** 可并行：两个分支独立

### 关键里程碑

| 阶段完成 | 可验证点 |
|----------|----------|
| Phase 1 | TCP 连接回归测试通过 |
| Phase 2 | WebSocket 协议格式与 Strophe.js 一致 |
| Phase 3 | `Whixp(websocketUrl: ...)` 能建立连接 |
| Phase 4 | arise_edx Native 用 TCP，参数配置后可用 WebSocket |
| Phase 5 | 完整测试套件通过 |

## References

- [RFC 7395: XMPP over WebSocket](https://www.rfc-editor.org/rfc/rfc7395.html)
- [Strophe.js websocket.js](https://github.com/strophe/strophejs/blob/master/src/websocket.js)
- [Conversations XmppConnection](https://github.com/iNPUTmice/Conversations)
