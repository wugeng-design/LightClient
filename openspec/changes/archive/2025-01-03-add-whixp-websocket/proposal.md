# Proposal: whixp WebSocket 支持

> **Change ID**: add-whixp-websocket
> **Status**: Draft
> **Created**: 2025-01-03
> **Author**: Claude Code

## Summary

为 whixp XMPP 库添加 WebSocket 传输支持，实现传输层抽象，使 whixp 同时支持 TCP 和 WebSocket 双协议。参考 Strophe.js 和 Conversations 的成熟实现，确保协议一致性。

## Problem Statement

### 现状

1. **双库维护成本高**: Native 端使用 whixp (Dart/TCP)，Web 端使用 Strophe.js (JavaScript/WebSocket)
2. **功能不一致**: whixp 支持 30+ XEP，Strophe.js 仅支持 25 个，且缺少现代 IM 功能（撤回、编辑、回复、已读）
3. **代码无法复用**: 同一功能需要在两个库中分别实现和维护
4. **whixp 不支持 WebSocket**: 无法在 Web 平台使用，限制了全平台统一架构

### 影响

- Web 端用户体验受限（缺少消息撤回/编辑/回复等功能）
- 维护成本翻倍（Bug 需要在两个库中分别修复）
- 功能迭代速度受限（每个新功能需要双倍工作量）

## Proposed Solution

### 核心思路

1. **传输层抽象**: 创建 `TransportAdapter` 接口，分离传输实现与协议逻辑
2. **协议层抽象**: 创建 `XmppProtocol` 接口，处理 TCP 和 WebSocket 的 XMPP 格式差异
3. **参考实现**: 参考 Strophe.js WebSocket 实现 (RFC 7395) 和 Conversations 最佳实践
4. **协议验证**: 通过对比测试确保 whixp 与 Strophe.js 行为一致

### 技术方案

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
   TcpProtocol  WebSocketProtocol  TcpAdapter  WebSocketAdapter
   (现有格式)   (RFC 7395)         (Connecta)   (dart:io WS)
```

### RFC 7395 关键差异处理

| 差异点 | TCP | WebSocket |
|--------|-----|-----------|
| Stream 开始 | `<stream:stream>` | `<open xmlns='urn:ietf:params:xml:ns:xmpp-framing'/>` |
| Stream 结束 | `</stream:stream>` | `<close xmlns='urn:ietf:params:xml:ns:xmpp-framing'/>` |
| TLS | STARTTLS 升级 | wss:// 直接加密 |
| 消息边界 | 流式传输 | 每条消息独立 XML 文档 |

## Scope

### In Scope

- [ ] whixp 传输层抽象接口 (`TransportAdapter`)
- [ ] whixp 协议层抽象接口 (`XmppProtocol`)
- [ ] TCP 适配器实现（封装现有 Connecta 逻辑）
- [ ] WebSocket 适配器实现（参考 Strophe.js）
- [ ] WebSocket XMPP 协议实现（RFC 7395）
- [ ] WebSocket 专用 StreamParser
- [ ] arise_edx 集成（自动选择传输方式）
- [ ] 协议一致性测试（对比 Strophe.js）

### Out of Scope

- Strophe.js 库的修改或增强
- BOSH 传输支持
- 服务器端 WebSocket 配置
- 其他平台（如 React Native）的适配

## Dependencies

- whixp 库源码访问权限（位于 `../whixp/`）
- ejabberd 服务器已配置 WebSocket 端点 (`ws://domain:5280/ws`)
- Strophe.js 源码作为参考（GitHub 公开）
- Conversations 源码作为参考（GitHub 公开）

## Risks & Mitigations

| 风险 | 影响 | 缓解措施 |
|------|------|---------|
| RFC 7395 实现细节遗漏 | 连接失败 | 参考 Strophe.js 源码逐行对照 |
| Stream Management 兼容性 | 重连失败 | 参考 Conversations XEP-0198 实现 |
| 跨平台 WebSocket API 差异 | Web 端不可用 | 创建平台特定适配器（dart:io vs dart:html） |
| 现有代码破坏性变更 | 回归 Bug | 保持 TCP 路径完全兼容，新增 WebSocket 作为可选 |

## Success Criteria

1. **功能完整**: WebSocket 连接能完成完整 XMPP 会话（认证、发消息、接收消息、断开）
2. **协议一致**: whixp WebSocket 输出与 Strophe.js 输出格式一致
3. **向后兼容**: 现有 TCP 连接方式无任何变化
4. **平台支持**: 在 Chrome/Web 平台能正常运行
5. **性能达标**: WebSocket 连接建立时间 < 3 秒

## Related Changes

- `im-connectivity`: 可能需要更新连接配置逻辑
- `im-core` spec: 需要添加传输层抽象规格

## References

- [RFC 7395: XMPP over WebSocket](https://www.rfc-editor.org/rfc/rfc7395.html)
- [Strophe.js GitHub](https://github.com/strophe/strophejs)
- [Conversations GitHub](https://github.com/iNPUTmice/Conversations)
- [XEP-0198: Stream Management](https://xmpp.org/extensions/xep-0198.html)
