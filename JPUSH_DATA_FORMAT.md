# 极光推送（JPush）原始数据格式详解

## 📋 概述

本文档详细说明极光推送 SDK 在不同回调中返回的原始数据格式，帮助开发者正确解析推送消息。

## 🔍 关键发现

### ⚠️ 重要警告

极光推送的 `onOpenNotification` 回调中，**自定义数据不在顶层**，而是嵌套在 `extras['cn.jpush.android.EXTRA']` 中！

```dart
// ❌ 错误的做法
final data = message['cn.jpush.android.EXTRA'];  // 返回 null

// ✅ 正确的做法
final data = message['extras']['cn.jpush.android.EXTRA'];  // 返回自定义数据
```

---

## 📱 Android 平台数据格式

### 1. onOpenNotification 回调（用户点击通知）

这是用户点击通知栏消息时触发的回调，数据格式如下：

```dart
{
  // 通知基本信息（顶层字段）
  'alert': '系统维护通知',        // 通知内容
  'title': '系统维护通知',       // 通知标题

  // 自定义数据（嵌套在 extras 中）
  'extras': {
    // 极光内部字段
    'cn.jpush.android.ALERT_TYPE': -1,
    'cn.jpush.android.MSG_ID': '181028181176952658',
    'cn.jpush.android.NOTIFICATION_ID': '519308152',

    // ⭐ 自定义数据在这里！
    'cn.jpush.android.EXTRA': {
      'notificationId': 54,
      'type': 'system_notification',
      'category': 'announcement',
      'priority': 2
    }
  }
}
```

#### 字段说明

| 字段路径 | 类型 | 说明 | 示例 |
|---------|------|------|------|
| `alert` | String | 通知内容 | "系统维护通知" |
| `title` | String | 通知标题 | "系统维护通知" |
| `extras` | Map | 扩展数据容器 | {...} |
| `extras['cn.jpush.android.ALERT_TYPE']` | int | 极光消息类型 | -1 |
| `extras['cn.jpush.android.MSG_ID']` | String | 极光消息 ID | "181028181..." |
| `extras['cn.jpush.android.NOTIFICATION_ID']` | String | 极光通知 ID | "519308152" |
| `extras['cn.jpush.android.EXTRA']` | Map | **自定义数据（关键！）** | {...} |

#### 自定义数据字段（cn.jpush.android.EXTRA）

这是服务端推送时设置的自定义字段：

```json
{
  "notificationId": 54,              // 通知记录ID（业务层）
  "type": "system_notification",     // 通知类型
  "category": "announcement",        // 通知分类
  "priority": 2                      // 优先级
}
```

### 2. onReceiveNotification 回调（接收通知）

应用在前台时接收到通知的回调：

```dart
{
  'alert': '你有一条新消息',
  'title': '新消息',
  'extras': {
    'cn.jpush.android.ALERT_TYPE': -1,
    'cn.jpush.android.MSG_ID': '...',
    'cn.jpush.android.NOTIFICATION_ID': '...',
    'cn.jpush.android.EXTRA': {
      'type': 'chat_message',
      'conversationId': '123456',
      'senderId': '789'
    }
  }
}
```

### 3. onReceiveMessage 回调（自定义消息）

接收自定义消息（不显示通知栏）：

```dart
{
  'message': '{"type":"custom","data":"..."}',  // 消息内容
  'extras': {
    'cn.jpush.android.MSG_ID': '...',
    'custom_field1': 'value1',
    'custom_field2': 'value2'
  }
}
```

---

## 🍎 iOS 平台数据格式

### APNs 推送数据格式

iOS 使用 APNs，数据格式不同：

```dart
{
  'alert': {
    'title': '系统维护通知',
    'body': '系统将于今晚维护'
  },
  'badge': 1,
  'sound': 'default',
  'category': 'NOTIFICATION_CATEGORY',

  // 自定义数据（直接在顶层）
  'notificationId': 54,
  'type': 'system_notification',
  'category': 'announcement',
  'priority': 2
}
```

**关键区别**：
- iOS 的自定义数据直接在 `aps` 字段外的顶层
- 不需要从嵌套的 `EXTRA` 中提取

---

## 🔧 正确的解析方式

### 完整解析代码

```dart
factory PushMessage.fromJPush(Map<String, dynamic> message) {
  final data = <String, dynamic>{};

  // 1. 获取 extras 字段
  final extras = message['extras'];
  if (extras != null && extras is Map) {

    // 2. 从 extras 中提取 cn.jpush.android.EXTRA
    final androidExtra = extras['cn.jpush.android.EXTRA'];

    if (androidExtra != null && androidExtra is Map) {
      // 3. 遍历自定义数据
      for (final entry in androidExtra.entries) {
        final key = entry.key.toString();
        final value = entry.value;
        data[key] = value;
      }
    } else {
      // 降级处理：直接使用 extras 的所有字段
      for (final entry in extras.entries) {
        final key = entry.key.toString();
        // 跳过极光内部字段
        if (!key.startsWith('cn.jpush.android.')) {
          data[key] = entry.value;
        }
      }
    }
  }

  return PushMessage(
    title: message['title'] as String?,
    body: message['alert'] as String?,
    data: data,  // 解析后的自定义数据
    collapseKey: null,
    sentTime: DateTime.now(),
  );
}
```

### 解析流程图

