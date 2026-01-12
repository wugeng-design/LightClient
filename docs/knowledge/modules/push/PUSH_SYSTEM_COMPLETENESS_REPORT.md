# iOS 和 macOS 推送系统完整性报告

> 生成日期: 2026-01-09

## 概述

经过全面检查，iOS 和 macOS 的推送通知系统已**完整实现**。

## 原生层实现

| 组件 | iOS | macOS | 状态 |
|------|-----|-------|------|
| **APNs 注册** | ✅ | ✅ | 完整 |
| **Token 获取** | ✅ | ✅ | 完整 |
| **权限请求** | ✅ | ✅ | 完整 |
| **MethodChannel** | ✅ `com.light.app/apns` | ✅ `com.light.app/apns` | 统一 |
| **前台通知显示** | ✅ banner/badge/sound | ✅ banner/badge/sound | 完整 |
| **通知点击处理** | ✅ `onMessageOpenedApp` | ✅ `onMessageOpenedApp` | 完整 |
| **静默推送** | ✅ `didReceiveRemoteNotification` | ✅ | 完整 |

### 关键文件

| 平台 | 文件 | 说明 |
|------|------|------|
| iOS | `ios/Runner/AppDelegate.swift` | iOS APNs 实现 |
| macOS | `macos/Runner/AppDelegate.swift` | macOS APNs 实现 |
| macOS | `macos/Runner/MainFlutterWindow.swift` | MethodChannel 初始化 |

## Entitlements 配置

| 文件 | 环境 | Key |
|------|------|-----|
| `macos/Runner/DebugProfile.entitlements` | development | `com.apple.developer.aps-environment` |
| `macos/Runner/Release.entitlements` | production | `com.apple.developer.aps-environment` |

> ⚠️ **重要**: macOS 必须使用完整 key 名 `com.apple.developer.aps-environment`，iOS 可用简写 `aps-environment`。

## Flutter 层实现

| 组件 | 文件 | 功能 |
|------|------|------|
| **APNs 服务** | `lib/features/im_v2/data/services/push/apns_push_service.dart` | Token 管理、消息监听 |
| **通道检测** | `lib/features/im_v2/data/services/push/region_detector.dart` | iOS/macOS → APNs |
| **权限服务** | `lib/features/im_v2/data/services/push/notification_permission_service.dart` | 权限检查、引导弹窗 |
| **初始化器** | `lib/features/im_v2/presentation/services/push_initializer.dart` | 启动初始化、登录/登出处理 |
| **Providers** | `lib/features/im_v2/presentation/providers/push_providers.dart` | Riverpod 状态管理 |

## 设备注册 API

| API | 端点 | 功能 |
|-----|------|------|
| 注册设备 | `POST /api/v2/notification-devices` | 上报 Token 和设备信息 |
| 登出设备 | `POST /api/v2/notification-devices/logout` | 停止推送 |
| 删除设备 | `DELETE /api/v2/notification-devices/{deviceId}` | 完全删除 |

### Device ID 策略

| 平台 | 获取方式 | 说明 |
|------|----------|------|
| iOS | `identifierForVendor` | 卸载重装会变化 |
| macOS | `systemGUID` | 硬件 UUID |
| Android | `androidId` | 如为空则生成 UUID |

- 使用 SharedPreferences 缓存
- 卸载重装后会变化（符合隐私预期）
- 不使用 Keychain/Keystore（避免冷启动访问问题）

## 权限管理

### 权限请求流程

1. **首次请求** - 显示引导弹窗说明用途
2. **已拒绝** - 显示设置引导弹窗
3. **macOS 专用** - 独立的设置路径提示（系统偏好设置 > 通知与专注）

### 权限状态

```dart
enum NotificationPermissionStatus {
  granted,           // 已授权
  denied,            // 已拒绝
  permanentlyDenied, // 永久拒绝
  restricted,        // 受限（家长控制等）
  notDetermined,     // 未确定
}
```

## 完整推送流程

```
App 启动
   ↓
PushInitializer.initialize()
   → 初始化推送服务
   → 获取 Token（不上报，等待登录）
   ↓
用户登录 → PushInitializer.onUserLogin()
   ↓
1. 请求通知权限（显示引导弹窗）
2. 设置用户别名（服务端维护）
3. 上报 Token 到服务端（带重试机制）
   ↓
收到推送
   → onMessage（前台消息）
   → onMessageOpenedApp（点击通知）
   ↓
用户登出 → PushInitializer.onUserLogout()
   ↓
1. 调用 logout API（停止推送）
2. 清除别名
3. 清除上报记录
```

## 重试机制

Token 上报失败时采用指数退避重试：

| 配置项 | 值 |
|--------|-----|
| 最大重试次数 | 3 次 |
| 初始延迟 | 2 秒 |
| 退避倍数 | 2.0 |
| 重试间隔 | 2s → 4s → 8s |

## 总结

| 维度 | 状态 |
|------|------|
| iOS 原生实现 | ✅ 完整 |
| macOS 原生实现 | ✅ 完整 |
| Flutter 服务层 | ✅ 完整 |
| 设备注册 API | ✅ 完整 |
| 权限管理 | ✅ 完整 |
| 登录/登出处理 | ✅ 完整 |
| 错误重试机制 | ✅ 完整（指数退避） |

**结论**: iOS 和 macOS 的推送系统已完整实现，包括原生 APNs 注册、Flutter MethodChannel 通信、设备注册 API、权限引导弹窗等全部功能。
