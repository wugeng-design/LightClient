import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/core.dart';
import '../../domain/entities/teaching_schedule.dart';
import '../../domain/repositories/schedule_repository.dart';

/// 课程表 Repository 实现
///
/// 对应 API 文档 v1-scheduling-api.md
class ScheduleRepositoryImpl implements ScheduleRepository {
  ScheduleRepositoryImpl(this._dio);

  final Dio _dio;

  @override
  Future<List<ScheduledClass>> getScheduledClasses({int? userId}) async {
    debugPrint('🔍 [ScheduleRepo] getScheduledClasses 请求: userId=$userId');

    final queryParams = <String, dynamic>{
      'page': 1,
      'pageSize': 100, // 获取足够多的班级
      if (userId != null) 'userId': userId,
    };

    final response = await _dio.get<Map<String, dynamic>>(
      '/api/v1/classes/scheduled',
      queryParameters: queryParams,
    );

    if (response.data == null) {
      throw Exception('获取授课班级列表失败：服务器无响应');
    }

    debugPrint('🔍 [ScheduleRepo] getScheduledClasses 响应: ${response.data}');

    final code = response.data!['code'] as int?;
    final msg = response.data!['msg'] as String? ?? '';

    if (code != 0) {
      throw Exception(ServerErrorMessages.getMessage(code ?? 0, msg, '获取授课班级列表失败'));
    }

    final data = response.data!['data'] as Map<String, dynamic>?;
    final list = data?['list'] as List<dynamic>? ?? [];

    return list
        .map((e) => ScheduledClass.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<TeachingStaffPage> getSeniorTeachers({
    int page = 1,
    int pageSize = 20,
  }) async {
    debugPrint('🔍 [ScheduleRepo] getSeniorTeachers 请求: page=$page, pageSize=$pageSize');

    final queryParams = <String, dynamic>{
      'page': page,
      'pageSize': pageSize,
    };

    final response = await _dio.get<Map<String, dynamic>>(
      '/api/v1/classes/members/senior-teachers',
      queryParameters: queryParams,
    );

    if (response.data == null) {
      throw Exception('获取大使列表失败：服务器无响应');
    }

    debugPrint('🔍 [ScheduleRepo] getSeniorTeachers 响应: ${response.data}');

    final code = response.data!['code'] as int?;
    final msg = response.data!['msg'] as String? ?? '';

    if (code != 0) {
      throw Exception(ServerErrorMessages.getMessage(code ?? 0, msg, '获取大使列表失败'));
    }

    final data = response.data!['data'] as Map<String, dynamic>?;
    if (data == null) {
      return const TeachingStaffPage(items: [], total: 0, hasMore: false);
    }

    return TeachingStaffPage.fromJson(data, page, pageSize);
  }

  @override
  Future<TeachingStaffPage> getTeachers({
    int page = 1,
    int pageSize = 20,
  }) async {
    debugPrint('🔍 [ScheduleRepo] getTeachers 请求: page=$page, pageSize=$pageSize');

    final queryParams = <String, dynamic>{
      'page': page,
      'pageSize': pageSize,
    };

    final response = await _dio.get<Map<String, dynamic>>(
      '/api/v1/classes/members/teachers',
      queryParameters: queryParams,
    );

    if (response.data == null) {
      throw Exception('获取教师列表失败：服务器无响应');
    }

    debugPrint('🔍 [ScheduleRepo] getTeachers 响应: ${response.data}');

    final code = response.data!['code'] as int?;
    final msg = response.data!['msg'] as String? ?? '';

    if (code != 0) {
      throw Exception(ServerErrorMessages.getMessage(code ?? 0, msg, '获取教师列表失败'));
    }

    final data = response.data!['data'] as Map<String, dynamic>?;
    if (data == null) {
      return const TeachingStaffPage(items: [], total: 0, hasMore: false);
    }

    return TeachingStaffPage.fromJson(data, page, pageSize);
  }

  @override
  Future<List<Course>> getScheduledCourses({
    required int classId,
    int? userId,
  }) async {
    debugPrint('🔍 [ScheduleRepo] getScheduledCourses 请求: classId=$classId, userId=$userId');

    final queryParams = <String, dynamic>{
      'classId': classId,
      'page': 1,
      'pageSize': 100, // 获取足够多的课程
      if (userId != null) 'userId': userId,
    };

    final response = await _dio.get<Map<String, dynamic>>(
      '/api/v1/courses/scheduled',
      queryParameters: queryParams,
    );

    if (response.data == null) {
      throw Exception('获取授课课程列表失败：服务器无响应');
    }

    debugPrint('🔍 [ScheduleRepo] getScheduledCourses 响应: ${response.data}');

    final code = response.data!['code'] as int?;
    final msg = response.data!['msg'] as String? ?? '';

    if (code != 0) {
      throw Exception(ServerErrorMessages.getMessage(code ?? 0, msg, '获取授课课程列表失败'));
    }

    final data = response.data!['data'] as Map<String, dynamic>?;
    final list = data?['list'] as List<dynamic>? ?? [];

    // 将 ScheduledCourse 转换为 Course（复用现有的 Course 实体）
    return list.map((e) {
      final json = e as Map<String, dynamic>;
      final statusValue = json['status'] as int? ?? 1;
      return Course(
        id: json['id'] as int,
        name: json['name'] as String? ?? '',
        classId: classId,
        description: json['description'] as String?,
        status: CourseStatus.fromInt(statusValue),
      );
    }).toList();
  }
}
