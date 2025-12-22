# IM功能清单与服务器模块检查

> **文档目的**：列出当前IM功能实现情况和需要检查的服务器模块  
> **适用对象**：开发团队、服务器管理员  
> **最后更新**：2025-11-11

---

## 📋 当前IM功能实现清单

### ✅ 已实现功能（21项）

#### 1. 连接与认证（9项）
- ✅ XMPP WebSocket连接（Native + Web）
- ✅ TLS/SSL支持
- ✅ SASL PLAIN认证
- ✅ 连接状态管理
- ✅ 自动重连（指数退避策略，最大10次）
- ✅ 手动重连（forceReconnect）
- ✅ Debug断连按钮
- ✅ 连接UI简化
- ✅ Web端自签名证书支持

#### 2. 联系人管理（7项）
- ✅ 添加联系人
- ✅ 删除联系人
- ✅ Roster获取
- ✅ 联系人分组支持
- ✅ 联系人备注支持
- ✅ 联系人头像显示
- ✅ 联系人搜索

#### 3. 消息收发（7项）
- ✅ 文本消息发送
- ✅ 消息状态管理（5种状态）
- ✅ 消息ID生成（UUID）
- ✅ 消息时间戳
- ✅ 消息类型支持
- ✅ 消息自动持久化
- ✅ 乐观更新

#### 4. 历史消息（5项）
- ✅ MAM查询（XEP-0313）
- ✅ RSM分页支持
- ✅ 本地缓存
- ✅ 增量同步
- ✅ 消息搜索

#### 5. 好友请求（5项）
- ✅ 订阅请求接收
- ✅ 同意订阅
- ✅ 拒绝订阅
- ✅ 自动添加到roster
- ✅ 好友请求UI

#### 6. UI功能（12项）
- ✅ 聊天列表
- ✅ 聊天详情
- ✅ 消息操作（复制、删除、重试、转发、多选）
- ✅ 输入增强（表情、文件选择、@提及）
- ✅ 搜索功能
- ✅ 未读管理
- ✅ 时间显示
- ✅ 联系人详情
- ✅ 消息转发（单条和多条）
- ✅ 多选消息
- ✅ 群聊管理UI框架
- ✅ 设备管理UI

#### 7. 数据层（4项）
- ✅ Drift数据库
- ✅ Messages表
- ✅ Contacts表
- ✅ Conversations表

---

## 🔍 服务器模块检查清单

### ✅ 必需模块（已实现功能依赖）

#### 1. WebSocket连接模块
**模块名称**：`mod_websocket` / `ejabberd_http_ws`

**检查命令**：
```bash
# 检查模块是否启用
ejabberdctl modules_installed | grep websocket

# 检查端口是否监听
sudo netstat -tlnp | grep 5280
sudo ss -tlnp | grep 5280

# 检查配置文件
grep -A 10 "ejabberd_http_ws" /etc/ejabberd/ejabberd.yml
```

**配置要求**：
```yaml
listen:
  -
    port: 5280
    module: ejabberd_http
    request_handlers:
      /ws: ejabberd_http_ws
```

**状态**：✅ 已配置（5280端口）

---

#### 2. TLS/SSL加密支持
**模块名称**：内置支持

**检查命令**：
```bash
# 检查TLS端口
sudo netstat -tlnp | grep 5443
sudo ss -tlnp | grep 5443

# 检查证书配置
grep -A 5 "certfiles" /etc/ejabberd/ejabberd.yml
```

**配置要求**：
```yaml
listen:
  -
    port: 5443
    module: ejabberd_http
    tls: true
    request_handlers:
      /ws: ejabberd_http_ws
```

**状态**：✅ 已配置（5443端口）

---

#### 3. SASL PLAIN认证
**模块名称**：内置支持

**检查命令**：
```bash
# 检查认证方法
grep "auth_method" /etc/ejabberd/ejabberd.yml

# 测试用户认证
ejabberdctl check_password test1 114.55.60.47 test1password
```

**配置要求**：
```yaml
auth_method: internal  # 或 ldap, sql, external
```

**状态**：✅ 已配置

---

#### 4. Roster（联系人管理）
**模块名称**：`mod_roster`（默认启用）

**检查命令**：
```bash
# 检查模块
ejabberdctl modules_installed | grep roster

# 检查配置
grep -A 5 "mod_roster" /etc/ejabberd/ejabberd.yml
```

**配置要求**：
```yaml
modules:
  mod_roster:
    versioning: true  # 推荐启用版本控制
```

**状态**：✅ 默认启用

---

#### 5. Presence订阅
**模块名称**：`mod_presence`（默认启用）

**检查命令**：
```bash
# 检查模块
ejabberdctl modules_installed | grep presence

# 检查配置
grep -A 5 "mod_presence" /etc/ejabberd/ejabberd.yml
```

