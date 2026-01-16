import 'package:equatable/equatable.dart';

import 'group.dart' show GroupRole;

/// 统一群信息实体
///
/// 聚合 XMPP (Groups 表) 和业务 API (ApiGroups 表) 的群信息
///
/// ## 数据来源说明
///
/// | 字段 | XMPP (Groups) | 业务 (ApiGroups) | 合并策略 |
/// |------|---------------|------------------|----------|
/// | name | ✓ | ✓ | 优先 ApiGroups |
/// | myRole | ✓ | ✓ | 优先 Groups (XMPP 实时更新) |
/// | myNickname | ✓ | - | 仅 Groups |
/// | subject | ✓ | - | 仅 Groups |
/// | isJoined | ✓ | - | 仅 Groups |
/// | classId | - | ✓ | 仅 ApiGroups |
/// | communityId | - | ✓ | 仅 ApiGroups |
/// | memberVersion | - | ✓ | 仅 ApiGroups |
/// | conversationId | - | ✓ | 仅 ApiGroups |
///
/// ## 使用场景
///
/// ```dart
/// final groupInfo = ref.watch(unifiedGroupInfoProvider(groupBareJid));
/// groupInfo.when(
///   data: (info) {
///     if (info == null) return Text('群不存在');
///     return Text(info.displayName);
///   },
///   loading: () => CircularProgressIndicator(),
///   error: (e, s) => Text('加载失败'),
/// );
/// ```
class UnifiedGroupInfo extends Equatable {
  const UnifiedGroupInfo({
    required this.roomBareJid,
    required this.name,
    this.subject,
    this.myRole = GroupRole.member,
    this.myNickname,
    this.isJoined = false,
    this.classId,
    this.communityId,
    this.communityName,
    this.memberVersion,
    this.conversationId,
    this.avatarUrl,
    this.memberCount,
    this.lastActiveAt,
  });

  /// 群 JID（主键）
  final String roomBareJid;

  /// 群名称
  ///
  /// 优先级：ApiGroups.title > Groups.name
  final String name;

  /// 群主题（仅 XMPP）
  ///
  /// 动态变更的群公告/主题
  final String? subject;

  /// 我在群中的角色
  ///
  /// 优先级：Groups.myRole (XMPP 实时更新)
  final GroupRole myRole;

  /// 我在群中的昵称（仅 XMPP）
  final String? myNickname;

  /// 是否已加入群（仅 XMPP）
  final bool isJoined;

  /// 班级 ID（仅业务数据）
  ///
  /// 用于识别班级群，调用班级相关 API
  final int? classId;

  /// 社区 ID（仅业务数据）
  ///
  /// API 返回 int 类型，0 或 null 表示非社区群
  final int? communityId;

  /// 社区名称（仅业务数据）
  final String? communityName;

  /// 成员版本号（仅业务数据）
  ///
  /// 用于增量同步群成员
  final int? memberVersion;

  /// 会话 ID（仅业务数据）
  ///
  /// 用于调用 v2 API
  final int? conversationId;

  /// 群头像 URL
  final String? avatarUrl;

  /// 成员数量
  final int? memberCount;

  /// 最后活跃时间
  final DateTime? lastActiveAt;

  @override
  List<Object?> get props => [
        roomBareJid,
        name,
        subject,
        myRole,
        myNickname,
        isJoined,
        classId,
        communityId,
        communityName,
        memberVersion,
        conversationId,
        avatarUrl,
        memberCount,
        lastActiveAt,
      ];

  /// 显示名称
  ///
  /// 优先使用主题（subject），其次使用名称（name）
  String get displayName =>
      (subject != null && subject!.isNotEmpty) ? subject! : name;

  /// 是否为班级群
  bool get isClassGroup => classId != null;

  /// 是否为社区群
  ///
  /// communityId 为 null 或 0 表示非社区群
  bool get isCommunityGroup => communityId != null && communityId != 0;

  /// 是否为群主
  bool get isOwner => myRole.isOwner;

  /// 是否为管理员（包括群主）
  bool get isAdmin => myRole.isAdmin;

  /// 是否可以发言
  bool get canSendMessage => isJoined && myRole.canSendMessage;

  /// 是否可以管理成员
  bool get canManageMembers => myRole.canInviteMember;

  /// 复制并修改部分字段
  UnifiedGroupInfo copyWith({
    String? roomBareJid,
    String? name,
    String? subject,
    GroupRole? myRole,
    String? myNickname,
    bool? isJoined,
    int? classId,
    int? communityId,
    String? communityName,
    int? memberVersion,
    int? conversationId,
    String? avatarUrl,
    int? memberCount,
    DateTime? lastActiveAt,
  }) {
    return UnifiedGroupInfo(
      roomBareJid: roomBareJid ?? this.roomBareJid,
      name: name ?? this.name,
      subject: subject ?? this.subject,
      myRole: myRole ?? this.myRole,
      myNickname: myNickname ?? this.myNickname,
      isJoined: isJoined ?? this.isJoined,
      classId: classId ?? this.classId,
      communityId: communityId ?? this.communityId,
      communityName: communityName ?? this.communityName,
      memberVersion: memberVersion ?? this.memberVersion,
      conversationId: conversationId ?? this.conversationId,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      memberCount: memberCount ?? this.memberCount,
      lastActiveAt: lastActiveAt ?? this.lastActiveAt,
    );
  }

  @override
  String toString() {
    return 'UnifiedGroupInfo(roomBareJid: $roomBareJid, name: $name, myRole: ${myRole.name})';
  }
}
