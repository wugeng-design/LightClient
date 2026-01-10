/// 解析后的 XMPP Stanza（节）
///
/// 这是从 XML 到业务逻辑的中间层，作为数据传输对象（DTO）。
///
/// 架构位置:
/// ```
/// XML Stanza
///    ↓ (StanzaParser 解析)
/// ParsedXmppStanza  ← 本层
///    ↓ (Processor 处理)
/// (IMEvent, PersistenceAction)
/// ```
///
/// 设计目标:
/// - **解耦**: XML 解析和业务逻辑分离
/// - **类型安全**: 松散的 XML 转换为强类型对象
/// - **扩展性**: 支持多种 XEP 协议扩展
/// - **一对多**: 一个 Stanza 可能产生多个 Event
///
/// 使用场景:
/// ```dart
/// // Parser 生成 (Data 层)
/// ParsedXmppStanza stanza = MessageParser().parse(xmlElement);
///
/// // Processor 消费 (Domain 层)
/// (IMEvent, PersistenceAction?) result = switch (stanza) {
///   ParsedMessage(:final body) => processMessage(stanza),
///   ParsedPresence(:final show) => processPresence(stanza),
///   ParsedRosterIQ(:final items) => processRoster(stanza),
///   // ... 穷尽匹配
/// };
/// ```
library;

import 'package:arise_edx/features/im_v2/domain/entities/chat_state.dart';

// 分文件定义（避免单文件过大）
part 'parsed_message.dart';
part 'parsed_presence.dart';

// IQ 按 XEP 协议拆分
part 'parsed_iq_base.dart'; // 基类 + Generic + Error
part 'parsed_iq_roster.dart'; // RFC 6121: Roster
part 'parsed_iq_disco.dart'; // XEP-0030: Service Discovery
part 'parsed_iq_vcard.dart'; // XEP-0054: vCard
part 'parsed_iq_mam.dart'; // XEP-0313: MAM
part 'parsed_iq_misc.dart'; // XEP-0092/0012/0199/0048/0363
part 'parsed_iq_muc_admin.dart'; // XEP-0045: MUC Admin Query

/// 解析后的 XMPP Stanza 基类
///
/// Sealed class 支持穷尽匹配，确保所有 Stanza 类型都被处理
sealed class ParsedXmppStanza {
  const ParsedXmppStanza();
}
