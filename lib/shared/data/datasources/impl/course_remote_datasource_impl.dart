import 'package:dio/dio.dart';

import '../../../../core/utils/safe_json_parser.dart';
import '../../models/api_response.dart';
import '../../models/course_dto.dart';
import '../course_remote_datasource.dart';

class CourseRemoteDatasourceImpl implements CourseRemoteDatasource {
  CourseRemoteDatasourceImpl(this._dio);

  final Dio _dio;

  @override
  Future<List<CourseDto>> getCourses({
    int? status,
  }) async {
    final queryParams = <String, dynamic>{
      if (status != null) 'status': status,
    };

    final response = await _dio.get<Map<String, dynamic>>(
      '/api/v1/courses',
      queryParameters: queryParams,
    );

    if (response.data == null) {
      throw Exception('获取课程列表失败：服务器无响应');
    }

    final apiResponse = ApiResponse.fromJson(
      response.data!,
      (json) => SafeJsonParser.parseList(json, CourseDto.fromJson),
    );

    if (!apiResponse.isSuccess) {
      throw Exception(apiResponse.msg.isNotEmpty ? apiResponse.msg : '获取课程列表失败');
    }

    return apiResponse.data ?? [];
  }

  @override
  Future<CourseDto> getCourseDetail({
    required int courseId,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/v1/courses/$courseId',
    );

    if (response.data == null) {
      throw Exception('获取课程详情失败：服务器无响应');
    }

    final apiResponse = ApiResponse.fromJson(
      response.data!,
      (json) => SafeJsonParser.parseObject(json, CourseDto.fromJson),
    );

    if (!apiResponse.isSuccess || apiResponse.data == null) {
      throw Exception(apiResponse.msg.isNotEmpty ? apiResponse.msg : '获取课程详情失败');
    }

    return apiResponse.data!;
  }
}
