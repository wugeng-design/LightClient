# whixp WebSocket 实现方案

> **创建时间**: 2025-01-03
> **最后更新**: 2025-01-22
> **状态**: ❌ **whixp 库不支持 WebSocket**
> **参考**: Strophe.js WebSocket 实现

---

## ⚠️ 当前实现状态

### 应用层配置

| 配置项 | 状态 | 说明 |
|--------|------|------|
| `XmppTransport` 枚举 | ✅ 已完成 | TCP / WebSocket 两种选项 |
| `AppSettings.xmppTransport` | ✅ 已完成 | 默认值已改为 WebSocket |
| 环境切换 UI | ✅ 已完成 | 可以选择 WebSocket |
| `XmppConnectionParams` | ✅ 已完成 | 支持 WebSocket URL 解析 |
| `ImConfig.transportType` | ✅ 已完成 | 从 AppSettings 读取 |

### whixp 底层库

| 组件 | 状态 | 说明 |
|------|------|------|
| `WebSocketTransport` | ❌ **未实现** | 类已创建但 whixp 核心不支持 |
| `FrameParser` | ❌ **未实现** | WebSocket 帧解析器 |
| `Whixp(websocketUrl:)` | ❌ **不支持** | API 参数被忽略 |

### 当前行为

**选择 WebSocket 后会自动降级到 TCP**

```dart
// xmpp_connection.dart:348-360
if (_config.transportType == XmppTransport.websocket) {
  imLogWarn(
    '⚠️ 配置为 WebSocket 模式，但 whixp 库暂不支持 WebSocket，自动降级到 TCP 模式',
    tag: 'XMPP',
  );
  final tempConfig = _config.copyWith(transportType: XmppTransport.tcp);
  params = XmppConnectionParams.fromConfig(tempConfig);
}
```

### 解决方案

需要完成以下 whixp 库修改才能真正支持 WebSocket：

1. 实现 `WebSocketFrameParser`（帧解析器）
2. 实现 `TcpTransportAdapter`（包装现有逻辑）
3. 重构 `Transport` 类使用 `TransportAdapter` 接口
4. `Whixp` 构造函数添加 `transportType` 参数

详见下方实现方案。

---

## 1. 核心设计：统一点在哪里？

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                       TCP vs WebSocket 架构对比                              │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                              │
│  ┌─────────────────────────────────────────────────────────────────────────┐│
│  │ Layer 5: 插件层 (MAM, MUC, Roster, Carbons...)                         ││
│  │          └── ✅ 完全相同，不关心传输                                    ││
│  └─────────────────────────────────────────────────────────────────────────┘│
│                                    │                                         │
│  ┌─────────────────────────────────────────────────────────────────────────┐│
│  │ Layer 4: Stanza 对象层 (Message, Presence, IQ, StreamFeatures)         ││
│  │          └── ✅ 完全相同                                                ││
│  └─────────────────────────────────────────────────────────────────────────┘│
│                                    │                                         │
│  ┌─────────────────────────────────────────────────────────────────────────┐│
│  │ Layer 3: XmlElement 层                                                  ││
│  │          └── ✅ 相同结构  ◄─────── 统一点！                             ││
│  └─────────────────────────────────────────────────────────────────────────┘│
│                                    ▲                                         │
│  ════════════════════════════════════════════════════════════════════════   │
│                         上层统一，下层分离                                   │
│  ════════════════════════════════════════════════════════════════════════   │
│                                    │                                         │
│  ┌────────────────────────────┐    │    ┌────────────────────────────┐      │
│  │ TCP 路径                   │    │    │ WebSocket 路径             │      │
│  ├────────────────────────────┤    │    ├────────────────────────────┤      │
│  │                            │    │    │                            │      │
│  │ Layer 2: StreamParser      │────┴────│ Layer 2: FrameParser       │      │
│  │ - 流式解析                 │  输出   │ - 帧式解析                 │      │
│  │ - 状态机跟踪 XML 深度      │ 相同的  │ - 每帧直接 parse           │      │
│  │ - 处理数据包边界           │XmlElement│ - 无需状态机              │      │
│  │                            │         │                            │      │
│  ├────────────────────────────┤         ├────────────────────────────┤      │
│  │ Layer 1: TcpXmppProtocol   │         │ Layer 1: WsXmppProtocol    │      │
│  │ - <stream:stream>          │         │ - <open xmlns="..."/>      │      │
│  │ - </stream:stream>         │         │ - <close/>                 │      │
│  │                            │         │                            │      │
│  ├────────────────────────────┤         ├────────────────────────────┤      │
│  │ Layer 0: TcpTransport      │         │ Layer 0: WebSocketTransport│      │
│  │ - Socket                   │         │ - WebSocket                │      │
│  │ - STARTTLS 升级            │         │ - WSS (直接加密)           │      │
│  │ - DNS SRV 解析             │         │ - 无需 DNS SRV             │      │
│  └────────────────────────────┘         └────────────────────────────┘      │
│                                                                              │
└─────────────────────────────────────────────────────────────────────────────┘
```

### 关键结论

| 层级 | TCP 实现 | WebSocket 实现 | 是否统一 |
|------|----------|----------------|----------|
| 插件层 | 现有插件 | 现有插件 | ✅ 完全相同 |
| Stanza 对象 | Message/IQ/Presence | Message/IQ/Presence | ✅ 完全相同 |
| **XmlElement** | **XmlElement** | **XmlElement** | **✅ 统一点** |
| 解析器 | StreamParser | FrameParser | ❌ 不同实现 |
| 协议格式 | `<stream:stream>` | `<open/>` | ❌ 不同格式 |
| 传输层 | Socket + TLS | WebSocket | ❌ 完全不同 |

---

## 2. 现有组件状态

### 已完成 ✅

| 组件 | 文件 | 说明 |
|------|------|------|
| `TransportAdapter` | `transport/transport_adapter.dart` | 传输层抽象接口 |
| `WebSocketTransport` | `transport/websocket_transport.dart` | WebSocket 传输实现 |
| `TcpXmppProtocol` | `transport/xmpp_protocol.dart` | TCP 协议格式 |
| `WebSocketXmppProtocol` | `transport/xmpp_protocol.dart` | WebSocket 协议格式 |

### 待实现 ❌

| 组件 | 说明 |
|------|------|
| `TcpTransportAdapter` | 包装现有 Connection 逻辑 |
| `FrameParser` | WebSocket 帧解析器 |
| `Transport` 重构 | 使用 TransportAdapter 接口 |
| `Whixp` 配置 | 添加 transportType 参数 |

---

## 3. 实现方案

### 3.1 解析器设计

```dart
/// 解析器统一输出接口
abstract class XmppParser {
  /// 输出 XmlElement 流 - 这是统一点
  Stream<XmlElement> get elementStream;

