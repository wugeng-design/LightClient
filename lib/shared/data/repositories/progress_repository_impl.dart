import '../../domain/entities/lesson_progress.dart';
import '../../domain/enums/enums.dart';
import '../../domain/repositories/progress_repository.dart';
import '../datasources/progress_remote_datasource.dart';

/// 学习进度 Repository 实现
class ProgressRepositoryImpl implements ProgressRepository {
  ProgressRepositoryImpl(this._remoteDatasource);

  final ProgressRemoteDatasource _remoteDatasource;

  @override
  Future<ProgressReportResult> reportProgress({
    required int lessonId,
    required ProgressReportType type,
    int? watchDuration,
    int? currentPosition,
    int? totalDuration,
    int? scrollProgress,
  }) async {
    final dto = await _remoteDatasource.reportProgress(
      lessonId: lessonId,
      type: type.value,
      watchDuration: watchDuration,
      currentPosition: currentPosition,
      totalDuration: totalDuration,
      scrollProgress: scrollProgress,
    );
    return dto.toEntity();
  }

  @override
  Future<LessonProgress> getLessonProgress({
    required int lessonId,
  }) async {
    final dto = await _remoteDatasource.getLessonProgress(lessonId: lessonId);
    return dto.toEntity();
  }

  @override
  Future<CourseProgress> getCourseProgress({
    required int courseId,
  }) async {
    final dto = await _remoteDatasource.getCourseProgress(courseId: courseId);
    return dto.toEntity();
  }
}
