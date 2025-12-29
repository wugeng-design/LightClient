# Debug Tools 使用指南

> AriseEdx 调试工具完整指南

## 概览

本项目集成了三个调试工具，覆盖不同的调试场景：

| 工具 | 用途 | 触发方式 |
|------|------|----------|
| **enterprise_state_inspector** | Riverpod 状态时间线 | 浮动按钮 |
| **flutter_debug_overlay** | Debug 面板 | 2指长按 / ALT+F12 |
| **MessageJourney** | 消息链路追踪 | 异常时自动 |

---

## 1. State Inspector (Riverpod 状态追踪)

### 功能

- Provider 状态时间线可视化
- 状态变化 Diff 对比
- Provider 依赖关系查看

### 使用

1. 在 Debug 模式运行 App
2. 点击屏幕右下角浮动按钮
3. 浏览 Provider 状态历史

### 代码位置

```dart
// lib/shared/debug/debug_tools_impl.dart
List<ProviderObserver> getRiverpodObservers() {
  return [StateInspectorRiverpodObserver()];
}
```

### 按钮位置配置

```dart
StateInspectorOverlay(
  toggleAlignment: Alignment.centerRight,  // 右侧居中，避免遮挡底部导航
  togglePadding: const EdgeInsets.only(right: 8),
  child: content,
)
```

可选位置：`topRight`, `centerRight`, `bottomRight` 等

---

## 2. Debug Overlay (调试面板)

### 触发方式

- **移动端**: 2指长按屏幕 2秒
- **桌面端**: ALT + F12

### 面板内容

| Tab | 说明 |
|-----|------|
| Logs | 系统日志（LogBucket） |
| HTTP | 网络请求（HttpBucket） |
| Info | 设备和应用信息 |

### 代码位置

```dart
// lib/shared/debug/debug_tools_impl.dart
Widget wrapWithDebugOverlay(BuildContext context, Widget? child) {
  return DebugOverlay.builder(
    logBucket: _logBucket,
    httpBucket: _httpBucket,
  )(context, child);
}
```

### Talker 日志

Talker 日志通过 TalkerScreen 查看：

```dart
import 'package:talker_flutter/talker_flutter.dart';
import 'package:arise_edx/core/logging/talker_logger_adapter.dart';

// 跳转到 TalkerScreen
Navigator.push(context, MaterialPageRoute(
  builder: (_) => TalkerScreen(talker: TalkerLoggerAdapter.instance),
));
```

---

## 3. MessageJourney (消息链路追踪)

### 设计理念

- **正常完成**: 静默，不输出任何日志
- **异常终止**: 输出完整处理链路

### 使用示例

```dart
final journey = MessageJourney.receive(messageId: 'msg_123');

journey.step('parse', data: {'from': 'user@server'});
journey.step('process');
journey.step('persist');

// 正常完成 - 静默
journey.arrive();

// 异常终止 - 输出链路
// journey.crash(error, stackTrace);
```

### 输出格式

```
❌ MessageJourney CRASHED [msg_123] receive
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
[0ms] → start
[2ms] → parse | {"from": "user@server"}
[5ms] → process
[8ms] ❌ CRASH: SomeException
Stack trace...
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
```

### 已集成位置

| 位置 | 追踪内容 |
|------|----------|
| `ReceiveCoordinator._processStanza()` | 接收消息链路 |
| `MessageSender.send()` | 发送消息链路 |

### 便捷方法

```dart
// 自动追踪异步操作
final result = await journey.run(() async {
  journey.step('fetch');
  final data = await fetchData();
  journey.step('process');
  return processData(data);
});
```

---

## 4. IM 日志系统

### 日志标签

```dart
// lib/features/im_v2/core/im_log_tags.dart

ImLogTags.xmpp        // XMPP 协议
ImLogTags.connection  // 连接状态
ImLogTags.message     // 消息操作
ImLogTags.mam         // MAM 历史同步
ImLogTags.muc         // 群组操作
ImLogTags.roster      // 联系人列表
ImLogTags.presence    // 在线状态
ImLogTags.journey     // MessageJourney
```

### 自定义日志类型

```dart
// lib/features/im_v2/core/im_talker_logs.dart

// 消息日志
TalkerLoggerAdapter.instance.log(ImMessageLog(
  messageId: 'msg_123',
  action: 'send',
  message: '发送消息成功',
));

// 连接日志
TalkerLoggerAdapter.instance.log(ImConnectionLog(
  state: 'connected',
  message: 'XMPP 连接成功',
));

// MAM 同步日志
TalkerLoggerAdapter.instance.log(ImMamLog(
  action: 'complete',
  message: '同步完成',
  count: 50,
));
```

---

## 5. Debuggable 接口

### 定义

```dart
// lib/shared/debug/debuggable.dart

mixin Debuggable {
  String get debugTitle;              // 简短标识
  Map<String, dynamic> get debugInfo; // 关键状态
  String get debugDescription;        // 格式化输出
}
```

### 使用

```dart
if (object is Debuggable) {
  print(object.debugTitle);       // "Conversation: 张三"
  print(object.debugInfo);        // {id: ..., name: ..., ...}
  object.printDebug();            // 格式化打印
}
```

### 已实现的类

| 类 | debugTitle |
|----|------------|
| `Conversation` | `Conversation: {name}` |
| `ImMessage` | `Message: {id前8位}...` |

---

## 6. 条件编译

所有 Debug 工具使用条件编译，Release 模式零开销：

```dart
// lib/shared/debug/debug_tools_setup.dart

// 条件导入
import 'debug_tools_stub.dart'
    if (dart.library.developer) 'debug_tools_impl.dart' as debug_tools;
```

### 文件结构

```
lib/shared/debug/
├── debug_tools_setup.dart    # 入口（条件编译）
├── debug_tools_impl.dart     # Debug 模式实现
├── debug_tools_stub.dart     # Release 模式空实现
└── debuggable.dart           # Debuggable mixin
```

---

## 7. 快速诊断流程

### 消息发送失败

1. 查看控制台 MessageJourney 输出
2. 确认失败步骤（check_connection? send_xmpp? persist?）
3. 根据步骤定位问题

### 状态不同步

1. 打开 State Inspector（点击浮动按钮）
2. 找到相关 Provider
3. 查看状态变化时间线
4. 检查是否有预期更新

### 查看 IM 日志

1. 跳转到 TalkerScreen
2. 按标签过滤（如 `[Connection]`）
3. 查看相关日志

---

## 依赖

```yaml
# pubspec.yaml
dependencies:
  enterprise_state_inspector: ^0.1.3
  flutter_debug_overlay: ^0.1.10
  talker_flutter: ^4.6.1  # 已有
```

---

## 相关文件

| 文件 | 说明 |
|------|------|
| `lib/shared/debug/debug_tools_setup.dart` | Debug 工具入口 |
| `lib/features/im_v2/core/message_journey.dart` | MessageJourney |
| `lib/features/im_v2/core/im_log_tags.dart` | IM 日志标签 |
| `lib/features/im_v2/core/im_talker_logs.dart` | 自定义日志类型 |
| `.claude/skills/im-debugger/SKILL.md` | Claude Skill |
