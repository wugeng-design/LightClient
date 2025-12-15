import '../entities/course.dart';

/// Course repository interface
abstract class CourseRepository {
  /// Get course list (我的课程)
  ///
  /// [status] 状态筛选：1-进行中，2-已结束，3-未开始
  Future<List<Course>> getCourses({
    int? status,
  });

  /// Get course detail (includes chapters)
  Future<Course> getCourseDetail({
    required int courseId,
  });
}
