# 学习数据上报方案

> 更新: 2025-01-14
> 状态: 📋 规划中
> OpenSpec: `openspec/changes/analytics/`

---

## 概述

本方案定义直播出勤、视频观看、图文资料预览三个核心场景的端上数据上报策略，用于支撑学习统计和运营分析。

---

## 一、直播出勤上报

### 1.1 上报时机

| 事件 | 触发条件 | 上报内容 |
|------|----------|----------|
| `live_enter` | 进入直播间 | 进入时间、课程ID、小节ID |
| `live_leave` | 离开直播间 | 离开时间、停留时长 |
| `live_heartbeat` | 每 60s 一次 | 在线状态确认 |

### 1.2 数据结构

```dart
class LiveAttendanceEvent {
  final String eventType;      // live_enter / live_leave / live_heartbeat
  final int lessonId;          // 小节ID
  final int courseId;          // 课程ID
  final int timestamp;         // 事件时间戳
  final int? duration;         // 停留时长（秒），仅 leave 时有值
  final String? leaveReason;   // 离开原因：user_exit / app_background / network_error
}
```

### 1.3 出勤判定规则

| 状态 | 判定条件 |
|------|----------|
| 正常出勤 | 直播开始前 5 分钟内进入，且停留时长 ≥ 总时长 80% |
| 迟到 | 直播开始 5 分钟后进入 |
| 早退 | 停留时长 < 总时长 50% |
| 缺席 | 无 enter 记录或停留时长 < 5 分钟 |

### 1.4 实现要点

```dart
// 集成位置: lib/features/home/presentation/widgets/lesson/lesson_live_button.dart

class LiveAttendanceTracker {
  Timer? _heartbeatTimer;
  DateTime? _enterTime;

  void onEnterLive(int lessonId, int courseId) {
    _enterTime = DateTime.now();
    _reportEvent(LiveAttendanceEvent(
      eventType: 'live_enter',
      lessonId: lessonId,
      courseId: courseId,
      timestamp: _enterTime!.millisecondsSinceEpoch ~/ 1000,
    ));
    _startHeartbeat(lessonId, courseId);
  }

  void onLeaveLive(int lessonId, int courseId, String reason) {
    _heartbeatTimer?.cancel();
    final duration = DateTime.now().difference(_enterTime!).inSeconds;
    _reportEvent(LiveAttendanceEvent(
      eventType: 'live_leave',
      lessonId: lessonId,
      courseId: courseId,
      timestamp: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      duration: duration,
      leaveReason: reason,
    ));
  }

  void _startHeartbeat(int lessonId, int courseId) {
    _heartbeatTimer = Timer.periodic(Duration(seconds: 60), (_) {
      _reportEvent(LiveAttendanceEvent(
        eventType: 'live_heartbeat',
        lessonId: lessonId,
        courseId: courseId,
        timestamp: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      ));
    });
  }
}
```

---

## 二、视频观看进度上报

### 2.1 上报时机

| 事件 | 触发条件 | 说明 |
|------|----------|------|
| `video_start` | 首次播放 | 开始观看 |
| `video_progress` | 每 30s 定时 | 定时进度同步 |
| `video_pause` | 用户暂停 | 暂停时立即上报 |
| `video_seek` | 拖动进度条 | 记录跳转行为 |
| `video_complete` | 播放到 95% | 标记完成 |
| `video_exit` | 退出页面 | 离开时上报最终进度 |

### 2.2 数据结构

```dart
class VideoProgressEvent {
  final String eventType;       // video_start / video_progress / video_pause / video_seek / video_complete / video_exit
  final int lessonId;           // 小节ID
  final int courseId;           // 课程ID
  final int timestamp;          // 事件时间戳
  final int position;           // 当前播放位置（秒）
  final int duration;           // 视频总时长（秒）
  final double progress;        // 进度百分比 (0-1)
  final int watchedDuration;    // 实际观看时长（秒，排除快进）
  final int? seekFrom;          // 跳转前位置（仅 seek 事件）
  final int? seekTo;            // 跳转后位置（仅 seek 事件）
}
```

### 2.3 进度计算规则

