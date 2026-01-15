import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/core.dart';
import 'analytics_events.dart';
import 'analytics_queue.dart';

/// 数据分析服务
///
/// 统一的数据上报入口，提供便捷的追踪方法
///
/// 使用方式:
/// ```dart
/// // 追踪页面访问
/// AnalyticsService.instance.trackPageView(
///   pageName: 'home',
///   pageRoute: '/home',
/// );
///
/// // 追踪按钮点击
/// AnalyticsService.instance.trackButtonClick(
///   buttonId: 'live_enter_btn',
///   buttonName: '进入直播',
///   pageName: 'home',
/// );
/// ```
///
/// 更新: 2025-01-15

class AnalyticsService {
  // 单例模式
  static final AnalyticsService instance = AnalyticsService._();
  AnalyticsService._();

  // 上报队列
  final AnalyticsReportQueue _queue = AnalyticsReportQueue();

  // 生命周期观察器
  AnalyticsLifecycleObserver? _lifecycleObserver;

  // 是否已初始化
  bool _initialized = false;

  // SharedPreferences 键名（与 AnalyticsReportQueue 保持一致）
  static const String _userIdKey = 'analytics_user_id';

  /// 设置当前用户ID
  ///
  /// 应该在登录成功后调用
  Future<void> setUserId(int userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_userIdKey, userId);
      Logger.debug('[Analytics] User ID set: $userId');
    } catch (e) {
      Logger.error('[Analytics] Failed to set user ID: $e');
    }
  }

  /// 清除当前用户ID
  ///
  /// 应该在退出登录时调用
  Future<void> clearUserId() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_userIdKey);
      Logger.debug('[Analytics] User ID cleared');
    } catch (e) {
      Logger.error('[Analytics] Failed to clear user ID: $e');
    }
  }

  /// 获取当前用户ID
  Future<int?> getCurrentUserId() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getInt(_userIdKey);
    } catch (e) {
      Logger.error('[Analytics] Failed to get user ID: $e');
      return null;
    }
  }

  /// 初始化服务
  ///
  /// 应该在应用启动时调用
  void initialize() {
    if (_initialized) {
      Logger.warning('[Analytics] Service already initialized');
      return;
    }

    Logger.info('[Analytics] Initializing service...');

    // 初始化队列（网络监听、离线补报等）
    _queue.initialize();

    // 注册生命周期监听
    _lifecycleObserver = AnalyticsLifecycleObserver(_queue);
    WidgetsBinding.instance.addObserver(_lifecycleObserver!);

    _initialized = true;
    Logger.info('[Analytics] ✅ Service initialized');
  }

  /// 添加事件到队列（通用方法）
  void addEvent(AnalyticsEvent event) {
    if (!_initialized) {
      Logger.warning('[Analytics] Service not initialized, call initialize() first');
      return;
    }

    _queue.addEvent(event);
  }

  // ============================================
  // 页面访问追踪
  // ============================================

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
      timestamp: _currentTimestamp(),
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
      timestamp: _currentTimestamp(),
      duration: duration,
      params: params,
    ));
  }

  // ============================================
  // Tab 切换追踪
  // ============================================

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
      timestamp: _currentTimestamp(),
      duration: duration,
    ));
  }

  // ============================================
  // 按钮点击追踪
  // ============================================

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
      timestamp: _currentTimestamp(),
      context: context,
    ));
  }

  // ============================================
  // 学习行为追踪
  // ============================================

  /// 追踪直播出勤事件
  void trackLiveAttendance({
    required String eventType, // 'live_enter', 'live_leave', 'live_heartbeat'
    required int lessonId,
    required int courseId,
    int? duration,
    String? leaveReason,
  }) {
    addEvent(LiveAttendanceEvent(
      eventType: eventType,
      lessonId: lessonId,
      courseId: courseId,
      timestamp: _currentTimestamp(),
      duration: duration,
      leaveReason: leaveReason,
    ));
  }

  /// 追踪视频观看进度
  void trackVideoProgress({
    required String eventType, // 'video_start', 'video_progress', 'video_pause', etc.
    required int lessonId,
    required int courseId,
    required int position,
    required int duration,
    required double progress,
    required int watchedDuration,
    int? seekFrom,
    int? seekTo,
  }) {
    addEvent(VideoProgressEvent(
      eventType: eventType,
      lessonId: lessonId,
      courseId: courseId,
      timestamp: _currentTimestamp(),
      position: position,
      duration: duration,
      progress: progress,
      watchedDuration: watchedDuration,
      seekFrom: seekFrom,
      seekTo: seekTo,
    ));
  }

  /// 追踪文档预览
  void trackDocumentView({
    required String eventType, // 'document_open', 'document_page', etc.
    required int documentId,
    required String documentType,
    int? currentPage,
    int? totalPages,
    int? viewDuration,
    double? scrollPosition,
  }) {
    addEvent(DocumentViewEvent(
      eventType: eventType,
      documentId: documentId,
      documentType: documentType,
      timestamp: _currentTimestamp(),
      currentPage: currentPage,
      totalPages: totalPages,
      viewDuration: viewDuration,
      scrollPosition: scrollPosition,
    ));
  }

  // ============================================
  // 工具方法
  // ============================================

  /// 强制立即上报（用于 App 进入后台等场景）
  Future<void> flush() async {
    await _queue.flushImmediately();
  }

  /// 获取当前队列大小
  int get queueSize => _queue.queueSize;

  /// 获取缓存大小
  Future<int> getCacheSize() async {
    return await _queue.getCacheSize();
  }

  /// 获取当前时间戳（秒）
  int _currentTimestamp() {
    return DateTime.now().millisecondsSinceEpoch ~/ 1000;
  }

  /// 清理资源
  void dispose() {
    if (_lifecycleObserver != null) {
      WidgetsBinding.instance.removeObserver(_lifecycleObserver!);
    }
    _queue.dispose();
    _initialized = false;
    Logger.info('[Analytics] Service disposed');
  }
}

/// App 生命周期观察器
///
/// 监听 App 前后台切换，确保数据不丢失
class AnalyticsLifecycleObserver extends WidgetsBindingObserver {
  final AnalyticsReportQueue _queue;

  AnalyticsLifecycleObserver(this._queue);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
        // App 进入后台，立即上报当前队列中的数据
        Logger.info('[Analytics] App paused, flushing queue...');
        _queue.flushImmediately();
        break;

      case AppLifecycleState.resumed:
        // App 恢复前台，无需特殊处理
        // 网络恢复会自动触发补报
        Logger.debug('[Analytics] App resumed');
        break;

      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
        // 其他状态不处理
        break;
    }
  }
}
