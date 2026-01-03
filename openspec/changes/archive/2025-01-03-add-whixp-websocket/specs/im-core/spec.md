# im-core Spec Delta: WebSocket 传输支持

> **Change ID**: add-whixp-websocket
> **Capability**: im-core
> **Type**: ADDED

---

## ADDED Requirements

### Requirement: 传输层抽象

系统 SHALL 支持多种传输协议（TCP、WebSocket），通过 `TransportAdapter` 接口实现传输层抽象。

#### Scenario: TCP 传输（默认）
- **GIVEN** Native 平台（Android/iOS/Desktop）
- **WHEN** 初始化 XMPP 连接
- **THEN** 使用 `TcpTransportAdapter` 建立连接
- **AND** 连接参数包括 host, port
- **AND** 支持 STARTTLS 升级

#### Scenario: WebSocket 传输
- **GIVEN** Web 平台或配置使用 WebSocket
- **WHEN** 初始化 XMPP 连接
- **THEN** 使用 `WebSocketTransportAdapter` 建立连接
- **AND** 连接参数包括 WebSocket URL (ws:// 或 wss://)
- **AND** wss:// 自动提供 TLS 加密

#### Scenario: 传输自动选择
- **GIVEN** 未明确指定传输方式
- **WHEN** 初始化 XMPP 连接
- **THEN** Web 平台自动选择 WebSocket
- **AND** Native 平台自动选择 TCP

---

### Requirement: 协议层抽象

系统 SHALL 支持 TCP 和 WebSocket 的 XMPP 协议格式差异，通过 `XmppProtocol` 接口实现协议层抽象。

#### Scenario: TCP 协议格式
- **GIVEN** 使用 TCP 传输
- **WHEN** 开始 XMPP 流
- **THEN** 发送 `<stream:stream xmlns='jabber:client' ...>`
- **AND** 结束时发送 `</stream:stream>`

#### Scenario: WebSocket 协议格式 (RFC 7395)
- **GIVEN** 使用 WebSocket 传输
- **WHEN** 开始 XMPP 流
- **THEN** 发送 `<open xmlns='urn:ietf:params:xml:ns:xmpp-framing' .../>`
- **AND** 结束时发送 `<close xmlns='urn:ietf:params:xml:ns:xmpp-framing'/>`
- **AND** 每条消息是独立的 XML 文档

---

### Requirement: WebSocket 消息边界

系统 SHALL 正确处理 WebSocket 的消息边界特性。

#### Scenario: 消息独立性
- **GIVEN** 使用 WebSocket 传输
- **WHEN** 发送 XMPP stanza
- **THEN** 每个 stanza 作为独立 WebSocket 消息发送
- **AND** 每个 stanza 是完整的 XML 文档

#### Scenario: 接收消息解析
- **GIVEN** 使用 WebSocket 传输
- **WHEN** 收到 WebSocket 消息
- **THEN** 将每条消息作为独立 XML 文档解析
- **AND** 不依赖流式 XML 解析器

---

### Requirement: WebSocket 连接配置

`ImConfig` SHALL 扩展支持 WebSocket 相关配置。

#### Scenario: WebSocket 配置项
- `websocketUrl`: WebSocket 端点 URL（如 `wss://domain:5280/ws`）
- `preferWebSocket`: 是否优先使用 WebSocket（默认 false）
- `websocketSubprotocol`: XMPP 子协议标识（默认 `xmpp`）

#### Scenario: 配置优先级
- **GIVEN** 同时配置了 TCP 和 WebSocket
- **WHEN** Web 平台初始化
- **THEN** 强制使用 WebSocket（TCP 不可用）

- **GIVEN** 同时配置了 TCP 和 WebSocket
- **WHEN** Native 平台初始化且 preferWebSocket=true
- **THEN** 优先尝试 WebSocket，失败后回退 TCP

---

### Requirement: 客户端 API 扩展

whixp 客户端 SHALL 提供 WebSocket 连接的工厂方法。

#### Scenario: WebSocket 工厂构造函数
- **GIVEN** 需要创建 WebSocket XMPP 连接
- **WHEN** 调用 `Whixp.websocket(url: 'wss://...', jid: ..., password: ...)`
- **THEN** 返回配置为 WebSocket 传输的 Whixp 实例

#### Scenario: 向后兼容
- **GIVEN** 现有使用 `Whixp()` 的代码
- **WHEN** 升级 whixp 版本
- **THEN** 行为不变，默认使用 TCP 传输

---

### Requirement: 传输层状态监控

系统 SHALL 提供传输层状态的监控能力。

#### Scenario: 传输状态流
- **GIVEN** 传输适配器已创建
- **WHEN** 订阅 `adapter.stateStream`
- **THEN** 收到状态变更通知（disconnected/connecting/connected/closing）

#### Scenario: 连接类型查询
- **GIVEN** XMPP 连接已建立
- **WHEN** 查询连接类型
- **THEN** 返回 `tcp` 或 `websocket`

#### Scenario: 安全性查询
- **GIVEN** XMPP 连接已建立
- **WHEN** 调用 `adapter.isSecure`
- **THEN** TCP+TLS 或 wss:// 返回 `true`

---

## Cross-References

- **im-messaging**: 消息发送/接收不受传输层影响
- **im-connectivity**: 重连逻辑需感知传输类型
