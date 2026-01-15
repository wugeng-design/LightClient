/// 数据分析事件定义
///
/// 定义所有上报事件的数据结构
///
/// 更新: 2025-01-15

/// 分析事件基类
abstract class AnalyticsEvent {
  final String eventType;
  final int timestamp;

  const AnalyticsEvent({
    required this.eventType,
    required this.timestamp,
  });

  /// 转换为 JSON 格式用于上报
  Map<String, dynamic> toJson();
}

// ============================================
// 一、学习行为事件
// ============================================

/// 直播出勤事件
class LiveAttendanceEvent extends AnalyticsEvent {
  final int lessonId;
  final int courseId;
  final int? duration;
  final String? leaveReason;

  const LiveAttendanceEvent({
    required super.eventType,
    required this.lessonId,
    required this.courseId,
    required super.timestamp,
    this.duration,
    this.leaveReason,
  });

  @override
  Map<String, dynamic> toJson() => {
        'type': eventType,
        'timestamp': timestamp,
        'data': {
          'lesson_id': lessonId,
          'course_id': courseId,
          if (duration != null) 'duration': duration,
          if (leaveReason != null) 'leave_reason': leaveReason,
        },
      };
}

/// 视频观看进度事件
class VideoProgressEvent extends AnalyticsEvent {
  final int lessonId;
  final int courseId;
  final int position;
  final int duration;
  final double progress;
  final int watchedDuration;
  final int? seekFrom;
  final int? seekTo;

  const VideoProgressEvent({
    required super.eventType,
    required this.lessonId,
    required this.courseId,
    required super.timestamp,
    required this.position,
    required this.duration,
    required this.progress,
    required this.watchedDuration,
    this.seekFrom,
    this.seekTo,
  });

  @override
  Map<String, dynamic> toJson() => {
        'type': eventType,
        'timestamp': timestamp,
        'data': {
          'lesson_id': lessonId,
          'course_id': courseId,
          'position': position,
          'duration': duration,
          'progress': progress,
          'watched_duration': watchedDuration,
          if (seekFrom != null) 'seek_from': seekFrom,
          if (seekTo != null) 'seek_to': seekTo,
        },
      };
}

/// 文档预览事件
class DocumentViewEvent extends AnalyticsEvent {
  final int documentId;
  final String documentType;
  final int? currentPage;
  final int? totalPages;
  final int? viewDuration;
  final double? scrollPosition;

  const DocumentViewEvent({
    required super.eventType,
    required this.documentId,
    required this.documentType,
    required super.timestamp,
    this.currentPage,
    this.totalPages,
    this.viewDuration,
    this.scrollPosition,
  });

  @override
  Map<String, dynamic> toJson() => {
        'type': eventType,
        'timestamp': timestamp,
        'data': {
          'document_id': documentId,
          'document_type': documentType,
          if (currentPage != null) 'current_page': currentPage,
          if (totalPages != null) 'total_pages': totalPages,
          if (viewDuration != null) 'view_duration': viewDuration,
          if (scrollPosition != null) 'scroll_position': scrollPosition,
        },
      };
}

// ============================================
// 二、用户行为事件
// ============================================

/// 页面访问事件
class PageViewEvent extends AnalyticsEvent {
  final String pageName;
  final String pageRoute;
  final String? referrer;
  final Map<String, dynamic>? params;
  final bool isReturn;

  const PageViewEvent({
    required this.pageName,
    required this.pageRoute,
    required super.timestamp,
    this.referrer,
    this.params,
    this.isReturn = false,
  }) : super(eventType: 'page_view');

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

/// 页面离开事件
class PageLeaveEvent extends AnalyticsEvent {
  final String pageName;
  final String pageRoute;
  final int duration;
  final Map<String, dynamic>? params;

  const PageLeaveEvent({
    required this.pageName,
    required this.pageRoute,
    required super.timestamp,
    required this.duration,
    this.params,
  }) : super(eventType: 'page_leave');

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

/// Tab 切换事件
class TabSwitchEvent extends AnalyticsEvent {
  final int fromTab;
  final int toTab;
  final String fromTabName;
  final String toTabName;
  final int duration;

  const TabSwitchEvent({
    required this.fromTab,
    required this.toTab,
    required this.fromTabName,
    required this.toTabName,
    required super.timestamp,
    required this.duration,
  }) : super(eventType: 'tab_switch');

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

/// 按钮点击事件
class ButtonClickEvent extends AnalyticsEvent {
  final String buttonId;
  final String buttonName;
  final String pageName;
  final Map<String, dynamic>? context;

  const ButtonClickEvent({
    required this.buttonId,
    required this.buttonName,
    required this.pageName,
    required super.timestamp,
    this.context,
  }) : super(eventType: 'button_click');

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
