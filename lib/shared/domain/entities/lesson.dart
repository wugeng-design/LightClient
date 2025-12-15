import 'package:equatable/equatable.dart';

import '../enums/enums.dart';
import 'attachment.dart';
import 'member_info.dart';

/// 统一的 Lesson 实体
///
/// 列表和详情共用同一个类，字段按需填充：
/// - 列表 API：返回基础字段
/// - 详情 API：返回全部字段
/// - UI 层根据字段是否有值决定显示
class Lesson extends Equatable {
  const Lesson({
    required this.id,
    required this.name,
    this.description,
    required this.lessonType,
    required this.discussMode,
    required this.classId,
    this.className,
    this.classBareJid,
    required this.courseId,
    this.courseName,
    required this.chapterId,
    this.chapterName,
    this.teacher,
    this.seniorTeacher,
    this.assistantTeacher,
    required this.startTime,
    required this.endTime,
    required this.duration,
    required this.status,
    this.sort,
    this.liveLink,
    this.liveProvider,
    this.videoFile,
    this.attachments = const [],
    this.content,
    this.remark,
  });

  final int id;
  final String name;
  final String? description;
  final LessonType lessonType;
  final DiscussMode discussMode;
  final int classId;
  final String? className;
  final String? classBareJid; // 班级的 IM 群 XMPP bareJid
  final int courseId;
  final String? courseName;
  final int chapterId;
  final String? chapterName;
  final MemberInfo? teacher;
  final MemberInfo? seniorTeacher;
  final MemberInfo? assistantTeacher;
  final int startTime;
  final int endTime;
  final int duration;
  final LessonStatus status;
  final int? sort;
  final String? liveLink;
  final String? liveProvider;
  final Attachment? videoFile; // 录播课视频文件
  final List<Attachment> attachments;
  final String? content;
  final String? remark;

  /// 获取描述（优先 description，其次 content）
  String get displayDescription => description ?? content ?? '';

  /// 获取班级名称（fallback 空字符串）
  String get displayClassName => className ?? '';

  /// 获取课程名称（fallback 空字符串）
  String get displayCourseName => courseName ?? '';

  /// 获取章节名称（fallback 空字符串）
  String get displayChapterName => chapterName ?? '';

  @override
  List<Object?> get props => [
    id,
    name,
    description,
    lessonType,
    discussMode,
    classId,
    className,
    classBareJid,
    courseId,
    courseName,
    chapterId,
    chapterName,
    teacher,
    seniorTeacher,
    assistantTeacher,
    startTime,
    endTime,
    duration,
    status,
    sort,
    liveLink,
    liveProvider,
    videoFile,
    attachments,
    content,
    remark,
  ];
}
