import 'package:equatable/equatable.dart';

import '../enums/enums.dart';

/// 课节学习进度实体
///
/// 对应 API: GET /api/v2/app/lessons/:lessonId/progress
class LessonProgress extends Equatable {
  const LessonProgress({
    required this.status,
    this.firstAccessAt,
    this.completedAt,
    this.watchProgress = 0,
    this.watchDuration = 0,
    this.lastPosition = 0,
    this.scrollProgress = 0,
    required this.completed,
  });

  /// 进度状态：0-未开始/1-学习中/2-已完成
  final ProgressStatus status;

  /// 首次访问时间（毫秒时间戳）
  final int? firstAccessAt;

  /// 完成时间（毫秒时间戳）
  final int? completedAt;

  /// 观看进度(0-100)，录播课用
  final int watchProgress;

  /// 累计观看时长(秒)，录播课用
  final int watchDuration;

  /// 上次播放位置(秒)，录播课用
  final int lastPosition;

  /// 滚动进度(0-100)，图文课用
  final int scrollProgress;

  /// 是否已完成
  final bool completed;

  @override
  List<Object?> get props => [
        status,
        firstAccessAt,
        completedAt,
        watchProgress,
        watchDuration,
        lastPosition,
        scrollProgress,
        completed,
      ];
}

/// 上报进度后的响应实体
///
/// 对应 API: POST /api/v2/app/lessons/:lessonId/progress
class ProgressReportResult extends Equatable {
  const ProgressReportResult({
    required this.status,
    this.watchProgress = 0,
    this.scrollProgress = 0,
    required this.completed,
  });

  /// 进度状态
  final ProgressStatus status;

  /// 观看进度(0-100)
  final int watchProgress;

  /// 滚动进度(0-100)
  final int scrollProgress;

  /// 是否已完成
  final bool completed;

  @override
  List<Object?> get props => [status, watchProgress, scrollProgress, completed];
}

/// 课节进度列表项
///
/// 用于课程进度列表中的单个课节进度信息
class LessonProgressItem extends Equatable {
  const LessonProgressItem({
    required this.lessonId,
    required this.lessonName,
    required this.lessonType,
    required this.status,
    this.watchProgress = 0,
    this.scrollProgress = 0,
    this.completedAt,
  });

  /// 课节ID
  final int lessonId;

  /// 课节名称
  final String lessonName;

  /// 课节类型
  final LessonType lessonType;

  /// 进度状态
  final ProgressStatus status;

  /// 观看进度(录播课)
  final int watchProgress;

  /// 滚动进度(图文课)
  final int scrollProgress;

  /// 完成时间（毫秒时间戳）
  final int? completedAt;

  @override
  List<Object?> get props => [
        lessonId,
        lessonName,
        lessonType,
        status,
        watchProgress,
        scrollProgress,
        completedAt,
      ];
}

/// 课程学习进度实体
///
/// 对应 API: GET /api/v2/app/courses/:id/progress
class CourseProgress extends Equatable {
  const CourseProgress({
    required this.totalLessons,
    required this.completedLessons,
    required this.progressPercent,
    required this.lessons,
  });

  /// 总课节数
  final int totalLessons;

  /// 已完成课节数
  final int completedLessons;

  /// 完成进度百分比
  final double progressPercent;

  /// 课节进度列表
  final List<LessonProgressItem> lessons;

  @override
  List<Object?> get props => [
        totalLessons,
        completedLessons,
        progressPercent,
        lessons,
      ];
}
