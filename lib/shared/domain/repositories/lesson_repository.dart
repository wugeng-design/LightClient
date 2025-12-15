import '../entities/attachment.dart';
import '../entities/lesson.dart';

/// Lesson repository interface
abstract class LessonRepository {
  /// Get homepage lessons
  Future<List<Lesson>> getHomepageLessons();

  /// Get lesson detail
  Future<Lesson> getLessonDetail({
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
    List<Attachment>? attachments,
  });

  /// Get my created assignments
  Future<List<Lesson>> getMyAssignments();
}