  /// 输入原始数据
  void addData(String data);

  /// 重置解析器状态
  void reset();
}

/// TCP 流式解析器 (现有 StreamParser 的包装)
class TcpStreamParser implements XmppParser {
  final StreamParser _parser = StreamParser();
  final _controller = StreamController<XmlElement>.broadcast();

  @override
  Stream<XmlElement> get elementStream => _controller.stream;

  @override
  void addData(String data) {
    // 流式解析，处理数据包边界
    // 当完整 stanza 解析完成时，emit XmlElement
  }
}

/// WebSocket 帧解析器 (新增)
class WebSocketFrameParser implements XmppParser {
  final _controller = StreamController<XmlElement>.broadcast();

  @override
  Stream<XmlElement> get elementStream => _controller.stream;

  @override
  void addData(String data) {
    // 每帧都是完整 XML，直接解析
    try {
      final doc = XmlDocument.parse(data);
      _controller.add(doc.rootElement);
    } catch (e) {
      // 处理解析错误
    }
  }
}
```

### 3.2 Transport 重构

```dart
enum TransportType { tcp, websocket }

class Transport {
  final TransportType _type;
  late final TransportAdapter _adapter;
  late final XmppProtocol _protocol;
  late final XmppParser _parser;

  Transport({
    required String host,
    required int port,
    TransportType type = TransportType.tcp,
  }) : _type = type {
    switch (type) {
      case TransportType.tcp:
        _adapter = TcpTransportAdapter(/* 现有 Connection 逻辑 */);
        _protocol = TcpXmppProtocol();
        _parser = TcpStreamParser();
      case TransportType.websocket:
        _adapter = WebSocketTransport(path: '/ws');
        _protocol = WebSocketXmppProtocol();
        _parser = WebSocketFrameParser();
    }
  }

  /// 连接并初始化
  Future<void> connect() async {
    await _adapter.connect(host: _host, port: _port, secure: true);

    // 监听数据，送入解析器
    _adapter.dataStream.listen((data) {
      Log.instance.debug('RECV: $data');
      _parser.addData(data);
    });

    // 解析器输出送入 Stanza 构建
    _parser.elementStream.listen((element) {
      _spawnEvent(element);  // 现有逻辑，构建 Stanza 对象
    });

    // 发送 stream 开启
    sendRaw(_protocol.formatStreamOpen(to: _host));
  }

  /// Stream Header (动态生成)
  String get streamHeader => _protocol.formatStreamOpen(to: _host);

