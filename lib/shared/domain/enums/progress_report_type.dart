/// 学习进度上报类型枚举
///
/// 对应 API 文档中的上报类型：
/// - video: 录播课（观看进度）
/// - text: 图文课（滚动进度）
/// - enter: 直播课/讨论课（点击进入）
enum ProgressReportType {
  video('video', '录播课'),
  text('text', '图文课'),
  enter('enter', '进入');

  const ProgressReportType(this.value, this.displayName);

  /// API 字符串值
  final String value;

  /// UI 显示名称
  final String displayName;

  static ProgressReportType fromString(String value) {
    return ProgressReportType.values.firstWhere(
      (e) => e.value == value,
      orElse: () => ProgressReportType.enter,
    );
  }
}
