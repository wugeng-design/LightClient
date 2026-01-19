import 'package:json_annotation/json_annotation.dart';

import '../../domain/entities/lesson_progress.dart';
import '../../domain/enums/enums.dart';

part 'lesson_progress_dto.g.dart';

/// 课节学习进度 DTO
///
/// 对应 API: GET /api/v2/app/lessons/:lessonId/progress
@JsonSerializable()
class LessonProgressDto {
  const LessonProgressDto({
    this.status,
    this.firstAccessAt,
    this.completedAt,
    this.watchProgress,
    this.watchDuration,
    this.lastPosition,
    this.scrollProgress,
    this.completed,
  });

  /// 进度状态：0-未开始/1-学习中/2-已完成
  final int? status;

  /// 首次访问时间（毫秒时间戳）
  final int? firstAccessAt;

  /// 完成时间（毫秒时间戳）
  final int? completedAt;

  /// 观看进度(0-100)，录播课用
  final int? watchProgress;

  /// 累计观看时长(秒)，录播课用
  final int? watchDuration;

  /// 上次播放位置(秒)，录播课用
  final int? lastPosition;

  /// 滚动进度(0-100)，图文课用
  final int? scrollProgress;

  /// 是否已完成
  final bool? completed;

  factory LessonProgressDto.fromJson(Map<String, dynamic> json) =>
      _$LessonProgressDtoFromJson(json);

  Map<String, dynamic> toJson() => _$LessonProgressDtoToJson(this);

  LessonProgress toEntity() {
    return LessonProgress(
      status: ProgressStatus.fromInt(status ?? 0),
      firstAccessAt: firstAccessAt,
      completedAt: completedAt,
      watchProgress: watchProgress ?? 0,
      watchDuration: watchDuration ?? 0,
      lastPosition: lastPosition ?? 0,
      scrollProgress: scrollProgress ?? 0,
      completed: completed ?? false,
    );
  }
}

/// 上报进度响应 DTO
///
/// 对应 API: POST /api/v2/app/lessons/:lessonId/progress
@JsonSerializable()
class ProgressReportResultDto {
  const ProgressReportResultDto({
    this.status,
    this.watchProgress,
    this.scrollProgress,
    this.completed,
  });

  /// 进度状态
  final int? status;

  /// 观看进度(0-100)
  final int? watchProgress;

  /// 滚动进度(0-100)
  final int? scrollProgress;

  /// 是否已完成
  final bool? completed;

  factory ProgressReportResultDto.fromJson(Map<String, dynamic> json) =>
      _$ProgressReportResultDtoFromJson(json);

  Map<String, dynamic> toJson() => _$ProgressReportResultDtoToJson(this);

  ProgressReportResult toEntity() {
    return ProgressReportResult(
      status: ProgressStatus.fromInt(status ?? 0),
      watchProgress: watchProgress ?? 0,
      scrollProgress: scrollProgress ?? 0,
      completed: completed ?? false,
    );
  }
}

/// 课节进度列表项 DTO
///
/// 用于课程进度列表中的单个课节进度信息
@JsonSerializable()
class LessonProgressItemDto {
  const LessonProgressItemDto({
    this.lessonId,
    this.lessonName,
    this.lessonType,
    this.status,
    this.watchProgress,
    this.scrollProgress,
    this.completedAt,
  });

  /// 课节ID
  final int? lessonId;

  /// 课节名称
  final String? lessonName;

  /// 课节类型
  final int? lessonType;

  /// 进度状态
  final int? status;

  /// 观看进度(录播课)
  final int? watchProgress;

  /// 滚动进度(图文课)
  final int? scrollProgress;

  /// 完成时间（毫秒时间戳）
  final int? completedAt;

  factory LessonProgressItemDto.fromJson(Map<String, dynamic> json) =>
      _$LessonProgressItemDtoFromJson(json);

  Map<String, dynamic> toJson() => _$LessonProgressItemDtoToJson(this);

  LessonProgressItem toEntity() {
    return LessonProgressItem(
      lessonId: lessonId ?? 0,
      lessonName: lessonName ?? '',
      lessonType: LessonType.fromInt(lessonType ?? 1),
      status: ProgressStatus.fromInt(status ?? 0),
      watchProgress: watchProgress ?? 0,
      scrollProgress: scrollProgress ?? 0,
      completedAt: completedAt,
    );
  }
}

/// 课程学习进度 DTO
///
/// 对应 API: GET /api/v2/app/courses/:id/progress
@JsonSerializable()
class CourseProgressDto {
  const CourseProgressDto({
    this.totalLessons,
    this.completedLessons,
    this.progressPercent,
    this.lessons,
  });

  /// 总课节数
  final int? totalLessons;

  /// 已完成课节数
  final int? completedLessons;

  /// 完成进度百分比
  final double? progressPercent;

  /// 课节进度列表
  final List<LessonProgressItemDto>? lessons;

  factory CourseProgressDto.fromJson(Map<String, dynamic> json) =>
      _$CourseProgressDtoFromJson(json);

  Map<String, dynamic> toJson() => _$CourseProgressDtoToJson(this);

  CourseProgress toEntity() {
    return CourseProgress(
      totalLessons: totalLessons ?? 0,
      completedLessons: completedLessons ?? 0,
      progressPercent: progressPercent ?? 0.0,
      lessons: lessons?.map((e) => e.toEntity()).toList() ?? [],
    );
  }
}
