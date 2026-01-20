import 'package:flutter_riverpod/flutter_riverpod.dart';

// Services
import '../services/homework_draft_service.dart';
import '../services/file_access_service.dart';
import '../services/progress_report_service.dart';

// 数据源
import '../data/datasources/class_remote_datasource.dart';
import '../data/datasources/course_remote_datasource.dart';
import '../data/datasources/lesson_remote_datasource.dart';
import '../data/datasources/progress_remote_datasource.dart';
import '../data/datasources/user_remote_datasource.dart';
import '../data/datasources/impl/class_remote_datasource_impl.dart';
import '../data/datasources/impl/course_remote_datasource_impl.dart';
import '../data/datasources/impl/lesson_remote_datasource_impl.dart';
import '../data/datasources/impl/progress_remote_datasource_impl.dart';
import '../data/datasources/impl/user_remote_datasource_impl.dart';

// Repository
import '../domain/repositories/class_repository.dart';
import '../domain/repositories/course_repository.dart';
import '../domain/repositories/feedback_repository.dart';
import '../domain/repositories/lesson_repository.dart';
import '../domain/repositories/progress_repository.dart';
import '../domain/repositories/user_repository.dart';
import '../data/repositories/class_repository_impl.dart';
import '../data/repositories/course_repository_impl.dart';
import '../data/repositories/feedback_repository_impl.dart';
import '../data/repositories/lesson_repository_impl.dart';
import '../data/repositories/progress_repository_impl.dart';
import '../data/repositories/user_repository_impl.dart';
import '../providers/shared_providers.dart';

// 教学反馈 Repository
import '../../features/workspace/domain/repositories/teaching_feedback_repository.dart';
import '../../features/workspace/data/repositories/teaching_feedback_repository_impl.dart';

// 课程表 Repository
import '../../features/workspace/domain/repositories/schedule_repository.dart';
import '../../features/workspace/data/repositories/schedule_repository_impl.dart';

// 资料中心 Repository
import '../../features/workspace/domain/repositories/document_repository.dart';
import '../../features/workspace/data/repositories/document_repository_impl.dart';
/// 班级远程数据源 Provider
final classRemoteDatasourceProvider = Provider<ClassRemoteDatasource>((ref) {
  final dio = ref.watch(dioProvider);
  return ClassRemoteDatasourceImpl(dio);
});

/// 课程远程数据源 Provider
final courseRemoteDatasourceProvider = Provider<CourseRemoteDatasource>((ref) {
  final dio = ref.watch(dioProvider);
  return CourseRemoteDatasourceImpl(dio);
});

/// 课时远程数据源 Provider
final lessonRemoteDatasourceProvider = Provider<LessonRemoteDatasource>((ref) {
  final dio = ref.watch(dioProvider);
  return LessonRemoteDatasourceImpl(dio);
});

/// 用户远程数据源 Provider
final userRemoteDatasourceProvider = Provider<UserRemoteDatasource>((ref) {
  final dio = ref.watch(dioProvider);
  return UserRemoteDatasourceImpl(dio);
});

/// 学习进度远程数据源 Provider
final progressRemoteDatasourceProvider = Provider<ProgressRemoteDatasource>((ref) {
  final dio = ref.watch(dioProvider);
  return ProgressRemoteDatasourceImpl(dio);
});

/// 班级Repository Provider (v2.7.1: ProviderScope Override 模式)
///
/// 依赖：ClassRemoteDatasource + SharedPreferences
/// 缓存策略：两级缓存（内存 + 磁盘），15 天有效期，SWR 模式
///
/// **v2.7.1 优化**：
/// - SharedPreferences 通过 main.dart 的 ProviderScope.overrides 注入
/// - 避免异步竞态条件，所有依赖同步获取
final classRepositoryProvider = Provider<ClassRepository>((ref) {
  final datasource = ref.watch(classRemoteDatasourceProvider);
  final prefs = ref.watch(sharedPreferencesProvider);

  return ClassRepositoryImpl(datasource, prefs);
});

/// 课程Repository Provider
final courseRepositoryProvider = Provider<CourseRepository>((ref) {
  final datasource = ref.watch(courseRemoteDatasourceProvider);
  return CourseRepositoryImpl(datasource);
});

