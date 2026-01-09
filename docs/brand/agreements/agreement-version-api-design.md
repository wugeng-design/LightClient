# 协议版本管理 API 设计方案

> 实现协议内容的版本控制，支持协议更新时重新获取用户同意

---

## 1. 概述

### 1.1 业务需求

- 用户首次启动 App 必须同意协议才能使用
- 协议内容更新后，需要用户重新同意新版本
- 记录用户同意的协议版本，用于合规审计
- 支持查看协议历史版本

### 1.2 协议类型

| 类型 | 标识 | 说明 |
|------|------|------|
| 用户协议 | `user_agreement` | 服务条款 |
| 隐私政策 | `privacy_policy` | 数据收集与使用说明 |

---

## 2. API 接口设计

### 2.1 获取协议版本列表（轻量级检查）

用于 App 启动时快速检查是否需要重新同意协议。

```
GET /api/v1/agreement/versions
```

**请求参数**：无

**响应示例**：
```json
{
  "code": 0,
  "message": "success",
  "data": {
    "user_agreement": {
      "version": "1.2.0",
      "updated_at": "2024-01-15T00:00:00Z",
      "force_agree": true,
      "summary": "更新了数据存储条款"
    },
    "privacy_policy": {
      "version": "1.1.0",
      "updated_at": "2024-01-10T00:00:00Z",
      "force_agree": true,
      "summary": "新增第三方 SDK 说明"
    }
  }
}
```

**字段说明**：

| 字段 | 类型 | 说明 |
|------|------|------|
| `version` | string | 版本号（语义化版本：major.minor.patch） |
| `updated_at` | string | 更新时间（ISO 8601 格式） |
| `force_agree` | boolean | 是否强制重新同意（false = 仅通知用户，不阻断使用） |
| `summary` | string | 本次更新摘要（可选，用于提示用户） |

---

### 2.2 获取协议内容

获取指定类型协议的完整内容。

```
GET /api/v1/agreement/{type}
```

**路径参数**：

| 参数 | 类型 | 必填 | 说明 |
|------|------|------|------|
| `type` | string | 是 | 协议类型：`user` 或 `privacy` |

**查询参数**：

| 参数 | 类型 | 必填 | 说明 |
|------|------|------|------|
| `version` | string | 否 | 指定版本号，不传则返回最新版本 |
| `format` | string | 否 | 响应格式：`json`（默认）或 `html`（纯 HTML） |

**响应示例（format=json）**：
```json
{
  "code": 0,
  "message": "success",
  "data": {
    "type": "user_agreement",
    "version": "1.2.0",
    "updated_at": "2024-01-15T00:00:00Z",
    "title": "用户服务协议",
    "content": "<html><body><h1>用户服务协议</h1><p>欢迎使用...</p></body></html>",
    "content_hash": "sha256:a1b2c3d4e5f6...",
    "previous_version": "1.1.0"
  }
}
```

**响应示例（format=html）**：
```html
<!DOCTYPE html>
<html>
<head>
  <meta name="agreement-version" content="1.2.0">
  <meta name="agreement-type" content="user_agreement">
  <title>用户服务协议</title>
</head>
<body>
  <h1>用户服务协议</h1>
  <p>欢迎使用...</p>
</body>
</html>
```

---

### 2.3 提交协议同意记录

用户点击"同意"后调用，记录同意信息。

```
POST /api/v1/agreement/consent
```

**请求头**：
```
Authorization: Bearer <token>  (如果已登录)
X-Device-ID: <device_id>       (设备唯一标识)
```

**请求体**：
```json
{
  "agreements": [
    {
      "type": "user_agreement",
      "version": "1.2.0",
      "content_hash": "sha256:a1b2c3d4e5f6..."
    },
    {
      "type": "privacy_policy",
      "version": "1.1.0",
      "content_hash": "sha256:b2c3d4e5f6a1..."
    }
  ],
  "consent_time": "2024-01-20T10:30:00Z",
  "consent_method": "dialog_confirm",
  "app_version": "1.0.0",
  "platform": "ios",
  "device_info": {
    "os_version": "17.2",
    "device_model": "iPhone 15",
    "locale": "zh-CN"
  }
}
```

**请求字段说明**：

| 字段 | 类型 | 必填 | 说明 |
|------|------|------|------|
| `agreements` | array | 是 | 同意的协议列表 |
| `agreements[].type` | string | 是 | 协议类型 |
| `agreements[].version` | string | 是 | 协议版本 |
| `agreements[].content_hash` | string | 否 | 内容哈希（用于校验） |
| `consent_time` | string | 是 | 同意时间（客户端时间） |
| `consent_method` | string | 是 | 同意方式（见下表） |
| `app_version` | string | 是 | App 版本 |
| `platform` | string | 是 | 平台：`ios` / `android` / `web` |
| `device_info` | object | 否 | 设备信息 |

