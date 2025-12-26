# Design: Agreement Versioning

## Architecture Overview

```
┌─────────────────┐     ┌─────────────────┐     ┌─────────────────┐
│   App 启动      │────▶│  版本检查服务    │────▶│  协议弹窗       │
└─────────────────┘     └─────────────────┘     └─────────────────┘
                               │                        │
                               ▼                        ▼
                        ┌─────────────────┐     ┌─────────────────┐
                        │  本地存储       │     │  同意记录上报    │
                        │  (版本号)       │     │  (POST API)     │
                        └─────────────────┘     └─────────────────┘
```

## API Endpoints

| Method | Endpoint | Purpose |
|--------|----------|---------|
| GET | `/api/v1/agreement/versions` | 获取版本列表（轻量级检查） |
| GET | `/api/v1/agreement/{type}?format=json` | 获取协议内容+元数据 |
| POST | `/api/v1/agreement/consent` | 提交同意记录 |

## Client Components

### Data Layer

```
lib/core/
├── models/
│   └── agreement_version.dart      # AgreementVersion, AgreementContent
├── services/
│   └── agreement_service.dart      # AgreementService
└── storage/
    └── app_config_storage.dart     # 扩展存储方法
```

### Presentation Layer

```
lib/shared/
├── providers/
│   └── agreement_provider.dart     # agreementCheckProvider
└── widgets/common/
    └── agreement_dialog.dart       # 更新弹窗逻辑
```

## Local Storage Schema

| Key | Type | Description |
|-----|------|-------------|
| `agreement_user_version` | String | 已同意的用户协议版本 |
| `agreement_privacy_version` | String | 已同意的隐私政策版本 |
| `agreement_consent_time` | String (ISO8601) | 同意时间 |
| `app_agreement_accepted` | bool | 兼容旧逻辑 |

## Version Check Flow

```dart
Future<AgreementCheckResult> checkNeedConsent() async {
  // 1. 获取服务器版本
  final serverVersions = await getVersions();

  // 2. 获取本地版本
  final localUserVersion = await storage.getUserAgreementVersion();
  final localPrivacyVersion = await storage.getPrivacyPolicyVersion();

  // 3. 比较版本
  final needUserAgree = localUserVersion != serverVersions.userAgreement.version;
  final needPrivacyAgree = localPrivacyVersion != serverVersions.privacyPolicy.version;

  // 4. 判断是否强制
  final forceAgree = (needUserAgree && serverVersions.userAgreement.forceAgree) ||
                     (needPrivacyAgree && serverVersions.privacyPolicy.forceAgree);

  return AgreementCheckResult(
    needConsent: needUserAgree || needPrivacyAgree,
    forceConsent: forceAgree,
    // ...
  );
}
```

## Offline Handling

| Scenario | Behavior |
|----------|----------|
| 网络错误 + 已同意过 | 允许进入（可能看到旧版本） |
| 网络错误 + 未同意过 | 阻断，提示检查网络 |

## Semantic Versioning

```
MAJOR.MINOR.PATCH
  │     │     └── 修复（不强制）
  │     └──────── 次要变更（可选强制）
  └────────────── 重大变更（强制）
```
