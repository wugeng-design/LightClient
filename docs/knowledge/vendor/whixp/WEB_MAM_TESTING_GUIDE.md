# Web端MAM功能测试指南

**日期**: 2025-11-13
**状态**: 准备测试
**修复版本**: Web端MAM 2.0

## 🎯 测试目的

验证Web端MAM修复后能否正常查询历史消息，包括：
- 正确的MAM 2.0查询格式
- Message handler正确接收消息
- 支持各种过滤条件
- 正确处理OMEMO加密消息

## 📋 测试前准备

### 1. 确认修复已应用

修复涉及的文件：
- ✅ `lib/features/im/data/datasources/xmpp_datasource_web.dart`
  - 修复MAM查询XML格式（1486-1530行）
  - 重写消息接收逻辑（1541-1660行）
  - 新增辅助方法（1672-1765行）
- ✅ 添加`deleteHandler`方法定义（93-115行）

### 2. 编译检查

```bash
cd arise_edx
flutter analyze lib/features/im/data/datasources/xmpp_datasource_web.dart
# 应该只有warning，没有error
```

### 3. 服务器准备

确保XMPP服务器：
- ✅ ejabberd 25.10已运行
- ✅ mod_mam模块已启用
- ✅ WebSocket端点可用（ws://114.55.60.47:5280/ws）
- ✅ 测试账号可用：
  - test1@114.55.60.47 / test1password
  - test2@114.55.60.47 / test2password
- ✅ 两个账号之间有历史消息

## 🚀 测试步骤

### 步骤1: 启动Web应用

```bash
cd arise_edx
flutter run -d chrome --web-renderer html
```

**说明**：使用html renderer以获得更好的Strophe.js兼容性。

### 步骤2: 打开浏览器开发者工具

1. 按 `F12` 或右键 → "检查"
2. 切换到 **Console** 标签
3. 准备查看日志输出

### 步骤3: 登录测试

1. 使用test1账号登录：
   - Server: `114.55.60.47`
   - Port: `5280`
   - Username: `test1`
   - Password: `test1password`
   - 勾选 **WebSocket** 选项

2. 观察Console日志，应该看到：
   ```
   🔌 [Web] 开始连接XMPP
   ✅ Strophe.js初始化检查通过
   ✅ Web端XMPP连接成功
   ```

### 步骤4: 测试历史消息查询

#### 测试4.1: 查询所有历史消息

1. 找到"历史消息"或"对话历史"功能
2. 不指定特定JID，查询所有消息

**预期结果**：
```
📜 [Web] 开始从服务器获取历史消息 (MAM查询)
   withJid: null
   limit: 50
✅ [Web] 已添加MAM message handler
📨 [Web] 收到MAM查询IQ响应（查询已被服务器接受）
⏳ [Web] 等待通过message stanza接收历史消息...
✅ [Web] 解析MAM历史消息 #1: ...
✅ [Web] 解析MAM历史消息 #2: ...
...
✅ [Web] 收到fin标记：complete=true，总消息数=XX
✅ [Web] MAM查询完成
```

#### 测试4.2: 查询指定对话历史

1. 打开与test2的对话
2. 加载历史消息

**预期结果**：
```
📜 [Web] 开始从服务器获取历史消息 (MAM查询)
   withJid: test2@114.55.60.47
   limit: 50
✅ [Web] 已添加MAM message handler
📨 [Web] 收到MAM查询IQ响应（查询已被服务器接受）
✅ [Web] 解析MAM历史消息 #1: test2@... -> ...
✅ [Web] 解析MAM历史消息 #2: test1@... -> ...
...
✅ [Web] MAM查询完成
   总消息数: XX
```

#### 测试4.3: 分页查询

1. 滚动到消息列表顶部
2. 触发"加载更多"功能

**预期结果**：
- 每次查询返回正确数量的消息（默认50条）
- 消息按时间排序（最新的在前）
- 没有重复消息

### 步骤5: 验证消息内容

检查返回的消息是否正确：

#### ✅ 普通文本消息
- from/to JID正确
- body内容正确
- timestamp准确
- isSentByMe标记正确

#### ✅ OMEMO加密消息
- 显示为空body或提示信息
- 不会导致查询失败
- 正确计入消息数量

#### ✅ Emoji消息
- emoji正确显示（😀、👍等）
- 不会乱码

