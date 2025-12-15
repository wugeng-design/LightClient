part of 'im_event.dart';

// =============================================================================
// 服务发现事件
// =============================================================================
//
// 使用场景:
// - CapabilitiesDiscovered: 发现对方支持的功能（回执、编辑、加密等）
// - ServiceDiscovered: 发现服务器提供的服务（会议室、文件存储等）
// - ExternalServiceDiscovered: STUN/TURN服务器（音视频通话需要）
//
// 能力发现用途:
// - 检查对方是否支持消息回执 → hasFeature('urn:xmpp:receipts')
// - 检查是否支持消息编辑 → hasFeature('urn:xmpp:message-correct:0')
// - 检查是否支持端对端加密 → hasFeature('eu.siacs.conversations.axolotl')
//
// 典型流程:
// 1. 连接服务器 → ServiceDiscovered(server features)
// 2. 发现MUC服务 → ServiceDiscovered(conference.example.com)
// 3. 开始聊天 → CapabilitiesDiscovered(peer features)
// 4. 发起视频通话 → ExternalServiceDiscovered(TURN server)
// =============================================================================

/// Entity capabilities discovered (XEP-0115)
class CapabilitiesDiscovered extends IMEvent {
  final String userBareJid;
  final Set<String> features; // Supported features (e.g., 'urn:xmpp:receipts')
  final String? node; // Capability node
  final String? verificationString;
  final DateTime _timestamp;

  CapabilitiesDiscovered(
    this.userBareJid,
    this.features, {
    this.node,
    this.verificationString,
  }) : _timestamp = DateTime.now();

  bool hasFeature(String feature) => features.contains(feature);

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() =>
      'CapabilitiesDiscovered(userBareJid: $userBareJid, features: ${features.length})';
}

/// Service discovery result (XEP-0030)
class ServiceDiscovered extends IMEvent {
  final String userBareJid;
  final List<ServiceIdentity> identities;
  final Set<String> features;
  final List<ServiceItem> items;
  final DateTime _timestamp;

  ServiceDiscovered(
    this.userBareJid, {
    this.identities = const [],
    this.features = const {},
    this.items = const [],
  }) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() =>
      'ServiceDiscovered(userBareJid: $userBareJid, identities: ${identities.length}, features: ${features.length})';
}

/// Service identity (XEP-0030)
class ServiceIdentity {
  final String category; // e.g., 'conference', 'client'
  final String type; // e.g., 'text', 'pc'
  final String? name;

  const ServiceIdentity(this.category, this.type, {this.name});
}

/// Service item (XEP-0030)
class ServiceItem {
  final String userBareJid;
  final String? name;
  final String? node;

  const ServiceItem(this.userBareJid, {this.name, this.node});
}

/// External service discovered (XEP-0215 STUN/TURN)
class ExternalServiceDiscovered extends IMEvent {
  final String serviceType; // 'stun', 'turn'
  final String host;
  final int port;
  final String? username;
  final String? password;
  final int? ttl; // Time to live in seconds
  final DateTime _timestamp;

  ExternalServiceDiscovered(
    this.serviceType,
    this.host,
    this.port, {
    this.username,
    this.password,
    this.ttl,
  }) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() =>
      'ExternalServiceDiscovered(type: $serviceType, host: $host:$port)';
}
