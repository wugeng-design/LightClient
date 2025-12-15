import '../../domain/entities/attachment.dart';
import '../../domain/entities/lesson.dart';
import '../../domain/repositories/lesson_repository.dart';
import '../datasources/lesson_remote_datasource.dart';
import '../models/attachment_dto.dart';

class LessonRepositoryImpl implements LessonRepository {
  LessonRepositoryImpl(this._remoteDatasource);

  final LessonRemoteDatasource _remoteDatasource;

  @override
  Future<List<Lesson>> getHomepageLessons() async {
    final dtos = await _remoteDatasource.getHomepageLessons();
    return dtos.map((e) => e.toEntity()).toList();
  }

  @override
  Future<Lesson> getLessonDetail({
    required int lessonId,
  }) async {
    final dto = await _remoteDatasource.getLessonDetail(lessonId: lessonId);
    return dto.toEntity();
  }

  @override
  Future<void> createAssignment({
    required int classId,
    required int courseId,
    required String name,
    required int chapterId,
    required String content,
    required int startTime,
    required int endTime,
    required int teacherId,
    List<Attachment>? attachments,
  }) async {
    final attachmentDtos = attachments
        ?.map(
          (e) => AttachmentDto(
            filename: e.filename,
            fullpath: e.fullpath,
            md5: e.md5,
            size: e.size,
          ),
        )
        .toList();

    await _remoteDatasource.createAssignment(
      classId: classId,
      courseId: courseId,
      name: name,
      chapterId: chapterId,
      content: content,
      startTime: startTime,
      endTime: endTime,
      teacherId: teacherId,
      attachments: attachmentDtos,
    );
  }

  @override
  Future<List<Lesson>> getMyAssignments() async {
    final dtos = await _remoteDatasource.getMyAssignments();
    return dtos.map((e) => e.toEntity()).toList();
  }
}
