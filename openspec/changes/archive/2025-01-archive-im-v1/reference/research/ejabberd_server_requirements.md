# ejabberd服务器配置要求

> **文档目的**：说明IM功能对ejabberd服务器的配置要求和依赖关系  
> **适用对象**：服务器管理员、后端开发人员  
> **最后更新**：2025-01-23

---

## 📊 功能与服务器支持对照表

| 功能 | XEP协议 | ejabberd模块 | 必需性 | 状态 |
|------|---------|--------------|--------|------|
| **已实现功能** |
| WebSocket连接 | XEP-0124, XEP-0206 | `mod_websocket` | ✅ 必需 | ✅ 已配置 |
| TLS/SSL加密 | RFC 6120 | 内置支持 | ✅ 必需 | ✅ 已配置 |
| SASL PLAIN认证 | RFC 6120 | 内置支持 | ✅ 必需 | ✅ 已配置 |
| 联系人管理 | XEP-0163 (Roster) | 内置支持 | ✅ 必需 | ✅ 已配置 |
| Presence订阅 | RFC 6121 | 内置支持 | ✅ 必需 | ✅ 已配置 |
| 历史消息 | XEP-0313 (MAM) | `mod_mam` | ✅ 必需 | ⚠️ 需确认 |
| **待实现功能** |
| 消息送达回执 | XEP-0184 | `mod_offline` + 客户端实现 | 🟡 推荐 | ❌ 未配置 |
| 消息已读回执 | XEP-0333 | 客户端实现 | 🟡 推荐 | ❌ 未配置 |
| 文件上传 | XEP-0363 (HTTP Upload) | `mod_http_upload` | 🟡 推荐 | ❌ 未配置 |
| 群聊功能 | XEP-0045 (MUC) | `mod_muc` | 🟡 推荐 | ❌ 未配置 |
| 消息撤回 | XEP-0424 | `mod_mam` + 客户端实现 | 🟡 推荐 | ❌ 未配置 |
| 流管理 | XEP-0198 | `mod_stream_mgmt` | 🟡 推荐 | ❌ 未配置 |
| 多设备登录 | XEP-0198 | `mod_stream_mgmt` | 🟢 可选 | ❌ 未配置 |
| 端到端加密 | XEP-0384 (OMEMO) | `mod_omemo` | 🟢 可选 | ❌ 未配置 |

---

## 1️⃣ 已实现功能 - 服务器配置要求

### ✅ 1.1 WebSocket连接

**功能说明**：客户端通过WebSocket连接到服务器

**服务器配置**（`ejabberd.yml`）：

```yaml
listen:
  -
    port: 5280
    ip: "::"
    module: ejabberd_http
    request_handlers:
      /ws: ejabberd_http_ws
      /bosh: mod_bosh
    web_admin: true
    captcha: false
    register: true
```

**端口要求**：
- **5280** - HTTP/WebSocket端口（必需）
- **5443** - HTTPS/WSS端口（推荐，用于安全连接）

**防火墙配置**：
```bash
# 开放WebSocket端口
sudo firewall-cmd --permanent --add-port=5280/tcp
sudo firewall-cmd --permanent --add-port=5443/tcp
sudo firewall-cmd --reload
```

**验证方法**：
```bash
# 检查端口是否监听
sudo netstat -tlnp | grep 5280
sudo ss -tlnp | grep 5280

# 测试WebSocket连接
curl -i -N -H "Connection: Upgrade" -H "Upgrade: websocket" \
  -H "Sec-WebSocket-Version: 13" \
  -H "Sec-WebSocket-Key: test" \
  http://your-server:5280/ws
```

---

### ✅ 1.2 TLS/SSL加密

**功能说明**：支持加密连接（wss://）

**服务器配置**：

```yaml
listen:
  -
    port: 5443
    ip: "::"
    module: ejabberd_http
    tls: true
    request_handlers:
      /ws: ejabberd_http_ws
```

**证书要求**：
- 有效的SSL/TLS证书（Let's Encrypt推荐）
- 证书路径配置在`ejabberd.yml`中

**配置示例**：
```yaml
certfiles:
  - "/etc/ejabberd/ejabberd.pem"
```

---

### ✅ 1.3 SASL PLAIN认证

**功能说明**：用户名密码认证

**服务器配置**：

```yaml
auth_method: internal  # 或 ldap, sql, external 等

# 如果使用内部认证，需要创建用户
# ejabberdctl register username domain password
```

**验证方法**：
```bash
# 创建测试用户
ejabberdctl register testuser your-domain.com testpass123

# 验证用户
ejabberdctl check_password testuser your-domain.com testpass123
```

---

### ✅ 1.4 联系人管理（Roster）

**功能说明**：好友列表管理

**服务器配置**：

```yaml
modules:
  mod_roster:
    versioning: true  # 启用版本控制（推荐）
```

