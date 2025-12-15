/// Lesson status enumeration (same as CourseStatus)
enum LessonStatus {
  scheduled(0),
  ongoing(1),
  completed(2),
  cancelled(3);

  const LessonStatus(this.value);
  final int value;

  static LessonStatus fromInt(int value) {
    return LessonStatus.values.firstWhere(
      (e) => e.value == value,
      orElse: () => LessonStatus.scheduled,
    );
  }
}
