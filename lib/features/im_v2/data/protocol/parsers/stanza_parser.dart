/// XMPP Stanza 解析器基类
///
/// 架构位置:
/// ```
/// whixp Stanza (Message/Presence/IQ)
///    ↓
/// StanzaParser.parse()  ← 本层
///    ↓
/// ParsedXmppStanza (Domain)
/// ```
///
/// 职责:
/// - 从 whixp Stanza 对象提取数据
/// - 使用 whixp 对象的直接属性 (from, to, body, etc.)
/// - 处理 XEP 扩展 (通过 toXML() 获取 XmlElement)
/// - 生成类型安全的 ParsedXmppStanza
///
/// 使用场景:
/// ```dart
/// // 在 ReceiveCoordinator 中使用
/// final message = ... // whixp Message 对象
/// final parsed = MessageParser().parse(message);
///
/// // 根据类型处理
/// switch (parsed) {
///   case ParsedMessage(:final body):
///     // 处理消息
///   case ParsedPresence(:final show):
///     // 处理在线状态
///   // ...
/// }
/// ```
library;

import 'package:arise_edx/features/im_v2/data/protocol/stanzas/parsed_xmpp_stanza.dart';

/// Stanza 解析器抽象基类
///
/// 泛型:
/// - S: 输入的 whixp Stanza 类型 (Message, Presence, IQ)
/// - T: 输出的 ParsedXmppStanza 类型
abstract class StanzaParser<S, T extends ParsedXmppStanza> {
  /// 解析 whixp Stanza 为 ParsedXmppStanza
  ///
  /// 参数:
  /// - stanza: whixp 的 Stanza 对象 (Message, Presence, IQ)
  ///
  /// 返回:
  /// - 解析后的 ParsedXmppStanza 对象
  ///
  /// 异常:
  /// - FormatException: 当数据格式不正确时
  T parse(S stanza);
}

/// XMPP 命名空间常量
class XmppNamespaces {
  XmppNamespaces._();

  // 核心命名空间
  static const String client = 'jabber:client';
  static const String server = 'jabber:server';

  // XEP-0203: Delayed Delivery
  static const String delay = 'urn:xmpp:delay';

  // XEP-0085: Chat State Notifications
  static const String chatStates = 'http://jabber.org/protocol/chatstates';

  // XEP-0184: Message Delivery Receipts
  static const String receipts = 'urn:xmpp:receipts';

  // XEP-0308: Last Message Correction
  static const String corrections = 'urn:xmpp:message-correct:0';

  // XEP-0461: Message Replies
  static const String replies = 'urn:xmpp:reply:0';

  // XEP-0333: Chat Markers
  static const String markers = 'urn:xmpp:chat-markers:0';

  // XEP-0425: Message Moderation
  static const String moderation = 'urn:xmpp:message-moderate:0';

  // XEP-0363: HTTP File Upload
  static const String httpUpload = 'urn:xmpp:http:upload:0';

  // XEP-0334: Message Processing Hints
  static const String hints = 'urn:xmpp:hints';

  // XEP-0115: Entity Capabilities
  static const String caps = 'http://jabber.org/protocol/caps';

  // XEP-0153: vCard-Based Avatars
  static const String vcardUpdate = 'vcard-temp:x:update';

  // XEP-0045: Multi-User Chat
  static const String muc = 'http://jabber.org/protocol/muc';
  static const String mucUser = 'http://jabber.org/protocol/muc#user';
  static const String mucAdmin = 'http://jabber.org/protocol/muc#admin';
  static const String mucOwner = 'http://jabber.org/protocol/muc#owner';

  // XEP-0249: Direct MUC Invitations
  static const String mucDirectInvite = 'jabber:x:conference';

  // Roster
  static const String roster = 'jabber:iq:roster';

  // XEP-0030: Service Discovery
  static const String discoInfo = 'http://jabber.org/protocol/disco#info';
  static const String discoItems = 'http://jabber.org/protocol/disco#items';

  // XEP-0054: vcard-temp
  static const String vcard = 'vcard-temp';

  // XEP-0313: Message Archive Management
  static const String mam = 'urn:xmpp:mam:2';

  // XEP-0048: Bookmarks
  static const String bookmarks = 'storage:bookmarks';

  // XEP-0049: Private XML Storage
  static const String privateXml = 'jabber:iq:private';

  // XEP-0092: Software Version
  static const String version = 'jabber:iq:version';

  // XEP-0012: Last Activity
  static const String lastActivity = 'jabber:iq:last';

  // XEP-0199: XMPP Ping
  static const String ping = 'urn:xmpp:ping';

  // Error
  static const String stanzaError = 'urn:ietf:params:xml:ns:xmpp-stanzas';

  // ===========================================================================
  // 以下扩展尚未支持，会进入 Message.extensions 但不会被处理
  // ===========================================================================
  //
  // XEP-0444: Message Reactions (消息表情回复)
  // - 命名空间: urn:xmpp:reactions:0
  // - 用途: 对消息添加 emoji 反应（👍❤️😂）
  // - 场景: 长按消息选择表情回复
  //
  // XEP-0421: Occupant Id (匿名群成员 ID)
  // - 命名空间: urn:xmpp:occupant-id:0
  // - 用途: 在匿名群中为成员分配稳定唯一 ID
  // - 场景: 识别匿名群中"同一个人"的多条消息（但无法获取真实 bareJid）
  //
  // XEP-0380: Explicit Message Encryption (加密消息提示)
  // - 命名空间: urn:xmpp:eme:0
  // - 用途: 告诉旧客户端消息已加密
  // - 场景: 端到端加密（E2EE）消息
  //
  // XEP-0367: Message Attaching (消息附加)
  // - 命名空间: urn:xmpp:message-attaching:1
  // - 用途: 将一条消息附加到另一条消息
  // - 场景: 补充说明、添加附件到已发消息
  //
  // XEP-0066: Out of Band Data (旧版文件链接)
  // - 命名空间: jabber:x:oob (旧版，新版 urn:xmpp:oob:0 已由 whixp 支持)
  // - 用途: 在消息中嵌入文件下载链接
  // - 场景: 兼容老服务器的文件消息
  //
}
