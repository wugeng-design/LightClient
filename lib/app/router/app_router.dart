import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/presentation/pages/login_page.dart';
import '../../features/auth/presentation/pages/change_password_page.dart';
import '../../features/auth/presentation/pages/reset_password_page.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';
import '../../features/home/presentation/pages/course_detail_page.dart';
import '../../features/profile/presentation/pages/edit_profile_page.dart';
import '../../features/profile/presentation/pages/feedback_page.dart';
import '../../features/profile/presentation/pages/about_page.dart';
import '../../features/profile/presentation/pages/more_page.dart';
import '../../features/profile/presentation/pages/agreement_page.dart';
import '../layout/main_layout.dart';
import 'route_names.dart';
import 'route_guards.dart';

/// GoRouter 刷新通知器
///
/// 监听认证状态变化，触发 GoRouter 重新检查 redirect
class GoRouterRefreshNotifier extends ChangeNotifier {
  late final ProviderSubscription<AuthState> _subscription;

  GoRouterRefreshNotifier(Ref ref) {
    // 监听 authProvider 变化，必须保存订阅防止被回收
    _subscription = ref.listen<AuthState>(authProvider, (previous, next) {
      // 认证状态变化时通知 GoRouter 重新检查
      if (previous?.status != next.status) {
        debugPrint('🔄 GoRouterRefreshNotifier: 认证状态变化 ${previous?.status} → ${next.status}');
        notifyListeners();
      }
    });
  }

  @override
  void dispose() {
    _subscription.close();
    super.dispose();
  }
}

/// GoRouter 路由配置
///
/// 功能职责：
/// - 定义应用的所有路由规则
/// - 配置路由守卫和权限控制
/// - 处理深度链接和导航
/// - 管理路由状态和参数传递
/// - 配置页面转场动画
///
/// 依赖关系：
/// - 使用 RouteNames 定义路由名称常量
/// - 使用 RouteGuards 进行权限验证
/// - 使用 AuthProvider 检查认证状态
/// - 使用各个功能模块的页面组件
///
/// 第三方库依赖：
/// - go_router: 声明式路由管理
/// - flutter_riverpod: 状态驱动的路由重定向
class AppRouter {
  /// 全局 Navigator Key
  /// 用于 Debug 工具 (浮动按钮、摇一摇、隐藏触发) 直接访问 Navigator
  static final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  /// 全局 ScaffoldMessenger Key
  /// 用于在任何地方显示 SnackBar/Toast，不依赖局部 context
  /// 特别适用于第三方库（image_picker、file_picker）回调后显示提示
  static final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

  static final Provider<GoRouter> routerProvider = Provider<GoRouter>((ref) {
    // 创建刷新通知器，监听认证状态变化
    final refreshNotifier = GoRouterRefreshNotifier(ref);

    return GoRouter(
      navigatorKey: navigatorKey,
      initialLocation: RouteNames.home,
      refreshListenable: refreshNotifier,
      routes: [
        // 认证路由 (Clean Architecture)
        GoRoute(path: RouteNames.login, name: RouteNames.login, builder: (context, state) => const LoginPage()),
        GoRoute(
          path: RouteNames.changePassword,
          name: RouteNames.changePassword,
          builder: (context, state) => const ChangePasswordPage(),
        ),
        GoRoute(
          path: RouteNames.resetPassword,
          name: RouteNames.resetPassword,
          builder: (context, state) => const ResetPasswordPage(),
        ),

        // 主应用路由 - 使用MainLayout包装
        GoRoute(path: RouteNames.home, name: RouteNames.home, builder: (context, state) => const MainLayout()),
        // 消息路由 - 也使用MainLayout（在debug模式下默认显示消息tab）
        GoRoute(path: RouteNames.messages, name: RouteNames.messages, builder: (context, state) => const MainLayout()),

        // 课程详情路由
        GoRoute(
          path: '/course/:courseId',
          name: 'courseDetail',
          builder: (context, state) {
            final courseId = int.tryParse(state.pathParameters['courseId'] ?? '') ?? 0;
            final initialName = state.uri.queryParameters['name'];
            return CourseDetailPage(courseId: courseId, initialName: initialName);
          },
        ),

        // Profile 子路由
        GoRoute(
          path: RouteNames.editProfile,
          name: RouteNames.editProfile,
          builder: (context, state) => const EditProfilePage(),
        ),
        GoRoute(
          path: RouteNames.feedback,
          name: RouteNames.feedback,
          builder: (context, state) => const FeedbackPage(),
        ),
        GoRoute(
          path: RouteNames.about,
          name: RouteNames.about,
          builder: (context, state) => const AboutPage(),
        ),
        GoRoute(
          path: RouteNames.more,
          name: RouteNames.more,
          builder: (context, state) => const MorePage(),
        ),
        GoRoute(
          path: RouteNames.privacyPolicy,
          name: RouteNames.privacyPolicy,
          builder: (context, state) => const AgreementPage(
            type: AgreementType.privacy,
          ),
        ),
        GoRoute(
          path: RouteNames.userAgreement,
          name: RouteNames.userAgreement,
          builder: (context, state) => const AgreementPage(
            type: AgreementType.user,
          ),
        ),
      ],
      redirect: (context, state) {
        // 首先检查认证状态
        final authRedirect = RouteGuards.checkAuth(ref, state);
        if (authRedirect != null) {
          return authRedirect;
        }

        // 然后检查角色权限
        final roleRedirect = RouteGuards.checkRole(ref, state);
        if (roleRedirect != null) {
          return roleRedirect;
        }

        // 无需重定向
        return null;
      },
    );
  });
}
