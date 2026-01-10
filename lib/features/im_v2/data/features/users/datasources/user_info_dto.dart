/// 用户信息 DTO
///
/// 统一的用户信息数据传输对象，用于不同数据源之间的数据交换。
///
/// 支持从以下来源创建：
/// - VCards 表（XMPP）
/// - ApiUsers 表（业务）
///
/// 字段说明：
/// - bareJid: XMPP 唯一标识（必填）
/// - userId: 业务用户 ID（可选，仅业务数据源）
/// - displayName: 显示名称（优先级：ApiUsers.name > VCards.nickname > VCards.fullName）
/// - avatarUrl: 头像 URL
/// - phone: 手机号（可选）
/// - role: 业务角色（可选，如 teacher/student/admin）
/// - gender: 性别（可选）
class UserInfoDto {
  const UserInfoDto({
    required this.bareJid,
    this.userId,
    this.displayName,
    this.avatarUrl,
    this.phone,
    this.role,
    this.gender,
  });

  /// XMPP bareJid（唯一标识）
  final String bareJid;

  /// 业务用户 ID（仅业务数据源）
  final int? userId;

  /// 显示名称
  final String? displayName;

  /// 头像 URL
  final String? avatarUrl;

  /// 手机号
  final String? phone;

  /// 业务角色（teacher/student/admin 等）
  final String? role;

  /// 性别
  final String? gender;

  /// 是否有有效的显示信息
  bool get hasDisplayInfo => displayName != null || avatarUrl != null;

  /// 获取显示名称（带默认值）
  String get displayNameOrJid => displayName ?? bareJid.split('@').first;

  /// 复制并修改
  UserInfoDto copyWith({
    String? bareJid,
    int? userId,
    String? displayName,
    String? avatarUrl,
    String? phone,
    String? role,
    String? gender,
  }) {
    return UserInfoDto(
      bareJid: bareJid ?? this.bareJid,
      userId: userId ?? this.userId,
      displayName: displayName ?? this.displayName,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      phone: phone ?? this.phone,
      role: role ?? this.role,
      gender: gender ?? this.gender,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UserInfoDto &&
          runtimeType == other.runtimeType &&
          bareJid == other.bareJid &&
          userId == other.userId &&
          displayName == other.displayName &&
          avatarUrl == other.avatarUrl &&
          phone == other.phone &&
          role == other.role &&
          gender == other.gender;

  @override
  int get hashCode =>
      bareJid.hashCode ^
      userId.hashCode ^
      displayName.hashCode ^
      avatarUrl.hashCode ^
      phone.hashCode ^
      role.hashCode ^
      gender.hashCode;

  @override
  String toString() =>
      'UserInfoDto(bareJid: $bareJid, userId: $userId, displayName: $displayName)';
}
