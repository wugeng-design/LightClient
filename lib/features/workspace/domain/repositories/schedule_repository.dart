import '../../../../core/core.dart';
import '../entities/teaching_schedule.dart';

/// 课程表 Repository 接口
///
/// 对应 API 文档 v1-scheduling-api.md
abstract class ScheduleRepository {
  /// 1.1 获取授课班级列表
  ///
  /// [userId] 可选，查询指定用户的授课班级，不传则查询当前登录用户
  /// 返回用户参与授课的所有班级
  ///
  /// API: GET /api/v1/classes/scheduled
  Future<List<ScheduledClass>> getScheduledClasses({int? userId});

  /// 1.2 获取高级教师（大使）列表
  ///
  /// 分页接口，支持下拉刷新和加载更多
  /// 仅大使和管理员可访问
  ///
  /// API: GET /api/v1/classes/members/senior-teachers
  Future<TeachingStaffPage> getSeniorTeachers({
    int page = 1,
    int pageSize = 20,
  });

  /// 1.3 获取教师列表
  ///
  /// 分页接口，支持下拉刷新和加载更多
  /// 仅大使和管理员可访问
  ///
  /// API: GET /api/v1/classes/members/teachers
  Future<TeachingStaffPage> getTeachers({
    int page = 1,
    int pageSize = 20,
  });

  /// 2.1 获取授课课程列表
  ///
  /// [classId] 班级ID（必填）
  /// [userId] 可选，查询指定用户在该班级的授课课程，不传则查询当前登录用户
  ///
  /// API: GET /api/v1/courses/scheduled
  Future<List<Course>> getScheduledCourses({
    required int classId,
    int? userId,
  });
}
