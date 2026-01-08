import '../entities/teaching_schedule.dart';

/// 课程表 Repository 接口
abstract class ScheduleRepository {
  /// 获取我的任教课节
  ///
  /// 返回当前用户任教的所有班级及其课节列表
  Future<List<TeachingClass>> getMyTeachingSchedule();

  /// 获取团队教学人员列表
  ///
  /// 返回所有有授课任务的人员，按角色分组
  Future<TeachingStaffList> getTeachingStaffList();

  /// 获取指定人员的任教课节
  ///
  /// [userId] 目标用户ID
  /// 返回该用户任教的所有班级及其课节列表
  Future<List<TeachingClass>> getUserTeachingSchedule(int userId);
}