```dart
/// 有效观看时长计算
/// - 正常播放：累加实际播放时间
/// - 快进跳过：不计入有效时长
/// - 重复观看：同一段只计算一次
class WatchedDurationCalculator {
  final Set<int> _watchedSegments = {}; // 已观看的秒数集合

  void addWatchedSecond(int second) {
    _watchedSegments.add(second);
  }

  int get totalWatchedDuration => _watchedSegments.length;

  double getEffectiveProgress(int totalDuration) {
    return _watchedSegments.length / totalDuration;
  }
}
```

### 2.4 实现要点

```dart
// 集成位置: lib/shared/widgets/video_player/src/core/video_player_controller.dart

class VideoProgressTracker {
  Timer? _progressTimer;
  final WatchedDurationCalculator _calculator = WatchedDurationCalculator();
  int _lastReportedPosition = 0;

  void startTracking(VideoPlayerController controller, int lessonId, int courseId) {
    // 监听状态变化
    controller.stateStream.listen((state) {
      if (state.isPlaying) {
        _startProgressTimer(controller, lessonId, courseId);
      } else {
        _stopProgressTimer();
        _reportPause(controller, lessonId, courseId);
      }
    });
  }

  void _startProgressTimer(VideoPlayerController controller, int lessonId, int courseId) {
    _progressTimer = Timer.periodic(Duration(seconds: 1), (_) {
      final currentSecond = controller.state.position.inSeconds;
      _calculator.addWatchedSecond(currentSecond);

      // 每 30 秒上报一次
      if (currentSecond - _lastReportedPosition >= 30) {
        _reportProgress(controller, lessonId, courseId);
        _lastReportedPosition = currentSecond;
      }
    });
  }

  void onSeek(int fromPosition, int toPosition, int lessonId, int courseId) {
    _reportEvent(VideoProgressEvent(
      eventType: 'video_seek',
      lessonId: lessonId,
      courseId: courseId,
      seekFrom: fromPosition,
      seekTo: toPosition,
      // ...
    ));
  }
}
```

### 2.5 断点续播支持

```dart
/// 本地缓存最后播放位置
class VideoProgressCache {
  static const _cacheKey = 'video_progress_cache';

  Future<void> saveProgress(int lessonId, int position) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('${_cacheKey}_$lessonId', position);
  }

  Future<int?> getLastPosition(int lessonId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt('${_cacheKey}_$lessonId');
  }
}
```

---

## 三、图文资料预览上报

### 3.1 上报时机

| 事件 | 触发条件 | 说明 |
|------|----------|------|
| `document_open` | 打开文档 | 开始预览 |
| `document_page` | 翻页 | PDF 翻页记录 |
| `document_scroll` | 滚动停留 >3s | 图文内容停留 |
| `document_close` | 关闭文档 | 结束预览 |
| `document_download` | 下载文件 | 下载行为 |

### 3.2 数据结构

```dart
class DocumentViewEvent {
  final String eventType;       // document_open / document_page / document_scroll / document_close / document_download
  final int documentId;         // 文档ID
  final String documentType;    // pdf / image / doc / other
  final int timestamp;          // 事件时间戳
  final int? currentPage;       // 当前页码（PDF）
  final int? totalPages;        // 总页数（PDF）
  final int? viewDuration;      // 查看时长（秒）
  final double? scrollPosition; // 滚动位置百分比 (0-1)
}
```

### 3.3 预览完成判定

| 文档类型 | 完成条件 |
|----------|----------|
| PDF | 浏览页数 ≥ 总页数 80% |
| 图片 | 停留时间 ≥ 3 秒 |
| 其他文件 | 已下载或已打开 |

### 3.4 实现要点

