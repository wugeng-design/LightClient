import 'package:equatable/equatable.dart';

import '../enums/enums.dart';

/// User entity
class User extends Equatable {
  const User({
    required this.id,
    this.bareJid,
    required this.email,
    required this.nickname,
    required this.avatar,
    required this.gender,
    required this.roles,
    required this.active,
  });

  final int id;
  final String? bareJid; // 用户的 XMPP bareJid
  final String email;
  final String nickname;
  final String avatar;
  final Gender gender;
  final List<UserRole> roles;
  final bool active;

  /// 获取第一个角色的字符串值（向后兼容）
  /// 注意：用户可能有多个角色，建议使用 hasRole() 方法检查
  String get role {
    if (roles.isEmpty) return UserRole.student.value;
    return roles.first.value;
  }

  /// 检查用户是否拥有指定角色
  bool hasRole(UserRole targetRole) {
    return roles.contains(targetRole);
  }

  /// 检查用户是否拥有指定角色（字符串版本）
  bool hasRoleString(String roleValue) {
    return roles.any((r) => r.value == roleValue);
  }

  // ===== 基础角色判断 =====

  /// 检查用户是否是学员
  bool get isStudent => hasRole(UserRole.student);

  /// 检查用户是否是教师
  bool get isTeacher => hasRole(UserRole.teacher);

  /// 检查用户是否是后台员工
  bool get isBackendStaff => hasRole(UserRole.backendStaff);

  /// 检查用户是否是机构员工
  bool get isOrgStaff => hasRole(UserRole.orgStaff);

  /// 检查用户是否是财务
  bool get isFinance => hasRole(UserRole.finance);

  /// 检查用户是否是管理员（admin 或 superAdmin）
  bool get isAdmin =>
      hasRole(UserRole.admin) || hasRole(UserRole.superAdmin);

  /// 检查用户是否是超级管理员
  bool get isSuperAdmin => hasRole(UserRole.superAdmin);

  // ===== 向后兼容的废弃方法 =====

  /// 检查用户是否是班长（已废弃）
  @Deprecated('This role is deprecated')
  bool get isClassMonitor => hasRole(UserRole.classMonitor);

  /// 检查用户是否是高级教师（已废弃）
  @Deprecated('This role is deprecated')
  bool get isSeniorTeacher => hasRole(UserRole.seniorTeacher);

  // ===== 组合角色判断（常用场景） =====

  /// 是否具有员工角色（后台员工、机构员工）
  bool get isStaff => isBackendStaff || isOrgStaff;

  /// 是否具有管理权限（员工、管理员、超级管理员）
  bool get hasManagementPermission => isStaff || isAdmin;

  /// 复制并修改部分字段
  User copyWith({
    int? id,
    String? bareJid,
    String? email,
    String? nickname,
    String? avatar,
    Gender? gender,
    List<UserRole>? roles,
    bool? active,
  }) {
    return User(
      id: id ?? this.id,
      bareJid: bareJid ?? this.bareJid,
      email: email ?? this.email,
      nickname: nickname ?? this.nickname,
      avatar: avatar ?? this.avatar,
      gender: gender ?? this.gender,
      roles: roles ?? this.roles,
      active: active ?? this.active,
    );
  }

  /// 合并另一个 User 的数据（非空字段覆盖）
  ///
  /// 用于 refreshUserInfo 场景：/me 返回的数据合并到现有数据
  /// 如果 other 的字段为空字符串，保留 this 的值
  User mergeWith(User other) {
    return User(
      id: other.id,
      bareJid: other.bareJid ?? bareJid,
      email: other.email.isNotEmpty ? other.email : email,
      nickname: other.nickname.isNotEmpty ? other.nickname : nickname,
      avatar: other.avatar.isNotEmpty ? other.avatar : avatar,
      gender: other.gender,
      roles: other.roles.isNotEmpty ? other.roles : roles,
      active: other.active,
    );
  }

  @override
  List<Object?> get props => [
        id,
        bareJid,
        email,
        nickname,
        avatar,
        gender,
        roles,
        active,
      ];
}
