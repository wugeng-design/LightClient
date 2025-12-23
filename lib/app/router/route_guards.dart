/// 路由守卫
///
/// 功能职责：
/// - 实现路由权限验证逻辑
/// - 检查用户认证状态
/// - 验证用户角色和权限
/// - 处理未授权访问重定向
/// - 管理路由访问控制
///
/// 依赖关系：
/// - 使用 AuthProvider 检查认证状态
/// - 使用 UserProvider 获取用户信息
/// - 使用 RouteNames 进行路由匹配
/// - 使用 Logger 记录访问日志
///
/// 第三方库依赖：
/// - flutter_riverpod: 状态管理
/// - go_router: 路由守卫集成

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';
import '../../core/logging/logger.dart';
import 'route_names.dart';

/// 路由守卫类
class RouteGuards {
  /// 检查认证状态
  ///
  /// 返回需要重定向的路由，如果不需要重定向则返回null
  static String? checkAuth(Ref ref, GoRouterState state) {
    try {
      // 使用 ref.read() 而不是 ref.watch()，避免在 provider 重建期间访问
      // GoRouter 的 refreshListenable 会处理状态变化后的重新检查
      final authState = ref.read(authStateProvider);
      final isLoginRoute = state.matchedLocation == RouteNames.login;
      final isChangePasswordRoute = state.matchedLocation == RouteNames.changePassword;
      final isResetPasswordRoute = state.matchedLocation == RouteNames.resetPassword;

      Logger.debug('RouteGuards: 检查路由守卫 - 当前路径: ${state.matchedLocation}');
      Logger.debug('RouteGuards: 认证状态: ${authState.status}');
      Logger.debug('RouteGuards: 是否已认证: ${authState.isAuthenticated}');
      Logger.debug('RouteGuards: 是否在登录页: $isLoginRoute');

      // 如果正在加载认证状态，保持当前位置等待
      // 🔥 修复：不再重定向到登录页，避免用户在 loading 时看到登录页
      // 然后又被重定向走（如果旧 session 有效）
      if (authState.status == AuthStatus.loading) {
        Logger.debug('RouteGuards: 认证状态加载中，保持当前位置等待');
        return null; // 不重定向，等待初始化完成
      }

      // 如果未认证且不在登录页、修改密码页或重置密码页，重定向到登录页
      if (!authState.isAuthenticated && !isLoginRoute && !isChangePasswordRoute && !isResetPasswordRoute) {
        Logger.debug('RouteGuards: 未认证且不在登录页，重定向到登录页');
        return RouteNames.login;
      }

      // 如果已认证且在登录页或重置密码页，重定向到主页（除非需要强制修改密码）
      if (authState.isAuthenticated && (isLoginRoute || isResetPasswordRoute)) {
        // 首次登录需要强制修改密码
        if (authState.isFirstLogin) {
          Logger.debug('RouteGuards: 首次登录，重定向到修改密码页');
          return RouteNames.changePassword;
        }
        Logger.debug('RouteGuards: 已认证且在登录页或重置密码页，重定向到主页');
        return RouteNames.home;
      }

      // 首次登录强制修改密码：已认证但isFirstLogin=true，且不在修改密码页
      if (authState.isAuthenticated && authState.isFirstLogin && !isChangePasswordRoute) {
        Logger.debug('RouteGuards: 首次登录未修改密码，强制重定向到修改密码页');
        return RouteNames.changePassword;
      }

      // 其他情况不重定向
      Logger.debug('RouteGuards: 无需重定向');
      return null;
    } catch (e) {
      // 如果认证状态获取失败，重定向到登录页
      Logger.error('RouteGuards: 认证状态获取失败', error: e);
      return RouteNames.login;
    }
  }

