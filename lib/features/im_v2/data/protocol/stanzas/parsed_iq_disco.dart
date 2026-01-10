/// Service Discovery IQ (XEP-0030)
///
/// 服务发现相关的 IQ 类型
part of 'parsed_xmpp_stanza.dart';

// =============================================================================
// XEP-0030: Service Discovery
// =============================================================================

/// 服务发现 - 信息查询（Disco#info）
///
/// 用于查询实体的身份和支持的功能
class ParsedDiscoInfoIQ extends ParsedIQ {
  /// 实体身份列表（一个实体可以有多个身份）
  final List<DiscoIdentity> identities;

  /// 支持的功能列表（XEP 命名空间）
  final List<String> features;

  /// 查询的节点（可选）
  final String? node;

  const ParsedDiscoInfoIQ({
    required super.id,
    super.from,
    super.to,
    required super.type,
    required this.identities,
    required this.features,
    this.node,
  });

  /// 是否支持某个功能
  bool hasFeature(String feature) => features.contains(feature);

  @override
  String toString() =>
      'ParsedDiscoInfoIQ(identities: ${identities.length}, features: ${features.length})';
}

/// 服务发现身份
class DiscoIdentity {
  /// 类别（如：'client', 'server', 'conference'）
  final String category;

  /// 类型（如：'pc', 'phone', 'text'）
  final String type;

  /// 名称（如：'Exodus 0.9.1'）
  final String? name;

  const DiscoIdentity({
    required this.category,
    required this.type,
    this.name,
  });

  @override
  String toString() =>
      'DiscoIdentity(category: $category, type: $type, name: $name)';
}

/// 服务发现 - 项目查询（Disco#items）
///
/// 用于查询实体提供的服务/房间列表
class ParsedDiscoItemsIQ extends ParsedIQ {
  /// 项目列表
  final List<DiscoItem> items;

  /// 查询的节点（可选）
  final String? node;

  const ParsedDiscoItemsIQ({
    required super.id,
    super.from,
    super.to,
    required super.type,
    required this.items,
    this.node,
  });

  @override
  String toString() => 'ParsedDiscoItemsIQ(items: ${items.length})';
}

/// 服务发现项目
class DiscoItem {
  /// 项目 JID（XMPP 协议层，可能是 bare 或 full）
  final String xmppJid;

  /// 项目名称
  final String? name;

  /// 项目节点
  final String? node;

  const DiscoItem({
    required this.xmppJid,
    this.name,
    this.node,
  });

  @override
  String toString() => 'DiscoItem(xmppJid: $xmppJid, name: $name)';
}
