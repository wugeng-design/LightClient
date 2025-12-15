part of 'parsed_xmpp_stanza.dart';

/// MUC Admin Query IQ 解析结果
///
/// 用于解析 affiliations 查询响应

/// MUC Admin Query 中的成员项
class MucAdminItem {
  const MucAdminItem({
    this.xmppJid,
    this.nick,
    this.affiliation,
    this.role,
  });

  /// 成员 JID（XMPP 协议层，通常是 bareJid）
  final String? xmppJid;

  /// 成员昵称
  final String? nick;

  /// 成员 affiliation: owner, admin, member, outcast, none
  final String? affiliation;

  /// 成员 role: moderator, participant, visitor, none
  final String? role;

  @override
  String toString() =>
      'MucAdminItem(xmppJid: $xmppJid, nick: $nick, affiliation: $affiliation, role: $role)';
}

/// MUC Admin Query IQ 解析结果
///
/// 用于 affiliations 列表查询响应
class ParsedMucAdminIQ extends ParsedIQ {
  const ParsedMucAdminIQ({
    required super.id,
    required super.from,
    required super.to,
    required super.type,
    required this.items,
  });

  /// 成员列表
  final List<MucAdminItem> items;

  @override
  String toString() =>
      'ParsedMucAdminIQ(id: $id, from: $from, items: ${items.length})';
}