**consent_method 枚举值**：

| 值 | 说明 |
|----|------|
| `dialog_confirm` | 首次启动弹窗确认 |
| `update_confirm` | 协议更新后确认 |
| `register_confirm` | 注册时确认 |
| `settings_review` | 设置页查看后确认 |

**响应示例**：
```json
{
  "code": 0,
  "message": "success",
  "data": {
    "consent_id": "cst_20240120103000_abc123",
    "recorded_at": "2024-01-20T10:30:01Z"
  }
}
```

---

### 2.4 查询用户同意记录（可选）

用于用户查看自己的同意历史。

```
GET /api/v1/agreement/consent/history
```

**请求头**：
```
Authorization: Bearer <token>
```

**响应示例**：
```json
{
  "code": 0,
  "message": "success",
  "data": {
    "records": [
      {
        "consent_id": "cst_20240120103000_abc123",
        "agreements": [
          {"type": "user_agreement", "version": "1.2.0"},
          {"type": "privacy_policy", "version": "1.1.0"}
        ],
        "consent_time": "2024-01-20T10:30:00Z",
        "consent_method": "dialog_confirm",
        "app_version": "1.0.0",
        "platform": "ios"
      }
    ]
  }
}
```

---

## 3. 客户端实现

### 3.1 数据模型

```dart
// lib/core/models/agreement_version.dart

import 'package:freezed_annotation/freezed_annotation.dart';

part 'agreement_version.freezed.dart';
part 'agreement_version.g.dart';

/// 协议版本信息
@freezed
class AgreementVersion with _$AgreementVersion {
  const factory AgreementVersion({
    required String version,
    required DateTime updatedAt,
    @Default(true) bool forceAgree,
    String? summary,
  }) = _AgreementVersion;

  factory AgreementVersion.fromJson(Map<String, dynamic> json) =>
      _$AgreementVersionFromJson(json);
}

/// 协议版本列表响应
@freezed
class AgreementVersionsResponse with _$AgreementVersionsResponse {
  const factory AgreementVersionsResponse({
    required AgreementVersion userAgreement,
    required AgreementVersion privacyPolicy,
  }) = _AgreementVersionsResponse;

  factory AgreementVersionsResponse.fromJson(Map<String, dynamic> json) =>
      _$AgreementVersionsResponseFromJson(json);
}

/// 协议内容
@freezed
class AgreementContent with _$AgreementContent {
  const factory AgreementContent({
    required String type,
    required String version,
    required DateTime updatedAt,
    required String title,
    required String content,
    String? contentHash,
    String? previousVersion,
  }) = _AgreementContent;

  factory AgreementContent.fromJson(Map<String, dynamic> json) =>
      _$AgreementContentFromJson(json);
}

/// 协议同意项
@freezed
class AgreementConsentItem with _$AgreementConsentItem {
  const factory AgreementConsentItem({
    required String type,
    required String version,
    String? contentHash,
  }) = _AgreementConsentItem;

  factory AgreementConsentItem.fromJson(Map<String, dynamic> json) =>
      _$AgreementConsentItemFromJson(json);
}
```

### 3.2 本地存储扩展

```dart
// lib/core/storage/app_config_storage.dart (添加以下方法)

// ============================================================================
// 协议版本存储
// ============================================================================

/// 保存已同意的用户协议版本
static Future<void> saveUserAgreementVersion(String version) async {
  final prefs = await _prefsInstance;
  await prefs.setString('agreement_user_version', version);
}

/// 获取已同意的用户协议版本
static Future<String?> getUserAgreementVersion() async {
  final prefs = await _prefsInstance;
  return prefs.getString('agreement_user_version');
}

/// 保存已同意的隐私政策版本
static Future<void> savePrivacyPolicyVersion(String version) async {
  final prefs = await _prefsInstance;
  await prefs.setString('agreement_privacy_version', version);
}

/// 获取已同意的隐私政策版本
static Future<String?> getPrivacyPolicyVersion() async {
  final prefs = await _prefsInstance;
  return prefs.getString('agreement_privacy_version');
}

/// 保存协议同意时间
static Future<void> saveAgreementConsentTime(DateTime time) async {
  final prefs = await _prefsInstance;
  await prefs.setString('agreement_consent_time', time.toIso8601String());
}

/// 获取协议同意时间
static Future<DateTime?> getAgreementConsentTime() async {
  final prefs = await _prefsInstance;
  final timeStr = prefs.getString('agreement_consent_time');
  return timeStr != null ? DateTime.tryParse(timeStr) : null;
}

/// 清除协议同意记录（用于测试或重置）
static Future<void> clearAgreementRecords() async {
  final prefs = await _prefsInstance;
  await prefs.remove('agreement_user_version');
  await prefs.remove('agreement_privacy_version');
  await prefs.remove('agreement_consent_time');
  await prefs.remove('app_agreement_accepted');
}
```

