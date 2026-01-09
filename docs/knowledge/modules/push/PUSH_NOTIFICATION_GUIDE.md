# 推送通知系统指南

## 概述

本项目支持 iOS、macOS 和 Android 三个平台的推送通知功能。

| 平台 | 推送通道 | 说明 |
|------|----------|------|
| iOS | APNs | Apple Push Notification service |
| macOS | APNs | 与 iOS 共用证书 |
| Android (国内) | 极光推送 | JPush |
| Android (海外) | FCM | Firebase Cloud Messaging |

## 架构图

```
┌─────────────────────────────────────────────────────────────┐
│                        服务端                                │
│  ┌─────────────────────────────────────────────────────┐   │
│  │              推送服务 (统一接口)                      │   │
│  │  - APNs Key (p8) → iOS + macOS                      │   │
│  │  - FCM Server Key → Android 海外                    │   │
│  │  - JPush Key → Android 国内                         │   │
│  └─────────────────────────────────────────────────────┘   │
└─────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────┐
│                      客户端                                  │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────────────┐ │
│  │    iOS      │  │   macOS     │  │      Android        │ │
│  │   APNs      │  │   APNs      │  │  FCM / JPush        │ │
│  │ .mobileprov │  │ .provisionp │  │                     │ │
│  └─────────────┘  └─────────────┘  └─────────────────────┘ │
└─────────────────────────────────────────────────────────────┘
```

## iOS vs macOS 证书配置对比

### 共用部分

| 项目 | iOS | macOS | 说明 |
|------|-----|-------|------|
| **App ID** | ai.walkinlight.light | ai.walkinlight.light | 相同 Bundle ID |
| **APNs Key (p8)** | ✅ 共用 | ✅ 共用 | 服务端使用同一个 Key |
| **Push Notifications Capability** | ✅ | ✅ | 在 App ID 中启用 |

### 独立部分

| 项目 | iOS | macOS |
|------|-----|-------|
| **Provisioning Profile 格式** | `.mobileprovision` | `.provisionprofile` |
| **Provisioning Profile 类型** | iOS App Development / Distribution | macOS App Development / Distribution |
| **Entitlements 文件** | `ios/Runner/*.entitlements` | `macos/Runner/*.entitlements` |
| **aps-environment Key** | `aps-environment` | `com.apple.developer.aps-environment` |

### Entitlements 配置示例

**iOS (ios/Runner/Runner.entitlements):**
```xml
<key>aps-environment</key>
<string>development</string>
```

**macOS (macos/Runner/DebugProfile.entitlements):**
```xml
<key>com.apple.developer.aps-environment</key>
<string>development</string>
```

> ⚠️ **注意**: macOS 必须使用完整的 key 名称 `com.apple.developer.aps-environment`，否则会出现 `OSStatus错误13`。

## Apple Developer 后台配置步骤

### 1. 配置 App ID

