/// Course status enumeration
///
/// API 定义: 1-未开始, 2-进行中, 3-已结束
enum CourseStatus {
  notStarted(1),  // 未开始
  ongoing(2),     // 进行中
  completed(3);   // 已结束

  const CourseStatus(this.value);
  final int value;

  static CourseStatus fromInt(int value) {
    return CourseStatus.values.firstWhere(
      (e) => e.value == value,
      orElse: () => CourseStatus.notStarted,
    );
  }
}
