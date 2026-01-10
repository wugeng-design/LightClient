/// Roster IQ (RFC 6121)
///
/// 好友列表管理相关的 IQ 类型
part of 'parsed_xmpp_stanza.dart';

// =============================================================================
// Roster Management (RFC 6121)
// =============================================================================

/// Roster 查询/更新（好友列表）
///
/// 使用场景:
/// - 获取好友列表 (type='get')
/// - 添加好友 (type='set')
/// - 删除好友 (type='set', subscription='remove')
/// - 好友推送 (type='set', 服务器主动推送)
class ParsedRosterIQ extends ParsedIQ {
  /// Roster 项列表
  final List<ParsedRosterItem> items;

  /// Roster 版本（XEP-0237: Roster Versioning）
  final String? ver;

  const ParsedRosterIQ({
    required super.id,
    super.from,
    super.to,
    required super.type,
    required this.items,
    this.ver,
  });

  /// 是否是好友列表推送
  bool get isPush => type == 'set';

  @override
  String toString() => 'ParsedRosterIQ(items: ${items.length}, ver: $ver)';
}

/// Roster 项（好友信息）
class ParsedRosterItem {
  /// 好友 JID（XMPP 协议层，通常是 bareJid）
  final String xmppJid;

  /// 好友备注名
  final String? name;

  /// 订阅状态
  /// - 'none': 无订阅关系
  /// - 'to': 我订阅了对方（能看到对方状态）
  /// - 'from': 对方订阅了我（对方能看到我的状态）
  /// - 'both': 双向订阅（互为好友）
  /// - 'remove': 删除好友
  final String subscription;

  /// 分组列表（如：['Friends', 'Colleagues']）
  final List<String> groups;

  /// 待处理的订阅请求（'subscribe', 'unsubscribe'）
  final String? ask;

  const ParsedRosterItem({
    required this.xmppJid,
    this.name,
    required this.subscription,
    this.groups = const [],
    this.ask,
  });

  /// 是否要删除
  bool get isRemove => subscription == 'remove';

  /// 是否有待处理的订阅请求
  bool get hasPendingSubscription => ask == 'subscribe';

  @override
  String toString() =>
      'ParsedRosterItem(xmppJid: $xmppJid, name: $name, subscription: $subscription)';
}
