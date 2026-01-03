# IM 连接基准测试记录

> 最后更新: 2025-01-03

## 测试工具

```bash
# Staging (使用密码认证)
dart run tool/whixp/e2e_connection_benchmark.dart --env=staging

# Prod (使用 IM Token)
dart run tool/whixp/e2e_connection_benchmark.dart --env=prod

# 参数说明
--env=dev|staging|prod     # 环境选择
--iterations=N             # 迭代次数 (默认 3)
--use-password-as-token    # 强制使用密码认证
--use-im-token             # 强制使用 IM Token
```

---

## 测试记录

### 2025-01-03: 国内访问海外服务器

**测试条件**:
- 位置: 中国大陆
- 目标: 海外服务器 (prod: lightim.walkinlight.ai)

#### TCP/XMPP 方式 (端口 6222)

| 环境 | 协议 | 结果 | 耗时 |
|------|------|------|------|
| Staging (114.55.60.47:6222) | TCP+TLS | ✅ 成功 | ~6.3s |
| Prod (lightim.walkinlight.ai:6222) | TCP+TLS | ❌ 超时 | 30s+ |

**Prod 失败原因**: 国内 → 海外 TCP 6222 端口被墙/不稳定

```
TimeoutException after 0:00:30.000000: Future not completed
总计: 33333ms  失败
```

#### WSS 方式 (端口 443)

| 环境 | 协议 | 结果 | 耗时 |
|------|------|------|------|
| Prod (wss://light.walkinlight.ai/im/ws) | WSS | ✅ 成功 | ~4s |

**结论**: 国内用户访问海外 prod 必须使用 WSS 协议

---

### 2025-01-03: 同网络环境测试 (海外 → 海外)

**测试条件**:
- 位置: 海外 (或代理)
- 两个环境 TCP 直连

| 环境 | 业务登录 | IM Token | XMPP 连接 | 总计 |
|------|---------|----------|-----------|------|
| **Staging** | 1406ms | 0ms (跳过) | 4867ms | **6273ms** |
| **Prod** | 1484ms | 1680ms | 5138ms | **8302ms** |

**账号信息**:
- Staging: `user2@114.55.60.47` (密码: 999999)
- Prod: `user8@lightim.walkinlight.ai` (IM Token)

---

## 环境配置

| 环境 | API | XMPP Host | TCP | WSS |
|------|-----|-----------|-----|-----|
| dev | 114.55.60.47:7799 | 114.55.60.47 | 5222 | 5443 |
| staging | 114.55.60.47:9933 | 114.55.60.47 | 6222 | 6443 |
| prod | light.walkinlight.ai | lightim.walkinlight.ai | 6222 | 443 (nginx) |

**Prod WSS 地址**: `wss://light.walkinlight.ai/im/ws`

---

## 关键发现

### 1. 协议选择

| 场景 | 推荐协议 | 原因 |
|------|---------|------|
| 国内 → 海外 | **WSS** | TCP 端口被墙，WSS 走 443 更稳定 |
| 海外 → 海外 | TCP/WSS | 两者均可，TCP 略快 |
| 内网/测试 | TCP | 简单直接 |

### 2. 性能分析

- **业务登录**: ~1.4s (API 调用)
- **IM Token**: ~1.7s (仅 prod 需要)
- **XMPP 连接**: ~5s (TLS 握手 + 流协商)
- **总计**: 6-8s (首次连接)

### 3. 待优化项

- [ ] 实现 WSS 传输层 (whixp WebSocketTransport)
- [ ] Stream Resume 快速恢复 (目前每次都是新连接)
- [ ] 连接池/预连接机制
- [ ] IM Token 缓存 (减少重复获取)

---

## 已知问题

### 连接超时后 disconnect 异常

```
LateInitializationError: Field '_ioSocket@206486213' has not been initialized.
```

**原因**: 连接超时时 socket 未初始化，直接调用 disconnect 导致
**状态**: 待修复 (whixp/connecta)
