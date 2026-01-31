import 'package:json_annotation/json_annotation.dart';

part 'learning_statistics_dto.g.dart';

/// 班级统计项 DTO
@JsonSerializable()
class ClassStatisticsItemDto {
  const ClassStatisticsItemDto({
    required this.classId,
    required this.className,
    required this.totalStudents,
    required this.avgCompletionRate,
    this.courseName,
  });

  final int classId;
  final String className;
  final int totalStudents;
  final double avgCompletionRate;

  /// 课程名称（可选，支持 courseName 和 course_name 两种格式）
  @JsonKey(readValue: _readCourseName)
  final String? courseName;

  /// 读取课程名称，支持 courseName 和 course_name 两种格式
  static Object? _readCourseName(Map<dynamic, dynamic> json, String key) {
    return json['courseName'] ?? json['course_name'];
  }

  factory ClassStatisticsItemDto.fromJson(Map<String, dynamic> json) =>
      _$ClassStatisticsItemDtoFromJson(json);

  Map<String, dynamic> toJson() => _$ClassStatisticsItemDtoToJson(this);
}

/// 课节类型进度 DTO
@JsonSerializable()
class LessonTypeProgressDto {
  const LessonTypeProgressDto({
    required this.lessonType,
    required this.lessonTypeName,
    required this.totalLessons,
    required this.completedLessons,
    required this.completionRate,
  });

  /// 课节类型：1-录播，2-图文
  final int lessonType;
  /// 类型名称
  final String lessonTypeName;
  /// 该类型总课节数
  final int totalLessons;
  /// 该类型已完成数
  final int completedLessons;
  /// 该类型完成率
  final double completionRate;

  factory LessonTypeProgressDto.fromJson(Map<String, dynamic> json) =>
      _$LessonTypeProgressDtoFromJson(json);

  Map<String, dynamic> toJson() => _$LessonTypeProgressDtoToJson(this);
}

/// 班级统计列表响应 DTO
@JsonSerializable()
class ClassStatisticsListDto {
  const ClassStatisticsListDto({
    required this.classes,
  });

  final List<ClassStatisticsItemDto> classes;

  factory ClassStatisticsListDto.fromJson(Map<String, dynamic> json) =>
      _$ClassStatisticsListDtoFromJson(json);

  Map<String, dynamic> toJson() => _$ClassStatisticsListDtoToJson(this);
}

/// 学员统计项 DTO
@JsonSerializable()
class StudentStatisticsItemDto {
  const StudentStatisticsItemDto({
    required this.userId,
    required this.nickname,
    this.avatar,
    this.email,
    required this.completedLessons,
    required this.completionRate,
    required this.overdueCount,
    this.typeProgress,
  });

  final int userId;
  final String nickname;
  final String? avatar;
  final String? email;
  final int completedLessons;
  final double completionRate;
  final int overdueCount;
  /// 按课节类型分类的进度
  final List<LessonTypeProgressDto>? typeProgress;

  factory StudentStatisticsItemDto.fromJson(Map<String, dynamic> json) =>
      _$StudentStatisticsItemDtoFromJson(json);

  Map<String, dynamic> toJson() => _$StudentStatisticsItemDtoToJson(this);
}

/// 班级学员统计响应 DTO
@JsonSerializable()
class ClassStudentsStatisticsDto {
  const ClassStudentsStatisticsDto({
    required this.classId,
    required this.className,
    required this.totalLessons,
    required this.students,
  });

  final int classId;
  final String className;
  final int totalLessons;
  final List<StudentStatisticsItemDto> students;

  factory ClassStudentsStatisticsDto.fromJson(Map<String, dynamic> json) =>
      _$ClassStudentsStatisticsDtoFromJson(json);

  Map<String, dynamic> toJson() => _$ClassStudentsStatisticsDtoToJson(this);
}

/// 学员课节详情项 DTO
@JsonSerializable()
class LessonDetailItemDto {
  const LessonDetailItemDto({
    required this.lessonId,
    required this.lessonName,
    required this.lessonType,
    required this.status,
    this.completedAt,
    this.endTime,
    this.isOverdue,
    this.watchProgress,
    this.scrollProgress,
  });

  final int lessonId;
  final String lessonName;
  final int lessonType;
  final int status;
  final int? completedAt;
  final int? endTime;
  final bool? isOverdue;
  final int? watchProgress;
  final int? scrollProgress;

  factory LessonDetailItemDto.fromJson(Map<String, dynamic> json) =>
      _$LessonDetailItemDtoFromJson(json);

  Map<String, dynamic> toJson() => _$LessonDetailItemDtoToJson(this);
}

/// 学员课节详情响应 DTO
@JsonSerializable()
class StudentLessonDetailDto {
  const StudentLessonDetailDto({
    required this.userId,
    required this.nickname,
    required this.classId,
    required this.className,
    required this.totalLessons,
    required this.completedLessons,
    required this.completionRate,
    required this.lessons,
  });

  final int userId;
  final String nickname;
  final int classId;
  final String className;
  final int totalLessons;
  final int completedLessons;
  final double completionRate;
  final List<LessonDetailItemDto> lessons;

  factory StudentLessonDetailDto.fromJson(Map<String, dynamic> json) =>
      _$StudentLessonDetailDtoFromJson(json);

  Map<String, dynamic> toJson() => _$StudentLessonDetailDtoToJson(this);
}
