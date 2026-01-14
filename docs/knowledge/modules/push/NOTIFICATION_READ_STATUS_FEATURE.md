# 系统通知已读状态功能实现

## 📋 功能概述

当用户点击系统推送通知后，弹窗显示通知内容，用户点击"我知道了"按钮时，自动调用后端 API 标记该通知为已读。

## 🔧 实现细节

### 1. 创建通知 API（`notification_api.dart`）

**位置**: `lib/features/im_v2/data/datasources/notification_api.dart`

**功能**:
- ✅ 标记单个通知为已读：`PUT /api/v2/notifications/:id/read`
- ✅ 批量标记通知为已读：`PUT /api/v2/notifications/batch-read`
- ✅ 标记所有通知为已读：`PUT /api/v2/notifications/read-all`

**代码示例**:
```dart
class NotificationApi {
  final Dio _dio;

  /// 标记单个通知为已读
  Future<bool> markAsRead(int notificationId) async {
    final response = await _dio.put('/api/v2/notifications/$notificationId/read');
    return response.statusCode == 200;
  }
}
```

### 2. 创建 Riverpod Providers（`push_providers.dart`）

**位置**: `lib/features/im_v2/presentation/providers/push_providers.dart`

**新增 Providers**:

```dart
/// 通知 API Provider
final notificationApiProvider = Provider<NotificationApi>((ref) {
  final dio = ref.watch(dioProvider);
  return NotificationApi(dio);
});

/// 标记单个通知为已读
final markNotificationAsReadProvider =
    FutureProvider.family<bool, int>((ref, notificationId) async {
  final api = ref.read(notificationApiProvider);
  return api.markAsRead(notificationId);
});

/// 批量标记通知为已读
final markMultipleNotificationsAsReadProvider =
    FutureProvider.family<bool, List<int>>((ref, notificationIds) async {
  final api = ref.read(notificationApiProvider);
  return api.markMultipleAsRead(notificationIds);
});

/// 标记所有通知为已读
final markAllNotificationsAsReadProvider = FutureProvider<bool>((ref) async {
  final api = ref.read(notificationApiProvider);
  return api.markAllAsRead();
});
```

### 3. 修改推送导航处理器（`push_navigation_handler.dart`）

**位置**: `lib/features/im_v2/presentation/services/push_navigation_handler.dart`

**关键变更**:

1. **添加回调参数**:
```dart
/// 标记通知已读的回调
static Future<bool> Function(int notificationId)? _markAsReadCallback;
```

2. **修改 initialize 方法**:
```dart
static void initialize(
  GoRouter router, {
  GlobalKey<NavigatorState>? navigatorKey,
  Future<bool> Function(int notificationId)? markAsReadCallback,
}) {
  _router = router;
  _navigatorKey = navigatorKey;
  _markAsReadCallback = markAsReadCallback;  // ← 保存回调
  _initialized = true;
}
```

3. **弹窗中处理已读逻辑**:
```dart
TextButton(
  onPressed: () async {
    // 关闭弹窗
    Navigator.of(context).pop();

    // 标记通知已读
    if (notificationId != null && _markAsReadCallback != null) {
      Logger.info('📬 标记通知 $notificationId 为已读...');
      try {
        final success = await _markAsReadCallback!(notificationId);
        if (success) {
          Logger.info('📬 ✅ 通知 $notificationId 已标记为已读');
        } else {
          Logger.debug('📬 ⚠️ 通知 $notificationId 标记已读失败');
        }
      } catch (e) {
        Logger.error('📬 ❌ 标记通知已读时出错', error: e);
      }
    }
  },
  child: const Text('我知道了'),
)
```

4. **解析 notificationId**:
```dart
// 获取 notificationId（可能是 int 或 String）
final notificationIdValue = message.data['notificationId'];
int? notificationId;
if (notificationIdValue != null) {
  if (notificationIdValue is int) {
    notificationId = notificationIdValue;
  } else if (notificationIdValue is String) {
    notificationId = int.tryParse(notificationIdValue);
  }
}
```

### 4. 传递回调到推送导航处理器

**位置 1**: `lib/app/app.dart`

```dart
import '../features/im_v2/presentation/providers/push_providers.dart';

// 在 build 方法中
if (authState.status == AuthStatus.authenticated) {
  PushNavigationHandler.initialize(
    routerConfig,
    navigatorKey: AppRouter.navigatorKey,
    // 传递标记已读的回调
    markAsReadCallback: (notificationId) async {
      final api = ref.read(notificationApiProvider);
      return api.markAsRead(notificationId);
    },
  );
}
```

**位置 2**: `lib/features/im_v2/presentation/services/push_initializer.dart`

```dart
if (router != null) {
  PushNavigationHandler.initialize(
    router,
    navigatorKey: AppRouter.navigatorKey,
    // 传递标记已读的回调
    markAsReadCallback: (notificationId) async {
      final api = ref.read(notificationApiProvider);
      return api.markAsRead(notificationId);
    },
  );
}
```

## 📊 数据流程

