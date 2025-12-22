# ejabberd 与 XMPP IM 核心概念详解

## 📚 目录
1. [ejabberd 简介](#ejabberd-简介)
2. [XMPP 协议基础](#xmpp-协议基础)
3. [IM 核心概念](#im-核心概念)
4. [Roster（好友列表）详解](#roster好友列表详解)
5. [Presence（在线状态）详解](#presence在线状态详解)
6. [Subscription（订阅关系）详解](#subscription订阅关系详解)
7. [消息传递机制](#消息传递机制)
8. [实际应用示例](#实际应用示例)

---

## ejabberd 简介

### 什么是 ejabberd？

**ejabberd** 是一个用 Erlang 编写的开源 XMPP 服务器，是目前最流行和稳定的 XMPP 服务器实现之一。

### 主要特点

1. **高性能**
   - 基于 Erlang/OTP，天然支持高并发
   - 可以处理数百万并发连接
   - 支持集群部署

2. **功能丰富**
   - 完整的 XMPP 协议支持
   - 支持多域（Multi-tenancy）
   - 内置 MUC（多用户聊天室）
   - 支持文件传输、消息归档（MAM）等扩展

3. **跨平台**
   - 支持 Linux、macOS、Windows
   - 易于部署和维护

4. **安全性**
   - 支持 TLS/SSL 加密
   - 支持 SASL 认证
   - 支持访问控制列表（ACL）

### 默认端口配置

- **5222**: 客户端 TCP 连接（标准 XMPP）
- **5280**: HTTP/WebSocket 连接（用于 Web 客户端）
- **5269**: 服务器间通信（S2S）
- **5443**: HTTPS（管理界面）

---

## XMPP 协议基础

### XMPP 是什么？

**XMPP**（Extensible Messaging and Presence Protocol，可扩展消息与存在协议）是一个基于 XML 的即时通讯协议。

### 核心特点

1. **去中心化架构**
   - 类似电子邮件，可以有多个服务器
   - 不同服务器的用户可以互相通信

2. **基于 XML**
   - 所有消息都是 XML 格式
   - 易于扩展和解析

3. **实时通信**
   - 基于长连接（TCP/WebSocket）
   - 支持双向实时消息传递

### JID（Jabber ID）

**JID** 是 XMPP 中的唯一标识符，格式为：`user@domain/resource`

- **user**: 用户名（如：`alice`）
- **domain**: 服务器域名（如：`example.com`）
- **resource**: 资源标识符（可选，用于多设备登录，如：`mobile`、`desktop`）

**示例**：
- `alice@example.com` - 基本 JID
- `alice@example.com/mobile` - 带资源的 JID
- `test1@114.55.60.47` - 使用 IP 地址的 JID（你的测试环境）

### XMPP Stanza（节）

XMPP 中的三种主要 stanza 类型：

1. **Message** - 消息
2. **Presence** - 在线状态
3. **IQ (Info/Query)** - 信息查询（请求/响应）

---

## IM 核心概念

### 1. Roster（好友列表/联系人列表）

**Roster** 是 XMPP 中存储联系人信息的列表，类似于微信的"通讯录"。

#### 关键特性

- **存储在服务器端**：Roster 数据存储在 ejabberd 服务器上
- **同步机制**：客户端连接后可以获取完整的 roster
- **订阅关系**：每个 roster 条目都有订阅状态（none、to、from、both）

#### Roster Item 结构

```xml
<item jid="alice@example.com" 
      name="Alice" 
      subscription="both"
      ask="none">
  <group>Friends</group>
  <group>Work</group>
</item>
```

**字段说明**：
- `jid`: 联系人的 JID
- `name`: 显示名称（昵称）
- `subscription`: 订阅关系（见下方详解）
- `ask`: 是否有待处理的订阅请求
- `group`: 分组（可以多个）

### 2. Presence（在线状态）

**Presence** 表示用户的在线状态和可用性。

#### 状态类型

- **available**: 在线（默认）
- **unavailable**: 离线
- **away**: 离开
- **chat**: 空闲/可聊天
- **dnd**: 请勿打扰（Do Not Disturb）
- **xa**: 长时间离开（Extended Away）

#### Presence Stanza 示例

```xml
<!-- 设置在线状态 -->
<presence>
  <show>away</show>
  <status>在开会</status>
  <priority>10</priority>
</presence>

<!-- 设置为离线 -->
<presence type="unavailable">
  <status>已离线</status>
</presence>
```

### 3. Subscription（订阅关系）

**Subscription** 控制谁可以看到谁的在线状态，类似于"好友关系"。

#### 订阅状态

| 状态 | 说明 | 示例 |
|------|------|------|
| **none** | 无订阅关系 | 双方互不认识 |
| **to** | 我订阅了对方 | 我发送了订阅请求，对方未同意 |
| **from** | 对方订阅了我 | 对方发送了订阅请求，我未同意 |
| **both** | 相互订阅 | 双方互为好友，可以看到彼此状态 |

#### 订阅流程

```
1. Alice 想添加 Bob 为好友
   ↓
2. Alice 发送 subscribe 请求给 Bob
   ↓
3. Bob 收到请求，可以选择：
   - 同意（accept）→ 状态变为 both
   - 拒绝（deny）→ 状态保持 to/from
   - 忽略（不做任何操作）
   ↓
4. 如果 Bob 同意，Bob 也可以发送 subscribe 给 Alice
   ↓
5. 最终状态变为 both（相互订阅）
```

#### Presence 类型与订阅

| Presence Type | 说明 | 使用场景 |
|---------------|------|----------|
| **subscribe** | 订阅请求 | 添加好友时发送 |
| **subscribed** | 订阅已接受 | 同意好友请求时发送 |
| **unsubscribe** | 取消订阅 | 删除好友时发送 |
| **unsubscribed** | 订阅已拒绝 | 拒绝好友请求时发送 |
| **probe** | 状态查询 | 主动查询对方状态 |
| **available/unavailable** | 在线/离线 | 正常状态更新 |

---

## Roster（好友列表）详解

### Roster 的作用

1. **存储联系人信息**
   - 保存好友的 JID、昵称、分组等

2. **管理订阅关系**
   - 记录与每个联系人的订阅状态

3. **同步多设备**
   - 由于存储在服务器，多设备登录时自动同步

### 获取 Roster

#### XMPP IQ 请求

```xml
<!-- 客户端请求 roster -->
<iq type="get" id="roster1">
  <query xmlns="jabber:iq:roster"/>
</iq>
```

#### 服务器响应

```xml
<!-- 服务器返回 roster -->
<iq type="result" id="roster1">
  <query xmlns="jabber:iq:roster">
    <item jid="alice@example.com" 
          name="Alice" 
          subscription="both"/>
    <item jid="bob@example.com" 
          name="Bob" 
          subscription="to"/>
    <item jid="charlie@example.com" 
          name="Charlie" 
          subscription="from"/>
  </query>
</iq>
```

### 添加联系人到 Roster

#### 步骤 1: 添加 Roster Item

```xml
<iq type="set" id="add1">
  <query xmlns="jabber:iq:roster">
    <item jid="alice@example.com" name="Alice"/>
  </query>
</iq>
```

#### 步骤 2: 发送订阅请求

```xml
<presence to="alice@example.com" type="subscribe"/>
```

### 删除联系人

```xml
<iq type="set" id="remove1">
  <query xmlns="jabber:iq:roster">
    <item jid="alice@example.com" subscription="remove"/>
  </query>
</iq>
```

### Roster 更新通知

当 roster 发生变化时（如对方同意好友请求），服务器会主动推送更新：

```xml
<iq type="set" id="roster-update">
  <query xmlns="jabber:iq:roster">
    <item jid="alice@example.com" 
          name="Alice" 
          subscription="both"/>
  </query>
</iq>
```

---

## Presence（在线状态）详解

### Presence 的作用

1. **显示在线状态**
   - 在线、离线、忙碌等

2. **状态消息**
   - 自定义状态文本（如"在开会"、"正在输入..."）

3. **优先级管理**
   - 多设备登录时，优先级高的设备接收消息

### 发送 Presence

#### 设置在线状态

```xml
<presence>
  <show>away</show>
  <status>在开会，稍后回复</status>
  <priority>10</priority>
</presence>
```

#### 设置为离线

```xml
<presence type="unavailable">
  <status>已离线</status>
</presence>
```

### 接收 Presence

当好友状态变化时，你会收到 presence stanza：

```xml
<presence from="alice@example.com/mobile">
  <show>chat</show>
  <status>在线</status>
</presence>
```

### Presence 优先级

- **数值范围**: -128 到 127
- **默认值**: 0
- **规则**: 数值越大，优先级越高
- **用途**: 多设备登录时，消息会发送到优先级最高的设备

---

## Subscription（订阅关系）详解

### 订阅状态详解

#### none（无订阅）

- 双方没有任何订阅关系
- 无法看到对方的在线状态
- 可以发送消息（取决于服务器配置）

#### to（我订阅了对方）

- 我发送了订阅请求
- 对方还没有同意
- 我无法看到对方的在线状态
- 对方可以看到我的在线状态（如果对方也订阅了我）

#### from（对方订阅了我）

- 对方发送了订阅请求
- 我还没有同意
- 对方无法看到我的在线状态
- 我可以看到对方的在线状态（如果我也订阅了对方）

#### both（相互订阅）

- 双方都订阅了对方
- 这是"好友关系"的完整状态
- 双方都可以看到彼此的在线状态
- 可以正常收发消息

### 订阅流程示例

#### 场景：Alice 想添加 Bob 为好友

**步骤 1**: Alice 添加 Bob 到 roster 并发送订阅请求

```xml
<!-- Alice 添加 Bob 到 roster -->
<iq type="set" id="add-bob">
  <query xmlns="jabber:iq:roster">
    <item jid="bob@example.com" name="Bob"/>
  </query>
</iq>

<!-- Alice 发送订阅请求 -->
<presence to="bob@example.com" type="subscribe"/>
```

**步骤 2**: Bob 收到订阅请求

Bob 会收到：
```xml
<presence from="alice@example.com" type="subscribe"/>
```

**步骤 3**: Bob 同意请求

```xml
<!-- Bob 同意订阅 -->
<presence to="alice@example.com" type="subscribed"/>

<!-- Bob 也可以添加 Alice 到 roster 并发送订阅请求 -->
<iq type="set" id="add-alice">
  <query xmlns="jabber:iq:roster">
    <item jid="alice@example.com" name="Alice"/>
  </query>
</iq>

<presence to="alice@example.com" type="subscribe"/>
```

**步骤 4**: Alice 同意 Bob 的订阅请求

```xml
<presence to="bob@example.com" type="subscribed"/>
```

**结果**: 双方状态都变为 `both`，成为好友

---

## 消息传递机制

### Message Stanza 结构

```xml
<message to="alice@example.com" 
         type="chat" 
         id="msg-123">
  <body>你好！</body>
  <thread>conversation-id</thread>
</message>
```

### 消息类型

- **chat**: 一对一聊天（默认）
- **groupchat**: 群聊（MUC）
- **normal**: 普通消息
- **headline**: 通知消息
- **error**: 错误消息

### 消息传递流程

```
发送方客户端
    ↓
发送 <message> stanza
    ↓
ejabberd 服务器
    ↓
路由到接收方
    ↓
接收方客户端
```

### 消息确认（可选）

XMPP 支持消息回执（XEP-0184）：

```xml
<!-- 发送消息 -->
<message to="alice@example.com" id="msg-123">
  <body>你好</body>
  <request xmlns="urn:xmpp:receipts"/>
</message>

<!-- 接收方发送回执 -->
<message to="sender@example.com">
  <received xmlns="urn:xmpp:receipts" id="msg-123"/>
</message>
```

---

## 实际应用示例

### 在你的 Flutter 项目中的应用

根据你的代码结构，以下是关键实现点：

#### 1. 获取 Roster（好友列表）

```dart
// 在 XmppDataSource 中实现
Future<List<ImContact>> getRoster() async {
  // 发送 IQ get 请求获取 roster
  // 解析响应中的 <item> 元素
  // 转换为 ImContact 对象列表
}
```

#### 2. 添加联系人

```dart
Future<void> addContact(String jid, {String? name}) async {
  // 1. 发送 IQ set 添加 roster item
  // 2. 发送 presence subscribe 请求
}
```

#### 3. 监听 Presence 更新

```dart
// 监听 presence stanza
// 更新联系人的在线状态
// 通过 presenceStream 通知 UI
```

#### 4. 处理订阅请求

```dart
// 监听 type="subscribe" 的 presence
// 显示好友请求通知
// 用户同意后发送 type="subscribed" 的 presence
```

### 完整流程示例

#### 场景：用户 A 添加用户 B 为好友

```dart
// 1. 用户 A 添加 B 到 roster
await xmppDataSource.addContact('b@example.com', name: 'Bob');

// 2. 用户 A 发送订阅请求（addContact 内部已处理）
// <presence to="b@example.com" type="subscribe"/>

// 3. 用户 B 收到订阅请求（通过 presenceStream）
presenceStream.listen((presence) {
  if (presence.type == 'subscribe') {
    // 显示好友请求通知
    showFriendRequestDialog(presence.from);
  }
});

// 4. 用户 B 同意请求
await xmppDataSource.acceptSubscription('a@example.com');

// 5. 双方 roster 更新，状态变为 'both'
// 服务器会推送 roster 更新
```

---

## 常见问题 FAQ

### Q1: Roster 和好友列表有什么区别？

**A**: Roster 就是 XMPP 中的"好友列表"概念。它存储了联系人信息，但订阅状态（subscription）决定了是否是真正的"好友"：
- `subscription="both"` → 真正的双向好友
- `subscription="to"` → 我发送了请求，对方未同意
- `subscription="from"` → 对方发送了请求，我未同意

### Q2: 为什么需要 Subscription？

**A**: Subscription 机制提供了隐私控制：
- 不是所有人都能看到你的在线状态
- 只有相互订阅（both）的用户才能看到彼此的状态
- 这类似于微信的"好友验证"机制

### Q3: 可以给非好友发送消息吗？

**A**: 取决于服务器配置。大多数情况下：
- 可以发送消息给任何人（如果知道 JID）
- 但无法看到对方的在线状态（除非订阅）

### Q4: Presence 和 Subscription 的关系？

**A**: 
- **Subscription** 控制"谁可以看到我的状态"
- **Presence** 是"我的实际状态"
- 只有订阅了你的人才能收到你的 presence 更新

### Q5: 多设备登录如何处理？

**A**: 
- 每个设备使用不同的 `resource`（如 `/mobile`、`/desktop`）
- 每个 resource 可以设置不同的 `priority`
- 消息会路由到优先级最高的设备
- Presence 会显示所有在线的 resource

---

## 参考资料

- [XMPP 官方文档](https://xmpp.org/)
- [ejabberd 官方文档](https://docs.ejabberd.im/)
- [XEP-0163: Personal Eventing Protocol](https://xmpp.org/extensions/xep-0163.html)
- [XEP-0045: Multi-User Chat](https://xmpp.org/extensions/xep-0045.html)
- [XEP-0313: Message Archive Management](https://xmpp.org/extensions/xep-0313.html)

---

**最后更新**: 2025-01-23

