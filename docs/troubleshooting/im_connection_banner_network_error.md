# IM Connection Banner 显示"网络连接异常"问题诊断

> 为什么 im_connection_banner 显示"网络连接异常，点击重试"

**问题**: ImConnectionBanner 在会话列表顶部显示红色错误横幅
**文件**: `lib/features/im_v2/presentation/widgets/business/im_connection_banner.dart`

---

## 📊 显示逻辑分析

### 触发条件

ImConnectionBanner 显示"网络连接异常"的条件：

```dart
// im_connection_banner.dart:504-562
if (connectionState.hasError && !_shouldShowError) {
  // 防抖期间（2秒内）显示"连接恢复中..."
  return "连接恢复中..." with CircularProgressIndicator;
}

if (connectionState.hasError && _shouldShowError) {
  // 错误持续超过2秒后显示
  return "网络连接异常，点击重试" with error styling;
}
```

**关键判断**:
```dart
// connection_provider.dart:85
bool get hasError => status == ConnectionState.error;
```

**防抖机制**:
- 错误状态需要持续 **2 秒**才显示红色横幅
- 防止短暂网络波动导致横幅闪烁
- 防抖期间显示"连接恢复中..."（黄色）

---

## 🔍 错误状态来源

### ConnectionState.error 的所有触发点

| 位置 | 触发条件 | 代码行 |
|------|---------|--------|
| **连接超时** | 连接建立超过30秒 | xmpp_connection.dart:417 |
| **连接失败** | Socket/WebSocket连接异常 | xmpp_connection.dart:428 |
| **SASL认证失败** | 用户名/密码/Token错误 | xmpp_connection.dart:762 |
| **TLS握手失败** | 证书验证失败 | xmpp_connection.dart:798 |
| **Stream错误** | XMPP流异常 | xmpp_connection.dart:851 |

---

## 🛠️ 诊断步骤

### Step 1: 检查日志

在应用日志中搜索以下关键词：

```bash
# 查看连接状态变化
grep "ConnectionStateChanged" logs/

# 查看错误信息
grep "error\|Error\|ERROR" logs/ | grep -i "xmpp\|connection"

# 查看认证失败
grep "SASL\|auth\|认证" logs/
```

**关键日志模式**:
```
❌ ConnectionStateChanged(state: error, error: ...)
❌ SASL authentication failed: ...
❌ 连接超时
❌ TLS handshake failed
```

### Step 2: 检查网络连接

```bash
# 检查 XMPP 服务器可达性
ping xmpp.example.com

# 检查 WebSocket 端口（通常是5280或5443）
telnet xmpp.example.com 5280

# 检查 TLS 证书（生产环境）
openssl s_client -connect xmpp.example.com:5223 -showcerts
```

### Step 3: 检查配置

**文件**: `lib/core/config/dist_config.dart` 或 `lib/features/im_v2/core/im_config.dart`

```dart
// 检查 XMPP 服务器配置
final xmppDomain = DistConfig.xmppDomain;  // 例如: "im.example.com"
final xmppHost = ImConfig.xmppHost;        // 例如: "xmpp.example.com"
final xmppPort = ImConfig.xmppPort;        // 例如: 5280

// 检查是否允许自签名证书（测试环境）
final allowSelfSigned = ImConfig.allowSelfSignedCert;  // 应为 true
```

**常见配置问题**:
- ❌ xmppDomain 与服务器不匹配
- ❌ xmppHost DNS 无法解析
- ❌ xmppPort 被防火墙阻止
- ❌ 测试环境使用自签名证书但 allowSelfSignedCert = false

### Step 4: 检查认证凭据

**文件**: `lib/features/im_v2/presentation/providers/im_module_provider.dart:187-191`

```dart
// 检查密码是否存储
final secureStorage = ref.read(secureStorageServiceProvider);
final password = await secureStorage.read(AuthRepositoryImpl.imAuthPasswordKey);

if (password == null || password.isEmpty) {
  // ❌ 密码未存储，无法连接
}
```

**密码存储位置**:
- Key: `AuthRepositoryImpl.imAuthPasswordKey` (通常是 `"im_password"`)
- Storage: FlutterSecureStorage

**检查方法**:
```dart
// 在 Debug 模式添加日志
imLog('存储的 IM 密码长度: ${password?.length ?? 0}', tag: 'Auth');
```

