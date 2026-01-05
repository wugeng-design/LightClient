/// 教学反馈类型枚举
enum TeachingFeedbackType {
  /// 课程内容类
  courseContent(1),

  /// 教师与教学类
  teacherAndTeaching(2),

  /// 学习效果类
  learningEffect(3),

  /// 课程运营与体验类
  courseOperation(4),

  /// 服务与支持类
  serviceAndSupport(5),

  /// 其他建议
  otherSuggestion(6);

  const TeachingFeedbackType(this.value);
  final int value;

  static TeachingFeedbackType fromInt(int value) {
    return TeachingFeedbackType.values.firstWhere(
      (e) => e.value == value,
      orElse: () => TeachingFeedbackType.otherSuggestion,
    );
  }
}

/// 教学反馈请求参数
class TeachingFeedbackRequest {
  const TeachingFeedbackRequest({
    required this.type,
    required this.description,
    this.images = const [],
    this.logUrl,
  });

  /// 反馈类型
  final TeachingFeedbackType type;

  /// 反馈描述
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

/// Teaching Feedback repository interface
///
/// 教学反馈相关操作
/// API: POST /api/v1/teaching-feedbacks
abstract class TeachingFeedbackRepository {
  /// 提交教学反馈
  Future<void> submitTeachingFeedback(TeachingFeedbackRequest request);
}
