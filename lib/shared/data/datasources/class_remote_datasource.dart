import '../models/class_info_dto.dart';
import '../models/course_dto.dart';

/// Class remote datasource interface
abstract class ClassRemoteDatasource {
  /// Get class list
  ///
  /// API: GET /api/v1/classes
  /// [status] 状态筛选
  Future<List<ClassInfoDto>> getClasses({
    int? status,
  });

  /// Get class members
  ///
  /// [roles] 人员类型筛选：student/teacher/senior_teacher/class_monitor
  Future<ClassMembersDto> getClassMembers({
    required int classId,
    String? roles,
  });

  /// Get class courses
  Future<List<CourseDto>> getClassCourses({
    required int classId,
    int? status,
  });
}
