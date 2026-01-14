# 推送系统技术文档

> 最后更新: 2026-01-13 (v2 - 补充权限检查触发点说明)

## 概述

Light App 支持三种推送通道：
- **APNs** - iOS/macOS 平台
- **FCM** - Android 海外用户（Google Play）
- **JPush** - Android 国内用户

## 目录

1. [整体架构](#1-整体架构)
2. [初始化流程](#2-初始化流程)
3. [Token 获取与上报](#3-token-获取与上报)
4. [DeviceId 生成策略](#4-deviceid-生成策略)
5. [权限检查与弹窗逻辑](#5-权限检查与弹窗逻辑)
6. [推送消息解析](#6-推送消息解析)
7. [通知点击处理](#7-通知点击处理)
8. [关键文件清单](#8-关键文件清单)

---

## 1. 整体架构

```
┌─────────────────────────────────────────────────────────────────────────┐
│                           Flutter Layer                                  │
├─────────────────────────────────────────────────────────────────────────┤
│  PushInitializer           推送服务生命周期管理                            │
│       │                                                                  │
│       ├── PushNotificationService (抽象接口)                              │
│       │       ├── ApnsPushService    (iOS/macOS)                        │
│       │       ├── FcmPushService     (Android 海外)                      │
│       │       └── JPushService       (Android 国内)                      │
│       │                                                                  │
│       ├── NotificationPermissionService  权限管理                         │
│       │                                                                  │
│       └── PushNavigationHandler          通知点击导航                      │
├─────────────────────────────────────────────────────────────────────────┤
│                           Native Layer                                   │
├─────────────────────────────────────────────────────────────────────────┤
│  iOS: AppDelegate.swift (MethodChannel: com.light.app/apns)             │
│  Android: FCM SDK / JPush SDK                                            │
└─────────────────────────────────────────────────────────────────────────┘
```

---

## 2. 初始化流程

### 2.1 时序图

```
┌──────────┐     ┌───────────────┐     ┌─────────────────┐     ┌──────────┐
│   App    │     │PushInitializer│     │PushNotification │     │  Server  │
│  启动    │     │               │     │    Service      │     │          │
└────┬─────┘     └───────┬───────┘     └────────┬────────┘     └────┬─────┘
     │                   │                      │                   │
     │ initialize()      │                      │                   │
     │──────────────────>│                      │                   │
     │                   │ 创建服务实例           │                   │
     │                   │─────────────────────>│                   │
     │                   │                      │ 获取 Token         │
     │                   │                      │<──────────────────│
     │                   │ 缓存 Token            │                   │
     │                   │<─────────────────────│                   │
     │                   │                      │                   │
     │ (用户登录)         │                      │                   │
     │                   │                      │                   │
     │ onUserLogin()     │                      │                   │
     │──────────────────>│                      │                   │
     │                   │ 检查权限               │                   │
     │                   │─────────────────────>│                   │
     │                   │ 设置 Alias            │                   │
     │                   │─────────────────────>│                   │
     │                   │                      │                   │
     │                   │ 上报 Token + DeviceId                    │
     │                   │─────────────────────────────────────────>│
     │                   │                      │                   │
```

### 2.2 初始化代码位置

**入口文件**: `lib/features/im_v2/presentation/services/push_initializer.dart`

```dart
// App 启动时调用（不阻塞启动）
PushInitializer.initialize(ref, router: router);

// 用户登录后调用
PushInitializer.onUserLogin(ref, userId, context: context);

// 用户登出时调用
PushInitializer.onUserLogout(ref);
```

### 2.3 初始化不上报 Token 的原因

- Token 需要绑定 userId
- 服务端通过 `(userId, deviceId)` 组合区分用户设备
- 未登录时上报 Token 无意义

---

## 3. Token 获取与上报

### 3.1 Token 类型

| 平台 | Token 名称 | 获取方式 |
|------|-----------|---------|
| iOS/macOS | APNs Device Token | `registerForRemoteNotifications()` 回调 |
| Android (FCM) | FCM Registration Token | `FirebaseMessaging.instance.getToken()` |
| Android (JPush) | Registration ID | `JPush().getRegistrationID()` |

### 3.2 上报时机

1. **用户登录后** - 首次上报
2. **Token 刷新时** - 系统重新生成 Token 时
3. **24 小时间隔** - 保持心跳（可配置）

### 3.3 上报接口

```
POST /api/v2/notification-devices
Authorization: Bearer <access_token>

{
  "deviceId": "xxx",           // 必填
  "platform": "ios",           // 必填: ios/macos/android
  "pushProvider": "apns",      // 必填: apns/fcm/jpush
  "pushToken": "xxx",          // 必填
  "deviceName": "iPhone 15",   // 可选
  "deviceModel": "iPhone16,1", // 可选
  "osVersion": "18.0",         // 可选
  "appVersion": "1.0.0+1"      // 可选
}
```

### 3.4 重试机制

- 最大重试次数: 3 次
- 退避策略: 指数退避 (2s, 4s, 8s)
- 重试条件: 用户已登录 && Token 未变化

---

## 4. DeviceId 生成策略

### 4.1 获取策略

| 平台 | 来源 | 特点 |
|------|------|------|
| iOS | `identifierForVendor` | 卸载重装后变化 |
| macOS | `systemGUID` | 硬件 UUID，固定不变 |
| Android | `androidId` | 恢复出厂设置后变化 |
| 回退 | UUID v4 | 前缀 `uuid_` |

### 4.2 存储策略

```dart
// 使用 SharedPreferences 缓存（App 生命周期内保持一致）
static const String _deviceIdKey = 'push_device_unique_id';
```

### 4.3 设计原则

- **隐私友好**: 卸载重装后生成新 ID
- **避免冷启动问题**: 不使用 Keychain/Keystore
- **服务端清理**: 失效的旧设备记录由服务端自动清理

---

## 5. 权限检查与弹窗逻辑

### 5.1 权限状态枚举

```dart
enum NotificationPermissionStatus {
  granted,           // 已授权
  denied,            // 已拒绝（可再次请求）
  permanentlyDenied, // 永久拒绝（需去设置）
  restricted,        // 受限（家长控制等）
  notDetermined,     // 未确定（首次请求前）
}
```

### 5.2 权限检查触发点

权限检查有两个触发场景，统一调用 `PushInitializer.requestNotificationPermission(context)`:

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                         权限检查触发点                                        │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                             │
│  场景 1: 手动登录                                                            │
│  ┌─────────────────┐                                                        │
│  │   LoginPage     │                                                        │
│  │   登录成功后     │ ──► PushInitializer.requestNotificationPermission()   │
│  │   跳转首页前     │     （带 context，可显示弹窗）                           │
│  └─────────────────┘                                                        │
│  📍 文件: lib/features/auth/presentation/pages/login_page.dart              │
│                                                                             │
│  场景 2: App 启动时恢复登录态                                                  │
│  ┌─────────────────┐                                                        │
│  │   MainLayout    │                                                        │
│  │ isJustAuthenticated │ ──► PushInitializer.requestNotificationPermission()│
│  │   检测到已登录   │     （带 context，可显示弹窗）                           │
│  └─────────────────┘                                                        │
│  📍 文件: lib/app/layout/main_layout.dart                                   │
│                                                                             │
├─────────────────────────────────────────────────────────────────────────────┤
│  ⚠️ 注意：AuthNotifier.onUserLogin() 不传 context，使用静默检查              │
│     因为该方法在后台调用，无法获取有效的 BuildContext                          │
└─────────────────────────────────────────────────────────────────────────────┘
```

### 5.3 检查流程（iOS 专用原生层）

```
checkStatus()
     │
     ▼
┌─────────────────────────────────────┐
│ Platform.isIOS || Platform.isMacOS? │
└─────────────────┬───────────────────┘
                  │
       ┌──────────┴──────────┐
       │ Yes                 │ No
       ▼                     ▼
 原生层检查              permission_handler
 (MethodChannel)              (Android)
       │                         │
       ▼                         ▼
 UNUserNotificationCenter   Permission.notification
 .getNotificationSettings()     .status
```

**为什么 iOS 用原生层？**
- `permission_handler` 在 iOS 上返回不准确
- 已授权可能错误返回 `permanentlyDenied`
- 原生层使用 `UNUserNotificationCenter.getNotificationSettings()` 更可靠

**iOS 原生状态映射:**
| authorizationStatus | 返回值 | Flutter 映射 |
|---------------------|--------|-------------|
| .authorized / .provisional / .ephemeral | `"granted"` | `granted` |
| .denied | `"denied"` | `permanentlyDenied` |
| .notDetermined | `"notDetermined"` | `notDetermined` |

### 5.4 弹窗逻辑（统一入口）

**处理函数**: `PushInitializer._checkAndRequestNotificationPermission(context)`

```
requestNotificationPermission(context)
     │
     ▼
checkStatus()
     │
     ├─► granted ─────────────► 无弹窗，直接返回 true
     │
     ├─► notDetermined ───────► showPermissionRequestDialog()
     │                              │
     │                              ├─► "去开启" → requestPermission()
     │                              │              → 系统权限弹窗
     │                              │              → 授权成功 → APNs 注册
     │                              │
     │                              └─► "稍后再说" → 返回 false
     │
     └─► denied/                ► showPermissionGuideDialog()
         permanentlyDenied/          │
         restricted                  └─► "前往设置" → openAppSettings()
                                         "暂不开启" → 返回 false
```

### 5.5 弹窗 UI

| 弹窗类型 | 标题 | 内容 | 按钮 |
|---------|------|------|------|
| 首次请求 | "开启通知" | "开启通知，及时获取课程提醒..." | "去开启" / "稍后再说" |
| 已拒绝 | "通知权限已关闭" | "您已关闭通知权限，可能错过..." | "前往设置" / "暂不开启" |

### 5.6 权限请求后的 APNs 注册

当用户首次授权通知权限后，需要触发 APNs 注册以获取 Device Token:

```dart
// 授权成功后触发 APNs 注册
if (granted && _pushService != null) {
  await _triggerApnsRegistrationIfNeeded();
}
```

`_triggerApnsRegistrationIfNeeded()` 会调用原生层的 `registerForRemoteNotifications` 方法，
触发系统向 APNs 服务器注册，成功后通过 `onTokenRefresh` 回调返回 Device Token

---

## 6. 推送消息解析

### 6.1 统一消息模型

```dart
class PushMessage {
  final String? title;              // 通知标题
  final String? body;               // 通知内容
  final Map<String, dynamic> data;  // 自定义数据
  final String? collapseKey;        // 消息去重键
  final DateTime? sentTime;         // 发送时间
}
```

### 6.2 各平台消息格式

#### APNs (iOS/macOS)

```json
{
  "aps": {
    "alert": {
      "title": "新消息",
      "body": "你有一条新消息"
    },
    "sound": "default",
    "badge": 1
  },
  "type": "chat_message",
  "conversationId": "123456"
}
```

#### FCM (Android)

```json
{
  "notification": {
    "title": "新消息",
    "body": "你有一条新消息"
  },
  "data": {
    "type": "chat_message",
    "conversationId": "123456"
  }
}
```

#### JPush (Android)

```json
{
  "title": "新消息",
  "alert": "你有一条新消息",
  "extras": {
    "cn.jpush.android.EXTRA": {
      "type": "chat_message",
      "conversationId": "123456"
    }
  }
}
```

### 6.3 解析代码

```dart
// FCM
PushMessage.fromFcmData(
  title: message.notification?.title,
  body: message.notification?.body,
  data: message.data,
);

// JPush - 自定义数据在 extras['cn.jpush.android.EXTRA'] 中
PushMessage.fromJPush(message);

// APNs - 通过 MethodChannel 传递，格式与 FCM 类似
```

---

## 7. 通知点击处理

### 7.1 消息类型

| type | 说明 | 处理方式 |
|------|------|---------|
| `chat_message` | 聊天消息 | 切换到消息 Tab |
| `system_notification` | 系统通知 | 跳转首页 + 弹窗显示 |
| `deep_link` | 深链接 | 跳转指定页面或打开网页 |

### 7.2 extras 数据格式

#### 聊天消息
```json
{
  "type": "chat_message",
  "notificationId": "10001",
  "conversationId": "123456",
  "conversationType": "1",
  "senderId": "789",
  "senderName": "张三"
}
```

#### 系统通知
```json
{
  "type": "system_notification",
  "notificationId": "10002",
  "category": "system",
  "priority": "2"
}
```

#### 深链接
```json
{
  "type": "deep_link",
  "notificationId": "10003",
  "url": "/course/detail?id=123",
  "urlType": "page",
  "title": "新课程发布"
}
```

### 7.3 处理代码位置

`lib/features/im_v2/presentation/services/push_navigation_handler.dart`

---

## 8. 关键文件清单

### 服务层
| 文件 | 说明 |
|------|------|
| `push_notification_service.dart` | 推送服务抽象接口 |
| `apns_push_service.dart` | APNs 实现 (iOS/macOS) |
| `fcm_push_service.dart` | FCM 实现 (Android 海外) |
| `jpush_service.dart` | 极光推送实现 (Android 国内) |
| `push_service_factory.dart` | 推送服务工厂 |
| `notification_permission_service.dart` | 权限管理服务 |

### 模型层
| 文件 | 说明 |
|------|------|
| `push_message.dart` | 统一消息模型 |
| `push_channel.dart` | 推送通道枚举 |
| `notification_device_model.dart` | 设备注册模型 |

### 业务层
| 文件 | 说明 |
|------|------|
| `push_initializer.dart` | 推送服务生命周期管理 |
| `push_navigation_handler.dart` | 通知点击导航处理 |
| `push_providers.dart` | Riverpod Providers |

### 原生层
| 文件 | 说明 |
|------|------|
| `ios/Runner/AppDelegate.swift` | iOS 原生 APNs 处理 |

---

## 附录: MethodChannel 接口 (iOS)

**Channel 名称**: `com.light.app/apns`

| 方法 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `initialize` | 无 | `{permissionGranted: bool, token: String?}` | 初始化 APNs |
| `checkPermissionStatus` | 无 | `"granted"/"denied"/"notDetermined"` | 检查权限状态 |
| `registerForRemoteNotifications` | 无 | `bool` | 触发 APNs 注册 |
| `getToken` | 无 | `String?` | 获取当前 Token |

**回调方法** (Native → Flutter):
| 方法 | 参数 | 说明 |
|------|------|------|
| `onTokenRefresh` | `String token` | Token 刷新 |
| `onMessage` | `Map userInfo` | 收到消息 |
| `onMessageOpenedApp` | `Map userInfo` | 用户点击通知 |
