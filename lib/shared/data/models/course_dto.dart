import 'package:json_annotation/json_annotation.dart';

import '../../domain/entities/course.dart';
import '../../domain/enums/enums.dart';
import 'chapter_dto.dart';

part 'course_dto.g.dart';

/// 统一的 CourseDto
///
/// 列表和详情共用同一个 DTO，字段按需填充：
/// - 列表 API：返回基础字段
/// - 详情 API：返回全部字段（含 description, startDate, endDate, chapters）
@JsonSerializable()
class CourseDto {
  const CourseDto({
    required this.id, // id 是必需字段
    this.name,
    this.classId,
    this.className,
    this.classBareJid,
    this.description,
    this.startDate,
    this.endDate,
    this.status,
    this.chapters,
  });

  final int id; // id 是必需字段
  final String? name;
  final int? classId;
  final String? className;
  final String? classBareJid; // 班级的 IM 群 XMPP bareJid
  final String? description;
  final int? startDate;
  final int? endDate;
  final int? status;
  final List<ChapterDto>? chapters;

  factory CourseDto.fromJson(Map<String, dynamic> json) => _$CourseDtoFromJson(json);

  Map<String, dynamic> toJson() => _$CourseDtoToJson(this);

  Course toEntity() {
    // TODO: 后端应下发 classBareJid，待后端实现后移除此检查
    assert(() {
      if (classBareJid == null || classBareJid!.isEmpty) {
        // ignore: avoid_print
        print('[CourseDto] ⚠️ classBareJid is null/empty for course id=$id, classId=$classId');
      }
      return true;
    }());
    return Course(
      id: id,
      name: name ?? '',
      classId: classId ?? 0,
      className: className,
      classBareJid: classBareJid,
      description: description,
      startDate: startDate,
      endDate: endDate,
      status: CourseStatus.fromInt(status ?? 0),
      chapters: chapters
          ?.map((e) => e.toEntity(
                classId: classId ?? 0,
                classBareJid: classBareJid,
                courseId: id,
                courseName: name ?? '',
              ))
          .toList(),
    );
  }
}
