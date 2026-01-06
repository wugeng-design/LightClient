/// Processor Registry - 处理器注册表
///
/// @deprecated v20 架构重构后，此类不再需要。
/// 三个独立的 Receiver 各自持有对应的 Processor，无需统一注册表。
///
/// 新架构：
/// - MessageReceiver 直接使用 MessageProcessor
/// - PresenceReceiver 直接使用 PresenceProcessor
/// - IQReceiver 直接使用 IQProcessor
///
/// 此类保留用于向后兼容，将在未来版本中删除。
library;

import 'message_processor.dart';
import 'presence_processor.dart';
import 'iq_processor.dart';
import 'stanza_processor.dart';
import 'package:arise_edx/features/im_v2/data/stanzas/parsed_xmpp_stanza.dart';

/// Processor Registry
///
/// 根据 Stanza 类型路由到对应的 Processor
///
/// 使用示例：
/// ```dart
/// final registry = ProcessorRegistry(
///   messageProcessor: MessageProcessor(currentUserBareJid),
///   presenceProcessor: PresenceProcessor(),
///   iqProcessor: IQProcessor(),
/// );
///
/// final stanza = parser.parse(xmlElement);
/// final result = registry.process(stanza);
/// ```
class ProcessorRegistry {
  final MessageProcessor _messageProcessor;
  final PresenceProcessor _presenceProcessor;
  final IQProcessor _iqProcessor;

  ProcessorRegistry({
    required MessageProcessor messageProcessor,
    required PresenceProcessor presenceProcessor,
    required IQProcessor iqProcessor,
  })  : _messageProcessor = messageProcessor,
        _presenceProcessor = presenceProcessor,
        _iqProcessor = iqProcessor;

  /// 处理 Stanza
  ///
  /// 根据 Stanza 类型路由到对应的 Processor
  ///
  /// 支持的类型：
  /// - ParsedMessage → MessageProcessor
  /// - ParsedPresence → PresenceProcessor
  /// - ParsedIQ 及其子类 → IQProcessor
  ///
  /// 返回：
  /// - ProcessResult 包含事件和持久化操作
  /// - 未知类型返回空结果
  ProcessResult process(ParsedXmppStanza stanza) {
    // 根据类型路由
    if (stanza is ParsedMessage) {
      return _messageProcessor.process(stanza);
    } else if (stanza is ParsedPresence) {
      return _presenceProcessor.process(stanza);
    } else if (stanza is ParsedIQ) {
      // ParsedIQ 的所有子类（ParsedRosterIQ, ParsedDiscoInfoIQ等）
      // 都由 IQProcessor 处理
      return _iqProcessor.process(stanza);
    }

    // 未知类型，返回空结果（不应该发生，因为 ParsedXmppStanza 是 sealed）
    return const ProcessResult.empty();
  }

  /// 判断是否支持某个 Stanza 类型
  ///
  /// 用于测试和调试
  bool canProcess(ParsedXmppStanza stanza) {
    return stanza is ParsedMessage ||
        stanza is ParsedPresence ||
        stanza is ParsedIQ;
  }

  /// 获取 Stanza 类型的名称
  ///
  /// 用于日志和调试
  String getStanzaTypeName(ParsedXmppStanza stanza) {
    if (stanza is ParsedMessage) {
      return 'Message';
    } else if (stanza is ParsedPresence) {
      return 'Presence';
    } else if (stanza is ParsedIQ) {
      return 'IQ (${stanza.runtimeType})';
    }
    return 'Unknown';
  }
}
