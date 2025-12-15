/// 群聊邀请实体 - Phase 21
///
/// 收到群聊邀请时的信息包装
import 'package:equatable/equatable.dart';

import 'package:arise_edx/features/im_v2/core/jid_helper.dart';

/// 群聊邀请实体
class GroupInvitation extends Equatable {
  const GroupInvitation({
    required this.roomBareJid,
    required this.inviterBareJid,
    this.roomName,
    this.inviterName,
    this.reason,
    this.password,
    this.receivedAt,
  });

  /// 群聊房间 bareJid (格式: room@conference.server)
  final String roomBareJid;

  /// 邀请者 bareJid
  final String inviterBareJid;

  /// 群组名称（如果已知）
  final String? roomName;

  /// 邀请者名称（如果已知）
  final String? inviterName;

  /// 邀请原因/消息
  final String? reason;

  /// 房间密码（如果有）
  final String? password;

  /// 收到邀请的时间
  final DateTime? receivedAt;

  /// 获取显示的群组名称
  String get displayRoomName =>
      roomName ?? JidHelper.getJidLocalpart(roomBareJid) ?? roomBareJid;

  /// 获取显示的邀请者名称
  String get displayInviterName =>
      inviterName ?? JidHelper.getJidLocalpart(inviterBareJid) ?? inviterBareJid;

  @override
  List<Object?> get props => [roomBareJid];

  GroupInvitation copyWith({
    String? roomBareJid,
    String? inviterBareJid,
    String? roomName,
    String? inviterName,
    String? reason,
    String? password,
    DateTime? receivedAt,
  }) {
    return GroupInvitation(
      roomBareJid: roomBareJid ?? this.roomBareJid,
      inviterBareJid: inviterBareJid ?? this.inviterBareJid,
      roomName: roomName ?? this.roomName,
      inviterName: inviterName ?? this.inviterName,
      reason: reason ?? this.reason,
      password: password ?? this.password,
      receivedAt: receivedAt ?? this.receivedAt,
    );
  }
}
