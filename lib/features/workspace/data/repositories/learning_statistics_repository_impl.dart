import 'package:dio/dio.dart';

import '../../../../core/utils/safe_json_parser.dart';
import '../../../../shared/data/models/api_response.dart';
import '../../domain/entities/class_statistics.dart';
import '../../domain/repositories/learning_statistics_repository.dart';
import '../models/learning_statistics_dto.dart';

/// 学习统计 Repository 实现
///
/// API:
/// - GET /api/v1/classes/statistics (App 端)
/// - GET /api/v1/classes/:id/students/statistics (App 端)
/// - GET /api/v1/classes/:id/students/:userId/lessons (App 端)
class LearningStatisticsRepositoryImpl implements LearningStatisticsRepository {
  LearningStatisticsRepositoryImpl(this._dio);

  final Dio _dio;

  @override
  Future<List<ClassStatistics>> getClassStatistics() async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/v1/classes/statistics',
    );

    if (response.data == null) {
      throw Exception('获取班级统计失败：服务器无响应');
    }

    final apiResponse = ApiResponse.fromJson(
      response.data!,
      (json) => SafeJsonParser.parseObject(json, ClassStatisticsListDto.fromJson),
    );

    if (!apiResponse.isSuccess || apiResponse.data == null) {
      throw Exception(apiResponse.msg.isNotEmpty ? apiResponse.msg : '获取班级统计失败');
    }

    final listDto = apiResponse.data as ClassStatisticsListDto;

    // 转换 DTO 为 Entity
    return listDto.classes.map((dto) => ClassStatistics(
      classId: dto.classId,
      className: dto.className,
      totalStudents: dto.totalStudents,
      avgCompletionRate: dto.avgCompletionRate,
      courseName: dto.courseName,
    )).toList();
  }

  @override
  Future<ClassStudentsStatistics> getClassStudentsStatistics({
    required int classId,
    String sortBy = 'completionRate',
    String order = 'desc',
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/v1/classes/$classId/students/statistics',
      queryParameters: {
        'sortBy': sortBy,
        'order': order,
      },
    );

    if (response.data == null) {
      throw Exception('获取学员统计失败：服务器无响应');
    }

    final apiResponse = ApiResponse.fromJson(
      response.data!,
      (json) => SafeJsonParser.parseObject(json, ClassStudentsStatisticsDto.fromJson),
    );

    if (!apiResponse.isSuccess || apiResponse.data == null) {
      throw Exception(apiResponse.msg.isNotEmpty ? apiResponse.msg : '获取学员统计失败');
    }

    final dto = apiResponse.data as ClassStudentsStatisticsDto;

    // 转换 DTO 为 Entity
    return ClassStudentsStatistics(
      classId: dto.classId,
      className: dto.className,
      totalLessons: dto.totalLessons,
      students: dto.students.map((s) => StudentStatistics(
        userId: s.userId,
        nickname: s.nickname,
        avatar: s.avatar,
        email: s.email,
        completedLessons: s.completedLessons,
        completionRate: s.completionRate,
        overdueCount: s.overdueCount,
        typeProgress: s.typeProgress?.map((tp) => LessonTypeProgress(
          lessonType: tp.lessonType,
          lessonTypeName: tp.lessonTypeName,
          totalLessons: tp.totalLessons,
          completedLessons: tp.completedLessons,
          completionRate: tp.completionRate,
        )).toList(),
      )).toList(),
    );
  }

  @override
  Future<StudentLessonDetail> getStudentLessonDetail({
    required int classId,
    required int userId,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/v1/classes/$classId/students/$userId/lessons',
    );

    if (response.data == null) {
      throw Exception('获取学员课节详情失败：服务器无响应');
    }

    final apiResponse = ApiResponse.fromJson(
      response.data!,
      (json) => SafeJsonParser.parseObject(json, StudentLessonDetailDto.fromJson),
    );

    if (!apiResponse.isSuccess || apiResponse.data == null) {
      throw Exception(apiResponse.msg.isNotEmpty ? apiResponse.msg : '获取学员课节详情失败');
    }

    final dto = apiResponse.data as StudentLessonDetailDto;

    // 转换 DTO 为 Entity
    return StudentLessonDetail(
      userId: dto.userId,
      nickname: dto.nickname,
      classId: dto.classId,
      className: dto.className,
      totalLessons: dto.totalLessons,
      completedLessons: dto.completedLessons,
      completionRate: dto.completionRate,
      lessons: dto.lessons.map((l) => LessonDetail(
        lessonId: l.lessonId,
        lessonName: l.lessonName,
        lessonType: LessonType.fromInt(l.lessonType),
        status: ProgressStatus.fromInt(l.status),
        completedAt: l.completedAt,
        endTime: l.endTime,
        isOverdue: l.isOverdue ?? false,
        watchProgress: l.watchProgress,
        scrollProgress: l.scrollProgress,
      )).toList(),
    );
  }
}
