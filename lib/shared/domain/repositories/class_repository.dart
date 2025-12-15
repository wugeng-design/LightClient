import '../entities/class_info.dart';
import '../entities/class_members.dart';
import '../entities/course.dart';
import '../enums/enums.dart';

/// Class repository interface
abstract class ClassRepository {
  /// Get class list
  ///
  /// [status] 状态筛选
  Future<List<ClassInfo>> getClasses({
    ClassStatus? status,
  });

  /// Get class members
  Future<ClassMembers> getClassMembers({
    required int classId,
  });

  /// Get class courses
  Future<List<Course>> getClassCourses({
    required int classId,
    CourseStatus? status,
  });
}