```dart
// 集成位置: lib/features/workspace/presentation/pages/resource_center_page.dart

class DocumentViewTracker {
  DateTime? _openTime;
  Set<int> _viewedPages = {};

  void onOpenDocument(int documentId, String documentType, int? totalPages) {
    _openTime = DateTime.now();
    _viewedPages.clear();
    _reportEvent(DocumentViewEvent(
      eventType: 'document_open',
      documentId: documentId,
      documentType: documentType,
      timestamp: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      totalPages: totalPages,
    ));
  }

  void onPageChanged(int documentId, int page, int totalPages) {
    _viewedPages.add(page);
    _reportEvent(DocumentViewEvent(
      eventType: 'document_page',
      documentId: documentId,
      currentPage: page,
      totalPages: totalPages,
      timestamp: DateTime.now().millisecondsSinceEpoch ~/ 1000,
    ));
  }

  void onCloseDocument(int documentId) {
    final duration = DateTime.now().difference(_openTime!).inSeconds;
    _reportEvent(DocumentViewEvent(
      eventType: 'document_close',
      documentId: documentId,
      viewDuration: duration,
      timestamp: DateTime.now().millisecondsSinceEpoch ~/ 1000,
    ));
  }
}
```

---

## 四、用户行为上报

### 4.1 页面访问统计

#### 4.1.1 路由级别追踪

基于 GoRouter 的 `NavigatorObserver` 机制，自动追踪所有页面访问。

**实现位置：** `lib/app/router/analytics_route_observer.dart` (新建)

```dart
/// 数据分析路由观察器
/// 自动追踪页面访问和停留时长
class AnalyticsRouteObserver extends NavigatorObserver {
  String? _currentPage;
  String? _currentRoute;
  DateTime? _enterTime;
  Map<String, dynamic>? _currentParams;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _trackPageLeave(previousRoute); // 先结束上一个页面的追踪
    _trackPageView(route, previousRoute: previousRoute);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _trackPageLeave(route);
    if (previousRoute != null) {
      // 返回到之前的页面，重新开始追踪
      _trackPageView(previousRoute, isReturn: true);
    }
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _trackPageLeave(oldRoute);
    if (newRoute != null) {
      _trackPageView(newRoute);
    }
  }

  void _trackPageView(
    Route<dynamic> route, {
    Route<dynamic>? previousRoute,
    bool isReturn = false,
  }) {
    final pageName = _extractPageName(route);
    final pageRoute = route.settings.name ?? 'unknown';
    final params = _extractParams(route);

    _enterTime = DateTime.now();

    // 记录来源页面
    final referrer = previousRoute != null ? _extractPageName(previousRoute) : null;

    // 上报页面访问事件
    AnalyticsService.instance.addEvent(PageViewEvent(
      pageName: pageName,
      pageRoute: pageRoute,
      timestamp: _enterTime!.millisecondsSinceEpoch ~/ 1000,
      referrer: referrer,
      params: params,
      isReturn: isReturn,
    ));

    // 更新当前页面状态
    _currentPage = pageName;
    _currentRoute = pageRoute;
    _currentParams = params;
  }

  void _trackPageLeave(Route<dynamic>? route) {
    if (route == null || _enterTime == null || _currentPage == null) return;

    final duration = DateTime.now().difference(_enterTime!).inSeconds;

    // 只有停留时间 >= 1 秒才上报（过滤掉瞬间跳转）
    if (duration >= 1) {
      AnalyticsService.instance.addEvent(PageLeaveEvent(
        pageName: _currentPage!,
        pageRoute: _currentRoute ?? 'unknown',
        timestamp: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        duration: duration,
        params: _currentParams,
      ));
    }
  }

  /// 从路由中提取页面名称
  String _extractPageName(Route<dynamic> route) {
    final name = route.settings.name ?? '';

    // 标准化页面名称映射
    if (name == '/' || name.contains('/home')) return 'home';
    if (name.contains('/conversation')) return 'messages';
    if (name.contains('/workspace')) return 'workspace';
    if (name.contains('/profile')) return 'profile';
    if (name.contains('/course/')) return 'course_detail';
    if (name.contains('/lesson/')) return 'lesson_detail';
    if (name.contains('/homework/')) return 'homework_detail';
    if (name.contains('/live/')) return 'live_room';
    if (name.contains('/resource')) return 'resource_center';

    // 其他页面使用最后一段路径
    return name.split('/').where((s) => s.isNotEmpty).lastOrNull ?? 'unknown';
  }

  /// 从路由中提取参数
  Map<String, dynamic>? _extractParams(Route<dynamic> route) {
    final arguments = route.settings.arguments;

    // 如果是 Map，直接返回
    if (arguments is Map<String, dynamic>) {
      return arguments;
    }

    // 如果是特定对象，提取关键信息
    if (arguments != null) {
      return {'argument_type': arguments.runtimeType.toString()};
    }

    // 尝试从路由路径中提取参数（如 /course/123）
    final name = route.settings.name ?? '';
    final segments = name.split('/').where((s) => s.isNotEmpty).toList();

    if (segments.length >= 2) {
      final id = int.tryParse(segments.last);
      if (id != null) {
        return {'id': id, 'type': segments[segments.length - 2]};
      }
    }

    return null;
  }
}
```