**XEP协议**：XEP-0163 (Roster Versioning)

**验证方法**：
- 客户端可以正常获取、添加、删除联系人
- 联系人变更会实时同步

---

### ✅ 1.5 Presence订阅

**功能说明**：在线状态和好友请求

**服务器配置**：

```yaml
modules:
  mod_presence:
    # 默认已启用，无需额外配置
```

**验证方法**：
- 客户端可以发送/接收Presence消息
- 好友请求可以正常处理

---

### ⚠️ 1.6 历史消息（MAM）

**功能说明**：消息归档和查询

**服务器配置**：

```yaml
modules:
  mod_mam:
    ## 归档消息到数据库
    db_type: sql
    ## 或归档到Mnesia（默认）
    # db_type: mnesia
    
    ## 默认归档所有消息
    default: always
    
    ## 归档规则
    # always: 总是归档
    # never: 不归档
    # roster: 只归档联系人消息
```

**XEP协议**：XEP-0313 (Message Archive Management)

**数据库配置**（如果使用SQL）：

```yaml
sql_type: mysql  # 或 pgsql, sqlite
sql_server: "localhost"
sql_database: "ejabberd"
sql_username: "ejabberd"
sql_password: "password"
```

**验证方法**：
```bash
# 检查MAM模块是否启用
ejabberdctl modules_available
ejabberdctl modules_installed

# 测试MAM查询（需要客户端支持）
# 客户端发送MAM查询IQ，服务器应返回归档消息
```

**注意事项**：
- MAM需要存储空间，建议配置数据库归档
- 大量消息可能影响性能，建议设置归档策略

---

## 2️⃣ 待实现功能 - 服务器配置要求

### 🟡 2.1 消息送达回执（XEP-0184）

**功能说明**：消息送达确认（单勾）

**服务器配置**：

```yaml
modules:
  mod_offline:
    # 存储离线消息（回执需要离线消息支持）
    access_max_user_messages: max_user_offline_messages
```

**XEP协议**：XEP-0184 (Message Delivery Receipts)

**实现说明**：
- 客户端发送消息时包含`<request xmlns='urn:xmpp:receipts'/>`
- 接收方收到消息后发送`<received xmlns='urn:xmpp:receipts' id='message-id'/>`
- 服务器负责转发回执消息

**验证方法**：
- 发送消息后，应收到`<received>`回执
- 离线消息应被存储，上线后接收

---

### 🟡 2.2 消息已读回执（XEP-0333）

**功能说明**：消息已读确认（双勾）

**服务器配置**：

```yaml
# XEP-0333主要由客户端实现，服务器只需转发消息
# 无需额外模块配置
```

**XEP协议**：XEP-0333 (Chat Markers)

**实现说明**：
- 客户端发送`<markable xmlns='urn:xmpp:chat-markers:0'/>`标记消息可标记
- 接收方阅读后发送`<displayed xmlns='urn:xmpp:chat-markers:0' id='message-id'/>`
- 服务器负责转发标记消息

**注意事项**：
- 群聊回执会产生大量消息（每个成员每条消息一个回执）
- 建议默认关闭，用户可选择开启

---

### 🟡 2.3 文件上传（XEP-0363）

**功能说明**：图片、语音、视频等文件上传

**服务器配置**：

```yaml
modules:
  mod_http_upload:
    ## 上传文件大小限制（字节）
    max_size: 10485760  # 10MB
    
    ## 存储路径
    docroot: "/var/lib/ejabberd/upload"
    
    ## 访问URL前缀
    put_url: "https://your-server.com:5443/upload"
    
    ## 访问控制
    custom_headers:
      "Access-Control-Allow-Origin": "*"
      "Access-Control-Allow-Methods": "GET,HEAD,PUT,OPTIONS"
```

**XEP协议**：XEP-0363 (HTTP File Upload)

**存储配置**：
- 需要配置HTTP服务器（Nginx/Apache）或使用ejabberd内置HTTP服务
- 建议使用对象存储（S3、OSS等）作为后端

**Nginx配置示例**（推荐）：
```nginx
location /upload {
    proxy_pass http://localhost:5280;
    proxy_set_header Host $host;
    proxy_set_header X-Real-IP $remote_addr;
    client_max_body_size 10M;
}
```

**验证方法**：
```bash
# 测试文件上传
curl -X PUT \
  -H "Content-Type: image/png" \
  -H "Authorization: Bearer token" \
  --data-binary @test.png \
  https://your-server.com:5443/upload/test.png
```

**注意事项**：
- 文件上传需要大量存储空间
- 建议配置CDN加速
- 需要配置访问控制和安全策略

---

### 🟡 2.4 群聊功能（XEP-0045）

**功能说明**：多用户聊天室（MUC）