---

## 🐛 常见问题及解决方案

### 问题 1: 测试服务器自签名证书被拒绝

**症状**:
```
ConnectionStateChanged(state: error, error: TLS handshake failed)
```

**原因**: 测试服务器使用自签名证书，但客户端未配置信任

**解决方案**:

1. **临时方案（仅测试环境）**:
   ```dart
   // lib/features/im_v2/core/im_config.dart:293
   static bool allowSelfSignedCert = true;  // ✅ 改为 true
   ```

2. **长期方案**:
   - 为测试服务器配置受信任的证书（Let's Encrypt）
   - 或在客户端添加测试证书到信任列表

**验证**:
```bash
# 检查服务器证书
openssl s_client -connect xmpp.example.com:5223 -showcerts
```

---

### 问题 2: IM 密码未存储

**症状**:
```
ImModuleManager: 无存储密码，无法连接 IM
```

**原因**:
- Auth 登录成功但未保存 IM 密码到 SecureStorage
- SecureStorage 初始化失败

**解决方案**:

1. **检查 Auth 登录时是否保存密码**:
   ```dart
   // lib/features/auth/data/repositories/auth_repository_impl.dart
   await _secureStorage.write(
     key: imAuthPasswordKey,
     value: password,  // ✅ 确保保存
   );
   ```

2. **手动重新登录**:
   - 登出应用
   - 重新登录（触发密码保存）

**验证**:
```dart
// 添加调试日志
final password = await secureStorage.read(key: 'im_password');
imLog('IM 密码已存储: ${password != null}', tag: 'Debug');
```

---

### 问题 3: XMPP 服务器不可达

**症状**:
```
ConnectionStateChanged(state: error, error: 连接超时)
```

**原因**:
- XMPP 服务器宕机
- 网络防火墙阻止连接
- DNS 解析失败

**解决方案**:

1. **检查服务器状态**:
   ```bash
   # Ping 服务器
   ping xmpp.example.com

   # Telnet 检查端口
   telnet xmpp.example.com 5280
   ```

2. **检查防火墙规则**:
   - 确保端口 5280（WebSocket）或 5223（TLS）开放
   - 如果使用 VPN，检查 VPN 是否允许连接

3. **检查 DNS**:
   ```bash
   nslookup xmpp.example.com
   ```

**临时解决方案**:
```dart
// 使用 IP 地址替代域名（仅测试）
final xmppHost = '192.168.1.100';  // 直接 IP
```

---

### 问题 4: Token 过期或无效

**症状**:
```
ImTokenExpiredEvent(reason: not-authorized)
ConnectionStateChanged(state: error, error: SASL authentication failed)
```

**原因**:
- IM Token（JWT）已过期
- Token 签名验证失败
- 用户账号被禁用

**解决方案**:

1. **Phase R27 自动刷新机制**:
   ```dart
   // ImTokenRefreshHandler 会自动处理
   // 监听 ImTokenExpiredEvent → 调用 getImToken() → 重新连接
   ```

2. **手动触发刷新**:
   - 登出后重新登录
   - 或点击"网络连接异常"横幅触发重连

3. **检查服务器配置**:
   - 确认服务器支持 IM Token 刷新接口
   - 检查 Token 有效期配置

**验证**:
```bash
# 查看日志中的 Token 刷新过程
grep "ImTokenExpiredEvent\|Token refresh" logs/
```

---

### 问题 5: 用户信息不完整

**症状**:
```
ImModuleManager: Auth 登录成功但用户信息不完整，跳过 IM 初始化
```

**原因**:
- Auth 登录返回的 user.bareJid 为 null
- user.id 为 null

**解决方案**:

1. **检查 Auth API 响应**:
   ```dart
   // lib/features/auth/data/repositories/auth_repository_impl.dart
   // 确保登录响应包含 bareJid
   {
     "id": 123,
     "bareJid": "user@im.example.com",  // ✅ 必须有
     "nickname": "张三"
   }
   ```

2. **后端修复**:
   - 确保登录接口返回 `bareJid` 字段
   - 格式: `username@domain`

**临时解决方案**:
```dart
// lib/features/auth/domain/entities/user.dart
// 添加 bareJid 生成逻辑（如果后端暂时无法修复）
String get bareJid => _bareJid ?? 'user$id@${DistConfig.xmppDomain}';
```

