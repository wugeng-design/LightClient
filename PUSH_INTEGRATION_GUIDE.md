# 推送服务集成指南

## 目录

- [架构概览](#架构概览)
- [性能优化](#性能优化)
- [快速开始](#快速开始)
- [通知导航](#通知导航)
- [平台配置](#平台配置)
- [API 说明](#api-说明)

## 架构概览

### 推送通道分配

| 平台 | 地区 | 推送服务 | 说明 |
|------|------|---------|------|
| iOS | 全球 | APNs | 原生实现，不依赖 Firebase |
| Android | 国内 | 极光推送 | 国内网络环境更稳定 |
| Android | 海外 | FCM | Google 推送服务 |

### 架构图

```
┌─────────────────────────────────────────────────────────────┐
│                      Application Layer                       │
│                    (PushInitializer)                         │
└─────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────┐
│                    Provider Layer                            │
│  (pushTokenProvider, registerPushDeviceProvider, etc.)       │
└─────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────┐
│                    Service Layer                             │
│           (PushNotificationService Interface)                │
└─────────────────────────────────────────────────────────────┘
                              │
        ┌─────────────────────┼─────────────────────┐
        ▼                     ▼                     ▼
┌──────────────┐    ┌──────────────┐    ┌──────────────┐
│ ApnsPushService│    │FcmPushService │    │JPushService  │
│   (iOS)       │    │ (Android 海外)│    │(Android 国内)│
└──────────────┘    └──────────────┘    └──────────────┘
        │                     │                     │
        ▼                     ▼                     ▼
┌──────────────┐    ┌──────────────┐    ┌──────────────┐
│  APNs Server  │    │  FCM Server   │    │ JPush Server │
└──────────────┘    └──────────────┘    └──────────────┘
```

## 性能优化

### 1. 非阻塞启动

**问题**: 推送服务初始化可能耗时较长，阻塞应用启动

**解决方案**:
- 使用 `Future.microtask()` 异步初始化
- Token 注册在后台完成
- 通过 Stream 异步通知结果

```dart
// ✅ 优化后 - 不阻塞启动
void initialize(WidgetRef ref) {
  Future.microtask(() => _initializeAsync(ref));
}

// ❌ 优化前 - 阻塞启动
Future<void> initialize(WidgetRef ref) async {
  await _initializeAsync(ref);
}
```

**性能对比**:
- 优化前: 应用启动 + 推送初始化耗时 = 3-5s
- 优化后: 应用启动耗时 = 1-2s，推送初始化在后台并行执行

### 2. 避免重复上报

**问题**: Token 可能多次触发，导致重复上报

**解决方案**:
- 缓存上次上报的 Token
- 对比后再决定是否上报

```dart
// 避免重复上报
if (token.isEmpty || token == _lastReportedToken) {
  return;
}
_lastReportedToken = token;
```

**性能收益**:
- 减少不必要的网络请求
- 降低服务器压力

### 3. 平台检测优化

**问题**: 跨平台 SDK 可能在错误平台初始化

**解决方案**:
- 每个服务添加平台检查
- iOS 不初始化 Firebase
- Android 根据地区选择服务

```dart
// iOS - 仅使用 APNs
if (!Platform.isIOS) {
  debugPrint('APNs 推送服务仅支持 iOS 平台');
  return;
}

// Android - 根据地区选择
if (Platform.isIOS) {
  return PushChannel.apns;
}
final isChina = await isMainlandChina();
return isChina ? PushChannel.jpush : PushChannel.fcm;
```

### 4. 资源管理

**问题**: Stream 订阅可能导致内存泄漏

**解决方案**:
- Riverpod Provider 自动管理生命周期
- ref.onDispose 自动清理资源

```dart
final pushNotificationServiceProvider = FutureProvider((ref) async {
  final service = PushServiceFactory.create(channel);
  await service.initialize();

  // 自动清理
  ref.onDispose(() => service.dispose());

  return service;
});
```

## 快速开始

### 1. 在 `main.dart` 中初始化

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'features/im_v2/presentation/services/push_initializer.dart';

void main() {
  runApp(
    ProviderScope(
      child: MyApp(),
    ),
  );
}

class MyApp extends ConsumerStatefulWidget {
  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp> {
  @override
  void initState() {
    super.initState();

    // 初始化推送服务（不阻塞启动）
    WidgetsBinding.instance.addPostFrameCallback((_) {
      PushInitializer.initialize(ref);
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Light',
      home: HomePage(),
    );
  }
}
```

### 2. 用户登录时绑定

```dart
// 在登录成功后调用
Future<void> onLoginSuccess(WidgetRef ref, String userId) async {
  await PushInitializer.onUserLogin(ref, userId);
}
```

### 3. 用户登出时解绑

```dart
// 在登出时调用
Future<void> onLogout(WidgetRef ref) async {
  await PushInitializer.onUserLogout(ref);
}
```

## 通知导航

### 概述

当用户点击推送通知时，应用会自动打开并跳转到对应页面。`PushNavigationHandler` 负责处理推送通知的导航逻辑。

### 支持的通知类型

| 类型 | type 值 | 必需字段 | 跳转目标 |
|------|---------|---------|---------|
| 聊天消息 | `chat_message` | `conversation_jid` 或 `conversation_id` | 聊天会话页面 |
| 系统通知 | `system_notification` | `notification_id` (可选) | 通知中心 |
| 深链接 | `deep_link` | `deep_link` 或 `url` | 自定义页面 |
| 会话通知 | `conversation` | `conversation_jid` (可选) | 会话列表或指定会话 |

### 推送消息数据格式

服务端推送的数据应包含以下字段：

```json
{
  "title": "消息标题",
  "body": "消息内容",
  "data": {
    "type": "chat_message",
    "conversation_jid": "user@domain.com",
    "message_id": "msg_12345"
  }
}
```

### 各类型数据格式示例

#### 1. 聊天消息通知

```json
{
  "title": "张三",
  "body": "你好，在吗？",
  "data": {
    "type": "chat_message",
    "conversation_jid": "user123@chat.light.ai",
    "message_id": "msg_abc123"
  }
}
```

跳转结果：
- 有 `message_id`：`/chat/user123@chat.light.ai?message_id=msg_abc123`
- 无 `message_id`：`/chat/user123@chat.light.ai`

#### 2. 系统通知

```json
{
  "title": "系统消息",
  "body": "您有新的系统通知",
  "data": {
    "type": "system_notification",
    "notification_id": "notif_xyz789"
  }
}
```

跳转结果：
- 有 `notification_id`：`/notifications?id=notif_xyz789`
- 无 `notification_id`：`/notifications`

#### 3. 深链接

```json
{
  "title": "查看详情",
  "body": "点击查看更多内容",
  "data": {
    "type": "deep_link",
    "deep_link": "/profile/settings"
  }
}
```

跳转结果：`/profile/settings`

注意：深链接必须以 `/` 开头，否则会被视为无效并跳转到首页。

#### 4. 会话通知

```json
{
  "title": "新会话",
  "body": "您有新的对话",
  "data": {
    "type": "conversation",
    "conversation_jid": "group123@conference.light.ai"
  }
}
```

跳转结果：
- 有 `conversation_jid`：`/chat/group123@conference.light.ai`
- 无 `conversation_jid`：`/conversations`

### 初始化

推送导航处理器会在应用启动时自动初始化，无需手动调用：

```dart
// 已在 app.dart 中自动初始化
// 当用户登录后，PushNavigationHandler 会自动绑定到路由
```

### 处理待处理的通知

如果应用在未启动时收到通知，用户点击通知启动应用：

1. 通知会被暂存在 `_pendingNotification` 中
2. 当路由初始化完成后，自动处理该通知
3. 用户直接跳转到目标页面

```dart
// 自动处理逻辑（内部实现）
static void initialize(GoRouter router) {
  _router = router;
  _initialized = true;

  // 处理待处理的通知
  if (_pendingNotification != null) {
    final notification = _pendingNotification;
    _pendingNotification = null;
    handleNotificationTap(notification!);
  }
}
```

### 降级处理

当通知类型未识别或数据缺失时，会执行降级处理：

1. **优先级 1**：如果有 `conversation_jid`，跳转到对应聊天
2. **优先级 2**：跳转到首页 `/`

### 自定义通知处理

如需添加新的通知类型，修改 `push_navigation_handler.dart`：

```dart
switch (notificationType) {
  case 'chat_message':
    _handleChatMessage(message);
    break;

  // 添加新类型
  case 'custom_type':
    _handleCustomType(message);
    break;

  default:
    _handleDefault(message);
}

// 实现自定义处理方法
static void _handleCustomType(PushMessage message) {
  final customData = message.data['custom_field'] as String?;
  if (customData != null) {
    _router?.push('/custom/$customData');
  }
}
```

## 平台配置

### iOS 配置

#### 1. 上传 APNs Auth Key

1. 登录 [Apple Developer](https://developer.apple.com/)
2. 创建 APNs Auth Key (.p8 文件)
3. 将 Key ID 和 Team ID 配置到服务端

#### 2. Xcode 配置

在 Xcode 中启用推送能力：
- Target -> Signing & Capabilities
- 添加 "Push Notifications"
- 添加 "Background Modes" -> "Remote notifications"

#### 3. Info.plist

已自动配置，无需额外操作。

### Android 配置

#### 1. FCM 配置（海外用户）

1. 创建 [Firebase 项目](https://console.firebase.google.com/)
2. 下载 `google-services.json`
3. 放置到 `android/app/` 目录

#### 2. 极光配置（国内用户）

已配置 AppKey: `c1b5a8ca873592d19dded846`

在极光控制台配置：
- 包名: `ai.walkinlight.light`
- 上传 Android 推送证书

## API 说明

### 服务端接口

#### 注册推送设备

**请求**:
```http
POST /api/v2/notification-devices
Authorization: Bearer <access_token>

{
  "deviceId": "设备唯一标识",
  "platform": "ios|android",
  "pushProvider": "apns|fcm|jpush",
  "pushToken": "推送 Token",
  "deviceName": "设备名称（可选）",
  "deviceModel": "设备型号（可选）",
  "osVersion": "系统版本（可选）",
  "appVersion": "应用版本（可选）"
}
```

**响应**:
```json
{
  "id": "设备记录 ID",
  "deviceId": "设备唯一标识",
  "pushToken": "推送 Token",
  "createdAt": "2024-01-01T00:00:00Z",
  "updatedAt": "2024-01-01T00:00:00Z"
}
```

#### 注销推送设备

**请求**:
```http
DELETE /api/v2/notification-devices/{deviceId}
Authorization: Bearer <access_token>
```

### 客户端 API

#### 初始化

```dart
// 应用启动时调用一次
PushInitializer.initialize(ref);
```

#### 用户登录

```dart
// 登录成功后绑定用户 ID
await PushInitializer.onUserLogin(ref, userId);
```

#### 用户登出

```dart
// 登出时解除绑定
await PushInitializer.onUserLogout(ref);
```

## 测试指南

### iOS 测试

1. 使用真机（模拟器不支持推送）
2. 登录应用
3. 检查日志：`APNs Token: xxx...`
4. 从服务端发送测试推送

### Android 测试

#### 极光推送（国内）

1. 确认网络可访问极光服务器
2. 检查日志：`极光 RegistrationID: xxx...`
3. 使用极光控制台发送测试推送

#### FCM（海外）

1. 确认 `google-services.json` 已配置
2. 检查日志：`FCM Token: xxx...`
3. 使用 Firebase 控制台发送测试推送

## 故障排查

### iOS 无法收到推送

1. 检查 APNs Token 是否生成
2. 确认 Xcode 开启了推送能力
3. 验证服务端 APNs Auth Key 配置
4. 检查设备通知权限

### Android 无法收到推送

#### 极光推送

1. 检查 AppKey 是否正确
2. 确认包名匹配
3. 验证极光控制台配置

#### FCM

1. 检查 `google-services.json` 是否存在
2. 确认 Firebase 项目配置
3. 验证 Google Play Services 可用

### Token 未上报

1. 检查网络连接
2. 确认用户已登录（Authorization header）
3. 查看日志错误信息
4. 验证服务端接口可用

## 性能监控

### 关键指标

| 指标 | 目标 | 说明 |
|------|------|------|
| 应用启动时间 | < 2s | 推送初始化不应阻塞启动 |
| Token 上报成功率 | > 95% | 自动重试机制 |
| 推送到达率 | > 90% | 依赖推送服务质量 |
| 内存占用 | < 10MB | 推送服务总内存占用 |

### 日志监控

关键日志标识：
- `推送服务初始化完成` - 初始化成功
- `推送 Token 变化` - Token 刷新
- `推送设备注册成功` - 上报成功
- `推送设备注册失败` - 上报失败（会自动重试）

## 常见问题

**Q: iOS 需要 Firebase 吗？**
A: 不需要。iOS 直接使用原生 APNs，不依赖 Firebase。

**Q: Token 多久刷新一次？**
A: 由系统决定，通常在应用重装、系统更新后刷新。我们会自动监听并上报。

**Q: 如何测试推送？**
A: 使用各平台的推送测试工具：APNs Pusher (iOS)、极光控制台 (Android 国内)、Firebase 控制台 (Android 海外)。

**Q: 推送初始化失败怎么办？**
A: 不影响应用正常使用。Token 刷新时会自动重试上报。

**Q: 如何区分开发和生产环境？**
A: 极光推送自动根据 `kDebugMode` 区分。APNs 和 FCM 由服务端配置决定。
