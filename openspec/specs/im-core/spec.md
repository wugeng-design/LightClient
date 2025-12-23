# im-core 规格

> 版本: 1.0
> 更新: 2025-12-23
> 状态: Baseline

IM 模块核心基础设施，包括连接管理、JID 处理、配置、事件总线。

---

## 1. 连接管理

### Requirement: XMPP 连接生命周期

系统 SHALL 管理 XMPP 连接的完整生命周期，包括连接、重连、断开。

#### Scenario: 正常连接
- **GIVEN** 用户已登录且有有效凭证
- **WHEN** 初始化 IM 模块
- **THEN** 系统建立 XMPP 连接
- **AND** 连接成功后发布 `ConnectionEstablished` 事件

#### Scenario: 自动重连
- **GIVEN** XMPP 连接已建立
- **WHEN** 网络中断或连接丢失
- **THEN** 系统自动尝试重连（指数退避）
- **AND** 发布 `ConnectionReconnecting` 事件

#### Scenario: 手动断开
- **GIVEN** XMPP 连接已建立
- **WHEN** 用户登出或主动断开
- **THEN** 系统优雅关闭连接
- **AND** 发布 `ConnectionDisconnected` 事件

---

### Requirement: 连接状态监控

系统 SHALL 提供连接状态的实时监控能力。

#### Scenario: 状态查询
- **GIVEN** IM 模块已初始化
- **WHEN** 任何组件查询连接状态
- **THEN** 返回当前状态（disconnected/connecting/connected/reconnecting）

#### Scenario: 状态变更通知
- **GIVEN** 组件订阅了连接状态
- **WHEN** 连接状态发生变化
- **THEN** 所有订阅者收到状态变更通知

---

## 2. JID 处理

### Requirement: JID 解析

系统 SHALL 正确解析 XMPP JID 的各个组成部分。

#### Scenario: 解析完整 JID (fullJid)
- **GIVEN** JID 为 `user@example.com/mobile`
- **WHEN** 调用 `JidHelper.parseJid()`
- **THEN** 返回 `(jidLocalpart: "user", jidDomain: "example.com", jidResource: "mobile")`

#### Scenario: 解析裸 JID (bareJid)
- **GIVEN** JID 为 `user@example.com`
- **WHEN** 调用 `JidHelper.parseJid()`
- **THEN** 返回 `(jidLocalpart: "user", jidDomain: "example.com", jidResource: null)`

#### Scenario: 解析纯域名
- **GIVEN** JID 为 `conference.example.com`
- **WHEN** 调用 `JidHelper.parseJid()`
- **THEN** 返回 `(jidLocalpart: null, jidDomain: "conference.example.com", jidResource: null)`

---

### Requirement: JID 规范化

系统 SHALL 将 JID 规范化为小写存储，以确保一致性。

#### Scenario: 规范化混合大小写 JID
- **GIVEN** JID 为 `User@Example.COM/Mobile`
- **WHEN** 调用 `JidHelper.normalizeJid()`
- **THEN** 返回 `user@example.com/Mobile`（resource 保持原始大小写）

#### Scenario: 规范化裸 JID
- **GIVEN** JID 为 `USER@EXAMPLE.COM`
- **WHEN** 调用 `JidHelper.normalizeBareJid()`
- **THEN** 返回 `user@example.com`

---

### Requirement: JID 比较

系统 SHALL 提供大小写不敏感的 JID 比较方法。

#### Scenario: 比较裸 JID
- **GIVEN** JID1 为 `User@Example.com`，JID2 为 `user@example.COM`
- **WHEN** 调用 `JidHelper.equalsBareJid(jid1, jid2)`
- **THEN** 返回 `true`

#### Scenario: 比较完整 JID
- **GIVEN** JID1 为 `user@example.com/Mobile`，JID2 为 `user@example.com/mobile`
- **WHEN** 调用 `JidHelper.equalsFullJid(jid1, jid2)`
- **THEN** 返回 `false`（resource 区分大小写）

---

### Requirement: JID 命名规范

代码中 SHALL 使用明确的 JID 变量命名，禁止使用模糊名称。

#### Scenario: 合规命名
- **GIVEN** 需要声明 JID 变量
- **WHEN** 编写代码
- **THEN** 使用 `bareJid`, `fullJid`, `roomBareJid`, `occupantFullJid`, `xmppJid` 等明确名称
- **AND** 禁止使用 `jid`, `userJid`, `targetJid` 等模糊名称

---

## 3. 配置管理

### Requirement: 统一配置

系统 SHALL 通过 `ImConfig` 集中管理所有 IM 相关配置。

#### Scenario: 获取配置
- **GIVEN** IM 模块已初始化
- **WHEN** 组件需要配置值（如 xmppDomain, 超时时间）
- **THEN** 从 `ImConfig` 统一获取
- **AND** 禁止硬编码配置值

#### Scenario: 配置来源优先级
- **GIVEN** 配置可来自多个来源
- **WHEN** 初始化 `ImConfig`
- **THEN** 优先级为：EnvironmentConfig > 默认值

---

### Requirement: 配置内容

`ImConfig` SHALL 包含以下配置项：

#### Scenario: XMPP 连接配置
- `xmppDomain`: XMPP 服务器域名
- `xmppHost`: XMPP 服务器地址
- `xmppPort`: XMPP 服务器端口
- `connectionTimeout`: 连接超时时间
- `allowSelfSignedCert`: 是否允许自签名证书

#### Scenario: 消息配置
- `mamPageSize`: MAM 分页大小
- `historyFetchLimit`: 历史消息获取限制
- `messageRetryCount`: 消息重试次数

---

## 4. 事件总线

### Requirement: 全局事件分发

系统 SHALL 通过 `EventBus` 实现松耦合的事件分发机制。

#### Scenario: 发布事件
- **GIVEN** 某模块需要通知其他模块
- **WHEN** 调用 `eventBus.fire(event)`
- **THEN** 所有订阅该事件类型的监听器收到通知

#### Scenario: 订阅事件
- **GIVEN** 模块需要监听特定事件
- **WHEN** 调用 `eventBus.on<EventType>().listen()`
- **THEN** 当该类型事件发布时，回调被执行

#### Scenario: 取消订阅
- **GIVEN** 模块已订阅事件
- **WHEN** 模块销毁或不再需要监听
- **THEN** 调用 `subscription.cancel()` 释放资源

---

## 5. 性能指标

### Requirement: 初始化性能收集

系统 SHALL 收集 IM 模块初始化的性能指标。

#### Scenario: 记录初始化耗时
- **GIVEN** IM 模块开始初始化
- **WHEN** 各阶段完成时
- **THEN** 记录阶段名称和耗时
- **AND** 支持导出完整初始化报告

---

## 6. 调试校验

### Requirement: Debug 模式断言

系统 SHALL 在 debug 模式下提供 JID 格式校验断言。

#### Scenario: 校验 bareJid
- **GIVEN** debug 模式
- **WHEN** 调用 `JidHelper.assertBareJid(fullJid)`
- **THEN** 抛出 `AssertionError` 提示格式错误

#### Scenario: Release 模式跳过
- **GIVEN** release 模式
- **WHEN** 调用任何 assert 方法
- **THEN** 不执行任何操作（零开销）