---

### 问题 6: 连接防抖导致误判

**症状**:
- 短暂网络波动后显示错误横幅
- 实际已重连成功

**原因**:
- 防抖定时器未正确取消
- 状态更新延迟

**解决方案**:

1. **检查防抖逻辑**:
   ```dart
   // im_connection_banner.dart:136-159
   void _handleErrorDebounce(ImConnectionState connectionState) {
     if (connectionState.hasError) {
       // 启动 2 秒防抖
     } else {
       // ✅ 取消防抖，立即隐藏错误
       _errorDebounceTimer?.cancel();
       _shouldShowError = false;
     }
   }
   ```

2. **验证状态流**:
   ```
   error (启动防抖) → connecting (取消防抖) → connected (隐藏横幅)
   ```

**如果仍有问题**:
```dart
// 减少防抖时间（调试用）
static const _errorDebounceDelay = Duration(seconds: 1);  // 从 2 秒改为 1 秒
```

---

## 🧪 调试技巧

### 1. 启用详细日志

```dart
// lib/features/im_v2/core/im_logger.dart
// 确保 DEBUG 级别日志开启
void imLog(String message, {String tag = 'IM'}) {
  logger.debug('[$tag] $message');  // ✅ 改为 debug 查看所有日志
}
```

### 2. 使用 Debug 横幅手动连接

**步骤**:
1. 确保在 Debug 模式 (`DistConfig.shouldShowDebugFeatures = true`)
2. 在 ImConnectionBanner 会看到登录表单
3. 输入用户 ID 和密码手动连接
4. 观察详细错误信息

### 3. 检查 EventBus 事件流

```dart
// 添加监听所有连接事件
_eventBus.on<ConnectionStateChanged>().listen((event) {
  print('🔄 状态变化: ${event.state}, 错误: ${event.errorMessage}');
});
```

### 4. 使用 Flutter DevTools

- **Network**: 查看 WebSocket 连接状态
- **Logging**: 查看实时日志输出
- **Performance**: 检查是否有性能问题导致连接异常

---

## 📋 检查清单

使用此清单逐项排查：

- [ ] **日志检查**: 搜索 "error" 关键词，找到具体错误信息
- [ ] **网络连接**: Ping 和 Telnet 验证服务器可达性
- [ ] **配置验证**: 检查 xmppDomain, xmppHost, xmppPort
- [ ] **证书信任**: 测试环境 allowSelfSignedCert = true
- [ ] **密码存储**: 确认 SecureStorage 有密码
- [ ] **用户信息**: 确认 Auth 返回 bareJid
- [ ] **Token 刷新**: 检查 ImTokenExpiredEvent 是否正常处理
- [ ] **防火墙**: 确认端口未被阻止

---

## 🎯 快速解决流程

### 最常见情况（90%）

```
问题: 网络连接异常
  ↓
1. 检查日志中的错误信息
  ↓
2. 如果是 "TLS handshake failed"
   → 设置 allowSelfSignedCert = true
  ↓
3. 如果是 "无存储密码"
   → 重新登录应用
  ↓
4. 如果是 "连接超时"
   → 检查网络连接和服务器状态
  ↓
5. 如果是 "SASL authentication failed"
   → 检查密码或 Token
  ↓
✅ 解决！
```

---

## 📞 仍未解决？

如果按照上述步骤仍无法解决，请收集以下信息：

1. **完整日志**:
   ```bash
   # 导出日志
   grep -A 10 -B 10 "ConnectionStateChanged.*error" logs/ > connection_error.log
   ```

2. **配置信息**:
   ```dart
   xmppDomain: ...
   xmppHost: ...
   xmppPort: ...
   allowSelfSignedCert: ...
   ```

3. **网络测试结果**:
   ```bash
   ping xmpp.example.com
   telnet xmpp.example.com 5280
   ```

4. **重现步骤**:
   - 何时开始出现问题
   - 是否能稳定复现
   - 是否在特定网络环境下出现

---

**最后更新**: 2026-01-08
**相关文件**:
- `im_connection_banner.dart`
- `connection_provider.dart`
- `xmpp_connection.dart`
- `im_module_provider.dart`
