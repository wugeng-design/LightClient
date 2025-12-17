/// Lesson status enumeration
///
/// API 定义: 1-未开始, 2-进行中, 3-已结束
enum LessonStatus {
  notStarted(1),  // 未开始
  ongoing(2),     // 进行中
  completed(3);   // 已结束

  const LessonStatus(this.value);
  final int value;

  static LessonStatus fromInt(int value) {
    return LessonStatus.values.firstWhere(
      (e) => e.value == value,
      orElse: () => LessonStatus.notStarted,
    );
  }
}
