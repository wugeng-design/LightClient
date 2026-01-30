import 'package:dio/dio.dart';

import '../../../../core/error/codes/server_error_codes.dart';
import '../../../../core/utils/safe_json_parser.dart';
import '../../../../shared/data/models/api_response.dart';
import '../../domain/repositories/teaching_feedback_repository.dart';
import '../models/teaching_feedback_dto.dart';

/// 教学反馈 Repository 实现
///
/// API v2:
/// - POST /api/v2/teaching-feedbacks
/// - GET /api/v2/teaching-feedbacks
class TeachingFeedbackRepositoryImpl implements TeachingFeedbackRepository {
  TeachingFeedbackRepositoryImpl(this._dio);

  final Dio _dio;

  @override
  Future<void> submitTeachingFeedback(TeachingFeedbackRequest request) async {
    // 转换为 v2 API 请求格式
    final v2Request = request.toV2Request();

    final response = await _dio.post<Map<String, dynamic>>(
      '/api/v2/teaching-feedbacks',
      data: v2Request.toJson(),
    );

    if (response.data == null) {
      throw Exception('提交教学反馈失败：服务器无响应');
    }

    final apiResponse = ApiResponse.fromJson(
      response.data!,
      (json) => SafeJsonParser.parseObject(json, TeachingFeedbackDto.fromJson),
    );

    if (!apiResponse.isSuccess) {
      throw Exception(ServerErrorMessages.getMessage(
        apiResponse.code,
        apiResponse.msg,
        '提交教学反馈失败',
      ));
    }
  }

  @override
  Future<TeachingFeedbackListResponse> getTeachingFeedbacks({
    int page = 1,
    int pageSize = 20,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/v2/teaching-feedbacks',
      queryParameters: {
        'page': page,
        'pageSize': pageSize,
      },
    );

    if (response.data == null) {
      throw Exception('获取教学反馈列表失败：服务器无响应');
    }

    final apiResponse = ApiResponse.fromJson(
      response.data!,
      (json) => SafeJsonParser.parseObject(json, TeachingFeedbackListDto.fromJson),
    );

    if (!apiResponse.isSuccess || apiResponse.data == null) {
      throw Exception(ServerErrorMessages.getMessage(
        apiResponse.code,
        apiResponse.msg,
        '获取教学反馈列表失败',
      ));
    }

    final listDto = apiResponse.data as TeachingFeedbackListDto;

    // 转换 DTO 为 Entity
    final feedbacks = listDto.list.map((dto) => dto.toEntity()).toList();

    return TeachingFeedbackListResponse(
      feedbacks: feedbacks,
      total: listDto.total,
      page: listDto.page,
      pageSize: listDto.pageSize,
    );
  }
}
