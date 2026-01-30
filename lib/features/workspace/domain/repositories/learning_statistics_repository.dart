import '../entities/class_statistics.dart';

/// 学习统计 Repository 接口
abstract class LearningStatisticsRepository {
  /// 获取班级列表统计
  ///
  /// 老师只能看到自己任教的班级
  /// 管理员/超管可以看到所有班级
  Future<List<ClassStatistics>> getClassStatistics();

  /// 获取班级学员统计
  ///
  /// [classId] 班级 ID
  /// [sortBy] 排序字段：completionRate(完成率)/overdueCount(逾期数)
  /// [order] 排序方向：asc(升序)/desc(降序)
  Future<ClassStudentsStatistics> getClassStudentsStatistics({
    required int classId,
    String sortBy = 'completionRate',
    String order = 'desc',
  });

  /// 获取学员课节详情
  ///
  /// [classId] 班级 ID
  /// [userId] 学员 ID
  Future<StudentLessonDetail> getStudentLessonDetail({
    required int classId,
    required int userId,
  });
}