  /// Stream Footer (动态生成)
  String get streamFooter => _protocol.formatStreamClose();
}
```

### 3.3 数据流图

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                          数据流 (两种传输统一)                               │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                              │
│  服务器                                                                      │
│    │                                                                         │
│    │ 原始数据                                                                │
│    ▼                                                                         │
│  ┌────────────────────┐                                                      │
│  │ TransportAdapter   │  TCP: Socket 数据                                    │
│  │ (TCP/WebSocket)    │  WS:  WebSocket 帧                                   │
│  └─────────┬──────────┘                                                      │
│            │ String (原始 XML)                                               │
│            ▼                                                                 │
│  ┌────────────────────┐                                                      │
│  │ XmppParser         │  TCP: StreamParser (流式)                            │
│  │ (TCP/WebSocket)    │  WS:  FrameParser (帧式)                             │
│  └─────────┬──────────┘                                                      │
│            │ XmlElement  ◄─────── 统一点！                                   │
│            ▼                                                                 │
│  ┌────────────────────┐                                                      │
│  │ XMLParser          │  统一的 Stanza 构建逻辑                              │
│  │ .nextPacket()      │  XmlElement → Packet (Message/IQ/Presence)           │
│  └─────────┬──────────┘                                                      │
│            │ Packet (Stanza 对象)                                            │
│            ▼                                                                 │
│  ┌────────────────────┐                                                      │
│  │ Router             │  路由到 Handler                                      │
│  └─────────┬──────────┘                                                      │
│            │                                                                 │
│            ▼                                                                 │
│  ┌────────────────────┐                                                      │
│  │ Plugins            │  MAM, MUC, Roster, Carbons...                        │
│  │ (完全相同)         │                                                      │
│  └────────────────────┘                                                      │
│                                                                              │
└─────────────────────────────────────────────────────────────────────────────┘
```

---

## 4. 实施步骤

### Phase 1: 创建抽象和 WebSocket 解析器 (Day 1)

```
任务:
├── 1.1 创建 XmppParser 接口
├── 1.2 创建 WebSocketFrameParser
├── 1.3 创建 TcpStreamParser (包装现有 StreamParser)
└── 1.4 单元测试

文件变更:
├── 新建 whixp/lib/src/parser/xmpp_parser.dart
├── 新建 whixp/lib/src/parser/websocket_frame_parser.dart
├── 新建 whixp/lib/src/parser/tcp_stream_parser.dart
└── 新建 whixp/test/parser/frame_parser_test.dart
```

### Phase 2: 创建 TcpTransportAdapter (Day 1)

```
任务:
├── 2.1 创建 TcpTransportAdapter
├── 2.2 包装现有 Connection 逻辑
└── 2.3 确保 TCP 路径不受影响

文件变更:
├── 新建 whixp/lib/src/transport/tcp_transport_adapter.dart
└── 修改 whixp/lib/src/transport/transport.dart (导出)
```

### Phase 3: 重构 Transport 类 (Day 2)

```
任务:
├── 3.1 Transport 使用 TransportAdapter
├── 3.2 Transport 使用 XmppParser
├── 3.3 动态 streamHeader/streamFooter
└── 3.4 TCP 回归测试

文件变更:
├── 修改 whixp/lib/src/transport.dart
└── 修改 whixp/lib/src/client.dart
```

### Phase 4: 端到端测试 (Day 3)

```
任务:
├── 4.1 WebSocket 连接测试
├── 4.2 认证流程测试
├── 4.3 消息收发测试
├── 4.4 与 Strophe.js 对比验证
└── 4.5 TCP 完整回归测试

验证方式:
├── 用 Strophe.js 工具记录 XML 交互
├── 用 whixp WebSocket 记录 XML 交互
└── 对比是否一致
```

---

## 5. 风险与缓解

| 风险 | 概率 | 影响 | 缓解措施 |
|------|------|------|----------|
| TCP 回归问题 | 中 | 高 | 先完整测试 TCP 路径，保持现有逻辑 |
| 解析器边界情况 | 中 | 中 | 参考 Strophe.js 处理方式 |
| 认证流程差异 | 低 | 中 | SASL 与传输无关，风险低 |
| Stream 重启处理 | 中 | 中 | 参考 Strophe.js 的 `_onStreamRestart` |

---

## 6. 验证清单

- [x] TCP 连接正常 ✅
- [x] TCP 认证正常 ✅
- [x] TCP 消息收发正常 ✅
- [ ] WebSocket 连接正常 ❌ **whixp 未实现**
- [ ] WebSocket 认证正常 ❌ **whixp 未实现**
- [ ] WebSocket 消息收发正常 ❌ **whixp 未实现**
- [x] MAM 历史查询正常 (TCP) ✅
- [ ] MAM 历史查询正常 (WebSocket) ❌ **whixp 未实现**
- [x] MUC 群聊正常 (TCP) ✅
- [ ] MUC 群聊正常 (WebSocket) ❌ **whixp 未实现**
- [ ] 与 Strophe.js 行为一致 ❌ **待验证**

---

## 7. 参考资料

- [RFC 7395: XMPP over WebSocket](https://datatracker.ietf.org/doc/html/rfc7395)
- [Strophe.js WebSocket 实现](https://github.com/strophe/strophejs/blob/master/src/websocket.js)
- [项目内 Strophe.js 测试工具](../../../../../../tool/whixp/)

---

**最后更新**: 2025-01-22
**实现状态**: ❌ whixp 库不支持，选择 WebSocket 会自动降级到 TCP
