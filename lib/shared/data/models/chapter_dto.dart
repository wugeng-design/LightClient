import 'package:json_annotation/json_annotation.dart';

import '../../domain/entities/chapter.dart';
import 'lesson_dto.dart';

part 'chapter_dto.g.dart';

@JsonSerializable()
class ChapterDto {
  const ChapterDto({required this.id, this.name, this.sort, this.lessonCount, this.lessons});

  final int id; // id 是必需字段
  final String? name;
  final int? sort; // API 返回 sort 而不是 order
  final int? lessonCount;
  final List<LessonDto>? lessons;

  factory ChapterDto.fromJson(Map<String, dynamic> json) => _$ChapterDtoFromJson(json);

  Map<String, dynamic> toJson() => _$ChapterDtoToJson(this);

  /// 转换为 Chapter 实体，需要传入课程上下文
  Chapter toEntity({
    required int classId,
    String? classBareJid,
    required int courseId,
    required String courseName,
  }) =>
      Chapter(
        id: id,
        name: name ?? '',
        order: sort ?? 0,
        lessonCount: lessonCount ?? lessons?.length ?? 0,
        lessons: lessons
                ?.map((e) => e.toEntity(
                      contextClassId: classId,
                      contextClassBareJid: classBareJid,
                      contextCourseId: courseId,
                      contextCourseName: courseName,
                      contextChapterId: id,
                      contextChapterName: name,
                    ))
                .toList() ??
            [],
      );
}
