/// 瞬态状态管理器
///
/// 职责：
/// - 管理不需要持久化的实时状态
/// - ChatState（正在输入...）
/// - Presence（在线状态）
///
/// 设计决策：
/// - 使用 ValueNotifier Map，按 key 分区
/// - 只有对应 key 的 UI 会重建，其他不受影响
/// - 晚订阅者能获取当前值（与 EventBus Stream 不同）
///
/// 使用示例：
/// ```dart
/// // 获取输入状态（UI 订阅）
/// ValueListenableBuilder<ChatState>(
///   valueListenable: manager.chatStateOf('user@server'),
///   builder: (context, state, _) => Text(state.name),
/// )
///
/// // 更新输入状态（Processor 调用）
/// manager.updateChatState('user@server', ChatState.composing);
/// ```
library;

import 'package:flutter/foundation.dart';

import 'package:arise_edx/features/im_v2/domain/entities/chat_state.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_presence.dart';
import '../logging/im_logger.dart';

/// 瞬态状态管理器
///
/// 管理 ChatState 和 Presence 的 ValueNotifier Map
class TransientStateManager {
  /// LRU 容量限制：避免内存无限增长
  static const int maxPresences = 1000;
  static const int maxChatStates = 500;

  /// ChatState by conversationBareJid
  final Map<String, ValueNotifier<ChatState>> _chatStates = {};

  /// Presence by userBareJid
  final Map<String, ValueNotifier<ImPresence>> _presences = {};

  /// ChatState 访问顺序（LRU）
  final List<String> _chatStateOrder = [];

  /// Presence 访问顺序（LRU）
  final List<String> _presenceOrder = [];

  // ─────────────────────────────────────────────────────────
  // ChatState
  // ─────────────────────────────────────────────────────────

  /// 获取会话的输入状态
  ///
  /// UI 使用 ValueListenableBuilder 订阅：
  /// ```dart
  /// ValueListenableBuilder<ChatState>(
  ///   valueListenable: manager.chatStateOf(conversationId),
  ///   builder: (context, state, _) {
  ///     if (state == ChatState.composing) {
  ///       return Text('对方正在输入...');
  ///     }
  ///     return SizedBox.shrink();
  ///   },
  /// )
  /// ```
  ValueNotifier<ChatState> chatStateOf(String conversationBareJid) {
    var notifier = _chatStates[conversationBareJid];
    if (notifier == null) {
      notifier = ValueNotifier(ChatState.gone);
      _chatStates[conversationBareJid] = notifier;
      _touchChatState(conversationBareJid);
    }
    return notifier;
  }

  /// 更新输入状态
  ///
  /// 由 EventDispatcher 调用
  void updateChatState(String conversationBareJid, ChatState state) {
    final notifier = chatStateOf(conversationBareJid);
    if (notifier.value != state) {
      notifier.value = state;
      _touchChatState(conversationBareJid);
    }
  }

  /// 更新 LRU 顺序并检查容量
  void _touchChatState(String key) {
    _chatStateOrder.remove(key);
    _chatStateOrder.add(key);

    // 超过容量，移除最旧的
    while (_chatStateOrder.length > maxChatStates) {
      final oldest = _chatStateOrder.removeAt(0);
      _chatStates.remove(oldest)?.dispose();
    }
  }

  // ─────────────────────────────────────────────────────────
  // Presence
  // ─────────────────────────────────────────────────────────

  /// 获取用户在线状态
  ///
  /// UI 使用 ValueListenableBuilder 订阅：
  /// ```dart
  /// ValueListenableBuilder<ImPresence>(
  ///   valueListenable: manager.presenceOf(userBareJid),
  ///   builder: (context, presence, _) {
  ///     return Icon(
  ///       Icons.circle,
  ///       size: 8,
  ///       color: presence.isOnline ? Colors.green : Colors.grey,
  ///     );
  ///   },
  /// )
  /// ```
  ValueNotifier<ImPresence> presenceOf(String userBareJid) {
    var notifier = _presences[userBareJid];
    if (notifier == null) {
      // 默认离线状态：type='unavailable'
      notifier = ValueNotifier(ImPresence(from: userBareJid, type: 'unavailable'));
      _presences[userBareJid] = notifier;
      _touchPresence(userBareJid);
    }
    return notifier;
  }

  /// 更新在线状态
  ///
  /// 由 EventDispatcher 调用
  void updatePresence(String userBareJid, ImPresence presence) {
    final notifier = presenceOf(userBareJid);
    if (notifier.value != presence) {
      notifier.value = presence;
      _touchPresence(userBareJid);
    }
  }

  /// 更新 LRU 顺序并检查容量
  void _touchPresence(String key) {
    _presenceOrder.remove(key);
    _presenceOrder.add(key);

    // 超过容量，移除最旧的
    while (_presenceOrder.length > maxPresences) {
      final oldest = _presenceOrder.removeAt(0);
      _presences.remove(oldest)?.dispose();
    }
  }

  // ─────────────────────────────────────────────────────────
  // 便捷方法
  // ─────────────────────────────────────────────────────────

  /// 用户是否正在输入
  bool isTyping(String conversationBareJid) {
    final notifier = _chatStates[conversationBareJid];
    return notifier?.value == ChatState.composing;
  }

  /// 用户是否在线
  bool isOnline(String userBareJid) {
    final notifier = _presences[userBareJid];
    return notifier?.value.isOnline ?? false;
  }

  /// 获取当前 ChatState 值（不创建 notifier）
  ChatState? getChatState(String conversationBareJid) {
    return _chatStates[conversationBareJid]?.value;
  }

  /// 获取当前 Presence 值（不创建 notifier）
  ImPresence? getPresence(String userBareJid) {
    return _presences[userBareJid]?.value;
  }

  // ─────────────────────────────────────────────────────────
  // Cleanup
  // ─────────────────────────────────────────────────────────

  /// 清理指定会话的状态
  void clearConversation(String conversationBareJid) {
    _chatStates.remove(conversationBareJid)?.dispose();
    _chatStateOrder.remove(conversationBareJid);
  }

  /// 清理指定用户的状态
  void clearUser(String userBareJid) {
    _presences.remove(userBareJid)?.dispose();
    _presenceOrder.remove(userBareJid);
  }

  /// 清理所有状态（登出时）
  void clearAll() {
    imLog('清理所有瞬态状态: ${_chatStates.length} chatStates, ${_presences.length} presences',
        tag: 'TransientState');

    for (final notifier in _chatStates.values) {
      notifier.dispose();
    }
    for (final notifier in _presences.values) {
      notifier.dispose();
    }

    _chatStates.clear();
    _presences.clear();
    _chatStateOrder.clear();
    _presenceOrder.clear();
  }

  // ─────────────────────────────────────────────────────────
  // Debug
  // ─────────────────────────────────────────────────────────

  /// 调试信息
  Map<String, dynamic> get debugInfo => {
        'chatStatesCount': _chatStates.length,
        'presencesCount': _presences.length,
        'chatStateKeys': _chatStates.keys.toList(),
        'presenceKeys': _presences.keys.toList(),
      };

  /// 释放资源
  void dispose() {
    clearAll();
  }
}