/// 课时Repository Provider
final lessonRepositoryProvider = Provider<LessonRepository>((ref) {
  final datasource = ref.watch(lessonRemoteDatasourceProvider);
  return LessonRepositoryImpl(datasource);
});

/// 用户Repository Provider
///
/// 用于获取其他用户信息（当前用户从 AuthState 获取）
/// API: /api/users/batch
final userRepositoryProvider = Provider<UserRepository>((ref) {
  final datasource = ref.watch(userRemoteDatasourceProvider);
  return UserRepositoryImpl(datasource);
});

/// 学习进度Repository Provider
///
/// 用于上报和查询学习进度
/// API v2:
/// - POST /api/v2/app/lessons/:lessonId/progress (上报进度)
/// - GET /api/v2/app/lessons/:lessonId/progress (获取课节进度)
/// - GET /api/v2/app/courses/:id/progress (获取课程进度)
final progressRepositoryProvider = Provider<ProgressRepository>((ref) {
  final datasource = ref.watch(progressRemoteDatasourceProvider);
  return ProgressRepositoryImpl(datasource);
});

/// 学习进度上报服务 Provider
///
/// 提供防抖上报、离线缓存、自动上报等功能
/// 使用场景：
/// - 录播课：每 30 秒自动上报观看进度
/// - 图文课：滚动时防抖上报
/// - 直播课/讨论课：进入时立即上报
final progressReportServiceProvider = Provider<ProgressReportService>((ref) {
  final repository = ref.watch(progressRepositoryProvider);
  final prefs = ref.watch(sharedPreferencesProvider);
  return ProgressReportService(
    progressRepository: repository,
    sharedPreferences: prefs,
  );
});

/// 反馈Repository Provider
/// API: POST /api/v1/feedbacks
final feedbackRepositoryProvider = Provider<FeedbackRepository>((ref) {
  final dio = ref.watch(dioProvider);
  return FeedbackRepositoryImpl(dio);
});

/// 教学反馈Repository Provider
/// API v2:
/// - POST /api/v2/teaching-feedbacks
/// - GET /api/v2/teaching-feedbacks
final teachingFeedbackRepositoryProvider =
    Provider<TeachingFeedbackRepository>((ref) {
  final dio = ref.watch(dioProvider);
  return TeachingFeedbackRepositoryImpl(dio);
});

/// 作业草稿服务 Provider
final homeworkDraftServiceProvider = Provider<HomeworkDraftService>((ref) {
  return HomeworkDraftService();
});

/// 文件访问服务 Provider
///
/// 用于获取对象存储文件的临时访问链接
/// API: POST /api/v1/files/access-url
final fileAccessServiceProvider = Provider<FileAccessService>((ref) {
  final dio = ref.watch(dioProvider);
  // 复用 shared_providers.dart 中的 _apiBaseUrl 逻辑
  const useMockServer = bool.fromEnvironment('USE_MOCK', defaultValue: false);
  final baseUrl = useMockServer
      ? 'http://localhost:8080' // Mock server
      : ref.read(dioProvider).options.baseUrl; // 从 Dio 获取已配置的 baseUrl

  return FileAccessService(dio: dio, baseUrl: baseUrl);
});

/// 课程表Repository Provider
/// 用于获取我的课程表、团队课程表等
/// API v1:
/// - GET /api/v1/classes/scheduled (1.1 获取授课班级列表)
/// - GET /api/v1/classes/members/senior-teachers (1.2 获取大使列表)
/// - GET /api/v1/classes/members/teachers (1.3 获取教师列表)
/// - GET /api/v1/courses/scheduled (2.1 获取授课课程列表)
final scheduleRepositoryProvider = Provider<ScheduleRepository>((ref) {
  final dio = ref.watch(dioProvider);
  return ScheduleRepositoryImpl(dio);
});

/// 资料中心Repository Provider
/// 用于获取授权的文档资料列表
/// API v1:
/// - GET /api/v1/documents (获取文档列表)
/// - GET /api/v1/documents/:id (获取文档详情)
/// - GET /api/v1/documents/:id/download-url (获取下载链接)
/// - GET /api/v1/documents/search (搜索文档)
final documentRepositoryProvider = Provider<DocumentRepository>((ref) {
  final dio = ref.watch(dioProvider);
  return DocumentRepositoryImpl(dio);
});