**配置要求**：
```yaml
modules:
  mod_presence:
    # 默认已启用，无需额外配置
```

**状态**：✅ 默认启用

---

#### 6. MAM（消息归档管理）⚠️ **需要确认**
**模块名称**：`mod_mam`

**检查命令**：
```bash
# 检查模块是否启用
ejabberdctl modules_installed | grep mam

# 检查配置
grep -A 10 "mod_mam" /etc/ejabberd/ejabberd.yml

# 检查数据库连接（如果使用SQL）
ejabberdctl status | grep -i database
```

**配置要求**：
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

**数据库配置**（如果使用SQL）：
```yaml
sql_type: mysql  # 或 pgsql, sqlite
sql_server: "localhost"
sql_database: "ejabberd"
sql_username: "ejabberd"
sql_password: "password"
```

**状态**：⚠️ **需要确认** - 这是历史消息功能的关键模块

**验证方法**：
```bash
# 使用客户端测试MAM查询
# 或运行测试：flutter test test/features/im/im_integration_test.dart --name "测试9"
```

---

### 🟡 推荐模块（待实现功能依赖）

#### 7. 离线消息存储
**模块名称**：`mod_offline`

**检查命令**：
```bash
ejabberdctl modules_installed | grep offline
grep -A 5 "mod_offline" /etc/ejabberd/ejabberd.yml
```

**用途**：消息送达回执（XEP-0184）需要离线消息支持

**状态**：❌ 未配置（待实现功能）

---

#### 8. HTTP文件上传
**模块名称**：`mod_http_upload`

**检查命令**：
```bash
ejabberdctl modules_installed | grep http_upload
grep -A 10 "mod_http_upload" /etc/ejabberd/ejabberd.yml
```

**用途**：图片、文件、语音消息上传

**配置要求**：
```yaml
modules:
  mod_http_upload:
    put_url: https://@HOST@:5443/upload
    docroot: /var/lib/ejabberd/upload
    max_size: 10485760  # 10MB
```

**状态**：❌ 未配置（待实现功能）

---

#### 9. 多用户聊天（MUC）
**模块名称**：`mod_muc`

**检查命令**：
```bash
ejabberdctl modules_installed | grep muc
grep -A 10 "mod_muc" /etc/ejabberd/ejabberd.yml
```

**用途**：群聊功能

**配置要求**：
```yaml
modules:
  mod_muc:
    host: "conference.@HOST@"
    access: muc
    access_create: muc_create
    access_persistent: muc_create
    access_admin: muc_admin
```

**状态**：❌ 未配置（待实现功能）

---

#### 10. 流管理
**模块名称**：`mod_stream_mgmt`

**检查命令**：
```bash
ejabberdctl modules_installed | grep stream_mgmt
grep -A 5 "mod_stream_mgmt" /etc/ejabberd/ejabberd.yml
```

**用途**：XEP-0198，恢复断线期间的消息

**状态**：❌ 未配置（待实现功能）

---

### 🟢 可选模块（高级功能）

#### 11. OMEMO加密
**模块名称**：`mod_omemo`

**检查命令**：
```bash
ejabberdctl modules_installed | grep omemo
```

**用途**：端到端加密（XEP-0384）

**状态**：❌ 未配置（可选功能）

---

## 📊 功能与模块对应表

| 功能 | XEP协议 | ejabberd模块 | 必需性 | 状态 | 检查命令 |
|------|---------|--------------|--------|------|----------|
| **已实现功能** |
| WebSocket连接 | XEP-0124, XEP-0206 | `mod_websocket` | ✅ 必需 | ✅ 已配置 | `ejabberdctl modules_installed \| grep websocket` |
| TLS/SSL加密 | RFC 6120 | 内置支持 | ✅ 必需 | ✅ 已配置 | `netstat -tlnp \| grep 5443` |
| SASL PLAIN认证 | RFC 6120 | 内置支持 | ✅ 必需 | ✅ 已配置 | `grep auth_method ejabberd.yml` |
| 联系人管理 | XEP-0163 (Roster) | `mod_roster` | ✅ 必需 | ✅ 已配置 | `ejabberdctl modules_installed \| grep roster` |
| Presence订阅 | RFC 6121 | `mod_presence` | ✅ 必需 | ✅ 已配置 | `ejabberdctl modules_installed \| grep presence` |
| 历史消息 | XEP-0313 (MAM) | `mod_mam` | ✅ 必需 | ⚠️ **需确认** | `ejabberdctl modules_installed \| grep mam` |
| **待实现功能** |
| 消息送达回执 | XEP-0184 | `mod_offline` | 🟡 推荐 | ❌ 未配置 | `ejabberdctl modules_installed \| grep offline` |
| 消息已读回执 | XEP-0333 | 客户端实现 | 🟡 推荐 | ❌ 未配置 | - |
| 文件上传 | XEP-0363 | `mod_http_upload` | 🟡 推荐 | ❌ 未配置 | `ejabberdctl modules_installed \| grep http_upload` |
| 群聊功能 | XEP-0045 (MUC) | `mod_muc` | 🟡 推荐 | ❌ 未配置 | `ejabberdctl modules_installed \| grep muc` |
| 消息撤回 | XEP-0424 | `mod_mam` + 客户端 | 🟡 推荐 | ❌ 未配置 | - |
| 流管理 | XEP-0198 | `mod_stream_mgmt` | 🟡 推荐 | ❌ 未配置 | `ejabberdctl modules_installed \| grep stream_mgmt` |
| 端到端加密 | XEP-0384 (OMEMO) | `mod_omemo` | 🟢 可选 | ❌ 未配置 | `ejabberdctl modules_installed \| grep omemo` |