**集成方式：** 在 `AppRouter` 中注册

```dart
// lib/app/router/app_router.dart

class AppRouter {
  static final analyticsObserver = AnalyticsRouteObserver();

  static final routerProvider = Provider<GoRouter>((ref) {
    return GoRouter(
      navigatorKey: navigatorKey,
      observers: [analyticsObserver], // 添加分析观察器
      // ... 其他配置
    );
  });
}
```

#### 4.1.2 Tab 切换追踪

追踪底部导航栏的 Tab 切换行为。

**实现位置：** 主导航页面（通常在 `lib/app/navigation/` 或主页面中）

```dart
/// Tab 切换追踪器
class TabSwitchTracker {
  int? _currentTab;
  DateTime? _tabEnterTime;

  /// Tab 切换回调
  void onTabChanged(int newTab, String newTabName) {
    // 记录离开旧 Tab 的时长
    if (_currentTab != null && _tabEnterTime != null && _currentTab != newTab) {
      final duration = DateTime.now().difference(_tabEnterTime!).inSeconds;
      final fromTabName = _getTabName(_currentTab!);

      // 上报 Tab 切换事件
      AnalyticsService.instance.addEvent(TabSwitchEvent(
        fromTab: _currentTab!,
        toTab: newTab,
        fromTabName: fromTabName,
        toTabName: newTabName,
        timestamp: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        duration: duration,
      ));
    }

    // 更新当前 Tab
    _currentTab = newTab;
    _tabEnterTime = DateTime.now();
  }

  String _getTabName(int index) {
    const tabNames = ['home', 'messages', 'workspace', 'profile'];
    return index >= 0 && index < tabNames.length ? tabNames[index] : 'unknown';
  }

  /// 应用进入后台时调用
  void onAppPaused() {
    // 记录当前 Tab 的停留时长
    if (_currentTab != null && _tabEnterTime != null) {
      final duration = DateTime.now().difference(_tabEnterTime!).inSeconds;
      // 可以选择上报或缓存
    }
  }

  /// 应用恢复时调用
  void onAppResumed() {
    _tabEnterTime = DateTime.now(); // 重置进入时间
  }
}
```

**使用示例：**

```dart
class MainNavigationPage extends StatefulWidget {
  // ...
}

class _MainNavigationPageState extends State<MainNavigationPage> {
  final _tabTracker = TabSwitchTracker();
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    // 初始化时记录第一个 Tab
    _tabTracker.onTabChanged(0, 'home');
  }

  void _onTabTapped(int index) {
    final tabNames = ['home', 'messages', 'workspace', 'profile'];
    _tabTracker.onTabChanged(index, tabNames[index]);

    setState(() {
      _currentIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: NavigationConstants.pages,
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: _onTabTapped,
        items: /* ... */,
      ),
    );
  }
}
```

### 4.2 点击行为追踪

#### 4.2.1 通用可追踪按钮

**实现位置：** `lib/shared/widgets/analytics/trackable_button.dart` (新建)

