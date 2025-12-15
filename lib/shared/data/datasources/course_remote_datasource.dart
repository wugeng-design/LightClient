import '../models/course_dto.dart';

/// Course remote datasource interface
abstract class CourseRemoteDatasource {
  /// Get course list (我的课程)
  ///
  /// API: GET /api/v1/courses
  /// [status] 状态筛选：1-进行中，2-已结束，3-未开始
  Future<List<CourseDto>> getCourses({
    int? status,
  });

  /// Get course detail (includes chapters)
  Future<CourseDto> getCourseDetail({
    required int courseId,
  });
}