**服务器配置**：

```yaml
modules:
  mod_muc:
    ## MUC服务域名
    host: "conference.@HOST@"
    
    ## 房间配置
    access:
      - allow
    access_admin:
      - allow: admin
    access_create:
      - allow
    access_persistent:
      - allow
    access_mam:
      - allow
    
    ## 房间历史记录
    history_size: 20
    
    ## 默认房间配置
    default_room_options:
      mam: true
      persistent: true
      public: false
```

**XEP协议**：XEP-0045 (Multi-User Chat)

**数据库配置**（如果使用SQL存储房间信息）：

```yaml
mod_muc:
  db_type: sql
  # 需要创建MUC相关表
```

**验证方法**：
```bash
# 检查MUC服务是否运行
ejabberdctl status

# 测试创建房间（需要客户端支持）
# 客户端发送IQ创建房间请求
```

**注意事项**：
- MUC需要额外的存储空间
- 大量房间可能影响性能
- 建议配置房间数量限制

---

### 🟡 2.5 消息撤回（XEP-0424）

**功能说明**：撤回已发送的消息

**服务器配置**：

```yaml
# XEP-0424主要由客户端实现，服务器需要MAM支持
modules:
  mod_mam:
    # 必须启用MAM才能支持消息撤回
    default: always
```

**XEP协议**：XEP-0424 (Message Retraction)

**实现说明**：
- 客户端发送`<retract xmlns='urn:xmpp:message-retract:0' id='message-id'/>`
- 服务器转发撤回请求给所有接收方
- 接收方客户端更新消息状态为"已撤回"

**验证方法**：
- 发送消息后，发送撤回请求
- 接收方应收到撤回通知并更新UI

---

### 🟡 2.6 流管理（XEP-0198）

**功能说明**：断线重连和消息恢复

**服务器配置**：

```yaml
modules:
  mod_stream_mgmt:
    ## 启用流管理
    resume_timeout: 600  # 10分钟
```

**XEP协议**：XEP-0198 (Stream Management)

**实现说明**：
- 客户端连接时启用流管理
- 断线后可以恢复会话
- 可以恢复断线期间的消息和回执

**验证方法**：
- 客户端连接后，检查是否支持流管理
- 断线重连后，应能恢复未确认的消息

---

### 🟢 2.7 多设备登录

**功能说明**：同一账号多设备同时在线

**服务器配置**：

```yaml
# 多设备登录需要流管理支持
modules:
  mod_stream_mgmt:
    resume_timeout: 600
  
  ## 资源绑定配置（默认已支持）
  # 无需额外配置，ejabberd默认支持多资源
```

**实现说明**：
- ejabberd默认支持多资源（resource）
- 每个设备使用不同的resource连接
- 消息会广播到所有在线设备

**验证方法**：
- 同一账号在不同设备登录
- 发送消息应能收到所有设备

---

### 🟢 2.8 端到端加密（OMEMO）

**功能说明**：消息端到端加密

**服务器配置**：

```yaml
modules:
  mod_omemo:
    ## OMEMO配置
    # 需要额外的依赖和配置
```

**XEP协议**：XEP-0384 (OMEMO Encryption)

**实现说明**：
- OMEMO是Signal协议在XMPP上的实现
- 需要客户端和服务器都支持
- 配置较复杂，建议后期实现

**注意事项**：
- OMEMO需要额外的依赖库
- 配置和维护较复杂
- 建议在基础功能完善后再实现

---

## 3️⃣ 服务器性能优化建议

### 3.1 数据库优化

**推荐配置**：

```yaml
# 使用MySQL/PostgreSQL存储数据
sql_type: mysql
sql_server: "localhost"
sql_database: "ejabberd"
sql_username: "ejabberd"
sql_password: "password"

# 连接池配置
sql_pool_size: 10
sql_keepalive_interval: 1000
```

**索引优化**：
```sql
-- MAM消息表索引
CREATE INDEX idx_mam_message_username_timestamp 
  ON mam_message(username, timestamp);

-- 消息表索引
CREATE INDEX idx_messages_fromjid_tojid_timestamp 
  ON messages(from_jid, to_jid, timestamp);
```

---

### 3.2 内存和连接限制

**推荐配置**：

```yaml
## 最大连接数
max_fsm_queue: 10000

## 进程限制
max_stanza_size: 262144  # 256KB

## 超时设置
shaper:
  normal: 1000  # 正常用户：1000条/秒
  fast: 50000   # 快速用户：50000条/秒
```

---

### 3.3 日志和监控

**推荐配置**：

```yaml
## 日志级别
loglevel: info  # 或 warning, error

## 日志文件
log_rotate_size: 10485760  # 10MB
log_rotate_count: 10

## 监控
modules:
  mod_admin_extra:
    # 管理命令
```

