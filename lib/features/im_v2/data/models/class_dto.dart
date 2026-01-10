/// 班级业务 DTO
///
/// 用于业务 API 与 IM 模块之间的数据传输
///
/// 这些类型由业务层（ClassRepository）提供数据，
/// 被 IM 模块（ClassSyncManager/ClassMemberSyncService）消费
library;

/// 班级成员信息
///
/// 从业务 API 获取的成员数据，用于同步到 IM 群组
typedef ClassMemberInfo = ({
  /// 成员 XMPP bare JID
  String memberBareJid,

  /// 业务用户 ID
  int uid,

  /// 昵称
  String nickname,

  /// 头像 URL
  String? avatar,

  /// 角色（teacher/student/assistant 等）
  String role,
});

/// 班级信息
///
/// 从业务 API 获取的班级数据，用于发现和同步班级群
typedef ClassInfo = ({
  /// 业务班级 ID
  int classId,

  /// 班级对应的 XMPP 群 JID
  String classBareJid,

  /// 班级名称
  String name,
});
