import 'package:equatable/equatable.dart';

/// 授课班级信息（对应 API 1.1 返回的 ScheduledClass）
class ScheduledClass extends Equatable {
  const ScheduledClass({
    required this.id,
    required this.name,
    this.remark,
    this.startTime,
    this.endTime,
    this.status,
    this.organizationId,
  });

  final int id;
  final String name;
  final String? remark;
  final int? startTime; // Unix timestamp (秒)
  final int? endTime; // Unix timestamp (秒)
  final int? status; // 状态：1-未开始 2-进行中 3-已结束
  final int? organizationId;

  factory ScheduledClass.fromJson(Map<String, dynamic> json) {
    return ScheduledClass(
      id: json['id'] as int,
      name: json['name'] as String? ?? '',
      remark: json['remark'] as String?,
      startTime: json['startTime'] as int?,
      endTime: json['endTime'] as int?,
      status: json['status'] as int?,
      organizationId: json['organizationId'] as int?,
    );
  }

  @override
  List<Object?> get props => [id, name, remark, startTime, endTime, status, organizationId];
}

/// 授课课程信息（对应 API 2.1 返回的 ScheduledCourse）
class ScheduledCourse extends Equatable {
  const ScheduledCourse({
    required this.id,
    required this.name,
    this.description,
    this.status,
    this.createdAt,
  });

  final int id;
  final String name;
  final String? description;
  final int? status;
  final int? createdAt; // Unix timestamp (秒)

  factory ScheduledCourse.fromJson(Map<String, dynamic> json) {
    return ScheduledCourse(
      id: json['id'] as int,
      name: json['name'] as String? ?? '',
      description: json['description'] as String?,
      status: json['status'] as int?,
      createdAt: json['createdAt'] as int?,
    );
  }

  @override
  List<Object?> get props => [id, name, description, status, createdAt];
}

/// 教学人员信息（对应 API 1.2 返回的 TeachingStaffMember）
class TeachingStaff extends Equatable {
  const TeachingStaff({
    required this.userId,
    required this.nickname,
    this.avatar,
  });

  final int userId;
  final String nickname;
  final String? avatar;

  factory TeachingStaff.fromJson(Map<String, dynamic> json) {
    return TeachingStaff(
      userId: json['userId'] as int,
      nickname: json['nickname'] as String? ?? '',
      avatar: json['avatar'] as String?,
    );
  }

  @override
  List<Object?> get props => [userId, nickname, avatar];
}

/// 教学人员分页结果（对应 API 1.2/1.3 返回结构）
class TeachingStaffPage extends Equatable {
  const TeachingStaffPage({
    required this.items,
    required this.total,
    required this.hasMore,
  });

  final List<TeachingStaff> items;
  final int total;
  final bool hasMore;

  factory TeachingStaffPage.fromJson(Map<String, dynamic> json, int currentPage, int pageSize) {
    final list = json['list'] as List<dynamic>? ?? [];
    final total = json['total'] as int? ?? 0;
    final items = list
        .map((e) => TeachingStaff.fromJson(e as Map<String, dynamic>))
        .toList();
    // 判断是否还有更多数据
    final hasMore = currentPage * pageSize < total;
    return TeachingStaffPage(
      items: items,
      total: total,
      hasMore: hasMore,
    );
  }

  @override
  List<Object?> get props => [items, total, hasMore];
}

/// 课节信息（对应课程下的课节列表）
class TeachingLesson extends Equatable {
  const TeachingLesson({
    required this.id,
    required this.name,
    this.lessonType,
    this.startTime = 0,
    this.endTime = 0,
    this.status,
  });

  final int id;
  final String name;
  final int? lessonType; // 课节类型：1-录播课 2-图文课 3-直播课 4-讨论课 5-作业
  final int startTime; // Unix timestamp (秒)
  final int endTime; // Unix timestamp (秒)
  final int? status; // 状态：1-未开始 2-进行中 3-已结束

  factory TeachingLesson.fromJson(Map<String, dynamic> json) {
    return TeachingLesson(
      id: json['id'] as int,
      name: json['name'] as String? ?? '',
      lessonType: json['lessonType'] as int?,
      startTime: json['startTime'] as int? ?? 0,
      endTime: json['endTime'] as int? ?? 0,
      status: json['status'] as int?,
    );
  }

  @override
  List<Object?> get props => [id, name, lessonType, startTime, endTime, status];
}

/// 团队教学人员列表（合并大使和教师，用于UI展示）
class TeachingStaffList extends Equatable {
  const TeachingStaffList({
    this.seniorTeachers = const [],
    this.teachers = const [],
  });

  final List<TeachingStaff> seniorTeachers; // 大使
  final List<TeachingStaff> teachers; // 教师

  bool get isEmpty => seniorTeachers.isEmpty && teachers.isEmpty;

  @override
  List<Object?> get props => [seniorTeachers, teachers];
}
