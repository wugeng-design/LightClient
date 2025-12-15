import 'package:dio/dio.dart';

import '../../domain/repositories/feedback_repository.dart';

/// FeedbackRepository 实现
///
/// POST /api/v1/feedbacks
class FeedbackRepositoryImpl implements FeedbackRepository {
  FeedbackRepositoryImpl(this._dio);

  final Dio _dio;

  @override
  Future<void> submitFeedback(FeedbackRequest request) async {
    await _dio.post<Map<String, dynamic>>(
      '/api/v1/feedbacks',
      data: request.toJson(),
    );
  }
}
