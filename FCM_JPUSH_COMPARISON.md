# FCM vs JPush 推送数据格式对比

## 📋 概述

本文档对比 FCM（Firebase Cloud Messaging）和极光推送（JPush）的数据格式差异，帮助开发者理解为什么需要不同的解析逻辑。

---

## 🔍 核心差异总结

| 特性 | FCM | JPush |
|-----|-----|-------|
| **数据位置** | 直接在 `data` 字段 | 嵌套在 `extras['cn.jpush.android.EXTRA']` |
| **数据结构** | ⭐ 简单扁平 | ❌ 复杂嵌套 |
| **解析难度** | ✅ 容易 | ⚠️ 需要特殊处理 |
| **平台** | Android + iOS | Android + iOS |
| **适用区域** | 海外 | 国内 |

---

## 📱 FCM 数据格式

### 1. 数据结构（简单）

```dart
RemoteMessage {
  messageId: '0:1234567890%abcdef',

  // 通知内容（可选）
  notification: {
    title: '系统维护通知',
    body: '系统将于今晚维护'
  },

  // ⭐ 自定义数据直接在这里！
  data: {
    'notificationId': '54',
    'type': 'system_notification',
    'category': 'announcement',
    'priority': '2'
  },

  collapseKey: 'notification_54',
  sentTime: DateTime(2026, 1, 13, 16, 30)
}
```

### 2. 解析代码（简单）

```dart
factory PushMessage.fromFcmData({
  String? title,
  String? body,
  required Map<String, dynamic> data,  // ← 直接使用，无需额外处理
  String? collapseKey,
  DateTime? sentTime,
}) {
  return PushMessage(
    title: title,
    body: body,
    data: data,  // 直接使用！
    collapseKey: collapseKey,
    sentTime: sentTime,
  );
}
```

### 3. 特点

✅ **优点**：
- 数据结构简单，易于理解
- 自定义数据直接可用
- 不需要额外的解析逻辑
- 官方文档清晰

⚠️ **注意事项**：
- 所有自定义字段都是 String 类型
- 需要手动转换类型（如 int、bool）

---

## 📱 JPush 数据格式

### 1. 数据结构（复杂嵌套）

```dart
{
  // 通知内容（顶层）
  'alert': '系统维护通知',
  'title': '系统维护通知',

  // 自定义数据（嵌套在 extras 中）
  'extras': {
    // ❌ 极光内部字段（需要过滤）
    'cn.jpush.android.ALERT_TYPE': -1,
    'cn.jpush.android.MSG_ID': '181028181176952658',
    'cn.jpush.android.NOTIFICATION_ID': '519308152',

    // ⭐ 自定义数据在这里！
    'cn.jpush.android.EXTRA': {
      'notificationId': 54,         // ← 注意：int 类型
      'type': 'system_notification',
      'category': 'announcement',
      'priority': 2                 // ← 注意：int 类型
    }
  }
}
```

### 2. 解析代码（需要特殊处理）

```dart
factory PushMessage.fromJPush(Map<String, dynamic> message) {
  final data = <String, dynamic>{};

  // 第一步：获取 extras
  final extras = message['extras'];
  if (extras != null && extras is Map) {

    // 第二步：从 extras 中提取 cn.jpush.android.EXTRA
    final androidExtra = extras['cn.jpush.android.EXTRA'];
    if (androidExtra != null && androidExtra is Map) {

      // 第三步：遍历自定义数据
      for (final entry in androidExtra.entries) {
        final key = entry.key.toString();
        final value = entry.value;
        data[key] = value;  // 终于得到自定义数据！
      }
    } else {
      // 降级处理：使用 extras 的所有字段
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
    data: data,
    collapseKey: null,
    sentTime: DateTime.now(),
  );
}
```

### 3. 特点

✅ **优点**：
- 支持多种数据类型（int、String、bool）
- 国内推送稳定可靠
- 支持厂商推送通道

❌ **缺点**：
- 数据结构复杂，嵌套深
- 需要特殊的解析逻辑
- 包含大量内部字段需要过滤
- 文档不够清晰

---

## 🔧 服务端推送格式对比

### FCM 推送格式