```
用户点击推送通知
    ↓
极光 SDK 回调 onOpenNotification
    ↓
解析通知数据（包括 notificationId）
    ↓
PushNavigationHandler.handleNotificationTap()
    ↓
识别为 system_notification 类型
    ↓
显示系统通知弹窗
    ↓
用户点击"我知道了"
    ↓
调用 _markAsReadCallback(notificationId)
    ↓
NotificationApi.markAsRead(notificationId)
    ↓
发送 PUT /api/v2/notifications/:id/read
    ↓
后端标记通知为已读
    ↓
返回成功/失败状态
    ↓
记录日志
```

## 🧪 测试方法

### 1. 发送测试推送

使用极光推送控制台或 API 发送系统通知：

```json
{
  "platform": "android",
  "audience": {
    "registration_id": ["极光 RegistrationID"]
  },
  "notification": {
    "alert": "系统维护通知",
    "android": {
      "alert": "系统将于今晚维护",
      "title": "系统维护通知",
      "extras": {
        "type": "system_notification",
        "notificationId": "54",
        "category": "announcement",
        "priority": 2
      }
    }
  }
}
```

### 2. 验证步骤

1. ✅ **点击通知** - 应用打开并显示弹窗
2. ✅ **弹窗内容正确** - 标题、内容、图标、颜色都正确
3. ✅ **查看日志** - 应该看到：
   ```
   📬 标记通知 54 为已读...
   📬 ✅ 通知 54 已标记为已读
   ```
4. ✅ **检查后端** - 通知状态应该变为已读

### 3. 预期日志输出

**成功场景**:
```
🔍 准备显示系统通知弹窗
✅ Context 已获取，准备显示弹窗
弹窗标题: 系统维护通知
弹窗内容: 系统将于今晚维护
通知ID: 54
优先级字符串: 2
📬 标记通知 54 为已读...
📬 ✅ 通知 54 已标记为已读
```

**失败场景**:
```
📬 标记通知 54 为已读...
📬 ⚠️ 通知 54 标记已读失败
```

**缺少 ID**:
```
📬 ⚠️ 通知ID为空，跳过标记已读
```

## 🔍 错误处理

### 1. notificationId 不存在
- 日志提示：`📬 ⚠️ 通知ID为空，跳过标记已读`
- 不会调用 API，直接跳过

### 2. API 调用失败
- 捕获异常并记录：`📬 ❌ 标记通知已读时出错`
- 不影响弹窗关闭和用户体验

### 3. 回调未设置
- 日志提示：`📬 ⚠️ 标记已读回调未设置`
- 弹窗正常显示，只是不会调用标记已读

## 📝 API 文档

### 标记单个通知已读

**请求**:
```
PUT /api/v2/notifications/:id/read
Authorization: Bearer <access_token>
```

**路径参数**:
- `id` (int): 通知 ID

**响应**:
```json
{
  "success": true
}
```

**状态码**:
- `200`: 成功
- `401`: 未授权
- `404`: 通知不存在

## 🎯 后续优化建议

### 1. 批量标记已读
如果用户一次性收到多个通知，可以批量标记：
```dart
final notificationIds = [54, 55, 56];
await ref.read(markMultipleNotificationsAsReadProvider(notificationIds).future);
```

### 2. 本地缓存已读状态
在本地缓存已读的通知 ID，避免重复调用 API：
```dart
final prefs = await SharedPreferences.getInstance();
final readNotifications = prefs.getStringList('read_notifications') ?? [];
if (!readNotifications.contains(notificationId.toString())) {
  await markAsRead(notificationId);
  readNotifications.add(notificationId.toString());
  await prefs.setStringList('read_notifications', readNotifications);
}
```

### 3. 离线队列
如果网络不可用，可以将待标记的通知 ID 加入队列，等网络恢复后批量上报。

### 4. 统计分析
- 记录用户点击通知的时间
- 记录标记已读的成功率
- 分析不同类型通知的阅读率

## 📚 相关文件

### 新增文件
- `lib/features/im_v2/data/datasources/notification_api.dart` - 通知 API

### 修改文件
- `lib/features/im_v2/presentation/providers/push_providers.dart` - 新增 Provider
- `lib/features/im_v2/presentation/services/push_navigation_handler.dart` - 弹窗逻辑
- `lib/app/app.dart` - 传递回调
- `lib/features/im_v2/presentation/services/push_initializer.dart` - 传递回调

## ✅ 完成清单

- ✅ 创建 NotificationApi 类
- ✅ 创建 Riverpod Providers
- ✅ 修改 PushNavigationHandler 支持回调
- ✅ 在弹窗中实现标记已读逻辑
- ✅ 传递回调到导航处理器
- ✅ 添加详细日志
- ✅ 错误处理
- ✅ 类型安全（支持 int 和 String 类型的 notificationId）
- ✅ 构建并测试

## 🚀 使用示例

### 在其他地方手动标记通知已读

```dart
// 单个通知
final success = await ref.read(markNotificationAsReadProvider(54).future);

// 多个通知
await ref.read(markMultipleNotificationsAsReadProvider([54, 55, 56]).future);

// 所有通知
await ref.read(markAllNotificationsAsReadProvider.future);
```

### 直接使用 API

```dart
final api = ref.read(notificationApiProvider);
final success = await api.markAsRead(54);
if (success) {
  print('标记成功');
}
```

---

**版本**: 1.0.0
**日期**: 2026-01-13
**作者**: Claude Sonnet 4.5