**监控命令**：
```bash
# 查看在线用户数
ejabberdctl connected_users_number

# 查看服务器状态
ejabberdctl status

# 查看模块状态
ejabberdctl modules_installed
```

---

## 4️⃣ 安全检查清单

### 4.1 必需安全配置

- [ ] 启用TLS/SSL加密
- [ ] 配置防火墙规则
- [ ] 限制管理员访问
- [ ] 配置访问控制列表（ACL）
- [ ] 定期更新ejabberd版本

### 4.2 推荐安全配置

- [ ] 启用SASL SCRAM-SHA-1（替代PLAIN）
- [ ] 配置IP白名单
- [ ] 启用日志审计
- [ ] 配置DDoS防护
- [ ] 使用反向代理（Nginx）

---

## 5️⃣ 测试和验证

### 5.1 功能测试清单

**已实现功能**：
- [ ] WebSocket连接测试
- [ ] TLS/SSL连接测试
- [ ] 用户认证测试
- [ ] 消息收发测试
- [ ] 联系人管理测试
- [ ] Presence订阅测试
- [ ] MAM历史消息查询测试

**待实现功能**：
- [ ] 消息回执测试（XEP-0184）
- [ ] 已读回执测试（XEP-0333）
- [ ] 文件上传测试（XEP-0363）
- [ ] 群聊功能测试（XEP-0045）
- [ ] 消息撤回测试（XEP-0424）
- [ ] 流管理测试（XEP-0198）

### 5.2 性能测试

```bash
# 压力测试工具
# 使用XMPP压力测试工具（如Tsung）进行测试

# 测试指标：
# - 并发连接数
# - 消息吞吐量
# - 响应时间
# - 内存使用
# - CPU使用
```

---

## 6️⃣ 故障排查

### 6.1 常见问题

**问题1：WebSocket连接失败**
```bash
# 检查端口是否监听
sudo netstat -tlnp | grep 5280

# 检查防火墙
sudo firewall-cmd --list-ports

# 检查ejabberd日志
tail -f /var/log/ejabberd/ejabberd.log
```

**问题2：MAM查询无结果**
```bash
# 检查mod_mam是否启用
ejabberdctl modules_installed | grep mam

# 检查数据库连接
ejabberdctl status

# 检查MAM配置
grep -A 10 mod_mam /etc/ejabberd/ejabberd.yml
```

**问题3：文件上传失败**
```bash
# 检查mod_http_upload配置
grep -A 10 mod_http_upload /etc/ejabberd/ejabberd.yml

# 检查存储路径权限
ls -la /var/lib/ejabberd/upload

# 检查Nginx配置（如果使用）
sudo nginx -t
```

---

## 7️⃣ 参考资源

### 7.1 官方文档

- [ejabberd官方文档](https://docs.ejabberd.im/)
- [XMPP协议规范](https://xmpp.org/rfcs/)
- [XEP扩展协议](https://xmpp.org/extensions/)

### 7.2 相关XEP协议

- [XEP-0124: Bidirectional-streams Over Synchronous HTTP (BOSH)](https://xmpp.org/extensions/xep-0124.html)
- [XEP-0206: XMPP Over BOSH](https://xmpp.org/extensions/xep-0206.html)
- [XEP-0313: Message Archive Management](https://xmpp.org/extensions/xep-0313.html)
- [XEP-0184: Message Delivery Receipts](https://xmpp.org/extensions/xep-0184.html)
- [XEP-0333: Chat Markers](https://xmpp.org/extensions/xep-0333.html)
- [XEP-0363: HTTP File Upload](https://xmpp.org/extensions/xep-0363.html)
- [XEP-0045: Multi-User Chat](https://xmpp.org/extensions/xep-0045.html)
- [XEP-0424: Message Retraction](https://xmpp.org/extensions/xep-0424.html)
- [XEP-0198: Stream Management](https://xmpp.org/extensions/xep-0198.html)

---

## 8️⃣ 总结

### 当前服务器状态

**已配置**：
- ✅ WebSocket连接（5280端口）
- ✅ TLS/SSL加密（5443端口）
- ✅ SASL PLAIN认证
- ✅ Roster联系人管理
- ✅ Presence订阅

**需要确认**：
- ⚠️ MAM模块是否启用
- ⚠️ MAM数据库配置是否正确

**待配置**：
- ❌ 消息回执支持（XEP-0184）
- ❌ 文件上传服务（XEP-0363）
- ❌ 群聊功能（XEP-0045）
- ❌ 流管理（XEP-0198）

### 优先级建议

1. **P0（必需）**：确认MAM模块配置
2. **P1（重要）**：配置文件上传服务
3. **P2（推荐）**：配置群聊功能
4. **P3（可选）**：配置流管理和消息回执

---

**最后更新**：2025-01-23  
**维护者**：开发团队