## 🔍 故障排查

### 问题1: 连接失败

**症状**：
```
❌ Web端XMPP连接错误
❌ WebSocket连接错误（Strophe.Status.ERROR）
```

**检查**：
1. WebSocket URL是否正确：`ws://114.55.60.47:5280/ws`
2. 服务器是否运行：`telnet 114.55.60.47 5280`
3. 浏览器Console → Network → WS查看WebSocket连接详情

### 问题2: MAM查询失败

**症状**：
```
❌ [Web] MAM查询失败
```

**检查**：
1. 服务器mod_mam是否启用
2. 账号是否有MAM权限
3. Console查看具体错误信息

### 问题3: 收不到消息

**症状**：
```
⏳ [Web] 等待通过message stanza接收历史消息...
（一直等待，没有消息）
```

**检查**：
1. 确认两个账号之间有历史消息
2. Console → Network → WS查看是否收到message stanza
3. 检查message handler是否正常添加

### 问题4: 消息数量为0

**症状**：
```
✅ [Web] MAM查询完成
   总消息数: 0
```

**可能原因**：
1. 服务器MAM存储为空
2. withJid过滤条件不匹配
3. before时间范围错误

**解决方案**：
- 先用test2发送几条消息给test1
- 不指定withJid查询所有消息
- 不指定before时间

## 📊 测试检查清单

### 基本功能
- [ ] Web端连接成功
- [ ] 能够发送消息
- [ ] 能够接收消息

### MAM功能
- [ ] 查询所有历史消息（不指定withJid）
- [ ] 查询指定对话历史（指定withJid）
- [ ] 分页加载（limit参数生效）
- [ ] 时间过滤（before参数生效）
- [ ] 消息按时间排序
- [ ] 消息内容正确
- [ ] isSentByMe标记正确
- [ ] 支持OMEMO加密消息
- [ ] 支持emoji消息

### 性能测试
- [ ] 查询50条消息耗时 < 2秒
- [ ] 查询100条消息耗时 < 5秒
- [ ] 内存使用正常（无泄漏）
- [ ] Handler正确清理（无累积）

### 边界情况
- [ ] 没有历史消息时返回空列表
- [ ] withJid不存在时返回空列表
- [ ] 网络中断时正确处理
- [ ] 查询超时时正确处理

## 📝 测试报告模板

### 测试环境
- 浏览器: __________
- 操作系统: __________
- Flutter版本: 3.35.4
- 服务器: ejabberd 25.10

### 测试结果

| 测试项 | 结果 | 备注 |
|--------|------|------|
| Web端连接 | ✅ / ❌ | |
| 查询所有消息 | ✅ / ❌ | 消息数: ___ |
| 查询指定对话 | ✅ / ❌ | 消息数: ___ |
| 分页查询 | ✅ / ❌ | |
| OMEMO消息 | ✅ / ❌ | |
| Emoji消息 | ✅ / ❌ | |
| 消息排序 | ✅ / ❌ | |
| isSentByMe | ✅ / ❌ | |

### 发现的问题

1. ___________________________
2. ___________________________
3. ___________________________

### 总体评价

- [ ] 完全正常，可以发布
- [ ] 基本正常，有小问题需修复
- [ ] 存在严重问题，需要继续修复

## 🔗 相关文档

- [WEB_MAM_FIX.md](./WEB_MAM_FIX.md) - Web端MAM修复说明
- [MAM_QUERY_FIX.md](./MAM_QUERY_FIX.md) - Native端MAM修复说明
- [XEP-0313](https://xmpp.org/extensions/xep-0313.html) - MAM规范

## 💡 测试技巧

### 查看详细日志

在`main.dart`中设置日志级别：
```dart
Logger.setLevel(LogLevel.debug);
```

### 使用浏览器开发者工具

1. **Console**: 查看日志输出
2. **Network → WS**: 查看WebSocket通信
3. **Performance**: 分析性能
4. **Memory**: 检测内存泄漏

### 对比测试工具

使用standalone测试工具验证：
```bash
open tools/xmpp_diagnostics/test_mam_web_debug.html
```

对比Flutter Web应用和测试工具的行为，确保一致。

---

**创建日期**: 2025-11-13
**测试状态**: 待测试
**下次更新**: 测试完成后
