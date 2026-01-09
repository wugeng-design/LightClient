# 用户协议同意 API 规范

> 版本: v1.0
> 日期: 2025-12-24
> 状态: 待实现

## 概述

用于记录和查询用户对《用户协议》和《隐私政策》的同意状态。

## 设计原则

**登录后上传**：用户同意协议时先存本地，登录成功后再上传服务器。

```
App 启动 → 协议弹窗 → 同意(存本地) → 登录 → 上传同意记录(带 user_id)
```

好处：
- 数据完整（一定有 user_id）
- 减少匿名数据处理
- 简化服务器逻辑

---

## 1. 记录协议同意（P0 必须实现）

登录成功后，客户端检查本地是否有未上传的同意记录，有则上传。

### 请求

```http
POST /api/v1/agreement/consent
Authorization: Bearer {token}
Content-Type: application/json
```

```json
{
  "version": "1.0.0",           // 同意的协议版本
  "device_id": "xxx-xxx-xxx",   // 设备唯一标识
  "device_info": {              // 可选，设备信息
    "platform": "ios",          // ios / android / macos
    "os_version": "17.0",
    "app_version": "1.0.0",
    "device_model": "iPhone 15 Pro"
  },
  "agreed_items": [             // 同意的具体项目
    "user_agreement",
    "privacy_policy"
  ],
  "consent_at": "2025-12-24T10:30:00Z"  // 客户端同意时间（原始时间）
}
```

### 响应

```json
{
  "code": 0,
  "message": "success",
  "data": {
    "consent_id": "cst_xxxxx",  // 同意记录 ID（用于审计）
    "recorded_at": "2025-12-24T10:30:01Z"
  }
}
```

### 错误响应

```json
{
  "code": 40001,
  "message": "Invalid version format",
  "data": null
}
```

### 幂等性

- 同一 user_id + version 重复提交，返回成功但不重复记录
- 客户端可安全重试

---

## 2. 检查协议状态（P1 协议更新时需要）

登录成功后调用，检查是否需要重新同意（协议版本更新）。

### 请求

```http
GET /api/v1/agreement/status
Authorization: Bearer {token}
```

### 响应

```json
{
  "code": 0,
  "message": "success",
  "data": {
    "need_consent": false,          // 是否需要重新同意
    "current_version": "1.0.0",     // 当前协议版本
    "user_agreed_version": "1.0.0", // 用户已同意的版本（null=从未同意）
    "user_agreed_at": "2025-12-24T10:30:00Z"
  }
}
```

### need_consent 判断逻辑

```
need_consent = true 当:
1. user_agreed_version == null (从未上传过同意记录)
2. user_agreed_version < current_version (协议已更新)
```

---

## 3. 查询同意历史（P2 可选）

用于审计和用户查询。

### 请求

```http
GET /api/v1/agreement/history
Authorization: Bearer {token}
```

### 响应

```json
{
  "code": 0,
  "message": "success",
  "data": {
    "records": [
      {
        "consent_id": "cst_xxxxx",
        "version": "1.0.0",
        "device_id": "xxx-xxx-xxx",
        "consent_at": "2025-12-24T10:30:00Z",
        "ip_address": "1.2.3.4"
      }
    ]
  }
}
```

---

## 数据库设计建议

### agreement_versions 表（协议版本）

| 字段 | 类型 | 说明 |
|------|------|------|
| id | BIGINT | 主键 |
| type | VARCHAR(20) | user / privacy |
| version | VARCHAR(20) | 版本号 |
| content_url | VARCHAR(255) | 协议内容 URL |
| effective_at | DATETIME | 生效时间 |
| created_at | DATETIME | 创建时间 |

### user_consents 表（用户同意记录）

| 字段 | 类型 | 说明 |
|------|------|------|
| id | BIGINT | 主键 |
| consent_id | VARCHAR(32) | 同意记录 ID |
| user_id | BIGINT | 用户 ID（可为空） |
| device_id | VARCHAR(64) | 设备 ID |
| version | VARCHAR(20) | 同意的协议版本 |
| agreed_items | JSON | 同意的具体项目 |
| device_info | JSON | 设备信息 |
| ip_address | VARCHAR(45) | IP 地址 |
| consent_at | DATETIME | 客户端同意时间 |
| created_at | DATETIME | 服务器记录时间 |

**索引建议**：
- `idx_user_id` - 按用户查询
- `idx_device_id` - 按设备查询
- `idx_consent_at` - 按时间查询

---

## 客户端调用时机

```
App 启动
    ↓
检查本地存储是否已同意
    ↓ 否
调用 GET /agreement/status
    ↓
need_consent == true?
    ↓ 是
显示协议弹窗
    ↓
用户点击"同意"
    ↓
1. 本地存储同意状态（立即）
2. 后台调用 POST /agreement/consent（异步）
    ↓
失败? → 静默重试（下次启动再试）
```

---

## 优先级

| API | 优先级 | 说明 |
|-----|--------|------|
| POST /consent | P0 | 必须，记录同意 |
| GET /status | P1 | 协议更新检测 |
| GET /history | P2 | 可选，审计用 |

---

## 安全考虑

1. **设备 ID 生成** - 使用 UUID，不使用 IMEI/IDFA 等隐私敏感标识
2. **IP 记录** - 服务端自动记录，不由客户端传递
3. **时间戳** - 同时记录客户端时间和服务器时间，防篡改
4. **防重放** - 同一 device_id + version 只记录一次
