import '../models/lesson_progress_dto.dart';

/// 学习进度远程数据源接口
///
/// 对应 API 文档中 App 端的学习进度相关接口
abstract class ProgressRemoteDatasource {
  /// 上报学习进度
  ///
  /// POST /api/v2/app/lessons/:lessonId/progress
  ///
  /// [lessonId] 课节ID
  /// [type] 上报类型：video(录播课)/text(图文课)/enter(直播课/讨论课)
  /// [watchDuration] 录播课：本次新增观看时长(秒)
  /// [currentPosition] 录播课：当前播放位置(秒)
  /// [totalDuration] 录播课：视频总时长(秒)
  /// [scrollProgress] 图文课：滚动进度(0-100)
  Future<ProgressReportResultDto> reportProgress({
    required int lessonId,
    required String type,
    int? watchDuration,
    int? currentPosition,
    int? totalDuration,
    int? scrollProgress,
  });

  /// 获取课节学习进度
  ///
  /// GET /api/v2/app/lessons/:lessonId/progress
  Future<LessonProgressDto> getLessonProgress({
    required int lessonId,
  });

  /// 获取课程学习进度
  ///
  /// GET /api/v2/app/courses/:id/progress
  Future<CourseProgressDto> getCourseProgress({
    required int courseId,
  });
}
