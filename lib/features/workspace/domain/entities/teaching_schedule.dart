import 'package:equatable/equatable.dart';

/// 任教课节信息
class TeachingLesson extends Equatable {
  const TeachingLesson({
    required this.id,
    required this.name,
    required this.startTime,
    required this.endTime,
    this.lessonType,
    this.status,
  });

  final int id;
  final String name;
  final int startTime; // Unix timestamp
  final int endTime; // Unix timestamp
  final int? lessonType; // 课程类型: 1-录播, 2-图文, 3-直播, 4-讨论, 5-作业
  final int? status; // 状态: 1-未开始, 2-进行中, 3-已结束

  @override
  List<Object?> get props => [id, name, startTime, endTime, lessonType, status];
}

/// 任教班级信息（包含该班级的课节列表）
class TeachingClass extends Equatable {
  const TeachingClass({
    required this.classId,
    required this.className,
    required this.lessons,
  });

  final int classId;
  final String className;
  final List<TeachingLesson> lessons;

  @override
  List<Object?> get props => [classId, className, lessons];
}

/// 教学人员信息
class TeachingStaff extends Equatable {
  const TeachingStaff({
    required this.id,
    required this.nickname,
    this.avatar,
    this.role,
  });

  final int id;
  final String nickname;
  final String? avatar;
  final String? role; // admin, senior_teacher, teacher

  @override
  List<Object?> get props => [id, nickname, avatar, role];
}

/// 团队教学人员列表（分组）
class TeachingStaffList extends Equatable {
  const TeachingStaffList({
    this.admins = const [],
    this.seniorTeachers = const [],
    this.teachers = const [],
  });

  final List<TeachingStaff> admins; // 有授课的管理员（大使长）
  final List<TeachingStaff> seniorTeachers; // 大使
  final List<TeachingStaff> teachers; // 教师

  bool get isEmpty =>
      admins.isEmpty && seniorTeachers.isEmpty && teachers.isEmpty;

  @override
  List<Object?> get props => [admins, seniorTeachers, teachers];
}
