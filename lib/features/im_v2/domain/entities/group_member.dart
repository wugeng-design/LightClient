/// 群组成员实体
///
/// Phase 13: 群聊功能
///
/// 字段说明:
/// - roomBareJid: 所属群组 bareJid
/// - memberXmppJid: 成员 XMPP JID（正常群为 bareJid，半匿名群为 occupant fullJid）
/// - nickname: 成员在群组中的昵称
/// - role: 成员角色
/// - isOnline: 是否在线
/// - joinedAt: 加入时间
/// - avatar: 头像 URL（可从联系人信息获取）
import 'package:equatable/equatable.dart';

import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import 'group.dart';

/// 群组成员实体
class ImGroupMember extends Equatable {
  const ImGroupMember({
    required this.roomBareJid,
    required this.memberXmppJid,
    required this.nickname,
    this.uid,
    this.role = GroupRole.member,
    this.isOnline = false,
    this.isAnonymous = false,
    this.joinedAt,
    this.leftAt,
    this.avatar,
  });

  /// 所属群组 bareJid
  final String roomBareJid;

  /// 成员 XMPP JID
  ///
  /// 类型说明：
  /// - 正常群：bareJid（格式：user@example.com）
  /// - 半匿名群：occupant fullJid（格式：room@conference/nickname），此时 [isAnonymous] 为 true
  final String memberXmppJid;

  /// 业务系统用户 ID（可选）
  ///
  /// 数据来源判断：
  /// - uid != null：来自业务 API，可关联业务系统用户
  /// - uid == null && isAnonymous == true：来自 XMPP（匿名群成员）
  /// - uid == null && isAnonymous == false：XMPP 成员，业务 API 未返回
  final int? uid;

  /// 成员在群组中的昵称
  final String nickname;

  /// 成员角色
  final GroupRole role;

  /// 是否在线
  final bool isOnline;

  /// 是否为匿名成员（半匿名群中无法获取真实 JID 的成员）
  ///
  /// 半匿名群（semi-anonymous）中，只有 moderator 可以看到成员的真实 JID，
  /// 普通成员只能看到 occupant JID（room@conference/nickname）。
  final bool isAnonymous;

  /// 加入时间
  final DateTime? joinedAt;

  /// 离开时间（可选）
  ///
  /// 用于软删除机制：
  /// - leftAt != null：成员已离开群组，但保留历史记录
  /// - leftAt == null：成员仍在群组中
  ///
  /// 用途：防止 XMPP 同步时恢复已离开成员，同时保留历史消息的发送者信息
  final DateTime? leftAt;

  /// 头像 URL（可选，从联系人信息获取）
  final String? avatar;

  @override
  List<Object?> get props => [
        roomBareJid,
        memberXmppJid,
        nickname,
        uid,
        role,
        isOnline,
        isAnonymous,
        joinedAt,
        leftAt,
        avatar,
      ];

  /// 复制并修改部分字段
  ImGroupMember copyWith({
    String? roomBareJid,
    String? memberXmppJid,
    String? nickname,
    int? uid,
    GroupRole? role,
    bool? isOnline,
    bool? isAnonymous,
    DateTime? joinedAt,
    DateTime? leftAt,
    String? avatar,
  }) {
    return ImGroupMember(
      roomBareJid: roomBareJid ?? this.roomBareJid,
      memberXmppJid: memberXmppJid ?? this.memberXmppJid,
      nickname: nickname ?? this.nickname,
      uid: uid ?? this.uid,
      role: role ?? this.role,
      isOnline: isOnline ?? this.isOnline,
      isAnonymous: isAnonymous ?? this.isAnonymous,
      joinedAt: joinedAt ?? this.joinedAt,
      leftAt: leftAt ?? this.leftAt,
      avatar: avatar ?? this.avatar,
    );
  }

  /// 从成员 XMPP JID 中提取用户 ID（技术标识符）
  ///
  /// 例如：123@example.com → 123
  ///
  /// ⚠️ 注意：
  /// - 此字段仅用于技术标识和协议匹配，不应用于 UI 显示！
  /// - 半匿名群时返回的是昵称，不是真实用户 ID
  /// - UI 显示请使用 [displayName]
  String get userId => JidHelper.getJidLocalpart(memberXmppJid) ?? memberXmppJid;

  /// 显示名称（使用昵称）
  String get displayName => nickname;

  /// 是否为群主
  bool get isOwner => role.isOwner;

  /// 是否为管理员（包括群主）
  bool get isAdmin => role.isAdmin;

  /// 是否可以发言
  bool get canSendMessage => role.canSendMessage;

  /// 是否可以被踢出（非群主可被管理员踢出）
  bool get canBeRemoved => !role.isOwner;
}
