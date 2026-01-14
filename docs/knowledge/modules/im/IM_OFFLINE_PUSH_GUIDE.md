# IM 离线消息推送流程

> XMPP 离线推送注册与注销机制

## 一、客户端登录后注册推送

客户端登录成功后，需要向 XMPP 服务器注册推送信息。

### 请求格式

```xml
<iq type='set' id='manual_push_setup'>
  <enable xmlns='urn:xmpp:push:0' jid='push.114.55.60.47' node='device_id_236666'>
    <x xmlns='jabber:x:data' type='submit'>
      <field var='FORM_TYPE'><value>http://jabber.org/protocol/pubsub#publish-options</value></field>
      <field var='platform'><value>android</value></field>
      <field var='region'><value>china</value></field>
      <field var='token'><value>jpush_token_gggggg</value></field>
    </x>
  </enable>
</iq>
```

### 参数说明

| 参数 | 说明 | 示例 |
|------|------|------|
| `jid` | 推送服务 JID，格式为 `push.{im域名}` | `push.lightim.walkinlight.ai` |
| `node` | 设备唯一标识，格式为 `device_id_{设备ID}` | `device_id_236666` |
| `platform` | 平台类型 | `android` / `ios` |
| `region` | 地区（决定推送通道） | `china` / `global` |
| `token` | 远程推送 Token（**重要**，推送服务用此 Token 下发通知） | 各推送平台的设备 Token |

### 服务端处理

注册推送成功后：
1. `push_session` 表中会新增一条记录
2. ejabberd 会将此记录更新到其内存中的 **ETS 缓存**

---

## 二、客户端退出登录时注销推送

**重要**：客户端点击退出登录时，**必须**发送 `disable` IQ 包注销推送。

### 请求格式

```xml
<iq type='set' id='manual_push_disable'>
  <disable xmlns='urn:xmpp:push:0' jid='push.114.55.60.47' node='device_id_236666'/>
</iq>
```

### 参数说明

| 参数 | 说明 |
|------|------|
| `jid` | 与注册时相同的推送服务 JID |
| `node` | 与注册时相同的设备标识 |

### 服务端处理

ejabberd 收到该指令后：
1. 根据 `jid` 和 `node` 在内存中查找匹配的 Session
2. 找到后，**同时**从内存和数据库中删除该记录
3. 后续消息到达时，`mod_push` 在内存里找不到该用户，就不会再向 Golang 后端发送推送请求

---

## 三、环境配置

### 各环境 IM 域名

| 环境 | IM 域名 | 推送服务 JID |
|------|---------|-------------|
| dev | `114.55.60.47` | `push.114.55.60.47` |
| staging | `114.55.60.47` | `push.114.55.60.47` |
| prod | `lightim.walkinlight.ai` | `push.lightim.walkinlight.ai` |

---

## 四、注意事项

1. **Token 是核心**：推送 Token 是远程推送的关键，必须确保正确上报
2. **退出必须注销**：退出登录时不发送 `disable` 会导致：
   - 用户已退出但仍收到推送
   - 数据库中残留无效的推送记录
3. **设备 ID 唯一性**：同一设备的 `node` 值应保持一致，避免重复注册

---

**Last Updated**: 2026-01-14
