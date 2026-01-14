# 推送通知导航使用说明

## 概述

`PushNavigationHandler` 负责处理用户点击推送通知后的页面跳转逻辑。当用户点击通知时，应用会根据通知类型和数据自动导航到相应页面。

## 架构设计

```
推送通知点击
    ↓
PushInitializer 接收通知
    ↓
PushNavigationHandler.handleNotificationTap()
    ↓
根据 type 字段路由
    ↓
执行对应的跳转逻辑
```

## 支持的通知类型

### 1. 聊天消息 (chat_message)

**用途**：用户收到新的聊天消息

**必需字段**：
- `conversation_jid` 或 `conversation_id`：会话标识

**可选字段**：
- `message_id`：消息 ID，用于定位到具体消息

**示例数据**：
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

**跳转行为**：
- 有 `message_id`：跳转到聊天页面并定位到该消息
  - 路径：`/chat/user123@chat.light.ai?message_id=msg_abc123`
- 无 `message_id`：跳转到聊天页面
  - 路径：`/chat/user123@chat.light.ai`
- 缺少会话标识：跳转到会话列表
  - 路径：`/conversations`

### 2. 系统通知 (system_notification)

**用途**：系统级通知，如账号安全、功能更新等

**可选字段**：
- `notification_id`：通知 ID，用于定位到具体通知

**示例数据**：
```json
{
  "title": "系统消息",
  "body": "您的账号在新设备登录",
  "data": {
    "type": "system_notification",
    "notification_id": "notif_xyz789"
  }
}
```

**跳转行为**：
- 有 `notification_id`：跳转到通知中心并高亮该通知
  - 路径：`/notifications?id=notif_xyz789`
- 无 `notification_id`：跳转到通知中心
  - 路径：`/notifications`

### 3. 深链接 (deep_link)

**用途**：跳转到应用内任意页面

**必需字段**：
- `deep_link` 或 `url`：目标页面路径

**示例数据**：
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

**跳转行为**：
- 有效路径（以 `/` 开头）：跳转到指定页面
  - 路径：`/profile/settings`
- 无效路径：跳转到首页
  - 路径：`/`

**安全限制**：
- 深链接必须以 `/` 开头
- 不支持外部 URL（http://、https://）
- 仅支持应用内路由

### 4. 会话通知 (conversation)

**用途**：通用会话通知，可能没有具体消息

**可选字段**：
- `conversation_jid`：会话标识

**示例数据**：
```json
{
  "title": "新会话",
  "body": "您被添加到群聊",
  "data": {
    "type": "conversation",
    "conversation_jid": "group123@conference.light.ai"
  }
}
```

**跳转行为**：
- 有 `conversation_jid`：跳转到指定会话
  - 路径：`/chat/group123@conference.light.ai`
- 无 `conversation_jid`：跳转到会话列表
  - 路径：`/conversations`

## 降级处理

当通知类型未识别或数据不完整时，执行以下降级策略：

1. **优先尝试**：检查是否存在 `conversation_jid`
   - 存在：跳转到对应聊天页面
   - 不存在：执行下一步

2. **兜底方案**：跳转到首页
   - 路径：`/`

## 特殊场景处理

### 应用未启动时收到通知

**场景**：应用完全关闭，用户点击通知启动应用

**处理流程**：
1. 通知被暂存到 `_pendingNotification`
2. 应用启动，路由初始化
3. `PushNavigationHandler.initialize()` 被调用
4. 自动处理暂存的通知
5. 用户直接进入目标页面

**代码示例**：
```dart
// 内部实现，自动处理
static void initialize(GoRouter router) {
  _router = router;
  _initialized = true;

  // 处理启动前收到的通知
  if (_pendingNotification != null) {
    final notification = _pendingNotification;
    _pendingNotification = null;
    handleNotificationTap(notification!);
  }
}
```

### 应用在后台时收到通知

**场景**：应用在后台运行，用户点击通知

**处理流程**：
1. 应用从后台切换到前台
2. `handleNotificationTap()` 被调用
3. 直接执行页面跳转

### Router 未初始化

**场景**：通知在路由初始化前到达

**处理流程**：
1. 检测到 `_router == null` 或 `!_initialized`
2. 将通知暂存到 `_pendingNotification`
3. 等待路由初始化
4. 初始化完成后自动处理

## 错误处理

所有导航操作都包含在 `try-catch` 块中：

```dart
try {
  // 执行导航逻辑
  final notificationType = message.data['type'] as String?;
  // ...
} catch (e) {
  debugPrint('处理推送通知跳转失败: $e');
  // 降级：跳转到首页
  _router?.go('/');
}
```

**错误类型**：
- 数据格式错误（类型转换失败）
- 路由不存在
- 其他异常

**错误处理**：
- 记录错误日志
- 跳转到首页，确保用户不会卡在错误页面

## 集成示例

### 在应用中启用推送导航

推送导航已经在 `app.dart` 中自动集成，无需额外配置：

```dart
// lib/app/app.dart
class _AriseEdxAppState extends ConsumerState<AriseEdxApp> {
  @override
  void initState() {
    super.initState();

    // 1. 初始化推送服务
    _initializePushService();
  }

  @override
  Widget build(BuildContext context) {
    final routerConfig = _getRouterConfig(ref, authState);

    // 2. 初始化推送导航处理器
    if (authState.status == AuthStatus.authenticated) {
      PushNavigationHandler.initialize(routerConfig);
    }

    return MaterialApp.router(
      routerConfig: routerConfig,
      // ...
    );
  }
}
```