```json
{
  "message": {
    "token": "FCM_DEVICE_TOKEN",
    "notification": {
      "title": "系统维护通知",
      "body": "系统将于今晚维护"
    },
    "data": {
      "notificationId": "54",
      "type": "system_notification",
      "category": "announcement",
      "priority": "2"
    },
    "android": {
      "priority": "high"
    }
  }
}
```

**关键点**：
- ✅ `data` 字段直接包含自定义数据
- ✅ 所有字段都是 String 类型
- ✅ 结构简单清晰

### JPush 推送格式

```json
{
  "platform": "android",
  "audience": {
    "registration_id": ["JPUSH_REGISTRATION_ID"]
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
    }
  }
}
```

**关键点**：
- ⚠️ `extras` 中的数据会被包装到 `cn.jpush.android.EXTRA` 中
- ✅ 支持多种数据类型（int、String、bool）
- ⚠️ 客户端需要额外解析

---

## 📊 解析流程对比

### FCM 解析流程（简单）

```
RemoteMessage
    ├── notification (可选)
    │   ├── title
    │   └── body
    └── data ⭐ 直接使用
            ├── notificationId
            ├── type
            ├── category
            └── priority
```

**步骤**：
1. 获取 `message.data`
2. 直接使用，无需转换
3. 完成！

### JPush 解析流程（复杂）

```
message
    ├── alert
    ├── title
    └── extras
            ├── cn.jpush.android.ALERT_TYPE (忽略)
            ├── cn.jpush.android.MSG_ID (忽略)
            ├── cn.jpush.android.NOTIFICATION_ID (忽略)
            └── cn.jpush.android.EXTRA ⭐ 提取这里
                    ├── notificationId
                    ├── type
                    ├── category
                    └── priority
```

**步骤**：
1. 获取 `message['extras']`
2. 从 extras 中获取 `cn.jpush.android.EXTRA`
3. 遍历 `cn.jpush.android.EXTRA` 提取数据
4. 过滤极光内部字段
5. 完成！

---

## 🚨 常见错误对比

### FCM 常见错误

#### 错误 1: 类型转换
```dart
// ❌ 错误 - FCM 的数据都是 String
final priority = data['priority'] as int;  // 运行时错误！

// ✅ 正确
final priority = int.tryParse(data['priority'] ?? '0');
```

#### 错误 2: null 处理
```dart
// ❌ 错误 - 可能为 null
final type = data['type'];  // 可能为 null

// ✅ 正确
final type = data['type'] ?? 'unknown';
```

### JPush 常见错误

#### 错误 1: 直接访问 EXTRA
```dart
// ❌ 错误 - EXTRA 不在顶层
final data = message['cn.jpush.android.EXTRA'];  // 返回 null

// ✅ 正确
final extras = message['extras'];
final data = extras['cn.jpush.android.EXTRA'];
```

#### 错误 2: 未过滤内部字段
```dart
// ❌ 错误 - 包含了内部字段
for (final entry in extras.entries) {
  data[entry.key] = entry.value;
}

// ✅ 正确 - 过滤内部字段
for (final entry in extras.entries) {
  if (!entry.key.toString().startsWith('cn.jpush.android.')) {
    data[entry.key.toString()] = entry.value;
  }
}
```

---

## 🧪 测试建议

### FCM 测试

1. **发送测试推送**：
```bash
curl -X POST https://fcm.googleapis.com/v1/projects/YOUR_PROJECT/messages:send \
  -H "Authorization: Bearer YOUR_ACCESS_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{
    "message": {
      "token": "DEVICE_TOKEN",
      "data": {
        "notificationId": "54",
        "type": "system_notification"
      }
    }
  }'
```

2. **验证数据**：
```dart
// FCM 现在有详细的调试日志，覆盖完整流程：

// 接收阶段 - 查看原始消息
Logger.info('📬 FCM 通知点击 (实例ID: $_instanceId)');
Logger.debug('📬 原始 message.messageId: ${message.messageId}');
Logger.debug('📬 message.data: ${message.data}');
Logger.debug('📬 message.data["type"]: ${message.data["type"]}');

// 解析阶段 - 查看转换过程
Logger.debug('🔄 _convertMessage 开始转换');
Logger.debug('🔄 data: ${message.data}');

// 处理阶段 - 查看 Stream 状态
Logger.debug('📬 _messageOpenedController.hasListener: ${_messageOpenedController.hasListener}');
Logger.debug('📬 消息已添加到 _messageOpenedController Stream');
```

