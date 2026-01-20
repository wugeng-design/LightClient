# 数据分析功能 - 待办事项

> 更新: 2025-01-15
> 状态: 基础设施已完成 ✅（含用户基础信息注入）

---

## ✅ 已完成

### Phase 1: 基础设施 (P0)

- [x] 创建事件模型 `analytics_events.dart`
  - [x] 7 种事件类型定义
  - [x] JSON 序列化
  - [x] Super parameters 优化

- [x] 创建离线缓存 `analytics_cache.dart`
  - [x] SharedPreferences 本地存储
  - [x] 最大 1000 条限制
  - [x] 部分删除和完全清空

- [x] 创建上报队列 `analytics_queue.dart`
  - [x] 批量上报（10条或30秒）
  - [x] 事件去重（1秒窗口）
  - [x] 网络状态监听
  - [x] 离线自动补报

- [x] 创建主服务 `analytics_service.dart`
  - [x] 单例模式
  - [x] 统一的追踪方法
  - [x] 生命周期处理

- [x] 用户基础信息注入 `analytics_queue.dart`
  - [x] 自动注入 userId、deviceId、platform 等
  - [x] 从 SharedPreferences 读取 userId
  - [x] 从 DeviceInfoHelper 获取设备信息
  - [x] 支持离线缓存事件的基础信息注入

- [x] 编写单元测试 `analytics_service_test.dart`
  - [x] 6 个测试用例全部通过

- [x] 编写集成文档 `analytics-integration.md`
  - [x] 基础信息字段说明
  - [x] API 接口设计文档

**编译状态**: ✅ 无错误、无警告

---

## 📋 待办事项

### 🔴 高优先级 (P0)

#### 1. 实现网络上报

**文件**: `lib/shared/services/analytics_queue.dart`

**任务**:
- [ ] 实现 `_sendEvents()` 方法的实际网络请求
- [ ] 调用后端 API: `POST /api/v1/analytics/events`
- [ ] 处理网络错误和重试逻辑
- [ ] 实现 `_sendCachedEvents()` 的网络请求

**代码位置**:
- Line 94: `TODO: 实现实际的网络请求`
- Line 187: `TODO: 实现实际的网络请求`

**依赖**: 需要后端 API 接口就绪

---

#### 2. 初始化服务

**文件**: `lib/main.dart`

**任务**:
- [ ] 在 `main()` 函数中添加 `AnalyticsService.instance.initialize()`
- [ ] 确保在 `SharedPreferences` 初始化之后调用
- [ ] 添加初始化成功日志

**代码示例**:
```dart
// 📊 初始化数据分析服务
AnalyticsService.instance.initialize();
Logger.info('✅ AnalyticsService 初始化完成');
```

**位置**: 在 MediaKit 初始化之后，runApp 之前

---

#### 3. 用户ID持久化

**文件**: `lib/features/auth/presentation/providers/auth_provider.dart`

**任务**:
- [ ] 在 `login()` 方法中调用 `AnalyticsService.instance.setUserId()`
- [ ] 在 `logout()` 方法中调用 `AnalyticsService.instance.clearUserId()`
- [ ] 在 `_initializeAuth()` 方法中设置 userId（自动登录场景）

**代码示例**:
```dart
// 登录成功后（login 方法末尾）
await AnalyticsService.instance.setUserId(session.user.id);

// 自动登录成功后（_initializeAuth 方法中）
await AnalyticsService.instance.setUserId(session.user.id);

// 退出登录时（logout 方法开头）
await AnalyticsService.instance.clearUserId();
```

**代码位置**:
- `login()`: Line 283-321（在推送服务绑定后添加）
- `_initializeAuth()`: Line 95-135（在推送服务绑定后添加）
- `logout()`: Line 337-383（在断开 IM 之前调用）

**说明**: 使用 SharedPreferences 持久化，键名 `analytics_user_id`

---

### 🟡 中优先级 (P1)

#### 4. 用户行为追踪组件

##### 4.1 路由监听器

**文件**: `lib/app/router/analytics_route_observer.dart` (新建)

**任务**:
- [ ] 创建 `AnalyticsRouteObserver` 类
- [ ] 实现 `didPush`、`didPop`、`didReplace` 方法
- [ ] 实现页面名称提取逻辑
- [ ] 实现路由参数提取逻辑
- [ ] 在 `AppRouter` 中注册观察器

**参考**: [learning-analytics.md Line 308-451](./learning-analytics.md)

---

##### 4.2 可追踪按钮组件

**文件**: `lib/shared/widgets/analytics/trackable_button.dart` (新建)

**任务**:
- [ ] 创建 `TrackableButton` Widget
- [ ] 实现 `TrackableButtonExtension` 扩展方法
- [ ] 定义按钮 ID 命名规范
- [ ] 编写使用文档

**参考**: [learning-analytics.md Line 560-625](./learning-analytics.md)

