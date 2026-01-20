/// 学习进度状态枚举
///
/// 对应 API 文档中的进度状态：
/// - 0: 未开始
/// - 1: 学习中
/// - 2: 已完成
enum ProgressStatus {
  notStarted(0, '未开始'),
  inProgress(1, '学习中'),
  completed(2, '已完成');

  const ProgressStatus(this.value, this.displayName);

  /// API 数值
  final int value;

  /// UI 显示名称
  final String displayName;

  static ProgressStatus fromInt(int value) {
    return ProgressStatus.values.firstWhere(
      (e) => e.value == value,
      orElse: () => ProgressStatus.notStarted,
    );
  }
}