```dart
/// 可追踪的按钮包装器
///
/// 在原有按钮外包装一层，自动追踪点击行为
/// 支持任意 Widget 作为 child
class TrackableButton extends StatelessWidget {
  final String buttonId;           // 按钮唯一标识
  final String buttonName;         // 按钮名称（用于展示）
  final Widget child;              // 实际的按钮 Widget
  final VoidCallback? onPressed;   // 点击回调
  final Map<String, dynamic>? context; // 上下文信息

  const TrackableButton({
    Key? key,
    required this.buttonId,
    required this.buttonName,
    required this.child,
    this.onPressed,
    this.context,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onPressed != null ? _handleTap : null,
      behavior: HitTestBehavior.translucent,
      child: child,
    );
  }

  void _handleTap() {
    // 先上报点击事件
    AnalyticsService.instance.addEvent(ButtonClickEvent(
      buttonId: buttonId,
      buttonName: buttonName,
      pageName: _getCurrentPageName(),
      timestamp: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      context: context,
    ));

    // 再执行原始回调
    onPressed?.call();
  }

  String _getCurrentPageName() {
    // 从全局路由观察器获取当前页面
    return AppRouter.analyticsObserver._currentPage ?? 'unknown';
  }
}

/// 扩展方法：为现有按钮添加追踪功能
extension TrackableButtonExtension on Widget {
  Widget trackable({
    required String buttonId,
    required String buttonName,
    Map<String, dynamic>? context,
  }) {
    return TrackableButton(
      buttonId: buttonId,
      buttonName: buttonName,
      context: context,
      onPressed: () {}, // 实际回调由原 Widget 处理
      child: this,
    );
  }
}
```

#### 4.2.2 关键按钮埋点

**1. 进入直播按钮**

```dart
// lib/features/home/presentation/widgets/lesson/lesson_live_button.dart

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

**2. 视频播放按钮**

```dart
IconButton(
  icon: Icon(Icons.play_arrow),
  onPressed: () => _playVideo(),
).trackable(
  buttonId: 'video_play_btn',
  buttonName: '播放视频',
  context: {
    'lessonId': lessonId,
    'videoId': videoId,
  },
);
```

**3. 作业提交按钮**

```dart
ElevatedButton(
  onPressed: () => _submitHomework(),
  child: Text('提交作业'),
).trackable(
  buttonId: 'homework_submit_btn',
  buttonName: '提交作业',
  context: {
    'homeworkId': homework.id,
    'courseId': homework.courseId,
  },
);
```

**4. 资料下载按钮**

```dart
IconButton(
  icon: Icon(Icons.download),
  onPressed: () => _downloadFile(resource),
).trackable(
  buttonId: 'resource_download_btn',
  buttonName: '下载资料',
  context: {
    'resourceId': resource.id,
    'resourceType': resource.type,
  },
);
```

**5. 工作台功能卡片**

```dart
GestureDetector(
  onTap: () => _navigateToResourceCenter(),
  child: FunctionCard(title: '资料中心'),
).trackable(
  buttonId: 'workspace_resource_card',
  buttonName: '资料中心入口',
);
```

### 4.3 事件数据结构

**页面访问事件：**

```dart
class PageViewEvent extends AnalyticsEvent {
  final String pageName;       // 页面名称
  final String pageRoute;      // 页面路由
  final String? referrer;      // 来源页面
  final Map<String, dynamic>? params; // 路由参数
  final bool isReturn;         // 是否是返回

  PageViewEvent({
    required this.pageName,
    required this.pageRoute,
    required int timestamp,
    this.referrer,
    this.params,
    this.isReturn = false,
  }) : super(
          eventType: 'page_view',
          timestamp: timestamp,
        );

  @override
  Map<String, dynamic> toJson() => {
        'type': eventType,
        'timestamp': timestamp,
        'data': {
          'page_name': pageName,
          'page_route': pageRoute,
          if (referrer != null) 'referrer': referrer,
          if (params != null) 'params': params,
          'is_return': isReturn,
        },
      };
}
```

**页面离开事件：**

```dart
class PageLeaveEvent extends AnalyticsEvent {
  final String pageName;
  final String pageRoute;
  final int duration;          // 停留时长（秒）
  final Map<String, dynamic>? params;

  PageLeaveEvent({
    required this.pageName,
    required this.pageRoute,
    required int timestamp,
    required this.duration,
    this.params,
  }) : super(
          eventType: 'page_leave',
          timestamp: timestamp,
        );

