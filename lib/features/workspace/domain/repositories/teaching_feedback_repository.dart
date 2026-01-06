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

/// 教学反馈提交请求参数 (API v2)
class TeachingFeedbackSubmitRequest {
  const TeachingFeedbackSubmitRequest({
    required this.typeId,
    required this.content,
  });

  /// 反馈类型 ID (1-6)
  final int typeId;

  /// 反馈内容
  final String content;

  Map<String, dynamic> toJson() => {
        'typeId': typeId,
        'content': content,
      };
}

/// 教学反馈列表查询参数
class TeachingFeedbackListParams {
  const TeachingFeedbackListParams({
    this.page = 1,
    this.pageSize = 20,
  });

  final int page;
  final int pageSize;

  Map<String, dynamic> toQueryParams() => {
        'page': page,
        'pageSize': pageSize,
      };
}

/// 教学反馈请求参数 (旧版，用于兼容现有提交表单)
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

  /// 转换为 API v2 请求格式
  TeachingFeedbackSubmitRequest toV2Request() {
    return TeachingFeedbackSubmitRequest(
      typeId: type.value,
      content: description,
    );
  }
}

/// 教学反馈列表响应
class TeachingFeedbackListResponse {
  const TeachingFeedbackListResponse({
    required this.feedbacks,
    required this.total,
    required this.page,
    required this.pageSize,
  });

  final List<dynamic> feedbacks; // 使用 dynamic，由 repository 层转换
  final int total;
  final int page;
  final int pageSize;
}

/// Teaching Feedback repository interface
///
/// 教学反馈相关操作
/// API v2:
/// - POST /api/v2/teaching-feedbacks
/// - GET /api/v2/teaching-feedbacks (仅管理员和大使)
abstract class TeachingFeedbackRepository {
  /// 提交教学反馈 (所有角色)
  Future<void> submitTeachingFeedback(TeachingFeedbackRequest request);

  /// 获取教学反馈列表 (仅管理员和大使)
  Future<TeachingFeedbackListResponse> getTeachingFeedbacks({
    int page = 1,
    int pageSize = 20,
  });
}
