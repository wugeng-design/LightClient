import 'package:json_annotation/json_annotation.dart';

import '../../domain/entities/lesson.dart';
import '../../domain/enums/enums.dart';
import 'attachment_dto.dart';
import 'member_info_dto.dart';

part 'lesson_dto.g.dart';

/// 处理 videoFile 字段：后端可能返回空对象 {}，需要转换为 null
AttachmentDto? _videoFileFromJson(Map<String, dynamic>? json) {
  if (json == null || json.isEmpty) {
    return null;
  }
  // 检查必需字段是否存在
  if (json['filename'] == null || json['fullpath'] == null) {
    return null;
  }
  return AttachmentDto.fromJson(json);
}

/// 统一的 LessonDto
///
/// 列表和详情共用同一个 DTO，字段按需填充：
/// - 列表 API：返回基础字段
/// - 详情 API：返回全部字段（含 content, remark, attachments 等）
/// - 章节内嵌时：仅返回简要字段（id, name, lessonType, sort, status, startTime, duration）
@JsonSerializable()
class LessonDto {
  const LessonDto({
    required this.id,
    required this.name,
    this.description,
    this.lessonType,
    this.discussMode,
    this.classId,
    this.className,
    this.classBareJid,
    this.courseId,
    this.courseName,
    this.chapterId,
    this.chapterName,
    this.teacher,
    this.seniorTeacher,
    this.assistantTeacher,
    this.startTime,
    this.endTime,
    this.duration,
    this.status,
    this.sort,
    this.liveLink,
    this.liveProvider,
    this.videoFile,
    this.attachments,
    this.content,
    this.remark,
  });

  final int id;
  final String name;
  final String? description;
  final int? lessonType;
  final int? discussMode;
  final int? classId;
  final String? className;
  final String? classBareJid; // 班级的 IM 群 XMPP bareJid
  final int? courseId;
  final String? courseName;
  final int? chapterId;
  final String? chapterName;
  final MemberInfoDto? teacher;
  final MemberInfoDto? seniorTeacher;
  final MemberInfoDto? assistantTeacher;
  final int? startTime;
  final int? endTime;
  final int? duration;
  final int? status;
  final int? sort;
  final String? liveLink;
  final String? liveProvider;
  @JsonKey(fromJson: _videoFileFromJson)
  final AttachmentDto? videoFile; // 录播课视频文件
  final List<AttachmentDto>? attachments;
  final String? content;
  final String? remark;

  factory LessonDto.fromJson(Map<String, dynamic> json) => _$LessonDtoFromJson(json);

  Map<String, dynamic> toJson() => _$LessonDtoToJson(this);

  /// 转换为 Lesson 实体
  ///
  /// 可选参数用于章节内嵌场景，补充上下文信息
  Lesson toEntity({
    int? contextClassId,
    String? contextClassBareJid,
    int? contextCourseId,
    String? contextCourseName,
    int? contextChapterId,
    String? contextChapterName,
  }) {
    final effectiveClassId = classId ?? contextClassId ?? 0;
    final effectiveClassBareJid = classBareJid ?? contextClassBareJid;
    final effectiveCourseId = courseId ?? contextCourseId ?? 0;
    final effectiveCourseName = courseName ?? contextCourseName;
    final effectiveChapterId = chapterId ?? contextChapterId ?? 0;
    final effectiveChapterName = chapterName ?? contextChapterName;

    // TODO: 后端应下发 classBareJid，待后端实现后移除此检查
    assert(() {
      if (effectiveClassBareJid == null || effectiveClassBareJid.isEmpty) {
        print('[LessonDto] ⚠️ classBareJid is null/empty for lesson id=$id, classId=$effectiveClassId');
      }
      return true;
    }());

    // 计算 endTime（如果未提供）
    final effectiveStartTime = startTime ?? 0;
    final effectiveDuration = duration ?? 0;
    final effectiveEndTime = endTime ?? (effectiveStartTime + effectiveDuration * 60);

    return Lesson(
      id: id,
      name: name,
      description: description,
      lessonType: LessonType.fromInt(lessonType ?? 1),
      discussMode: DiscussMode.fromInt(discussMode ?? 1),
      classId: effectiveClassId,
      className: className,
      classBareJid: effectiveClassBareJid,
      courseId: effectiveCourseId,
      courseName: effectiveCourseName,
      chapterId: effectiveChapterId,
      chapterName: effectiveChapterName,
      teacher: teacher?.toEntity(),
      seniorTeacher: seniorTeacher?.toEntity(),
      assistantTeacher: assistantTeacher?.toEntity(),
      startTime: effectiveStartTime,
      endTime: effectiveEndTime,
      duration: effectiveDuration,
      status: LessonStatus.fromInt(status ?? 0),
      sort: sort,
      liveLink: liveLink,
      liveProvider: liveProvider,
      videoFile: videoFile?.toEntity(),
      attachments: attachments?.map((e) => e.toEntity()).toList() ?? [],
      content: content,
      remark: remark,
    );
  }
}