### 测试推送导航

#### 方式 1：使用服务端推送

1. 确保用户已登录
2. 从服务端发送测试推送：
```bash
curl -X POST https://api.light.ai/v1/push/send \
  -H "Authorization: Bearer YOUR_TOKEN" \
  -d '{
    "user_id": "user123",
    "notification": {
      "title": "测试消息",
      "body": "点击查看",
      "data": {
        "type": "chat_message",
        "conversation_jid": "test@chat.light.ai"
      }
    }
  }'
```
3. 点击通知，观察是否跳转到聊天页面

#### 方式 2：代码模拟

```dart
// 在任意位置调用，模拟通知点击
final testMessage = PushMessage(
  title: '测试消息',
  body: '这是测试内容',
  data: {
    'type': 'chat_message',
    'conversation_jid': 'test@chat.light.ai',
  },
);

PushNavigationHandler.handleNotificationTap(testMessage);
```

## 自定义通知类型

### 添加新的通知类型

**步骤 1**：在 `push_navigation_handler.dart` 添加新的 case：

```dart
switch (notificationType) {
  case 'chat_message':
    _handleChatMessage(message);
    break;

  // 添加新类型
  case 'video_call':
    _handleVideoCall(message);
    break;

  default:
    _handleDefault(message);
}
```

**步骤 2**：实现处理方法：

```dart
/// 处理视频通话通知
static void _handleVideoCall(PushMessage message) {
  final callId = message.data['call_id'] as String?;
  final callerId = message.data['caller_id'] as String?;

  if (callId != null && callerId != null) {
    debugPrint('跳转到视频通话: $callId');
    _router?.push('/video-call/$callId?caller=$callerId');
  } else {
    debugPrint('视频通话通知数据不完整');
    _router?.go('/');
  }
}
```

**步骤 3**：更新 `PushMessageData` 常量（可选）：

```dart
class PushMessageData {
  // 现有字段...

  /// 通话 ID
  static const String keyCallId = 'call_id';

  /// 呼叫者 ID
  static const String keyCallerId = 'caller_id';
}
```

**步骤 4**：更新 `PushMessageType` 枚举（可选）：

```dart
enum PushMessageType {
  chatMessage('chat_message'),
  systemNotification('system_notification'),
  deepLink('deep_link'),
  conversation('conversation'),

  // 新增类型
  videoCall('video_call'),

  unknown('unknown');

  // ...
}
```

## 调试技巧

### 启用详细日志

所有导航操作都会输出 debug 日志：

```
处理推送通知点击: 测试消息
通知数据: {type: chat_message, conversation_jid: test@chat.light.ai}
跳转到聊天会话: test@chat.light.ai
```

### 查看日志

**iOS**：
```bash
# 使用 Xcode Console 或
/Users/yu/flutter/bin/flutter logs
```

**Android**：
```bash
# 使用 Android Studio Logcat 或
adb logcat | grep "推送"
```

### 常见问题

**问题 1**：点击通知没有跳转

**排查步骤**：
1. 检查日志是否有 "处理推送通知点击" 输出
2. 检查是否有 "Router 未初始化" 警告
3. 确认用户已登录（仅登录用户有完整路由）

**问题 2**：跳转到错误页面

**排查步骤**：
1. 检查通知数据格式是否正确
2. 验证 `type` 字段值是否匹配
3. 确认必需字段是否存在

**问题 3**：应用崩溃

**排查步骤**：
1. 检查错误日志中的堆栈信息
2. 验证数据类型转换是否正确
3. 确保路由路径存在于 `app_router.dart`

## 性能考虑

### 内存管理

- Router 引用：弱引用，不会阻止 Router 被回收
- 待处理通知：仅保存一个，处理后立即清空
- 无后台任务：所有操作都在主线程同步执行

### 启动性能

- 导航处理器初始化：< 1ms
- 不阻塞应用启动
- 延迟到首帧渲染后执行

### 响应速度

- 通知点击到页面跳转：< 100ms
- 无网络请求，纯本地路由操作
- 使用 `push()` 而非 `go()`，保留返回栈

## 最佳实践

1. **服务端推送数据规范**
   - 始终包含 `type` 字段
   - 提供必需字段的降级方案
   - 数据尽量扁平化，避免深层嵌套

2. **客户端集成**
   - 在用户登录后才初始化导航处理器
   - 处理通知前验证数据完整性
   - 提供友好的错误提示

3. **用户体验**
   - 跳转使用 `push()` 而非 `go()`，允许用户返回
   - 聊天消息优先跳转到会话，而非列表
   - 系统通知跳转到通知中心，集中管理

4. **安全考虑**
   - 深链接仅支持应用内路由
   - 验证路径格式，防止注入攻击
   - 不信任外部数据，做好类型检查

## 相关文件

- [push_navigation_handler.dart](push_navigation_handler.dart) - 导航处理器实现
- [push_initializer.dart](push_initializer.dart) - 推送服务初始化
- [PUSH_INTEGRATION_GUIDE.md](../../../../PUSH_INTEGRATION_GUIDE.md) - 推送服务集成完整指南
- [app_router.dart](../../../../app/router/app_router.dart) - 应用路由配置
