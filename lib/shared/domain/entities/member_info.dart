import 'package:equatable/equatable.dart';

/// Simplified member info (can be teacher, student, class monitor, etc.)
/// 对应 API 文档中的 UserBrief 对象
class MemberInfo extends Equatable {
  const MemberInfo({
    required this.id,
    this.bareJid,
    required this.nickname,
    required this.avatar,
    this.gender,
    this.isSystemAccount = false,
  });

  final int id; // 系统账号为 0
  final String? bareJid; // 用户的 XMPP bareJid
  final String nickname;
  final String avatar;
  final int? gender; // 0: 未知, 1: 男, 2: 女
  final bool isSystemAccount; // 是否是系统账号

  @override
  List<Object?> get props =>
      [id, bareJid, nickname, avatar, gender, isSystemAccount];
}
