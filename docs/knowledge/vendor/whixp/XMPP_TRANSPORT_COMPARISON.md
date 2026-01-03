# XMPP 传输层对比：TCP vs WebSocket

> **创建时间**: 2025-01-03
> **适用范围**: whixp 库、IM 模块开发
> **相关规范**: RFC 6120 (XMPP Core), RFC 7395 (XMPP over WebSocket)

---

## 概念澄清

```
┌─────────────────────────────────────────────────────────────┐
│  这不是 "WebSocket vs XMPP" 的比较                           │
│  而是 "XMPP over TCP" vs "XMPP over WebSocket" 的比较        │
│                                                              │
│  XMPP = 应用层协议 (消息格式、认证、插件)                     │
│  TCP / WebSocket = 传输层选择                                │
└─────────────────────────────────────────────────────────────┘
```

---

## 核心差异对比表

| 维度 | XMPP over TCP | XMPP over WebSocket (RFC 7395) |
|------|---------------|-------------------------------|
| **标准规范** | RFC 6120 | RFC 7395 |
| **默认端口** | 5222 (STARTTLS) / 5223 (DirectTLS) | 443 (WSS) |
| **连接建立** | TCP 三次握手 + TLS 升级 | HTTP 升级 + WebSocket 握手 |
| **加密方式** | STARTTLS 或 DirectTLS | WSS (TLS 包裹 WebSocket) |
| **数据格式** | 持续的 XML 流 | 独立的 XML 帧 |
| **防火墙穿透** | 可能被阻断 (非标准端口) | 几乎不被阻断 (443 端口) |
| **浏览器支持** | ❌ 不支持 | ✅ 原生支持 |
| **解析复杂度** | 需要流式解析器 | 每帧独立解析 |

---

## 1. Stream 开启/关闭方式

### TCP 方式 (RFC 6120)

```xml
<!-- 客户端发送 (流开始，没有闭合标签) -->
<stream:stream
  to='example.com'
  xmlns='jabber:client'
  xmlns:stream='http://etherx.jabber.org/streams'
  version='1.0'>

<!-- 服务器响应 -->
<stream:stream
  from='example.com'
  id='abc123'
  xmlns='jabber:client'
  xmlns:stream='http://etherx.jabber.org/streams'
  version='1.0'>

<!-- ... 中间所有通信 ... -->

<!-- 关闭 -->
</stream:stream>
```

**特点**: 整个会话是**一个未闭合的 XML 文档**，需要流式解析器

### WebSocket 方式 (RFC 7395)

```xml
<!-- 客户端发送 (自闭合标签) -->
<open to='example.com'
  xmlns='urn:ietf:params:xml:ns:xmpp-framing'
  version='1.0'/>

<!-- 服务器响应 -->
<open from='example.com'
  id='abc123'
  xmlns='urn:ietf:params:xml:ns:xmpp-framing'
  version='1.0'/>

<!-- ... 中间每条消息都是独立的完整 XML ... -->

<!-- 关闭 -->
<close xmlns='urn:ietf:params:xml:ns:xmpp-framing'/>
```

**特点**: 每条 WebSocket 消息是**独立的完整 XML**，不需要流式解析

---

## 2. TLS 加密流程差异

### TCP: STARTTLS 升级流程

```
┌──────────┐                    ┌──────────┐
│  Client  │                    │  Server  │
└────┬─────┘                    └────┬─────┘
     │                               │
     │ ─── TCP 连接 (明文) ──────────►│
     │                               │
     │ ─── <stream:stream> ─────────►│
     │◄─── <stream:features>         │
     │     <starttls/>               │
     │                               │
     │ ─── <starttls/> ─────────────►│
     │◄─── <proceed/> ───────────────│
     │                               │
     │ ═══ TLS 握手 ═════════════════│  ← 此时升级为加密连接
     │                               │
     │ ─── <stream:stream> ─────────►│  ← 重新开始流
     │◄─── <stream:features>         │
     │     <mechanisms/>             │
```

### WebSocket: WSS 直接加密

```
┌──────────┐                    ┌──────────┐
│  Client  │                    │  Server  │
└────┬─────┘                    └────┬─────┘
     │                               │
     │ ═══ WSS 连接 (已加密) ════════►│  ← 一开始就是 TLS
     │                               │
     │ ─── <open/> ─────────────────►│
     │◄─── <open/>                   │
     │◄─── <stream:features>         │
     │     <mechanisms/>             │  ← 直接进入认证
```

**关键差异**:
- TCP 需要"升级"连接 → 重新协商 → 重开流 (多一轮 RTT)
- WebSocket 使用 WSS，TLS 在建立连接时就完成了

---

## 3. 解析模式差异

### TCP: 流式解析 (Streaming Parser)

