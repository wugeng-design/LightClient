# Change: 数据看板

> 范围: 纯前端
> 优先级: P1
> 更新: 2025-01-14

## Why

支持 App 数据展示和用户行为上报，用于运营分析。

## What Changes (前端)

### 功能组成
```
数据看板 (Analytics)
├─ 学习统计展示
│   ├─ 学习时长统计
│   ├─ 课程进度概览
│   └─ 作业完成率
├─ 学习行为上报
│   ├─ 直播出勤上报
│   ├─ 视频观看进度上报
│   └─ 图文资料预览上报
├─ 用户行为上报 (新增)
│   ├─ 页面访问统计
│   ├─ 按钮点击追踪
│   └─ 功能使用分析
└─ 上报基础设施
    ├─ 批量上报队列
    ├─ 离线缓存补报
    └─ 生命周期处理
```

---

## 一、学习统计展示

基于 Figma 设计 (1432:9909 学习统计页面)

### 学生端统计维度
| 维度 | 说明 |
|------|------|
| 学习时长 | 累计时长、日/周/月趋势 |
| 课程进度 | 已完成/进行中/未开始 |
| 作业完成率 | 已提交/待提交/逾期 |
| 直播出勤 | 出勤率、迟到/缺席记录 |
| 视频观看 | 录播课进度、完成率 |

### 图表组件
- 环形图: 课程完成进度
- 折线图: 学习时长趋势
- 柱状图: 周/月对比
- 进度条: 单课程完成度

推荐库: `fl_chart`

---

## 二、学习行为上报

### 2.1 直播出勤上报

| 事件 | 触发条件 |
|------|----------|
| `live_enter` | 进入直播间 |
| `live_leave` | 离开直播间 |
| `live_heartbeat` | 每 60s 一次 |

**出勤判定:**
- 正常出勤: 开始前 5 分钟内进入，停留 ≥80%
- 迟到: 开始 5 分钟后进入
- 早退: 停留 <50%
- 缺席: 无 enter 或停留 <5 分钟

### 2.2 视频观看进度上报

| 事件 | 触发条件 |
|------|----------|
| `video_start` | 首次播放 |
| `video_progress` | 每 30s 定时 |
| `video_pause` | 用户暂停 |
| `video_seek` | 拖动进度条 |
| `video_complete` | 播放到 95% |
| `video_exit` | 退出页面 |

**进度计算:**
- 有效时长: 排除快进，去重计算
- 断点续播: 本地缓存播放位置

### 2.3 图文资料预览上报

| 事件 | 触发条件 |
|------|----------|
| `document_open` | 打开文档 |
| `document_page` | PDF 翻页 |
| `document_scroll` | 滚动停留 >3s |
| `document_close` | 关闭文档 |
| `document_download` | 下载文件 |

**完成判定:**
- PDF: 浏览 ≥80% 页数
- 图片: 停留 ≥3 秒
- 其他: 已下载或已打开

---

## 三、用户行为上报 (新增)

### 3.1 页面访问统计

#### 3.1.1 路由级别追踪

基于 GoRouter 的路由监听，自动追踪所有页面访问。

| 事件 | 触发条件 | 说明 |
|------|----------|------|
| `page_view` | 路由跳转完成 | 记录页面访问 |
| `page_leave` | 离开当前页面 | 记录停留时长 |

**关键页面追踪：**
- 首页 (HomePage)
- 消息列表 (ConversationListPage)
- 工作台/学习 (WorkspacePage)
- 个人中心 (ProfilePage)
- 课程详情页
- 作业详情页
- 直播间页面
- 资料中心

**数据结构：**
```dart
class PageViewEvent {
  final String pageName;       // 页面名称（如 'home', 'workspace', 'course_detail'）
  final String pageRoute;      // 页面路由（如 '/home', '/course/123'）
  final int timestamp;         // 进入时间戳
  final int? duration;         // 停留时长（秒），仅 page_leave 时有值
  final String? referrer;      // 来源页面
  final Map<String, dynamic>? params; // 页面参数（如 courseId, lessonId）
}
```

#### 3.1.2 Tab 切换追踪

追踪底部导航栏的 Tab 切换行为。

| 事件 | 触发条件 |
|------|----------|
| `tab_switch` | 切换底部导航 Tab |

**数据结构：**
```dart
class TabSwitchEvent {
  final int fromTab;           // 来源 Tab 索引（0-3）
  final int toTab;             // 目标 Tab 索引（0-3）
  final String fromTabName;    // 来源 Tab 名称（'home', 'messages', 'workspace', 'profile'）
  final String toTabName;      // 目标 Tab 名称
  final int timestamp;         // 切换时间戳
}
```

### 3.2 点击行为追踪

#### 3.2.1 关键按钮点击

通过包装关键按钮组件，追踪重要功能的使用情况。

**追踪范围：**
- 进入直播按钮 (lesson_live_button)
- 视频播放按钮
- 作业提交按钮
- 资料下载按钮
- 课程筛选/排序按钮
- 搜索按钮
- 分享按钮
- 收藏按钮

**数据结构：**
```dart
class ButtonClickEvent {
  final String buttonId;       // 按钮标识（如 'live_enter_btn', 'video_play_btn'）
  final String buttonName;     // 按钮名称（如 '进入直播', '播放视频'）
  final String pageName;       // 所在页面
  final int timestamp;         // 点击时间戳
  final Map<String, dynamic>? context; // 上下文信息（如 courseId, lessonId）
}
```

#### 3.2.2 功能模块入口点击

