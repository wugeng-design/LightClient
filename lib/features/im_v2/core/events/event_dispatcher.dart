/// 事件分发器
///
/// 职责：
/// - 根据事件类型选择正确的投递方式
/// - 瞬态事件 → TransientStateManager (ValueNotifier)
/// - 控制信号 → EventBus 广播
/// - 持久化相关 → 跳过（UI 监听 DB Stream）
///
/// 设计决策：
/// - 替代 EventBus.emitAll() 的直接调用
/// - 实现事件类型到投递方式的映射
/// - 避免不必要的广播，精准投递
///
/// 架构位置：
/// ```
/// ReceiveCoordinator
///        ↓
/// ProcessResult(events, actions)
///        ↓
///   EventDispatcher.dispatchAll()
///        ↓
///   ┌────────────────┬─────────────────┐
///   ↓                ↓                 ↓
/// TransientState   EventBus        (skip)
/// (ChatState)    (Connection)    (Message)
/// (Presence)     (SystemError)
/// ```
library;

import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import 'package:arise_edx/features/im_v2/core/state/transient_state_manager.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';

import '../logging/im_logger.dart';

/// 事件分发器
///
/// 根据事件类型分发到不同目标
class EventDispatcher {
  final TransientStateManager _transientState;
  final EventBus _eventBus;

  EventDispatcher({
    required TransientStateManager transientState,
    required EventBus eventBus,
  })  : _transientState = transientState,
        _eventBus = eventBus;

  /// 分发单个事件
  void dispatch(IMEvent event) {
    switch (event) {
      // ─────────────────────────────────────────────────────
      // 瞬态事件 → TransientStateManager (ValueNotifier)
      // ─────────────────────────────────────────────────────
      case ChatStateChanged(:final conversationBareJid, :final state):
        _transientState.updateChatState(conversationBareJid, state);

      case PresenceChanged(:final presence):
        // presence.from 可能是 fullJid，转换为 bareJid
        final bareJid = JidHelper.toBareJid(presence.from);
        _transientState.updatePresence(bareJid, presence);

      // ─────────────────────────────────────────────────────
      // 控制信号 → EventBus 广播
      // ─────────────────────────────────────────────────────
      case ConnectionStateChanged():
      case SystemError():
        _eventBus.emit(event);

      // ─────────────────────────────────────────────────────
      // 群组相关事件 → EventBus（MucManager 等订阅）
      // ─────────────────────────────────────────────────────
      case GroupEventReceived():
      case GroupInvitationReceived():
        _eventBus.emit(event);

      // ─────────────────────────────────────────────────────
      // 需要发送回执 → EventBus（ReceiptHandler 订阅）
      // ─────────────────────────────────────────────────────
      case ReceiptRequested():
        _eventBus.emit(event);

      // ─────────────────────────────────────────────────────
      // 持久化相关事件 → 不处理（UI 监听 DB Stream）
      // ─────────────────────────────────────────────────────
      case MessageReceived():
      case MessageStatusUpdated():
      case ConversationUpdated():
      case ChatMarkerReceived():
      case MessageRetracted():
      case MessageEdited():
        // No-op: UI watches database streams
        // 这些事件已经通过 PersistenceAction 入库
        // UI 通过 Drift watch() 获取更新
        break;

      // ─────────────────────────────────────────────────────
      // 处理错误事件 → EventBus（可能需要显示 toast）
      // ─────────────────────────────────────────────────────
      case MessageProcessingError():
        _eventBus.emit(event);

      // ─────────────────────────────────────────────────────
      // 其他事件 → 默认广播（保持兼容性）
      // 包括：RosterUpdated, BookmarksUpdated, MamPageCompleted,
      //       MamQueryError, MamMetadataReceived 等
      // ─────────────────────────────────────────────────────
      default:
        // 使用 debug 级别，避免日志冗余
        imLog('→ 广播: ${event.runtimeType}', tag: 'EventDispatcher');
        _eventBus.emit(event);
    }
  }

  /// 批量分发事件
  void dispatchAll(List<IMEvent> events) {
    for (final event in events) {
      dispatch(event);
    }
  }

  /// 调试：获取分发统计
  Map<String, int> get stats => {
        'transientChatStates': _transientState.debugInfo['chatStatesCount'] as int,
        'transientPresences': _transientState.debugInfo['presencesCount'] as int,
        'eventBusSubscriptions': _eventBus.subscriptionCount,
      };
}