  @override
  Map<String, dynamic> toJson() => {
        'type': eventType,
        'timestamp': timestamp,
        'data': {
          'page_name': pageName,
          'page_route': pageRoute,
          'duration': duration,
          if (params != null) 'params': params,
        },
      };
}
```

**Tab 切换事件：**

```dart
class TabSwitchEvent extends AnalyticsEvent {
  final int fromTab;
  final int toTab;
  final String fromTabName;
  final String toTabName;
  final int duration;          // 在上一个 Tab 的停留时长

  TabSwitchEvent({
    required this.fromTab,
    required this.toTab,
    required this.fromTabName,
    required this.toTabName,
    required int timestamp,
    required this.duration,
  }) : super(
          eventType: 'tab_switch',
          timestamp: timestamp,
        );

  @override
  Map<String, dynamic> toJson() => {
        'type': eventType,
        'timestamp': timestamp,
        'data': {
          'from_tab': fromTab,
          'to_tab': toTab,
          'from_tab_name': fromTabName,
          'to_tab_name': toTabName,
          'duration': duration,
        },
      };
}
```

**按钮点击事件：**

```dart
class ButtonClickEvent extends AnalyticsEvent {
  final String buttonId;
  final String buttonName;
  final String pageName;
  final Map<String, dynamic>? context;

  ButtonClickEvent({
    required this.buttonId,
    required this.buttonName,
    required this.pageName,
    required int timestamp,
    this.context,
  }) : super(
          eventType: 'button_click',
          timestamp: timestamp,
        );

  @override
  Map<String, dynamic> toJson() => {
        'type': eventType,
        'timestamp': timestamp,
        'data': {
          'button_id': buttonId,
          'button_name': buttonName,
          'page_name': pageName,
          if (context != null) 'context': context,
        },
      };
}
```

### 4.4 AnalyticsService 扩展

在 `lib/shared/services/analytics_service.dart` 中添加便捷方法：

```dart
class AnalyticsService {
  static final instance = AnalyticsService._();
  AnalyticsService._();

  final _queue = AnalyticsReportQueue();

  // ... 其他方法 ...

  /// 追踪页面访问
  void trackPageView({
    required String pageName,
    required String pageRoute,
    String? referrer,
    Map<String, dynamic>? params,
    bool isReturn = false,
  }) {
    addEvent(PageViewEvent(
      pageName: pageName,
      pageRoute: pageRoute,
      timestamp: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      referrer: referrer,
      params: params,
      isReturn: isReturn,
    ));
  }

  /// 追踪页面离开
  void trackPageLeave({
    required String pageName,
    required String pageRoute,
    required int duration,
    Map<String, dynamic>? params,
  }) {
    addEvent(PageLeaveEvent(
      pageName: pageName,
      pageRoute: pageRoute,
      timestamp: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      duration: duration,
      params: params,
    ));
  }

  /// 追踪 Tab 切换
  void trackTabSwitch({
    required int fromTab,
    required int toTab,
    required String fromTabName,
    required String toTabName,
    required int duration,
  }) {
    addEvent(TabSwitchEvent(
      fromTab: fromTab,
      toTab: toTab,
      fromTabName: fromTabName,
      toTabName: toTabName,
      timestamp: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      duration: duration,
    ));
  }

  /// 追踪按钮点击
  void trackButtonClick({
    required String buttonId,
    required String buttonName,
    required String pageName,
    Map<String, dynamic>? context,
  }) {
    addEvent(ButtonClickEvent(
      buttonId: buttonId,
      buttonName: buttonName,
      pageName: pageName,
      timestamp: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      context: context,
    ));
  }

  /// 通用事件添加方法
  void addEvent(AnalyticsEvent event) {
    _queue.addEvent(event);
  }
}
```

---

## 五、上报基础设施

### 5.1 上报队列管理

```dart
/// 上报队列管理器
/// - 批量上报：累积 10 条或 30 秒后批量发送
/// - 离线缓存：无网络时本地存储，重连后补报
/// - 去重机制：相同事件 1 秒内不重复上报
class AnalyticsReportQueue {
  final List<AnalyticsEvent> _queue = [];
  Timer? _batchTimer;

