import '../models/attachment_dto.dart';
import '../models/lesson_dto.dart';
import '../models/video_dto.dart';

/// Lesson remote datasource interface
abstract class LessonRemoteDatasource {
  /// Get homepage lessons
  Future<List<LessonDto>> getHomepageLessons();

  /// Get lesson detail
  Future<LessonDto> getLessonDetail({
    required int lessonId,
  });

  /// Create assignment
  Future<void> createAssignment({
    required int classId,
    required int courseId,
    required String name,
    required int chapterId,
    required String content,
    required int startTime,
    required int endTime,
    required int teacherId,
    List<AttachmentDto>? attachments,
  });

  /// Get my created assignments
  Future<List<LessonDto>> getMyAssignments();

  /// Get video information by MD5
  Future<VideoDto> getVideoUrlByMd5({required String md5});
}
