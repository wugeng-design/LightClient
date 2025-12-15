/// Class status enumeration
///
/// API 定义: 1-未开始, 2-进行中, 3-已结束
enum ClassStatus {
  notStarted(1),  // 未开始
  ongoing(2),     // 进行中
  completed(3);   // 已结束

  const ClassStatus(this.value);
  final int value;

  static ClassStatus fromInt(int value) {
    return ClassStatus.values.firstWhere(
      (e) => e.value == value,
      orElse: () => ClassStatus.notStarted,
    );
  }
}