### 3.3 协议服务

```dart
// lib/core/services/agreement_service.dart

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'dart:io';

import '../models/agreement_version.dart';
import '../storage/app_config_storage.dart';

/// 协议服务
class AgreementService {
  final Dio _dio;

  AgreementService(this._dio);

  /// 获取协议版本列表
  Future<AgreementVersionsResponse> getVersions() async {
    final response = await _dio.get('/api/v1/agreement/versions');
    return AgreementVersionsResponse.fromJson(response.data['data']);
  }

  /// 获取协议内容（JSON 格式）
  Future<AgreementContent> getContent({
    required String type, // 'user' or 'privacy'
    String? version,
  }) async {
    final response = await _dio.get(
      '/api/v1/agreement/$type',
      queryParameters: {
        if (version != null) 'version': version,
        'format': 'json',
      },
    );
    return AgreementContent.fromJson(response.data['data']);
  }

  /// 获取协议 HTML 内容（用于直接展示）
  Future<String> getHtmlContent({
    required String type,
    String? version,
  }) async {
    final response = await _dio.get<String>(
      '/api/v1/agreement/$type',
      queryParameters: {
        if (version != null) 'version': version,
        'format': 'html',
      },
      options: Options(responseType: ResponseType.plain),
    );
    return response.data ?? '';
  }

  /// 提交协议同意记录
  Future<void> submitConsent({
    required List<AgreementConsentItem> agreements,
    required String consentMethod,
  }) async {
    // 获取设备和应用信息
    final deviceInfo = await _getDeviceInfo();
    final packageInfo = await PackageInfo.fromPlatform();
    final platform = Platform.isIOS
        ? 'ios'
        : (Platform.isAndroid ? 'android' : 'other');

    await _dio.post(
      '/api/v1/agreement/consent',
      data: {
        'agreements': agreements.map((e) => e.toJson()).toList(),
        'consent_time': DateTime.now().toIso8601String(),
        'consent_method': consentMethod,
        'app_version': packageInfo.version,
        'platform': platform,
        'device_info': deviceInfo,
      },
    );

    // 保存到本地存储
    for (final item in agreements) {
      if (item.type == 'user_agreement') {
        await AppConfigStorage.saveUserAgreementVersion(item.version);
      } else if (item.type == 'privacy_policy') {
        await AppConfigStorage.savePrivacyPolicyVersion(item.version);
      }
    }
    await AppConfigStorage.saveAgreementAccepted(true);
    await AppConfigStorage.saveAgreementConsentTime(DateTime.now());
  }

  /// 检查是否需要同意协议
  Future<AgreementCheckResult> checkNeedConsent() async {
    try {
      // 1. 获取服务器最新版本
      final serverVersions = await getVersions();

      // 2. 获取本地已同意版本
      final localUserVersion = await AppConfigStorage.getUserAgreementVersion();
      final localPrivacyVersion = await AppConfigStorage.getPrivacyPolicyVersion();

      // 3. 比较版本
      final needUserAgree = localUserVersion != serverVersions.userAgreement.version;
      final needPrivacyAgree = localPrivacyVersion != serverVersions.privacyPolicy.version;

      // 4. 判断是否强制同意
      final forceAgree =
          (needUserAgree && serverVersions.userAgreement.forceAgree) ||
          (needPrivacyAgree && serverVersions.privacyPolicy.forceAgree);

      return AgreementCheckResult(
        needConsent: needUserAgree || needPrivacyAgree,
        forceConsent: forceAgree,
        isFirstTime: localUserVersion == null && localPrivacyVersion == null,
        userAgreement: needUserAgree ? serverVersions.userAgreement : null,
        privacyPolicy: needPrivacyAgree ? serverVersions.privacyPolicy : null,
      );
    } catch (e) {
      // 网络错误时，检查本地是否已同意过
      final accepted = await AppConfigStorage.getAgreementAccepted();
      return AgreementCheckResult(
        needConsent: !accepted,
        forceConsent: !accepted,
        isFirstTime: !accepted,
        networkError: true,
        errorMessage: e.toString(),
      );
    }
  }

  Future<Map<String, dynamic>> _getDeviceInfo() async {
    final deviceInfo = DeviceInfoPlugin();
    if (Platform.isIOS) {
      final ios = await deviceInfo.iosInfo;
      return {
        'os_version': ios.systemVersion,
        'device_model': ios.model,
        'locale': Platform.localeName,
      };
    } else if (Platform.isAndroid) {
      final android = await deviceInfo.androidInfo;
      return {
        'os_version': android.version.release,
        'device_model': android.model,
        'locale': Platform.localeName,
      };
    }
    return {'locale': Platform.localeName};
  }
}

/// 协议检查结果
class AgreementCheckResult {
  /// 是否需要同意（有新版本）
  final bool needConsent;

  /// 是否强制同意（阻断使用）
  final bool forceConsent;

  /// 是否首次（从未同意过）
  final bool isFirstTime;

  /// 需要同意的用户协议版本
  final AgreementVersion? userAgreement;

  /// 需要同意的隐私政策版本
  final AgreementVersion? privacyPolicy;

  /// 是否网络错误
  final bool networkError;

  /// 错误信息
  final String? errorMessage;

  AgreementCheckResult({
    required this.needConsent,
    required this.forceConsent,
    required this.isFirstTime,
    this.userAgreement,
    this.privacyPolicy,
    this.networkError = false,
    this.errorMessage,
  });
}
```