1. 登录 [Apple Developer](https://developer.apple.com/account)
2. 进入 **Certificates, Identifiers & Profiles**
3. 选择 **Identifiers** → 找到或创建 `ai.walkinlight.light`
4. 勾选 **Push Notifications** → 保存

### 2. 创建 APNs Key（推荐）

1. 选择 **Keys** → 点击 **+**
2. 输入名称，勾选 **Apple Push Notifications service (APNs)**
3. 点击 **Continue** → **Register**
4. 下载 `.p8` 文件（**只能下载一次！**）
5. 记录 **Key ID** 和 **Team ID**

### 3. 创建 iOS Provisioning Profile

1. 选择 **Profiles** → 点击 **+**
2. 选择 **iOS App Development**
3. 选择 App ID: `ai.walkinlight.light`
4. 选择证书和设备
5. 命名并生成，下载 `.mobileprovision`

### 4. 创建 macOS Provisioning Profile

1. 选择 **Profiles** → 点击 **+**
2. 选择 **macOS App Development**
3. 选择 App ID: `ai.walkinlight.light`
4. 选择证书和设备
5. 命名（如 `Light macOS Dev Push`）并生成
6. 下载 `.provisionprofile`，双击安装

## 项目配置

### iOS 配置

Xcode 会自动管理签名，确保：
- Team 正确
- Bundle ID 为 `ai.walkinlight.light`
- 自动签名已启用

### macOS 配置

由于需要使用包含 Push 权限的 Profile，建议使用手动签名：

```bash
# 构建时指定 Profile
xcodebuild -workspace macos/Runner.xcworkspace \
  -scheme Runner \
  -configuration Debug \
  PROVISIONING_PROFILE_SPECIFIER="Light macOS Dev Push" \
  CODE_SIGN_STYLE=Manual \
  build
```

## 代码结构

```
lib/features/im_v2/
├── data/
│   ├── services/push/
│   │   ├── apns_push_service.dart      # iOS/macOS APNs 服务
│   │   ├── fcm_push_service.dart       # Android FCM 服务
│   │   ├── jpush_push_service.dart     # Android 极光推送
│   │   ├── region_detector.dart        # 地区检测（国内/海外）
│   │   ├── push_channel.dart           # 推送通道枚举
│   │   ├── push_service_factory.dart   # 服务工厂
│   │   └── notification_permission_service.dart  # 权限管理
│   ├── datasources/
│   │   └── notification_device_api.dart  # 设备注册 API
│   └── models/
│       └── notification_device_model.dart  # 设备信息模型
├── presentation/
│   ├── providers/
│   │   └── push_providers.dart         # Riverpod Providers
│   └── services/
│       └── push_initializer.dart       # 初始化器

macos/Runner/
├── AppDelegate.swift           # APNs MethodChannel 实现
├── MainFlutterWindow.swift     # MethodChannel 初始化
├── DebugProfile.entitlements   # Debug 权限配置
└── Release.entitlements        # Release 权限配置

ios/Runner/
├── AppDelegate.swift           # APNs 实现
└── Runner.entitlements         # 权限配置
```

## API 接口

### 设备注册

```
POST /api/v2/notification-devices
Authorization: Bearer <token>

{
  "deviceId": "string",       // 设备唯一标识
  "pushToken": "string",      // APNs/FCM/JPush Token
  "pushProvider": "apns",     // apns | fcm | jpush
  "platform": "ios",          // ios | macos | android
  "deviceName": "string",
  "deviceModel": "string",
  "osVersion": "string",
  "appVersion": "string"
}
```

### 设备登出

```
POST /api/v2/notification-devices/logout
Authorization: Bearer <token>

{
  "deviceId": "string"
}
```

## 常见问题

### 1. macOS APNs 注册失败 (OSStatus错误13)

**原因**: entitlements 文件中 key 名称错误或 Provisioning Profile 不包含 Push 权限。

**解决**:
1. 确保使用 `com.apple.developer.aps-environment`（不是 `aps-environment`）
2. 使用包含 Push Notifications 的 Provisioning Profile

### 2. MissingPluginException

**原因**: MethodChannel 未正确注册。

**解决**: 确保 `MainFlutterWindow.swift` 中调用了 `appDelegate.setupAPNsChannel()`

### 3. 通知权限被拒绝

应用会在首页检测权限状态，如果被拒绝会显示引导弹窗，引导用户前往系统设置开启。

## 测试

### 验证签名配置

```bash
# 检查应用的 entitlements
codesign -d --entitlements :- /path/to/arise_edx.app

# 应包含:
# <key>com.apple.developer.aps-environment</key>
# <string>development</string>
```

### 验证 Token 获取

查看控制台日志：
```
macOS APNs MethodChannel 已设置
macOS 通知权限状态: 2
macOS APNs Token: <64位十六进制字符串>
```

## 参考

- [Apple Push Notification service](https://developer.apple.com/documentation/usernotifications)
- [Firebase Cloud Messaging](https://firebase.google.com/docs/cloud-messaging)
- [极光推送](https://docs.jiguang.cn/jpush/)
