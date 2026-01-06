import '../../../../shared/domain/repositories/feedback_repository.dart';
import '../repositories/teaching_feedback_repository.dart';

/// 反馈条目实体
class FeedbackItem {
  const FeedbackItem({
    required this.id,
    required this.description,
    required this.submitterName,
    required this.submittedAt,
    this.type,
    this.teachingType,
    this.submitterEmail,
    this.images = const [],
    this.logUrl,
    this.status = FeedbackStatus.pending,
  });

  /// 反馈 ID
  final int id;

  /// 问题反馈类型（用于问题反馈）
  final FeedbackType? type;

  /// 教学反馈类型（用于教学反馈）
  final TeachingFeedbackType? teachingType;

  /// 问题描述
  final String description;

  /// 提交人姓名
  final String submitterName;

  /// 提交人邮箱
  final String? submitterEmail;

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
