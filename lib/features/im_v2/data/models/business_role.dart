/// 业务角色枚举
///
/// 用于权限判断，与 XMPP affiliation 独立
///
/// 重要：权限判断使用业务角色，**不使用 XMPP affiliation**
/// - 老师不一定是群管理员（XMPP owner/admin）
/// - 权限由业务系统决定，而非 XMPP 协议
library;

/// 业务角色
///
/// 按权限从高到低排序
enum BusinessRole {
  /// 管理员 - 最高权限
  ///
  /// 权限：
  /// - 发起单聊（唯一可以发起单聊的角色）
  /// - 管理群设置
  /// - 添加/移除成员
  /// - 修改成员角色
  admin('admin', 0),

  /// 老师
  ///
  /// 权限：
  /// - 查看成员列表
  /// - 发送消息
  /// - 不能发起单聊（除非与管理员）
  teacher('teacher', 1),

  /// 学生
  ///
  /// 权限：
  /// - 查看成员列表
  /// - 发送消息
  student('student', 2),

  /// 普通成员 - 最低权限
  ///
  /// 权限：
  /// - 查看成员列表
  /// - 发送消息
  member('member', 3);

  const BusinessRole(this.value, this.priority);

  /// 数据库存储值
  final String value;

  /// 排序优先级（数值越小优先级越高）
  final int priority;

  /// 从字符串解析
  static BusinessRole fromString(String? value) {
    return BusinessRole.values.firstWhere(
      (e) => e.value == value,
      orElse: () => BusinessRole.member,
    );
  }

  /// 从 v2 API 角色数值解析
  ///
  /// API 返回值映射：
  /// - 2 → admin (owner)
  /// - 1 → admin
  /// - 0 → member
  static BusinessRole fromInt(int? value) {
    return switch (value) {
      2 => BusinessRole.admin, // owner → admin
      1 => BusinessRole.admin,
      _ => BusinessRole.member,
    };
  }

  /// 是否可以发起单聊
  ///
  /// 规则：仅管理员可与其他人发起单聊
  bool get canStartDirectChat => this == BusinessRole.admin;

  /// 是否可以管理群
  bool get canManageGroup => this == BusinessRole.admin;

  /// 是否可以管理成员
  bool get canManageMembers => this == BusinessRole.admin;

  /// 是否是教师或以上
  bool get isTeacherOrAbove =>
      this == BusinessRole.admin || this == BusinessRole.teacher;

  /// 比较权限高低
  ///
  /// 返回：
  /// - 负数：this 权限更高
  /// - 0：权限相同
  /// - 正数：other 权限更高
  int compareTo(BusinessRole other) => priority.compareTo(other.priority);

  /// 权限是否高于或等于指定角色
  bool isAtLeast(BusinessRole role) => priority <= role.priority;
}