---

## 🔧 快速检查脚本

### 一键检查所有模块

```bash
#!/bin/bash
# IM服务器模块检查脚本

echo "=== IM服务器模块检查 ==="
echo ""

echo "✅ 必需模块检查："
echo "1. WebSocket模块："
ejabberdctl modules_installed | grep -i websocket || echo "  ❌ 未找到"
echo ""

echo "2. Roster模块："
ejabberdctl modules_installed | grep -i roster || echo "  ❌ 未找到"
echo ""

echo "3. Presence模块："
ejabberdctl modules_installed | grep -i presence || echo "  ❌ 未找到"
echo ""

echo "4. MAM模块（历史消息）："
ejabberdctl modules_installed | grep -i mam || echo "  ⚠️  未找到 - 历史消息功能需要此模块"
echo ""

echo "🟡 推荐模块检查："
echo "5. 离线消息模块："
ejabberdctl modules_installed | grep -i offline || echo "  ❌ 未找到"
echo ""

echo "6. HTTP上传模块："
ejabberdctl modules_installed | grep -i http_upload || echo "  ❌ 未找到"
echo ""

echo "7. MUC模块（群聊）："
ejabberdctl modules_installed | grep -i muc || echo "  ❌ 未找到"
echo ""

echo "8. 流管理模块："
ejabberdctl modules_installed | grep -i stream_mgmt || echo "  ❌ 未找到"
echo ""

echo "=== 端口检查 ==="
echo "WebSocket端口 (5280):"
sudo netstat -tlnp | grep 5280 || echo "  ❌ 未监听"
echo ""

echo "WSS端口 (5443):"
sudo netstat -tlnp | grep 5443 || echo "  ❌ 未监听"
echo ""

echo "=== 检查完成 ==="
```

### 保存为脚本文件

```bash
# 保存脚本
cat > check_im_modules.sh << 'EOF'
# [上面的脚本内容]
EOF

# 添加执行权限
chmod +x check_im_modules.sh

# 运行脚本
./check_im_modules.sh
```

---

## ⚠️ 重点检查项

### 1. MAM模块（历史消息）⚠️ **最重要**

**为什么重要**：
- 历史消息功能依赖此模块
- 如果未启用，无法从服务器拉取历史消息
- 用户登录时同步历史消息功能会失败

**检查步骤**：
1. 运行检查命令：`ejabberdctl modules_installed | grep mam`
2. 检查配置：`grep -A 10 "mod_mam" /etc/ejabberd/ejabberd.yml`
3. 运行测试：`flutter test test/features/im/im_integration_test.dart --name "测试9"`

**如果未启用**：
- 需要配置 `mod_mam` 模块
- 配置数据库归档（推荐）或使用Mnesia
- 重启ejabberd服务

---

## 📝 检查清单

### 必需模块（6项）
- [ ] WebSocket模块（`mod_websocket`）
- [ ] TLS/SSL支持
- [ ] SASL PLAIN认证
- [ ] Roster模块（`mod_roster`）
- [ ] Presence模块（`mod_presence`）
- [ ] **MAM模块（`mod_mam`）⚠️ 需要确认**

### 推荐模块（5项）
- [ ] 离线消息模块（`mod_offline`）
- [ ] HTTP上传模块（`mod_http_upload`）
- [ ] MUC模块（`mod_muc`）
- [ ] 流管理模块（`mod_stream_mgmt`）
- [ ] 消息撤回支持（依赖MAM）

### 可选模块（1项）
- [ ] OMEMO加密模块（`mod_omemo`）

---

## 🔗 相关文档

- [ejabberd服务器配置要求](./ejabberd_server_requirements.md) - 详细配置说明
- [已完成功能清单](./status/COMPLETED_FEATURES.md) - 功能实现详情
- [功能对比清单](./status/IM_FEATURE_BENCHMARK.md) - 行业标准对比

---

**最后更新**: 2025-11-11  
**维护者**: 项目团队

