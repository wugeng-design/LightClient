# Tasks: whixp WebSocket 支持

> **Change ID**: add-whixp-websocket
> **Status**: Draft

## 任务列表

### Phase 1: 传输层抽象 (whixp)

- [ ] **1.1** 创建 `TransportAdapter` 抽象接口
  - 文件: `whixp/lib/src/transport/adapter.dart`
  - 定义 `connect()`, `send()`, `close()`, `dataStream`, `stateStream`
  - 验收: 接口编译通过，有完整文档注释

- [ ] **1.2** 创建 `TcpTransportAdapter` 实现
  - 文件: `whixp/lib/src/transport/tcp_adapter.dart`
  - 封装现有 Connecta 逻辑
  - 验收: 现有 TCP 连接功能不变，单元测试通过

- [ ] **1.3** 创建 `WebSocketTransportAdapter` 实现
  - 文件: `whixp/lib/src/transport/websocket_adapter.dart`
  - 使用 `dart:io` WebSocket (Native) 和 `dart:html` WebSocket (Web)
  - 验收: 能连接到 ejabberd WebSocket 端点

- [ ] **1.4** 重构 `Connection` 类使用 `TransportAdapter`
  - 文件: `whixp/lib/src/connection.dart`
  - 移除直接 Connecta 依赖，通过适配器注入
  - 验收: 现有测试全部通过

### Phase 2: 协议层抽象 (whixp)

- [ ] **2.1** 创建 `XmppProtocol` 抽象接口
  - 文件: `whixp/lib/src/protocol/protocol.dart`
  - 定义 `buildStreamOpen()`, `streamClose`, `createParser()`
  - 验收: 接口编译通过，有完整文档注释

- [ ] **2.2** 创建 `TcpXmppProtocol` 实现
  - 文件: `whixp/lib/src/protocol/tcp_protocol.dart`
  - 生成标准 `<stream:stream>` 格式
  - 验收: 现有 TCP 协议格式不变

- [ ] **2.3** 创建 `WebSocketXmppProtocol` 实现 (RFC 7395)
  - 文件: `whixp/lib/src/protocol/websocket_protocol.dart`
  - 生成 `<open>` / `<close>` 格式
  - 参考 Strophe.js `websocket.js` 实现
  - 验收: 输出格式与 Strophe.js 一致

- [ ] **2.4** 创建 WebSocket 专用 StreamParser
  - 文件: `whixp/lib/src/protocol/websocket_parser.dart`
  - 解析独立 XML 文档（非流式）
  - 验收: 能正确解析 ejabberd 返回的 WebSocket 消息

- [ ] **2.5** 重构 `Transport` 类使用 `XmppProtocol`
  - 文件: `whixp/lib/src/transport.dart`
  - 移除硬编码的 stream header/footer
  - 验收: 现有测试全部通过

### Phase 3: 客户端 API (whixp)

- [ ] **3.1** 添加 `Whixp.websocket()` 工厂构造函数
  - 文件: `whixp/lib/src/client.dart`
  - 参数: `url`, `domain`, `jid`, `password`
  - 验收: 能通过 WebSocket 建立 XMPP 连接

- [ ] **3.2** 更新 `Whixp` 默认构造函数
  - 保持向后兼容，默认使用 TCP
  - 验收: 现有代码无需修改

- [ ] **3.3** 导出新的公开 API
  - 文件: `whixp/lib/whixp.dart`
  - 导出适配器和协议类
  - 验收: arise_edx 能导入新类

### Phase 4: arise_edx 集成

- [ ] **4.1** 更新 `ImServiceFactory` 支持传输选择
  - 文件: `lib/features/im_v2/data/services/im_service_factory.dart`
  - 根据平台自动选择 TCP 或 WebSocket
  - 验收: Native 用 TCP，Web 用 WebSocket

- [ ] **4.2** 更新配置管理
  - 添加 WebSocket URL 配置项
  - 验收: 能配置 WebSocket 端点

- [ ] **4.3** 移除 Strophe.js 依赖
  - 文件: `web/index.html`
  - 移除 CDN 脚本加载
  - 验收: Web 端不再加载 Strophe.js

### Phase 5: 测试与验证

- [ ] **5.1** whixp 单元测试
  - TransportAdapter 接口测试
  - XmppProtocol 接口测试
  - 验收: 覆盖率 > 80%

- [ ] **5.2** whixp 集成测试
  - TCP 连接完整流程测试
  - WebSocket 连接完整流程测试
  - 验收: 两种传输都能完成认证和消息收发

- [ ] **5.3** 协议一致性测试
  - 对比 whixp 与 Strophe.js 输出
  - 验收: Stream 开启/关闭格式一致

- [ ] **5.4** arise_edx 端到端测试
  - Web 端登录、发消息、接收消息
  - 验收: 功能与 Native 端一致

## 依赖关系

```
1.1 → 1.2 → 1.4
1.1 → 1.3 → 1.4
2.1 → 2.2 → 2.5
2.1 → 2.3 → 2.4 → 2.5
1.4 + 2.5 → 3.1 → 3.2 → 3.3
3.3 → 4.1 → 4.2 → 4.3
4.3 → 5.1 → 5.2 → 5.3 → 5.4
```

## 可并行任务

- 1.2 和 1.3 可并行
- 2.2 和 2.3 可并行
- 5.1 和 5.2 可部分并行

## 风险检查点

| 阶段 | 检查点 | 回滚条件 |
|------|--------|----------|
| Phase 1 完成后 | TCP 连接稳定性 | 回归测试失败率 > 5% |
| Phase 2 完成后 | 协议兼容性 | ejabberd 拒绝连接 |
| Phase 4 完成后 | Web 端功能完整性 | 核心功能缺失 |