```dart
// TCP 数据可能这样到达（数据包边界任意）
packet1: "<message to='user@"
packet2: "example.com'><body>Hello"
packet3: "</body></message>"

// 需要流式解析器，状态机跟踪 XML 深度
class StreamParser {
  int _depth = 0;
  StringBuffer _buffer = StringBuffer();

  void onData(String chunk) {
    _buffer.write(chunk);
    // 复杂的状态机判断何时一个 stanza 完整
  }
}
```

### WebSocket: 消息边界清晰

```dart
// WebSocket 每帧就是一个完整消息
frame1: "<message to='user@example.com'><body>Hello</body></message>"
frame2: "<presence/>"
frame3: "<iq type='result'>...</iq>"

// 直接解析，无需状态机
void onMessage(String data) {
  final element = XmlDocument.parse(data).rootElement;
  handleStanza(element);
}
```

---

## 4. 防火墙穿透能力

```
┌─────────────────────────────────────────────────────────────┐
│  企业/酒店/中国大陆网络环境                                   │
│                                                              │
│  TCP 5222/5223:                                              │
│  ├── 可能被防火墙阻断                                        │
│  ├── 可能被 DPI 识别并限速                                   │
│  └── 测试结果: 从中国连海外超时 30s+                         │
│                                                              │
│  WebSocket 443:                                              │
│  ├── 与 HTTPS 相同端口，很少被阻断                           │
│  ├── 流量看起来像普通 HTTPS                                  │
│  └── 测试结果: 连接成功 ~4s                                  │
└─────────────────────────────────────────────────────────────┘
```

---

## 5. whixp 中的实现

### 协议格式差异 (xmpp_protocol.dart)

```dart
// TCP 协议
class TcpXmppProtocol implements XmppProtocol {
  @override
  String formatStreamOpen({required String to, ...}) {
    return "<stream:stream to='$to' "
        "xmlns='jabber:client' "
        "xmlns:stream='http://etherx.jabber.org/streams'>";
  }

  @override
  String formatStreamClose() => '</stream:stream>';
}

// WebSocket 协议 (RFC 7395)
class WebSocketXmppProtocol implements XmppProtocol {
  static const String framingNs = 'urn:ietf:params:xml:ns:xmpp-framing';

  @override
  String formatStreamOpen({required String to, ...}) {
    return "<open to='$to' xmlns='$framingNs'/>";  // 自闭合！
  }

  @override
  String formatStreamClose() => "<close xmlns='$framingNs'/>";
}
```

### 传输层差异

```dart
// TCP 传输 (现有 Connection 类)
class Connection {
  Connecta? _connecta;  // TCP socket 包装

  Future<bool> startTLS() async {
    // 需要处理 STARTTLS 升级
    await _connecta!.upgradeConnection(...);
  }
}

// WebSocket 传输 (WebSocketTransport)
class WebSocketTransport implements TransportAdapter {
  WebSocket? _socket;

  @override
  Future<void> upgradeToTls() async {
    // WebSocket 不需要 STARTTLS - 使用 WSS
    // 这是个 no-op
  }
}
```

---

## 6. 对上层的影响

```
┌─────────────────────────────────────────────────────────────┐
│  好消息: 上层协议完全相同！                                   │
│                                                              │
│  无论 TCP 还是 WebSocket，这些都一样:                        │
│  ├── SASL 认证流程                                           │
│  ├── 资源绑定                                                │
│  ├── <message/> <presence/> <iq/> 格式                       │
│  ├── 所有 XEP 扩展 (MAM, MUC, Carbons...)                   │
│  └── 插件系统                                                │
│                                                              │
│  唯一的差异在传输层，对业务代码透明                           │
└─────────────────────────────────────────────────────────────┘
```

---

## 7. 场景选择建议

| 选择 TCP 的场景 | 选择 WebSocket 的场景 |
|----------------|---------------------|
| 服务器端 / 服务间通信 | 浏览器 / Web 应用 |
| 内网环境 | 跨防火墙 / 中国出海 |
| 传统 XMPP 服务器 | 现代云服务 |
| 需要 DNS SRV 发现 | 已知 WebSocket 端点 |

### AriseEdx 项目建议

- 主要用户在中国，需要连接海外服务器
- TCP 5222 经常超时，WebSocket 443 稳定
- **推荐默认使用 WebSocket，TCP 作为 fallback**

---

## 参考资料

- [RFC 6120: XMPP Core](https://xmpp.org/rfcs/rfc6120.html)
- [RFC 7395: XMPP over WebSocket](https://datatracker.ietf.org/doc/html/rfc7395)
- [whixp transport 实现](../../../../../../whixp/lib/src/transport/)

---

**最后更新**: 2025-01-03
