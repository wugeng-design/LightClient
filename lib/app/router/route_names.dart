/// 路由名称常量
///
/// 功能职责：
/// - 定义所有路由的字符串常量
/// - 提供类型安全的路由名称
/// - 避免硬编码路由字符串
/// - 便于路由重构和维护
///
/// 依赖关系：
/// - 被 AppRouter 使用
/// - 被 RouteGuards 使用
/// - 被导航组件使用
///
/// 第三方库依赖：
/// - 无，纯常量定义
class RouteNames {
  // 认证相关路由
  static const String login = '/login';
  static const String changePassword = '/change-password';
  static const String resetPassword = '/reset-password';

  // 主应用路由
  static const String home = '/';
  static const String workspace = '/workspace';
  static const String messages = '/messages';
  static const String profile = '/profile';

  // 功能模块路由
  static const String assignments = '/assignments';
  static const String courses = '/courses';
  static const String notifications = '/notifications';
  static const String courseDetail = '/course/:courseId';
  static const String lessonDetail = '/course/:courseId/lesson/:lessonId';

  // Profile 子路由
  static const String editProfile = '/edit-profile';
  static const String feedback = '/feedback';
  static const String about = '/about';
  static const String more = '/more';
  static const String privacyPolicy = '/privacy-policy';
  static const String userAgreement = '/user-agreement';
}