---

##### 4.3 Tab 切换追踪器

**文件**: `lib/app/navigation/` (集成到主导航页面)

**任务**:
- [ ] 创建 `TabSwitchTracker` 类
- [ ] 在主导航页面的 `initState()` 中初始化
- [ ] 在 Tab 切换回调中调用 `onTabChanged()`
- [ ] 处理应用前后台切换

**参考**: [learning-analytics.md Line 460-551](./learning-analytics.md)

---

### 🟢 低优先级 (P2)

#### 5. 关键功能埋点

**任务**:
- [ ] 进入直播按钮埋点
- [ ] 视频播放按钮埋点
- [ ] 作业提交按钮埋点
- [ ] 资料下载按钮埋点
- [ ] 工作台功能卡片埋点

**说明**: 使用 `TrackableButton` 包装现有按钮

---

#### 6. 学习行为追踪

##### 6.1 直播出勤

**文件**: `lib/features/home/presentation/widgets/lesson/lesson_live_button.dart`

**任务**:
- [ ] 进入直播时上报 `live_enter`
- [ ] 离开直播时上报 `live_leave`
- [ ] 每 60 秒上报 `live_heartbeat`
- [ ] 处理网络断线重连

---

##### 6.2 视频观看进度

**文件**: `lib/shared/widgets/video_player/src/core/video_player_controller.dart`

**任务**:
- [ ] 首次播放上报 `video_start`
- [ ] 每 30 秒上报 `video_progress`
- [ ] 暂停时上报 `video_pause`
- [ ] 跳转时上报 `video_seek`
- [ ] 完成时上报 `video_complete` (95%)
- [ ] 退出时上报 `video_exit`
- [ ] 实现有效时长计算（去重、排除快进）

---

##### 6.3 文档预览

**文件**: `lib/features/workspace/presentation/pages/resource_center_page.dart`

**任务**:
- [ ] 打开文档时上报 `document_open`
- [ ] PDF 翻页时上报 `document_page`
- [ ] 滚动停留上报 `document_scroll` (>3s)
- [ ] 关闭文档时上报 `document_close`
- [ ] 下载文件时上报 `document_download`

---

#### 7. 学习统计页面

**文件**: `lib/features/workspace/presentation/pages/learning_stats_page.dart` (新建)

**任务**:
- [ ] 创建学习统计页面 (基于 Figma 1432:9909)
- [ ] 集成 `fl_chart` 图表库
- [ ] 实现学习时长趋势图
- [ ] 实现课程完成进度图
- [ ] 在工作台添加入口

---

### 🧪 测试

#### 单元测试

- [x] AnalyticsService 单例测试
- [x] 事件模型 JSON 序列化测试
- [ ] 批量上报队列逻辑测试
- [ ] 事件去重逻辑测试
- [ ] 离线缓存/补报测试

#### 集成测试

- [ ] 页面访问追踪测试
- [ ] Tab 切换追踪测试
- [ ] 按钮点击追踪测试
- [ ] 视频播放全流程测试
- [ ] 直播出勤全流程测试

#### 手工测试

- [ ] 正常网络上报验证
- [ ] 离线后恢复补报验证
- [ ] App 后台/前台切换验证
- [ ] 多场景并发上报验证
- [ ] 页面跳转链路验证（referrer 正确性）
- [ ] 按钮点击去重验证

---

## 🔗 相关文档

- [集成指南](./analytics-integration.md) - 如何使用数据分析服务
- [详细技术方案](./learning-analytics.md) - 完整的技术实现细节
- [OpenSpec 规划](../../../../openspec/changes/analytics/proposal.md) - 产品规划文档
- [任务清单](../../../../openspec/changes/analytics/tasks.md) - 完整任务列表

---

## 📝 备注

### 依赖项（后端）

- [ ] 学习统计 API (`GET /api/v1/analytics/progress`)
- [ ] 行为上报接口 (`POST /api/v1/analytics/events`)
- [ ] 数据统计服务（后端数据处理）

### 技术债务

- 网络请求部分使用模拟代码，需要实现真实的 HTTP 请求
- 暂未实现数据加密（如有需要）
- 暂未实现用户隐私授权提示

### 性能优化

- ✅ 批量上报减少网络请求
- ✅ 事件去重避免重复上报
- ✅ 离线缓存确保数据不丢失
- ✅ 异步处理不阻塞 UI
- ⏳ 大数据量场景的性能测试（待测试）

---

## 🎯 下一步行动

**立即可做**:
1. 在 `main.dart` 中初始化服务
2. 等待后端 API 接口就绪后实现网络上报

**需要时再做**:
1. 创建路由监听器和可追踪按钮组件
2. 在关键功能中添加埋点
3. 实现学习统计页面

---

**更新频率**: 每完成一个阶段更新一次
**负责人**: Daniel (前端)