  static const _batchSize = 10;
  static const _batchInterval = Duration(seconds: 30);

  void addEvent(AnalyticsEvent event) {
    // 去重检查
    if (_isDuplicate(event)) return;

    _queue.add(event);

    // 达到批量大小，立即发送
    if (_queue.length >= _batchSize) {
      _flush();
    } else {
      // 启动定时器
      _batchTimer ??= Timer(_batchInterval, _flush);
    }
  }

  Future<void> _flush() async {
    if (_queue.isEmpty) return;

    _batchTimer?.cancel();
    _batchTimer = null;

    final events = List<AnalyticsEvent>.from(_queue);
    _queue.clear();

    try {
      await _sendEvents(events);
    } catch (e) {
      // 发送失败，存入本地缓存
      await _cacheEvents(events);
    }
  }

  /// 应用启动时，补报离线数据
  Future<void> replayOfflineEvents() async {
    final cachedEvents = await _loadCachedEvents();
    if (cachedEvents.isNotEmpty) {
      await _sendEvents(cachedEvents);
      await _clearCache();
    }
  }
}
```

### 5.2 网络状态感知

```dart
/// 网络状态监听
class NetworkAwareReporter {
  bool _isOnline = true;

  void init() {
    Connectivity().onConnectivityChanged.listen((result) {
      final wasOffline = !_isOnline;
      _isOnline = result != ConnectivityResult.none;

      // 从离线恢复在线，触发补报
      if (wasOffline && _isOnline) {
        AnalyticsReportQueue.instance.replayOfflineEvents();
      }
    });
  }
}
```

### 5.3 生命周期处理

```dart
/// App 生命周期处理
class AnalyticsLifecycleObserver extends WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
        // App 进入后台，立即上报当前状态
        AnalyticsReportQueue.instance.flush();
        // 直播/视频场景记录离开原因
        LiveAttendanceTracker.instance.onAppBackground();
        VideoProgressTracker.instance.onAppBackground();
        break;
      case AppLifecycleState.resumed:
        // App 恢复前台，补报离线数据
        AnalyticsReportQueue.instance.replayOfflineEvents();
        break;
      default:
        break;
    }
  }
}
```

---

## 六、API 接口设计

### 6.1 批量上报接口

```
POST /api/v1/analytics/events
```

**Request Body:**
```json
{
  "events": [
    {
      "type": "video_progress",
      "lessonId": 123,
      "courseId": 456,
      "timestamp": 1705200000,
      "data": {
        "position": 120,
        "duration": 600,
        "progress": 0.2,
        "watchedDuration": 115
      }
    },
    {
      "type": "live_heartbeat",
      "lessonId": 124,
      "courseId": 456,
      "timestamp": 1705200060,
      "data": {}
    }
  ]
}
```

**Response:**
```json
{
  "success": true,
  "processed": 2
}
```

### 6.2 进度查询接口

```
GET /api/v1/analytics/progress?lessonId=123
```

**Response:**
```json
{
  "lessonId": 123,
  "videoProgress": 0.85,
  "lastPosition": 510,
  "watchedDuration": 480,
  "isCompleted": false
}
```

---

## 七、关键文件

| 场景 | 集成文件 |
|------|----------|
| 直播出勤 | `lib/features/home/presentation/widgets/lesson/lesson_live_button.dart` |
| 视频观看 | `lib/shared/widgets/video_player/src/core/video_player_controller.dart` |
| 资料预览 | `lib/features/workspace/presentation/pages/resource_center_page.dart` |
| 页面访问追踪 | `lib/app/router/analytics_route_observer.dart` (新建) |
| Tab 切换追踪 | 主导航页面 (集成 `TabSwitchTracker`) |
| 按钮点击追踪 | `lib/shared/widgets/analytics/trackable_button.dart` (新建) |
| 上报队列 | `lib/shared/services/analytics_service.dart` (新建) |
| 网络感知 | `lib/core/network/connectivity_service.dart` (新建) |

---

## 相关文档

- [工作台模块概览](./README.md)
- [资料中心模块](./resource-center.md)
- [OpenSpec 数据看板规划](../../../../openspec/changes/analytics/)
