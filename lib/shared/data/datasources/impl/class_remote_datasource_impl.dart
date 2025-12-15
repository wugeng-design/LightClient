import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/utils/safe_json_parser.dart';
import '../../models/api_response.dart';
import '../../models/class_info_dto.dart';
import '../../models/course_dto.dart';
import '../class_remote_datasource.dart';

class ClassRemoteDatasourceImpl implements ClassRemoteDatasource {
  ClassRemoteDatasourceImpl(this._dio);

  final Dio _dio;

  @override
  Future<List<ClassInfoDto>> getClasses({
    int? status,
  }) async {
    final queryParams = <String, dynamic>{
      if (status != null) 'status': status,
    };

    final response = await _dio.get<Map<String, dynamic>>(
      '/api/v1/classes',
      queryParameters: queryParams,
    );

    if (response.data == null) {
      throw Exception('获取班级列表失败：服务器无响应');
    }

    final apiResponse = ApiResponse.fromJson(
      response.data!,
      (json) => SafeJsonParser.parseList(json, ClassInfoDto.fromJson),
    );

    if (!apiResponse.isSuccess) {
      throw Exception(apiResponse.msg.isNotEmpty ? apiResponse.msg : '获取班级列表失败');
    }

    return apiResponse.data ?? [];
  }

  @override
  Future<ClassMembersDto> getClassMembers({
    required int classId,
    String? roles,
  }) async {
    final queryParams = <String, dynamic>{
      if (roles != null) 'roles': roles,
    };

    final response = await _dio.get<Map<String, dynamic>>(
      '/api/v1/classes/$classId/members',
      queryParameters: queryParams,
    );

    if (response.data == null) {
      throw Exception('获取班级成员失败：服务器无响应');
    }

    final apiResponse = ApiResponse.fromJson(
      response.data!,
      (json) => SafeJsonParser.parseObject(json, ClassMembersDto.fromJson),
    );

    if (!apiResponse.isSuccess || apiResponse.data == null) {
      throw Exception(apiResponse.msg.isNotEmpty ? apiResponse.msg : '获取班级成员失败');
    }

    return apiResponse.data!;
  }

  @override
  Future<List<CourseDto>> getClassCourses({
    required int classId,
    int? status,
  }) async {
    final queryParams = <String, dynamic>{
      if (status != null) 'status': status,
    };

    debugPrint('🔍 [ClassDatasource] getClassCourses 请求: /api/v1/classes/$classId/courses');

    final response = await _dio.get<Map<String, dynamic>>(
      '/api/v1/classes/$classId/courses',
      queryParameters: queryParams,
    );

    debugPrint('🔍 [ClassDatasource] getClassCourses 响应: ${response.data}');

    if (response.data == null) {
      throw Exception('获取班级课程失败：服务器无响应');
    }

    final apiResponse = ApiResponse.fromJson(
      response.data!,
      (json) => SafeJsonParser.parseList(json, CourseDto.fromJson),
    );

    debugPrint('🔍 [ClassDatasource] getClassCourses 解析结果: code=${apiResponse.code}, courses=${apiResponse.data?.length ?? 0}个');

    if (!apiResponse.isSuccess) {
      throw Exception(apiResponse.msg.isNotEmpty ? apiResponse.msg : '获取班级课程失败');
    }

    return apiResponse.data ?? [];
  }
}
