import '../entities/lesson_progress.dart';
import '../enums/enums.dart';

/// 学习进度 Repository 接口
///
/// 提供学习进度相关的业务操作
abstract class ProgressRepository {
  /// 上报学习进度
  ///
  /// [lessonId] 课节ID
  /// [type] 上报类型
  /// [watchDuration] 录播课：本次新增观看时长(秒)
  /// [currentPosition] 录播课：当前播放位置(秒)
  /// [totalDuration] 录播课：视频总时长(秒)
  /// [scrollProgress] 图文课：滚动进度(0-100)
  Future<ProgressReportResult> reportProgress({
    required int lessonId,
    required ProgressReportType type,
    int? watchDuration,
    int? currentPosition,
    int? totalDuration,
    int? scrollProgress,
  });

  /// 获取课节学习进度
  Future<LessonProgress> getLessonProgress({
    required int lessonId,
  });

  /// 获取课程学习进度
  Future<CourseProgress> getCourseProgress({
    required int courseId,
  });
}
