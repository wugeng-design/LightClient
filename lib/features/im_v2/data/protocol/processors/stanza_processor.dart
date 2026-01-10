/// XMPP Stanza 处理器基类
///
/// 架构位置:
/// ```
/// ParsedXmppStanza (DTO)
///    ↓
/// Processor.process()  ← 本层（业务逻辑）
///    ↓
/// ProcessResult {
///   events: [IMEvent, ...]        // 通知 UI
///   actions: [PersistenceAction, ...]  // 保存数据库
/// }
/// ```
///
/// 职责:
/// - 实现业务逻辑规则
/// - 从 DTO 转换为 Domain Events 和 Actions
/// - 一个 Stanza 可能产生多个 Event 和 Action
///
/// 设计原则:
/// - **无状态**: Processor 不保存状态，所有状态在 Repository
/// - **纯函数**: 相同输入产生相同输出
/// - **单一职责**: 每个 Processor 处理一种 Stanza 类型
///
/// 使用场景:
/// ```dart
/// // 在 Pipeline 或 EventBus 中使用
/// final stanza = MessageParser().parse(xmlElement);
/// final result = MessageProcessor(currentUserBareJid).process(stanza);
///
/// // 发送事件到 UI
/// for (final event in result.events) {
///   eventBus.fire(event);
/// }
///
/// // 执行数据库操作
/// for (final action in result.actions) {
///   repository.execute(action);
/// }
/// ```
library;

import 'package:arise_edx/features/im_v2/data/protocol/stanzas/parsed_xmpp_stanza.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import 'package:arise_edx/features/im_v2/domain/actions/persistence_action.dart';

/// 处理结果
///
/// 包含从一个 Stanza 产生的所有事件和操作
class ProcessResult {
  /// 事件列表（通知 UI）
  final List<IMEvent> events;

  /// 持久化操作列表（保存数据库）
  final List<PersistenceAction> actions;

  const ProcessResult({
    required this.events,
    this.actions = const [],
  });

  /// 便捷构造函数：单个事件（可选操作）
  ProcessResult.single({
    required IMEvent event,
    PersistenceAction? action,
  })  : events = [event],
        actions = action != null ? [action] : const [];

  /// 便捷构造函数：单个事件 + 单个操作
  ProcessResult.singlePair({
    required IMEvent event,
    required PersistenceAction action,
  })  : events = [event],
        actions = [action];

  /// 便捷构造函数：单个事件 + 多个操作
  ProcessResult.singleEventMultiActions({
    required IMEvent event,
    required this.actions,
  })  : events = [event];

  /// 便捷构造函数：空结果（跳过处理）
  const ProcessResult.empty()
      : events = const [],
        actions = const [];

  /// 是否有结果
  bool get hasResults => events.isNotEmpty || actions.isNotEmpty;

  /// 是否为空
  bool get isEmpty => !hasResults;

  @override
  String toString() {
    return 'ProcessResult(events: ${events.length}, actions: ${actions.length})';
  }
}

/// Stanza 处理器抽象基类
///
/// 泛型 T 必须是 ParsedXmppStanza 的子类
abstract class StanzaProcessor<T extends ParsedXmppStanza> {
  /// 处理 Stanza
  ///
  /// 参数:
  /// - stanza: 解析后的 XMPP Stanza
  ///
  /// 返回:
  /// - ProcessResult 包含事件和持久化操作
  ///
  /// 实现建议:
  /// - 检查 Stanza 的各种字段和扩展
  /// - 根据业务规则生成对应的事件和操作
  /// - 一个 Stanza 可能产生多个事件（如：MessageReceived + ConversationUpdated）
  /// - 确保生成的实体有完整的必需字段
  ProcessResult process(T stanza);
}