### 3.4 Riverpod Provider

```dart
// lib/shared/providers/agreement_provider.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/agreement_service.dart';
import '../../core/network/dio_provider.dart';

/// 协议服务 Provider
final agreementServiceProvider = Provider<AgreementService>((ref) {
  return AgreementService(ref.read(dioProvider));
});

/// 协议检查结果 Provider
final agreementCheckProvider = FutureProvider<AgreementCheckResult>((ref) async {
  final service = ref.read(agreementServiceProvider);
  return await service.checkNeedConsent();
});

/// 刷新协议状态
void refreshAgreementStatus(WidgetRef ref) {
  ref.invalidate(agreementCheckProvider);
}
```

---

## 4. 数据流程图

```
┌─────────────────────────────────────────────────────────────────────────┐
│                              App 启动                                    │
└─────────────────────────────────────────────────────────────────────────┘
                                    │
                                    ▼
┌─────────────────────────────────────────────────────────────────────────┐
│              GET /api/v1/agreement/versions                             │
│              获取服务器最新协议版本                                        │
└─────────────────────────────────────────────────────────────────────────┘
                                    │
                                    ▼
┌─────────────────────────────────────────────────────────────────────────┐
│              比较本地存储的版本 vs 服务器版本                              │
│              - agreement_user_version                                   │
│              - agreement_privacy_version                                │
└─────────────────────────────────────────────────────────────────────────┘
                                    │
                    ┌───────────────┴───────────────┐
                    │                               │
              版本相同                          版本不同
                    │                               │
                    ▼                               ▼
┌─────────────────────────┐       ┌─────────────────────────────────────┐
│      正常进入 App        │       │        显示协议弹窗                   │
│                         │       │   GET /api/v1/agreement/{type}      │
└─────────────────────────┘       │        获取协议内容                   │
                                  └─────────────────────────────────────┘
                                                    │
                                    ┌───────────────┴───────────────┐
                                    │                               │
                                  同意                            拒绝
                                    │                               │
                                    ▼                               ▼
                    ┌─────────────────────────────┐   ┌─────────────────────┐
                    │  POST /api/v1/agreement/    │   │  force_agree=true   │
                    │       consent               │   │  → 无法使用 App      │
                    │  提交同意记录到服务器          │   │                     │
                    │  保存版本到本地               │   │  force_agree=false  │
                    └─────────────────────────────┘   │  → 显示提示，可继续   │
                                    │                 └─────────────────────┘
                                    ▼
                    ┌─────────────────────────────┐
                    │        正常进入 App          │
                    └─────────────────────────────┘
```

---

## 5. 服务端数据表设计（参考）

### 5.1 协议版本表 (agreement_versions)

