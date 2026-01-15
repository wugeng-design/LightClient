# 数据分析服务集成指南

> 更新: 2025-01-15
> 状态: ✅ 基础设施已完成

## 概述

本文档说明如何将数据分析服务集成到应用中。

## 一、初始化服务

### 1.1 在 main.dart 中初始化

在 `main()` 函数中添加 AnalyticsService 的初始化：

```dart
// lib/main.dart

import 'shared/services/analytics_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // ... 其他初始化 ...

  // 📊 初始化数据分析服务
  AnalyticsService.instance.initialize();
  Logger.info('✅ AnalyticsService 初始化完成');

  // ... 启动应用 ...
  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      child: const AriseEdxApp(),
    ),
  );
}
```

### 1.2 初始化做了什么？

- ✅ 启动批量上报队列
- ✅ 注册网络状态监听（自动切换在线/离线模式）
- ✅ 注册应用生命周期监听（后台自动上报）
- ✅ 启动离线事件补报（延迟 2 秒，避免影响启动性能）

## 二、基本使用

### 2.1 追踪页面访问

```dart
// 在路由监听器中自动追踪
AnalyticsService.instance.trackPageView(
  pageName: 'home',
  pageRoute: '/home',
  referrer: 'login',
);
```

### 2.2 追踪按钮点击

```dart
// 方式1: 直接调用
AnalyticsService.instance.trackButtonClick(
  buttonId: 'live_enter_btn',
  buttonName: '进入直播',
  pageName: 'home',
  context: {
    'lessonId': 123,
    'courseId': 456,
  },
);

// 方式2: 使用 TrackableButton 包装（推荐）
// 见下文「三、用户行为追踪」
```

### 2.3 追踪学习行为

```dart
// 直播出勤
AnalyticsService.instance.trackLiveAttendance(
  eventType: 'live_enter',
  lessonId: 123,
  courseId: 456,
);

// 视频观看
AnalyticsService.instance.trackVideoProgress(
  eventType: 'video_progress',
  lessonId: 123,
  courseId: 456,
  position: 120,
  duration: 600,
  progress: 0.2,
  watchedDuration: 115,
);

// 文档预览
AnalyticsService.instance.trackDocumentView(
  eventType: 'document_open',
  documentId: 789,
  documentType: 'pdf',
  totalPages: 20,
);
```

## 三、用户行为追踪（下一步实现）

### 3.1 路由级别追踪（自动）

创建 `lib/app/router/analytics_route_observer.dart`，并在 `AppRouter` 中注册。

详细实现见: [learning-analytics.md](./learning-analytics.md#四用户行为上报)

### 3.2 可追踪按钮组件

创建 `lib/shared/widgets/analytics/trackable_button.dart`：

```dart
// 使用示例
ElevatedButton(
  onPressed: () => _enterLive(lesson),
  child: Text('进入直播'),
).trackable(
  buttonId: 'live_enter_btn',
  buttonName: '进入直播',
  context: {
    'lessonId': lesson.id,
    'courseId': lesson.courseId,
  },
);
```

### 3.3 Tab 切换追踪

在主导航页面中集成 `TabSwitchTracker`。

## 四、高级功能

### 4.1 强制立即上报

在特殊场景下需要立即上报数据（如 App 进入后台）：

```dart
await AnalyticsService.instance.flush();
```

> **注意**: 应用生命周期监听器会自动处理后台上报，通常不需要手动调用。

### 4.2 查询队列和缓存状态

```dart
// 获取当前队列大小
final queueSize = AnalyticsService.instance.queueSize;
print('队列中有 $queueSize 个事件待上报');

// 获取离线缓存大小
final cacheSize = await AnalyticsService.instance.getCacheSize();
print('缓存中有 $cacheSize 个事件');
```

## 五、工作原理

### 5.1 批量上报机制

- **触发条件1**: 累积 10 条事件
- **触发条件2**: 距离上次上报超过 30 秒
- **自动去重**: 1 秒内相同事件自动过滤

### 5.2 离线缓存

- **缓存上限**: 1000 条事件
- **触发时机**: 无网络或上报失败时
- **补报时机**: 网络恢复后自动补报

### 5.3 生命周期处理

- **App 进入后台**: 立即上报队列中的所有事件
- **App 恢复前台**: 自动检查并补报离线事件
- **网络状态变化**: 自动切换在线/离线模式

## 六、调试

### 6.1 查看日志

所有数据分析相关的日志都带有 `[Analytics]` 前缀：

```
[Analytics] Event added to queue: page_view (queue size: 3)
[Analytics] Flushing 10 events...
[Analytics] ✅ Successfully sent 10 events
[Analytics] Network status: Offline
[Analytics] Offline, caching 5 events
```

### 6.2 日志级别

- `Logger.debug`: 调试信息（事件添加、队列状态等）
- `Logger.info`: 重要信息（批量上报、网络状态变化等）
- `Logger.warning`: 警告信息（服务未初始化、离线缓存等）
- `Logger.error`: 错误信息（上报失败、缓存错误等）

## 七、注意事项

### 7.1 初始化时机

- ✅ **正确**: 在 `main()` 函数中初始化
- ❌ **错误**: 在页面 `initState()` 中初始化（会多次初始化）

### 7.2 性能影响

- ✅ 异步批量上报，不阻塞 UI
- ✅ 离线补报延迟 2 秒启动，不影响启动性能
- ✅ 事件去重避免重复上报
- ⚠️ 大量频繁的事件追踪可能影响性能，建议合理控制频率

### 7.3 数据隐私

- ⚠️ 用户行为数据收集需要用户授权同意
- ⚠️ 不应收集敏感个人信息
- ⚠️ 遵守相关隐私法规（GDPR、个人信息保护法等）

## 八、TODO

- [ ] 实现实际的网络请求（替换模拟代码）
- [ ] 实现路由监听器 `AnalyticsRouteObserver`
- [ ] 实现可追踪按钮 `TrackableButton`
- [ ] 实现 Tab 切换追踪 `TabSwitchTracker`
- [ ] 添加单元测试
- [ ] 添加集成测试

## 相关文档

- [详细上报方案](./learning-analytics.md)
- [OpenSpec 规划](../../../../openspec/changes/analytics/proposal.md)
- [任务清单](../../../../openspec/changes/analytics/tasks.md)