### JPush 测试

1. **发送测试推送**：使用极光推送控制台或 REST API

2. **验证数据**：
```dart
// 检查原始数据
Logger.debug('原始 message: $message');
Logger.debug('extras: ${message['extras']}');
Logger.debug('EXTRA: ${message['extras']['cn.jpush.android.EXTRA']}');

// 检查解析结果
final pushMessage = PushMessage.fromJPush(message);
Logger.debug('解析后 data: ${pushMessage.data}');
Logger.debug('type: ${pushMessage.data['type']}');  // 应该是 "system_notification"
```

---

## ✅ 最佳实践

### 1. 统一数据类型处理

```dart
// 在 PushNavigationHandler 中统一处理类型转换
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

### 2. 详细的日志记录 ⭐ 已实现

```dart
// FCM 和 JPush 现在都有完整的调试日志系统
// 覆盖：接收 → 解析 → 处理 三个阶段

// 接收阶段
Logger.info('📬 FCM/JPush 通知点击 (实例ID: $_instanceId)');
Logger.debug('📬 原始消息数据...');

// 解析阶段
Logger.debug('🔄 _convertMessage 开始转换');
Logger.debug('🔄 转换参数...');

// 处理阶段
Logger.debug('📬 Stream 状态检查...');
Logger.debug('📬 消息已添加到 Stream');
```

### 3. 错误处理

```dart
try {
  final pushMessage = PushMessage.fromJPush(message);
  // 处理消息
} catch (e, stackTrace) {
  Logger.error('解析推送消息失败', error: e, stackTrace: stackTrace);
}
```

---

## 📚 相关文档

### FCM
- [官方文档](https://firebase.google.com/docs/cloud-messaging)
- [数据消息格式](https://firebase.google.com/docs/cloud-messaging/concept-options#data_messages)
- [通知消息格式](https://firebase.google.com/docs/cloud-messaging/concept-options#notifications)

### JPush
- [官方文档](https://docs.jiguang.cn/jpush/guideline/intro/)
- [Android SDK](https://docs.jiguang.cn/jpush/client/Android/android_sdk)
- [REST API](https://docs.jiguang.cn/jpush/server/push/rest_api_v3_push)

### 本项目文档
- [JPUSH_DATA_FORMAT.md](JPUSH_DATA_FORMAT.md) - 极光推送数据格式详解
- [PUSH_DEBUG_GUIDE.md](PUSH_DEBUG_GUIDE.md) - 推送调试指南

---

## 📝 总结

### FCM 的优势
- ✅ 数据结构简单
- ✅ 解析逻辑直观
- ✅ 国际化支持好
- ✅ 官方文档完善

### JPush 的优势
- ✅ 国内推送稳定
- ✅ 支持多种数据类型
- ✅ 厂商推送通道
- ✅ 功能丰富

### 选择建议
- **国内用户** → JPush
- **海外用户** → FCM
- **双端支持** → 两者都集成（本项目方案）

---

## 🆕 最新改进 (2026-01-13)

### FCM 调试日志增强

FCM 推送服务现在与 JPush 拥有同等级别的详细调试日志：

**新增功能**：
- ✅ 实例 ID 跟踪（解决多实例调试问题）
- ✅ 接收阶段日志（原始 RemoteMessage 完整信息）
- ✅ 解析阶段日志（_convertMessage 转换过程）
- ✅ 处理阶段日志（Stream 状态检查）
- ✅ 错误捕获和日志（try-catch 包裹所有关键流程）

**日志覆盖**：
1. **前台消息** (onMessage)：4 个步骤
2. **通知点击** (onMessageOpenedApp)：7 个步骤
3. **启动消息** (getInitialMessage)：4 个步骤

**使用建议**：
在 Talker 日志查看器中搜索：
- `📬 FCM` - 查看所有 FCM 推送日志
- `🔄` - 查看消息转换过程
- `实例ID` - 追踪特定实例的消息流

这使得 FCM 和 JPush 的调试体验完全一致，便于对比分析两种推送服务的行为。

---

**作者**: Claude Sonnet 4.5
**最后更新**: 2026-01-13
