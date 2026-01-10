/// XMPP 协议处理层
///
/// 负责 XMPP 消息的解析、处理和序列化
library;

// Stanzas - 解析后的类型
// 注意: parsed_message.dart, parsed_presence.dart, parsed_iq_*.dart 是 part 文件
// 它们通过 parsed_xmpp_stanza.dart 统一导出
export 'stanzas/parsed_xmpp_stanza.dart';

// Parsers - XML → Stanza
export 'parsers/stanza_parser.dart';
export 'parsers/message_parser.dart';
export 'parsers/presence_parser.dart';
export 'parsers/iq_parser.dart';

// Processors - Stanza → 业务处理
export 'processors/stanza_processor.dart';
export 'processors/message_processor.dart';
export 'processors/presence_processor.dart';
export 'processors/iq_processor.dart';

// Receivers - 接收入口
export 'receivers/message_receiver.dart';
export 'receivers/presence_receiver.dart';
export 'receivers/iq_receiver.dart';

// Serializers - 出站序列化
export 'serializers/message_serializer.dart';
