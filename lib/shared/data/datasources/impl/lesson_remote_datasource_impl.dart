import 'package:dio/dio.dart';

import '../../../../core/utils/safe_json_parser.dart';
import '../../models/api_response.dart';
import '../../models/attachment_dto.dart';
import '../../models/lesson_dto.dart';
import '../../models/video_dto.dart';
import '../lesson_remote_datasource.dart';

class LessonRemoteDatasourceImpl implements LessonRemoteDatasource {
  LessonRemoteDatasourceImpl(this._dio);

  final Dio _dio;

  @override
  Future<List<LessonDto>> getHomepageLessons() async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/v1/lessons/homepage',
      queryParameters: {
        '_t': DateTime.now().millisecondsSinceEpoch, // 防止缓存
      },
    );

    if (response.data == null) {
      throw Exception('获取首页课程失败：服务器无响应');
    }

    final apiResponse = ApiResponse.fromJson(
      response.data!,
      (json) => SafeJsonParser.parseList(json, LessonDto.fromJson),
    );

    if (!apiResponse.isSuccess) {
      throw Exception(
        apiResponse.msg.isNotEmpty ? apiResponse.msg : '获取首页课程失败',
      );
    }

    return apiResponse.data ?? [];
  }

  @override
  Future<LessonDto> getLessonDetail({required int lessonId}) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/v1/lessons/$lessonId',
    );

    if (response.data == null) {
      throw Exception('获取课程详情失败：服务器无响应');
    }

    final apiResponse = ApiResponse.fromJson(
      response.data!,
      (json) => SafeJsonParser.parseObject(json, LessonDto.fromJson),
    );

    if (!apiResponse.isSuccess || apiResponse.data == null) {
      throw Exception(
        apiResponse.msg.isNotEmpty ? apiResponse.msg : '获取课程详情失败',
      );
    }

    return apiResponse.data!;
  }

  @override
  Future<void> createAssignment({
    required int classId,
    required int courseId,
    required String name,
    required int chapterId,
    required String content,
    required int startTime,
    required int endTime,
    required int teacherId,
    List<AttachmentDto>? attachments,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/v1/lessons/works',
      data: {
        'classId': classId,
        'courseId': courseId,
        'name': name,
        'chapterId': chapterId,
        'content': content,
        'startTime': startTime,
        'endTime': endTime,
        'teacherId': teacherId,
        if (attachments != null)
          'attachments': attachments.map((e) => e.toJson()).toList(),
      },
    );

    if (response.data == null) {
      throw Exception('创建作业失败：服务器无响应');
    }

    final apiResponse = ApiResponse<void>.fromJson(
      response.data!,
      (_) {},
    );

    if (!apiResponse.isSuccess) {
      throw Exception(
        apiResponse.msg.isNotEmpty ? apiResponse.msg : '创建作业失败',
      );
    }
  }

  @override
  Future<List<LessonDto>> getMyAssignments() async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/v1/lessons/myworks',
    );

    if (response.data == null) {
      throw Exception('获取我的作业失败：服务器无响应');
    }

    final apiResponse = ApiResponse.fromJson(
      response.data!,
      (json) => SafeJsonParser.parseList(json, LessonDto.fromJson),
    );

    if (!apiResponse.isSuccess) {
      throw Exception(
        apiResponse.msg.isNotEmpty ? apiResponse.msg : '获取我的作业失败',
      );
    }

    return apiResponse.data ?? [];
  }

  @override
  Future<VideoDto> getVideoUrlByMd5({required String md5}) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/v2/video/play-by-md5/$md5',
    );

    if (response.data == null) {
      throw Exception('获取视频信息失败：服务器无响应');
    }

    final apiResponse = ApiResponse.fromJson(
      response.data!,
      (json) => SafeJsonParser.parseObject(json, VideoDto.fromJson),
    );

    if (!apiResponse.isSuccess || apiResponse.data == null) {
      throw Exception(
        apiResponse.msg.isNotEmpty ? apiResponse.msg : '获取视频信息失败',
      );
    }

    return apiResponse.data!;
  }
}