  /// 检查角色权限
  ///
  /// 根据用户角色检查是否有权限访问特定路由
  /// 暂时给所有用户所有权限，不进行角色判断
  static String? checkRole(Ref ref, GoRouterState state) {
    try {
      final authState = ref.read(authStateProvider);

      if (!authState.isAuthenticated || authState.user == null) {
        return null; // 未认证用户由checkAuth处理
      }

      final user = authState.user!;
      final currentPath = state.matchedLocation;

      Logger.debug('RouteGuards: 检查角色权限 - 用户角色: ${user.role}');
      Logger.debug('RouteGuards: 当前路径: $currentPath');
      Logger.debug('RouteGuards: 暂时给所有用户所有权限，不进行角色判断');

      // TODO: 暂时给所有用户所有权限，后续可以根据需要启用角色权限检查
      // 根据路径检查权限
      // if (_requiresAdminRole(currentPath) && user.role != 'admin') {
      //   Logger.warning('RouteGuards: 用户 ${user.email} 无管理员权限访问 $currentPath');
      //   return RouteNames.home; // 重定向到主页
      // }

      // if (_requiresTeacherRole(currentPath) && user.role != 'teacher' && user.role != 'admin') {
      //   Logger.warning('RouteGuards: 用户 ${user.email} 无教师权限访问 $currentPath');
      //   return RouteNames.home; // 重定向到主页
      // }

      // if (_requiresStudentRole(currentPath) &&
      //     user.role != 'student' &&
      //     user.role != 'teacher' &&
      //     user.role != 'admin') {
      //   Logger.warning('RouteGuards: 用户 ${user.email} 无学生权限访问 $currentPath');
      //   return RouteNames.home; // 重定向到主页
      // }

      return null;
    } catch (e) {
      Logger.error('RouteGuards: 角色权限检查失败', error: e);
      return null;
    }
  }

  /// 检查是否需要管理员权限
  static bool _requiresAdminRole(String path) {
    const adminRoutes = [
      RouteNames.assignments, // 作业管理
      RouteNames.courses, // 课程管理
      RouteNames.notifications, // 通知管理
    ];
    return adminRoutes.contains(path);
  }

  /// 检查是否需要教师权限
  static bool _requiresTeacherRole(String path) {
    const teacherRoutes = [
      RouteNames.workspace, // 工作台（教师功能）
    ];
    return teacherRoutes.contains(path);
  }

  /// 检查是否需要学生权限
  static bool _requiresStudentRole(String path) {
    const studentRoutes = [
      RouteNames.messages, // 消息（学生功能）
      RouteNames.profile, // 个人资料（学生功能）
    ];
    return studentRoutes.contains(path);
  }

  /// 检查用户是否有权限访问特定路由
  static bool hasPermission(Ref ref, String route) {
    try {
      final authState = ref.read(authStateProvider);

      if (!authState.isAuthenticated || authState.user == null) {
        return false;
      }

      final user = authState.user!;
      final userRole = user.role;

      // 管理员拥有所有权限
      if (userRole == 'admin') {
        return true;
      }

      // 教师权限检查
      if (_requiresTeacherRole(route) && userRole == 'teacher') {
        return true;
      }

      // 学生权限检查
      if (_requiresStudentRole(route) && userRole == 'student') {
        return true;
      }

      // 管理员权限检查
      if (_requiresAdminRole(route) && userRole == 'admin') {
        return true;
      }

      return false;
    } catch (e) {
      Logger.error('RouteGuards: 权限检查失败', error: e);
      return false;
    }
  }

  /// 获取用户可访问的路由列表
  static List<String> getAccessibleRoutes(Ref ref) {
    try {
      final authState = ref.read(authStateProvider);

      if (!authState.isAuthenticated || authState.user == null) {
        return [RouteNames.login];
      }

      final user = authState.user!;
      final userRole = user.role;
      final accessibleRoutes = <String>[];

      // 所有用户都可以访问的路由
      accessibleRoutes.addAll([RouteNames.home, RouteNames.profile]);

      // 根据角色添加权限路由
      if (userRole == 'admin') {
        accessibleRoutes.addAll([
          RouteNames.workspace,
          RouteNames.messages,
          RouteNames.assignments,
          RouteNames.courses,
          RouteNames.notifications,
        ]);
      } else if (userRole == 'teacher') {
        accessibleRoutes.addAll([RouteNames.workspace, RouteNames.messages]);
      } else if (userRole == 'student') {
        accessibleRoutes.addAll([RouteNames.messages]);
      }

      return accessibleRoutes;
    } catch (e) {
      Logger.error('RouteGuards: 获取可访问路由失败', error: e);
      return [RouteNames.login];
    }
  }
}