```sql
CREATE TABLE agreement_versions (
    id BIGINT PRIMARY KEY AUTO_INCREMENT,
    type VARCHAR(50) NOT NULL,          -- 'user_agreement' | 'privacy_policy'
    version VARCHAR(20) NOT NULL,       -- '1.0.0'
    title VARCHAR(200) NOT NULL,        -- 协议标题
    content LONGTEXT NOT NULL,          -- HTML 内容
    content_hash VARCHAR(64),           -- SHA256 哈希
    summary VARCHAR(500),               -- 更新摘要
    force_agree BOOLEAN DEFAULT TRUE,   -- 是否强制重新同意
    status VARCHAR(20) DEFAULT 'draft', -- 'draft' | 'published' | 'archived'
    published_at DATETIME,              -- 发布时间
    created_at DATETIME DEFAULT NOW(),
    updated_at DATETIME DEFAULT NOW(),

    UNIQUE KEY uk_type_version (type, version),
    INDEX idx_type_status (type, status)
);
```

### 5.2 协议同意记录表 (agreement_consents)

```sql
CREATE TABLE agreement_consents (
    id BIGINT PRIMARY KEY AUTO_INCREMENT,
    consent_id VARCHAR(50) NOT NULL UNIQUE,  -- 唯一标识
    user_id BIGINT,                          -- 用户ID（可为空，未登录时）
    device_id VARCHAR(100),                  -- 设备ID

    -- 同意的协议信息（JSON 数组）
    agreements JSON NOT NULL,
    -- 示例: [{"type":"user_agreement","version":"1.0.0"}]

    consent_time DATETIME NOT NULL,          -- 客户端同意时间
    consent_method VARCHAR(50) NOT NULL,     -- 同意方式
    app_version VARCHAR(20),                 -- App 版本
    platform VARCHAR(20),                    -- 平台
    device_info JSON,                        -- 设备信息
    ip_address VARCHAR(50),                  -- IP 地址

    created_at DATETIME DEFAULT NOW(),

    INDEX idx_user_id (user_id),
    INDEX idx_device_id (device_id),
    INDEX idx_consent_time (consent_time)
);
```

---

## 6. 版本号规则

采用语义化版本 (Semantic Versioning)：

```
MAJOR.MINOR.PATCH
  │     │     │
  │     │     └── 修复：错别字、格式调整（不强制重新同意）
  │     └──────── 次要：条款细节调整（可选择是否强制）
  └────────────── 主要：重大条款变更（强制重新同意）
```

**示例**：
| 版本变化 | 说明 | force_agree |
|----------|------|-------------|
| `1.0.0` → `1.0.1` | 修复错别字 | `false` |
| `1.0.0` → `1.1.0` | 新增第三方 SDK 说明 | `true` |
| `1.0.0` → `2.0.0` | 重写数据收集条款 | `true` |

---

## 7. 客户端降级策略

```dart
/// 网络错误时的处理逻辑
Future<AgreementCheckResult> checkNeedConsent() async {
  try {
    // 正常流程：检查服务器版本...
  } catch (e) {
    final accepted = await AppConfigStorage.getAgreementAccepted();

    if (accepted) {
      // ✅ 已经同意过：允许进入（可能看到旧版本协议）
      return AgreementCheckResult(
        needConsent: false,
        forceConsent: false,
        isFirstTime: false,
        networkError: true,
      );
    } else {
      // ❌ 从未同意过：必须阻断，提示检查网络
      return AgreementCheckResult(
        needConsent: true,
        forceConsent: true,
        isFirstTime: true,
        networkError: true,
        errorMessage: '网络错误，请检查网络连接',
      );
    }
  }
}
```

---

## 8. 接口汇总

| 方法 | 接口 | 用途 | 需登录 |
|------|------|------|--------|
| GET | `/api/v1/agreement/versions` | 获取版本列表 | 否 |
| GET | `/api/v1/agreement/user` | 获取用户协议内容 | 否 |
| GET | `/api/v1/agreement/privacy` | 获取隐私政策内容 | 否 |
| POST | `/api/v1/agreement/consent` | 提交同意记录 | 否* |
| GET | `/api/v1/agreement/consent/history` | 查询同意历史 | 是 |

> *提交同意记录时，已登录用户携带 Token，未登录用户携带 Device-ID

---

## 9. 测试检查项

- [ ] 首次安装显示协议弹窗
- [ ] 同意后正常进入 App
- [ ] 拒绝后无法使用 App（force_agree=true）
- [ ] 拒绝后可继续使用（force_agree=false）
- [ ] 协议更新后重新弹窗
- [ ] 离线时已同意用户可进入
- [ ] 离线时未同意用户被阻断
- [ ] 同意记录正确上报服务器
- [ ] 本地版本号正确存储
- [ ] 可查看指定历史版本协议

---

**文档版本**: 1.0.0
**创建日期**: 2024-01-20
