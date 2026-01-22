/// User role enumeration
///
/// 角色定义（与服务器保持一致）：
/// - student: 学员
/// - teacher: 教师
/// - senior_teacher: 高级教师（已废弃）
/// - class_monitor: 班长（已废弃）
/// - backend_staff: 后台员工
/// - org_staff: 机构员工
/// - admin: 管理员
/// - super_admin: 超级管理员
enum UserRole {
  /// 学员（默认角色）
  student('student'),

  /// 教师
  teacher('teacher'),

  /// 高级教师（已废弃，保留用于向后兼容）
  @Deprecated('This role is deprecated')
  seniorTeacher('senior_teacher'),

  /// 班长（已废弃，保留用于向后兼容）
  @Deprecated('This role is deprecated')
  classMonitor('class_monitor'),

  /// 后台员工
  backendStaff('backend_staff'),

  /// 机构员工
  orgStaff('org_staff'),

  /// 财务
  finance('finance'),

  /// 管理员
  admin('admin'),

  /// 超级管理员
  superAdmin('super_admin');

  const UserRole(this.value);
  final String value;

  /// 从服务器返回的字符串值转换为枚举
  static UserRole fromString(String value) {
    return UserRole.values.firstWhere(
      (e) => e.value == value,
      orElse: () => UserRole.student,
    );
  }

  /// 获取角色的显示名称（中文）
  String get displayName {
    switch (this) {
      case UserRole.student:
        return '学员';
      case UserRole.teacher:
        return '教师';
      case UserRole.seniorTeacher:
        return '高级教师';
      case UserRole.classMonitor:
        return '班长';
      case UserRole.backendStaff:
        return '后台员工';
      case UserRole.orgStaff:
        return '机构员工';
      case UserRole.finance:
        return '财务';
      case UserRole.admin:
        return '管理员';
      case UserRole.superAdmin:
        return '超级管理员';
    }
  }

  /// 角色权重（用于权限比较）
  ///
  /// 数值越大，权限越高
  int get weight {
    switch (this) {
      case UserRole.student:
        return 10;
      case UserRole.classMonitor:
        return 20;
      case UserRole.teacher:
        return 30;
      case UserRole.seniorTeacher:
        return 40;
      case UserRole.backendStaff:
        return 50;
      case UserRole.orgStaff:
        return 60;
      case UserRole.finance:
        return 70;
      case UserRole.admin:
        return 90;
      case UserRole.superAdmin:
        return 100;
    }
  }
}
