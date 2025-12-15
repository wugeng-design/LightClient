/// Presence Stanza 解析器
///
/// 负责解析 whixp Presence 对象，包括各种 XEP 扩展
///
/// 使用 whixp 的 payload API 直接获取已解析的扩展对象，
/// 不再需要 toXML() 转换。
library;

import 'package:whixp/whixp.dart'
    show
        Presence,
        CapsStanza,
        VCardUpdateStanza,
        MucUserX;

import 'package:arise_edx/features/im_v2/core/im_logger.dart';
import 'package:arise_edx/features/im_v2/data/stanzas/parsed_xmpp_stanza.dart';
import 'stanza_parser.dart';

/// Presence Stanza 解析器
///
/// 支持的扩展:
/// - XEP-0115: Entity Capabilities
/// - XEP-0153: vCard-Based Avatars
/// - XEP-0045: Multi-User Chat
/// - XEP-0012: Last Activity
class PresenceParser extends StanzaParser<Presence, ParsedPresence> {
  @override
  ParsedPresence parse(Presence presence) {
    // 直接使用 whixp Presence 属性
    final from = presence.from?.toString();
    final to = presence.to?.toString();
    final type = presence.type;

    if (from == null || from.isEmpty) {
      throw FormatException('Required attribute "from" not found in presence');
    }

    // 基础属性直接从 Presence 对象获取
    final show = presence.show;
    final status = presence.status;
    final priority = presence.priority;

    // XEP-0115: Entity Capabilities (使用 whixp CapsStanza)
    String? capsHash;
    String? capsNode;
    String? capsVer;
    final caps = presence.get<CapsStanza>();
    if (caps != null) {
      capsHash = caps.hash;
      capsNode = caps.node;
      capsVer = caps.ver;
    }

    // XEP-0153: vCard-Based Avatars (使用 whixp VCardUpdateStanza)
    String? photoHash;
    final vcardUpdate = presence.get<VCardUpdateStanza>();
    if (vcardUpdate != null) {
      photoHash = vcardUpdate.photoHash;
    }

    // XEP-0045: Multi-User Chat (使用 whixp MucUserX)
    String? mucRole;
    String? mucAffiliation;
    List<int>? mucStatusCodes;
    String? mucJid;

    final mucUser = presence.get<MucUserX>();
    if (mucUser != null) {
      // 使用 MucUserX 的便捷属性
      mucRole = mucUser.role?.name;
      mucAffiliation = mucUser.affiliation?.name;
      mucJid = mucUser.realJid;

      // 状态码
      if (mucUser.statusCodes.isNotEmpty) {
        mucStatusCodes = mucUser.statusCodes;
      }

      // 🔍 调试：检查 MUC 解析结果
      imLog(
        '🔍 MUC Presence 解析: from=$from, '
        'role=$mucRole, affiliation=$mucAffiliation, '
        'realJid=$mucJid, statusCodes=$mucStatusCodes, '
        'itemsCount=${mucUser.items.length}',
        tag: 'PresenceParser',
      );
    } else if (from.contains('/') && from.contains('@conference')) {
      // 🔍 调试：可能是 MUC presence 但没有解析到 MucUserX
      imLogWarn(
        '⚠️ MUC-like presence 但 MucUserX 为 null: from=$from, '
        'payloads=${presence.payloads.map((p) => p.runtimeType).toList()}',
        tag: 'PresenceParser',
      );
    }

    // XEP-0012: Last Activity (使用 whixp LastActivityStanza)
    // 注意：Last Activity 通常用于 IQ 查询，在 Presence 中不常见
    int? lastActivitySeconds;
    // Presence.payloads 只包含 PresenceStanza 类型，而 LastActivityStanza 是 IQStanza
    // 所以这里不处理 LastActivity，如果需要可以通过其他方式获取

    // 错误处理 (使用 Presence.error)
    String? errorType;
    String? errorCondition;
    String? errorText;
    if (presence.error != null) {
      final error = presence.error!;
      errorType = error.type;
      errorCondition = error.reason; // ErrorStanza 使用 reason 存储条件
      errorText = error.text;
    }

    return ParsedPresence(
      from: from,
      to: to,
      type: type,
      show: show,
      status: status,
      priority: priority,
      capsHash: capsHash,
      capsNode: capsNode,
      capsVer: capsVer,
      photoHash: photoHash,
      mucRole: mucRole,
      mucAffiliation: mucAffiliation,
      mucStatusCodes: mucStatusCodes,
      mucJid: mucJid,
      lastActivitySeconds: lastActivitySeconds,
      errorType: errorType,
      errorCondition: errorCondition,
      errorText: errorText,
    );
  }
}