```
message (Map)
    ├── 'alert' (String) ← 通知内容
    ├── 'title' (String) ← 通知标题
    └── 'extras' (Map)
            ├── 'cn.jpush.android.ALERT_TYPE' (int) ← 忽略
            ├── 'cn.jpush.android.MSG_ID' (String) ← 忽略
            ├── 'cn.jpush.android.NOTIFICATION_ID' (String) ← 忽略
            └── 'cn.jpush.android.EXTRA' (Map) ⭐ 提取这里
                    ├── 'notificationId' (int) ← 提取
                    ├── 'type' (String) ← 提取
                    ├── 'category' (String) ← 提取
                    └── 'priority' (int) ← 提取
```

---

## 🚨 常见错误

### 错误 1: 直接从顶层获取 cn.jpush.android.EXTRA

```dart
// ❌ 错误
final androidExtra = message['cn.jpush.android.EXTRA'];
// 返回 null，因为这个字段不在顶层
```

**原因**: `cn.jpush.android.EXTRA` 嵌套在 `extras` 中，不在顶层。

### 错误 2: 类型转换错误

```dart
// ❌ 错误
final extras = message['extras'] as Map<String, dynamic>;
// 可能抛出类型转换异常，因为实际类型是 Map<dynamic, dynamic>
```

**正确做法**:
```dart
// ✅ 正确
final extras = message['extras'];
if (extras != null && extras is Map) {
  // 安全地遍历
}
```

### 错误 3: 忽略极光内部字段

```dart
// ❌ 错误 - 包含了内部字段
for (final entry in extras.entries) {
  data[entry.key.toString()] = entry.value;
}

// ✅ 正确 - 过滤内部字段
for (final entry in extras.entries) {
  final key = entry.key.toString();
  if (!key.startsWith('cn.jpush.android.')) {
    data[key] = entry.value;
  }
}
```

---

## 📊 服务端推送格式

### 极光 REST API 推送示例

要让客户端收到正确格式的数据，服务端需要这样构造推送：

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
        "notificationId": 54,
        "type": "system_notification",
        "category": "announcement",
        "priority": 2
      }
    },
    "ios": {
      "alert": {
        "title": "系统维护通知",
        "body": "系统将于今晚维护"
      },
      "extras": {
        "notificationId": 54,
        "type": "system_notification",
        "category": "announcement",
        "priority": 2
      }
    }
  }
}
```

**关键点**：
- `extras` 中的自定义字段会被极光包装到 `cn.jpush.android.EXTRA` 中
- Android 和 iOS 需要分别设置 `extras`
- 字段类型要保持一致（int、String 等）

---

## 🧪 调试技巧

### 1. 打印完整的原始数据

```dart
onOpenNotification: (Map<String, dynamic> message) async {
  // 打印完整消息
  Logger.debug('📬 原始 message: $message');
  Logger.debug('📬 message.keys: ${message.keys.toList()}');
  Logger.debug('📬 message.runtimeType: ${message.runtimeType}');

  // 检查各个字段
  Logger.debug('📬 message["cn.jpush.android.EXTRA"]: ${message["cn.jpush.android.EXTRA"]}');
  Logger.debug('📬 message["extras"]: ${message["extras"]}');

  final extras = message['extras'];
  if (extras is Map) {
    Logger.debug('📬 extras["cn.jpush.android.EXTRA"]: ${extras["cn.jpush.android.EXTRA"]}');
  }
}
```

### 2. 验证解析结果

```dart
final pushMessage = PushMessage.fromJPush(message);
Logger.debug('📬 解析后 data: ${pushMessage.data}');
Logger.debug('📬 data.keys: ${pushMessage.data.keys.toList()}');
Logger.debug('📬 type 字段: ${pushMessage.data['type']}');
```

### 3. 使用 Talker 查看日志

在应用中打开 Talker 日志查看器：
- 搜索 `📬` 过滤推送相关日志
- 搜索 `fromJPush` 查看解析过程
- 搜索 `cn.jpush.android.EXTRA` 查看原始数据

---

## 📖 参考文档

### 极光官方文档
- [Android SDK 集成指南](https://docs.jiguang.cn/jpush/client/Android/android_sdk)
- [iOS SDK 集成指南](https://docs.jiguang.cn/jpush/client/iOS/ios_sdk)
- [REST API 文档](https://docs.jiguang.cn/jpush/server/push/rest_api_v3_push)

### 相关代码文件
- `lib/features/im_v2/data/services/push/push_message.dart` - 数据解析
- `lib/features/im_v2/data/services/push/jpush_service.dart` - 极光服务
- `lib/features/im_v2/presentation/services/push_navigation_handler.dart` - 导航处理

---

## 📝 版本历史

| 版本 | 日期 | 说明 |
|-----|------|------|
| 1.0.0 | 2026-01-13 | 初始版本 |
| 1.1.0 | 2026-01-13 | 修复数据解析问题，更新文档 |

---

## ✅ 检查清单

使用本文档时，确保：

- [ ] 理解 `cn.jpush.android.EXTRA` 的嵌套位置
- [ ] 使用类型安全的方式访问 Map
- [ ] 过滤极光内部字段（`cn.jpush.android.*`）
- [ ] 添加降级处理逻辑
- [ ] 打印调试日志验证解析结果
- [ ] 服务端推送时正确设置 `extras` 字段
- [ ] 测试 Android 和 iOS 两个平台
- [ ] 处理类型转换（int ↔ String）

---

**作者**: Claude Sonnet 4.5
**最后更新**: 2026-01-13