追踪功能模块入口的使用频率，用于优化 UI 布局。

**关键入口：**
- 工作台功能卡片（推送管理、资料中心、数据统计等）
- 首页快捷入口
- 个人中心菜单项

### 3.3 实现策略

#### 3.3.1 全局路由监听

```dart
// 集成位置: lib/app/router/app_router.dart

class AnalyticsRouteObserver extends NavigatorObserver {
  String? _currentPage;
  DateTime? _enterTime;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _trackPageView(route);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _trackPageLeave(route);
    if (previousRoute != null) {
      _trackPageView(previousRoute, isReturn: true);
    }
  }

  void _trackPageView(Route<dynamic> route, {bool isReturn = false}) {
    final pageName = _extractPageName(route);
    final pageRoute = route.settings.name ?? 'unknown';

    _enterTime = DateTime.now();
    _currentPage = pageName;

    AnalyticsService.instance.trackPageView(
      pageName: pageName,
      pageRoute: pageRoute,
      referrer: _currentPage,
      params: _extractParams(route),
    );
  }

  void _trackPageLeave(Route<dynamic> route) {
    if (_enterTime != null && _currentPage != null) {
      final duration = DateTime.now().difference(_enterTime!).inSeconds;

      AnalyticsService.instance.trackPageLeave(
        pageName: _currentPage!,
        duration: duration,
      );
    }
  }

  String _extractPageName(Route<dynamic> route) {
    // 从路由中提取页面名称
    final name = route.settings.name ?? '';
    if (name.contains('home')) return 'home';
    if (name.contains('workspace')) return 'workspace';
    if (name.contains('conversation')) return 'messages';
    if (name.contains('profile')) return 'profile';
    // ... 其他页面映射
    return name.split('/').last;
  }

  Map<String, dynamic>? _extractParams(Route<dynamic> route) {
    // 从路由中提取参数
    final arguments = route.settings.arguments;
    if (arguments is Map<String, dynamic>) {
      return arguments;
    }
    return null;
  }
}
```

#### 3.3.2 可追踪按钮组件

```dart
// 新建文件: lib/shared/widgets/analytics/trackable_button.dart

/// 可追踪的按钮包装器
class TrackableButton extends StatelessWidget {
  final String buttonId;
  final String buttonName;
  final Widget child;
  final VoidCallback onPressed;
  final Map<String, dynamic>? context;

  const TrackableButton({
    Key? key,
    required this.buttonId,
    required this.buttonName,
    required this.child,
    required this.onPressed,
    this.context,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        // 先追踪点击事件
        AnalyticsService.instance.trackButtonClick(
          buttonId: buttonId,
          buttonName: buttonName,
          pageName: _getCurrentPageName(context),
          context: this.context,
        );

        // 再执行原始回调
        onPressed();
      },
      child: child,
    );
  }

  String _getCurrentPageName(BuildContext context) {
    // 从当前路由中获取页面名称
    final route = ModalRoute.of(context);
    return route?.settings.name ?? 'unknown';
  }
}
```

#### 3.3.3 Tab 切换监听

```dart
// 集成位置: lib/app/navigation/navigation_constants.dart 附近的 MainPage/NavigationPage

class TabSwitchTracker {
  int? _currentTab;

  void onTabChanged(int newTab, String newTabName) {
    if (_currentTab != null && _currentTab != newTab) {
      final fromTabName = _getTabName(_currentTab!);

      AnalyticsService.instance.trackTabSwitch(
        fromTab: _currentTab!,
        toTab: newTab,
        fromTabName: fromTabName,
        toTabName: newTabName,
      );
    }

    _currentTab = newTab;
  }

  String _getTabName(int index) {
    const tabNames = ['home', 'messages', 'workspace', 'profile'];
    return tabNames[index];
  }
}
```

---

## 四、上报基础设施

### 批量上报策略
- 累积 10 条或 30 秒后批量发送
- 离线时本地缓存，重连后补报
- 相同事件 1 秒内不重复上报

### 生命周期处理
- App 进入后台: 立即上报当前状态
- App 恢复前台: 补报离线数据
- 页面退出: 上报最终进度

### API 接口
```
POST /api/v1/analytics/events     # 批量上报
GET  /api/v1/analytics/progress   # 进度查询
```

---

## 关键文件

| 场景 | 集成位置 |
|------|----------|
| 直播出勤 | `lib/features/home/presentation/widgets/lesson/lesson_live_button.dart` |
| 视频观看 | `lib/shared/widgets/video_player/src/core/video_player_controller.dart` |
| 资料预览 | `lib/features/workspace/presentation/pages/resource_center_page.dart` |
| 页面访问追踪 | `lib/app/router/app_router.dart` (添加 AnalyticsRouteObserver) |
| Tab 切换追踪 | `lib/app/navigation/` (在主导航页面集成) |
| 按钮点击追踪 | `lib/shared/widgets/analytics/trackable_button.dart` (新建) |
| 上报队列 | `lib/shared/services/analytics_service.dart` (新建) |

---

## Dependencies (后端/其他端)

- [ ] 学习统计 API
- [ ] 行为上报接口 (`POST /api/v1/analytics/events`)
- [ ] 进度查询接口 (`GET /api/v1/analytics/progress`)
- [ ] 数据统计服务

## Technical Notes

- 详细上报方案见: `docs/knowledge/modules/workbench/learning-analytics.md`
- 视频播放器: 已有 `VideoPlayerController` 可扩展
- 资料中心: 已有 `ResourceCenterPage` 可扩展

## Owner

- **负责人**: Daniel (前端)
