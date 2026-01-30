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
  return user?.isSeniorTeacher ?? false;
});

/// 是否是班长 Provider
final isClassMonitorProvider = Provider<bool>((ref) {
  final user = ref.watch(currentUserProvider);
  return user?.isClassMonitor ?? false;
});

/// 是否是后台员工 Provider
final isBackendStaffProvider = Provider<bool>((ref) {
  final user = ref.watch(currentUserProvider);
  return user?.isBackendStaff ?? false;
});

/// 是否是机构员工 Provider
final isOrgStaffProvider = Provider<bool>((ref) {
  final user = ref.watch(currentUserProvider);
  return user?.isOrgStaff ?? false;
});

/// 是否是财务 Provider
final isFinanceProvider = Provider<bool>((ref) {
  final user = ref.watch(currentUserProvider);
  return user?.isFinance ?? false;
});

/// 是否具有员工角色 Provider
final isStaffProvider = Provider<bool>((ref) {
  final user = ref.watch(currentUserProvider);
  return user?.isStaff ?? false;
});

/// 是否具有管理权限 Provider
final hasManagementPermissionProvider = Provider<bool>((ref) {
  final user = ref.watch(currentUserProvider);
  return user?.hasManagementPermission ?? false;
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

  /// 判断用户是否是高级教师（大使）
  static bool isSeniorTeacher(User? user) {
    return user?.isSeniorTeacher ?? false;
  }

  /// 判断用户是否是班长
  static bool isClassMonitor(User? user) {
    return user?.isClassMonitor ?? false;
  }

  /// 判断用户是否是后台员工
  static bool isBackendStaff(User? user) {
    return user?.isBackendStaff ?? false;
  }

  /// 判断用户是否是机构员工
  static bool isOrgStaff(User? user) {
    return user?.isOrgStaff ?? false;
  }

  /// 判断用户是否是财务
  static bool isFinance(User? user) {
    return user?.isFinance ?? false;
  }

  /// 判断用户是否是员工（后台或机构）
  static bool isStaff(User? user) {
    return user?.isStaff ?? false;
  }

  /// 获取用户角色显示名称
  static String getRoleDisplayName(User? user) {
    if (user == null) return '';
    if (user.isSuperAdmin) return '超级管理员';
    if (user.isAdmin) return '管理员';
    if (user.isFinance) return '财务';
    if (user.isBackendStaff) return '后台员工';
    if (user.isOrgStaff) return '机构员工';
    if (user.isSeniorTeacher) return '大使';
    if (user.isTeacher) return '教师';
    if (user.isClassMonitor) return '班长';
    if (user.isStudent) return '学员';
    return '用户';
  }

  /// 获取用户所有角色的显示名称（逗号分隔）
  static String getAllRolesDisplayName(User? user) {
    if (user == null || user.roles.isEmpty) return '学员';
    return user.roles.map((r) => r.displayName).join('、');
  }
}
