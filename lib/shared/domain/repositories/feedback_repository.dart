/// 反馈类型枚举
enum FeedbackType {
  /// 功能异常
  bugReport(1),

  /// 产品建议
  suggestion(2),

  /// 其他
  other(3);

  const FeedbackType(this.value);
  final int value;

  static FeedbackType fromInt(int value) {
    return FeedbackType.values.firstWhere(
      (e) => e.value == value,
      orElse: () => FeedbackType.other,
    );
  }
}

/// 反馈请求参数
class FeedbackRequest {
  const FeedbackRequest({
    required this.type,
    required this.description,
    this.images = const [],
    this.logUrl,
  });

  /// 问题类型：1-功能异常，2-产品建议，3-其他
  final FeedbackType type;

  /// 问题描述
  final String description;

  /// 图片 URL 列表
  final List<String> images;

  /// 日志文件 URL (可选)
  final String? logUrl;

  Map<String, dynamic> toJson() => {
        'type': type.value,
        'description': description,
        if (images.isNotEmpty) 'images': images,
        if (logUrl != null) 'logUrl': logUrl,
      };
}

/// Feedback repository interface
///
/// 问题反馈相关操作
/// API: POST /api/v1/feedbacks
abstract class FeedbackRepository {
  /// 提交反馈
  Future<void> submitFeedback(FeedbackRequest request);
}
