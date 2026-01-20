import 'package:dio/dio.dart';

import '../../../../core/utils/safe_json_parser.dart';
import '../../models/api_response.dart';
import '../../models/lesson_progress_dto.dart';
import '../progress_remote_datasource.dart';

/// 学习进度远程数据源实现
class ProgressRemoteDatasourceImpl implements ProgressRemoteDatasource {
  ProgressRemoteDatasourceImpl(this._dio);

  final Dio _dio;

  @override
  Future<ProgressReportResultDto> reportProgress({
    required int lessonId,
    required String type,
    int? watchDuration,
    int? currentPosition,
    int? totalDuration,
    int? scrollProgress,
  }) async {
    final data = <String, dynamic>{
      'type': type,
    };

    // 根据类型添加对应参数
    if (type == 'video') {
      if (watchDuration != null) data['watchDuration'] = watchDuration;
      if (currentPosition != null) data['currentPosition'] = currentPosition;
      if (totalDuration != null) data['totalDuration'] = totalDuration;
    } else if (type == 'text') {
      if (scrollProgress != null) data['scrollProgress'] = scrollProgress;
    }
    // type == 'enter' 不需要额外参数

    final response = await _dio.post<Map<String, dynamic>>(
      '/api/v2/app/lessons/$lessonId/progress',
      data: data,
    );

    if (response.data == null) {
      throw Exception('上报学习进度失败：服务器无响应');
    }

    final apiResponse = ApiResponse.fromJson(
      response.data!,
      (json) => SafeJsonParser.parseObject(json, ProgressReportResultDto.fromJson),
    );

    if (!apiResponse.isSuccess || apiResponse.data == null) {
      throw Exception(
        apiResponse.msg.isNotEmpty ? apiResponse.msg : '上报学习进度失败',
      );
    }

    return apiResponse.data!;
  }

  @override
  Future<LessonProgressDto> getLessonProgress({
    required int lessonId,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/v2/app/lessons/$lessonId/progress',
    );

    if (response.data == null) {
      throw Exception('获取课节学习进度失败：服务器无响应');
    }

    final apiResponse = ApiResponse.fromJson(
      response.data!,
      (json) => SafeJsonParser.parseObject(json, LessonProgressDto.fromJson),
    );

    if (!apiResponse.isSuccess || apiResponse.data == null) {
      throw Exception(
        apiResponse.msg.isNotEmpty ? apiResponse.msg : '获取课节学习进度失败',
      );
    }

    return apiResponse.data!;
  }

  @override
  Future<CourseProgressDto> getCourseProgress({
    required int courseId,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/v2/app/courses/$courseId/progress',
    );

    if (response.data == null) {
      throw Exception('获取课程学习进度失败：服务器无响应');
    }

    final apiResponse = ApiResponse.fromJson(
      response.data!,
      (json) => SafeJsonParser.parseObject(json, CourseProgressDto.fromJson),
    );

    if (!apiResponse.isSuccess || apiResponse.data == null) {
      throw Exception(
        apiResponse.msg.isNotEmpty ? apiResponse.msg : '获取课程学习进度失败',
      );
    }

    return apiResponse.data!;
  }
}
