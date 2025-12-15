import 'package:equatable/equatable.dart';

import 'package:arise_edx/features/im_v2/core/jid_helper.dart';
import 'package:arise_edx/shared/domain/enums/gender.dart';
import 'package:arise_edx/shared/domain/enums/user_role.dart';

// 重新导出以便现有代码继续工作
export 'package:arise_edx/shared/domain/enums/gender.dart';
export 'package:arise_edx/shared/domain/enums/user_role.dart';

/// 联系人信息实体
///
/// 来自业务服务器的用户信息，包含显示所需的基本字段
///
/// 字段说明:
/// - uid: 业务系统用户 ID（唯一标识）
/// - jid: XMPP JID（格式：{uid}@{domain}）
/// - nickname: 用户昵称（显示名称）
/// - avatar: 头像 URL（CDN 地址，可能为空）
/// - gender: 性别（使用 Shared.Gender）
/// - email: 邮箱（仅管理员可见，可能为空）
/// - role: 角色（使用 Shared.UserRole）
/// - className: 班级名称（如 "2024级1班"，可能为空）
/// - updatedAt: 服务器最后更新时间（用于增量同步）
class ContactInfo extends Equatable {
  const ContactInfo({
    required this.uid,
    required this.userBareJid,
    required this.nickname,
    this.avatar,
    this.gender = Gender.unknown,
    this.email,
    this.role = UserRole.student,
    this.className,
    this.updatedAt,
  });

  /// 业务系统用户 ID
  final int uid;

  /// XMPP JID（{uid}@{domain}）
  final String userBareJid;

  /// 用户昵称
  final String nickname;

  /// 头像 URL（可能为空）
  final String? avatar;

  /// 性别（使用 Shared.Gender）
  final Gender gender;

  /// 邮箱（仅管理员可见，可能为空）
  final String? email;

  /// 角色（使用 Shared.UserRole）
  final UserRole role;

  /// 班级名称（如 "2024级1班"，可能为空）
  final String? className;

  /// 服务器最后更新时间（用于增量同步）
  final DateTime? updatedAt;

  @override
  List<Object?> get props =>
      [uid, userBareJid, nickname, avatar, gender, email, role, className, updatedAt];

  /// 从 JID 创建 ContactInfo（临时方案，用于缺失数据时的兜底）
  ///
  /// 例如：123@xmpp.server.com → ContactInfo(uid: 123, nickname: "123")
  factory ContactInfo.fromJid(String bareJid) {
    final uid = _extractUidFromJid(bareJid);
    return ContactInfo(
      uid: uid,
      userBareJid: bareJid,
      nickname: uid.toString(), // 使用 UID 作为临时昵称
      avatar: null,
      gender: Gender.unknown,
      email: null,
      role: UserRole.student,
    );
  }

  /// 从 JID 提取 UID
  ///
  /// 格式：{uid}@{domain} → uid
  /// 例如：123@xmpp.server.com → 123
  static int _extractUidFromJid(String jid) {
    final localpart = JidHelper.getJidLocalpart(jid);
    if (localpart == null) {
      throw ArgumentError('Invalid JID format: $jid');
    }
    return int.tryParse(localpart) ?? 0;
  }

  ContactInfo copyWith({
    int? uid,
    String? userBareJid,
    String? nickname,
    String? avatar,
    Gender? gender,
    String? email,
    UserRole? role,
    String? className,
    DateTime? updatedAt,
  }) {
    return ContactInfo(
      uid: uid ?? this.uid,
      userBareJid: userBareJid ?? this.userBareJid,
      nickname: nickname ?? this.nickname,
      avatar: avatar ?? this.avatar,
      gender: gender ?? this.gender,
      email: email ?? this.email,
      role: role ?? this.role,
      className: className ?? this.className,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// 获取副标题（用于 UI 显示）
  ///
  /// 返回格式：角色 · 班级 或 仅角色
  String get subtitle {
    final roleText = role.displayName;
    if (className != null && className!.isNotEmpty) {
      return '$roleText · $className';
    }
    return roleText;
  }

  /// 是否是管理员
  bool get isAdmin => role == UserRole.admin || role == UserRole.superAdmin;

  /// 是否是老师
  bool get isTeacher => role == UserRole.teacher || role == UserRole.seniorTeacher;

  /// 是否是学生
  bool get isStudent => role == UserRole.student || role == UserRole.classMonitor;
}

/// UserRole 扩展方法
extension UserRoleDisplayName on UserRole {
  /// 获取显示名称
  String get displayName {
    switch (this) {
      case UserRole.student:
        return '学员';
      case UserRole.classMonitor:
        return '班长';
      case UserRole.teacher:
        return '教师';
      case UserRole.seniorTeacher:
        return '高级教师';
      case UserRole.admin:
        return '管理员';
      case UserRole.superAdmin:
        return '超级管理员';
    }
  }
}
