import '../../../../shared/domain/repositories/feedback_repository.dart';

/// 反馈条目实体
class FeedbackItem {
  const FeedbackItem({
    required this.id,
    required this.type,
    required this.description,
    required this.submitterName,
    required this.submittedAt,
    this.images = const [],
    this.logUrl,
    this.status = FeedbackStatus.pending,
  });

  /// 反馈 ID
  final int id;

  /// 反馈类型
  final FeedbackType type;

  /// 问题描述
  final String description;

  /// 提交人姓名
  final String submitterName;

  /// 提交时间 (Unix timestamp)
  final int submittedAt;

  /// 图片 URL 列表
  final List<String> images;

  /// 日志文件 URL
  final String? logUrl;

  /// 反馈状态
  final FeedbackStatus status;
}

/// 反馈状态
enum FeedbackStatus {
  /// 待处理
  pending,

  /// 处理中
  processing,

  /// 已完成
  completed,

  /// 已关闭
  closed,
}
