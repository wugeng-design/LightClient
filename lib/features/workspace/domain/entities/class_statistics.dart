import '../../../../shared/domain/enums/lesson_type.dart';
import '../../../../shared/domain/enums/progress_status.dart';

// Re-export shared enums for convenience
export '../../../../shared/domain/enums/lesson_type.dart';
export '../../../../shared/domain/enums/progress_status.dart';

/// 班级统计实体
class ClassStatistics {
  const ClassStatistics({
    required this.classId,
    required this.className,
    required this.totalStudents,
    required this.avgCompletionRate,
    this.courseName,
  });

  /// 班级 ID
  final int classId;

  /// 班级名称
  final String className;

  /// 总学员数
  final int totalStudents;

  /// 平均完成率（百分比）
  final double avgCompletionRate;

  /// 课程名称（可选）
  final String? courseName;
}

/// 学员统计实体
class StudentStatistics {
  const StudentStatistics({
    required this.userId,
    required this.nickname,
    this.avatar,
    this.email,
    required this.completedLessons,
    required this.completionRate,
    required this.overdueCount,
  });

  /// 学员 ID
  final int userId;

  /// 学员昵称
  final String nickname;

  /// 头像
  final String? avatar;

  /// 邮箱
  final String? email;

  /// 已完成课节数
  final int completedLessons;

  /// 完成率（百分比）
  final double completionRate;

  /// 逾期课节数
  final int overdueCount;
}

/// 班级学员统计响应
class ClassStudentsStatistics {
  const ClassStudentsStatistics({
    required this.classId,
    required this.className,
    required this.totalLessons,
    required this.students,
  });

  /// 班级 ID
  final int classId;

  /// 班级名称
  final String className;

  /// 总课节数
  final int totalLessons;

  /// 学员列表
  final List<StudentStatistics> students;
}

/// 课节详情实体
class LessonDetail {
  const LessonDetail({
    required this.lessonId,
    required this.lessonName,
    required this.lessonType,
    required this.status,
    this.completedAt,
    this.endTime,
    this.isOverdue = false,
    this.watchProgress,
    this.scrollProgress,
  });

  /// 课节 ID
  final int lessonId;

  /// 课节名称
  final String lessonName;

  /// 课节类型
  final LessonType lessonType;

  /// 进度状态
  final ProgressStatus status;

  /// 完成时间（毫秒时间戳）
  final int? completedAt;

  /// 截止时间（毫秒时间戳）
  final int? endTime;

  /// 是否逾期
  final bool isOverdue;

  /// 观看进度（录播课）
  final int? watchProgress;

  /// 滚动进度（图文课）
  final int? scrollProgress;
}

/// 学员课节详情响应
class StudentLessonDetail {
  const StudentLessonDetail({
    required this.userId,
    required this.nickname,
    required this.classId,
    required this.className,
    required this.totalLessons,
    required this.completedLessons,
    required this.completionRate,
    required this.lessons,
  });

  /// 学员 ID
  final int userId;

  /// 学员昵称
  final String nickname;

  /// 班级 ID
  final int classId;

  /// 班级名称
  final String className;

  /// 总课节数
  final int totalLessons;

  /// 已完成课节数
  final int completedLessons;

  /// 完成率（百分比）
  final double completionRate;

  /// 课节列表
  final List<LessonDetail> lessons;
}
