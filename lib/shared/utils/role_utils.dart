import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/presentation/providers/auth_provider.dart';
import '../domain/entities/user.dart';
import '../domain/enums/user_role.dart';

/// 消息未读数 Provider
///
/// 由 IM 功能模块更新，导航组件读取显示 Badge
/// - 0: 不显示 Badge
/// - >0: 显示数字
/// - 使用 StateProvider 以便 IM 模块可以更新
final unreadMessageCountProvider = StateProvider<int>((ref) => 0);

/// 角色判断工具 Provider
///
/// 使用方式:
/// ```dart
/// final isTeacher = ref.watch(isTeacherProvider);
/// final isStudent = ref.watch(isStudentProvider);
/// final currentUser = ref.watch(currentUserProvider);
/// ```

/// 当前用户 Provider
final currentUserProvider = Provider<User?>((ref) {
  final authState = ref.watch(authProvider);
  return authState.user;
});

/// 是否是老师 Provider
final isTeacherProvider = Provider<bool>((ref) {
  final user = ref.watch(currentUserProvider);
  return user?.isTeacher ?? false;
});

/// 是否是学生 Provider
final isStudentProvider = Provider<bool>((ref) {
  final user = ref.watch(currentUserProvider);
  return user?.isStudent ?? true; // 默认为学生
});

/// 是否是管理员 Provider
final isAdminProvider = Provider<bool>((ref) {
  final user = ref.watch(currentUserProvider);
  return user?.isAdmin ?? false;
});

/// 是否是高级教师（大使）Provider
final isSeniorTeacherProvider = Provider<bool>((ref) {
  final user = ref.watch(currentUserProvider);
  return user?.hasRole(UserRole.seniorTeacher) ?? false;
});

/// 角色工具类 - 静态方法
///
/// 用于不使用 Riverpod 的场景（如纯函数）
class RoleUtils {
  RoleUtils._();

  /// 判断用户是否是老师
  static bool isTeacher(User? user) {
    return user?.isTeacher ?? false;
  }

  /// 判断用户是否是学生
  static bool isStudent(User? user) {
    return user?.isStudent ?? true;
  }

  /// 判断用户是否是管理员
  static bool isAdmin(User? user) {
    return user?.isAdmin ?? false;
  }

  /// 获取用户角色显示名称
  static String getRoleDisplayName(User? user) {
    if (user == null) return '';
    if (user.isAdmin) return '管理员';
    if (user.isTeacher) return '老师';
    if (user.isStudent) return '学生';
    return '用户';
  }
}
