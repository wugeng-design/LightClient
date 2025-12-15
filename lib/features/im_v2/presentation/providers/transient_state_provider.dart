/// 瞬态状态 Provider
///
/// 职责：
/// - 处理不持久化到数据库的瞬态事件
/// - ChatState（正在输入...）
/// - Presence（在线状态）
/// - SystemError（系统错误通知）
///
/// 架构位置：
/// ```
/// Pipeline → EventBus → TransientStateProvider → UI
/// ```
///
/// 与 Database-driven 的区别：
/// - 消息/会话：数据库 → Drift watch → UI
/// - 瞬态事件：EventBus → TransientState → UI
import 'dart:async';
import 'dart:collection';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:arise_edx/features/im_v2/core/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/jid_helper.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import 'package:arise_edx/features/im_v2/domain/entities/chat_state.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_presence.dart';
import 'connection_provider.dart';

/// 瞬态状态数据
class ImTransientState {
  /// 聊天状态（JID → ChatState）
  final Map<String, ChatState> chatStates;

  /// 在线状态（JID → Presence）
  final Map<String, ImPresence> presences;

  /// 最近的系统错误（用于显示 toast/snackbar）
  final SystemError? lastError;

  /// 错误计数（用于 UI 显示 badge）
  final int errorCount;

  const ImTransientState({
    this.chatStates = const {},
    this.presences = const {},
    this.lastError,
    this.errorCount = 0,
  });

  ImTransientState copyWith({
    Map<String, ChatState>? chatStates,
    Map<String, ImPresence>? presences,
    SystemError? lastError,
    int? errorCount,
  }) {
    return ImTransientState(
      chatStates: chatStates ?? this.chatStates,
      presences: presences ?? this.presences,
      lastError: lastError,
      errorCount: errorCount ?? this.errorCount,
    );
  }

  /// 获取用户的聊天状态
  ChatState? getChatState(String userBareJid) => chatStates[userBareJid];

  /// 获取用户的在线状态
  ImPresence? getPresence(String userBareJid) => presences[userBareJid];

  /// 用户是否正在输入
  bool isTyping(String userBareJid) {
    final state = chatStates[userBareJid];
    return state == ChatState.composing;
  }

  /// 用户是否在线
  bool isOnline(String userBareJid) {
    final presence = presences[userBareJid];
    return presence?.isOnline ?? false;
  }
}

/// 瞬态状态 Provider
///
/// 订阅 EventBus 的瞬态事件，更新状态供 UI 使用。
final transientStateProvider =
    StateNotifierProvider<TransientStateNotifier, ImTransientState>((ref) {
      final eventBus = ref.watch(eventBusProvider);
      return TransientStateNotifier(eventBus);
    });

/// 瞬态状态 Notifier
class TransientStateNotifier extends StateNotifier<ImTransientState> {
  final EventBus _eventBus;

  /// LRU 容量限制：避免内存无限增长
  static const int maxPresences = 1000;
  static const int maxChatStates = 500;

  /// 聊天状态变化订阅
  StreamSubscription<ChatStateChanged>? _chatStateSubscription;

  /// 在线状态变化订阅
  StreamSubscription<PresenceChanged>? _presenceSubscription;

  /// 系统错误订阅
  StreamSubscription<SystemError>? _errorSubscription;

  TransientStateNotifier(this._eventBus) : super(const ImTransientState()) {
    // 订阅瞬态事件
    _chatStateSubscription = _eventBus.on<ChatStateChanged>().listen(
      _handleChatStateChanged,
    );

    _presenceSubscription = _eventBus.on<PresenceChanged>().listen(
      _handlePresenceChanged,
    );

    _errorSubscription = _eventBus.on<SystemError>().listen(_handleSystemError);
  }

  /// 处理聊天状态变化
  void _handleChatStateChanged(ChatStateChanged event) {
    final newChatStates = LinkedHashMap<String, ChatState>.from(
      state.chatStates,
    );

    // LRU: 移除后重新添加（移到最新位置）
    newChatStates.remove(event.conversationBareJid);
    newChatStates[event.conversationBareJid] = event.state;

    // 超过容量限制，删除最旧的
    if (newChatStates.length > maxChatStates) {
      newChatStates.remove(newChatStates.keys.first);
    }

    state = state.copyWith(chatStates: newChatStates);
  }

  /// 处理在线状态变化
  void _handlePresenceChanged(PresenceChanged event) {
    final newPresences = LinkedHashMap<String, ImPresence>.from(
      state.presences,
    );

    // 使用 bareJid 作为 key，确保 UI 查询时能匹配
    // presence.from 可能是 fullJid (如 user@server/resource)
    // conversation.id 是 bareJid (如 user@server)
    final bareJid = JidHelper.toBareJid(event.presence.from);

    // LRU: 移除后重新添加（移到最新位置）
    newPresences.remove(bareJid);
    newPresences[bareJid] = event.presence;

    // 超过容量限制，删除最旧的
    if (newPresences.length > maxPresences) {
      newPresences.remove(newPresences.keys.first);
    }

    state = state.copyWith(presences: newPresences);
  }

  /// 处理系统错误
  void _handleSystemError(SystemError event) {
    state = state.copyWith(lastError: event, errorCount: state.errorCount + 1);
  }

  /// 清除最近的错误（用户已查看后调用）
  void clearLastError() {
    state = state.copyWith(lastError: null);
  }

  /// 重置错误计数
  void resetErrorCount() {
    state = state.copyWith(errorCount: 0);
  }

  /// 清除特定用户的聊天状态
  void clearChatState(String userBareJid) {
    final newChatStates = Map<String, ChatState>.from(state.chatStates);
    newChatStates.remove(userBareJid);

    state = state.copyWith(chatStates: newChatStates);
  }

  @override
  void dispose() {
    // 取消所有订阅
    _chatStateSubscription?.cancel();
    _presenceSubscription?.cancel();
    _errorSubscription?.cancel();
    super.dispose();
  }
}

/// 便捷 Provider：获取特定用户的在线状态
final userPresenceProvider = Provider.family<ImPresence?, String>((ref, bareJid) {
  final transientState = ref.watch(transientStateProvider);
  return transientState.getPresence(bareJid);
});

/// 便捷 Provider：获取特定用户的聊天状态
final userChatStateProvider = Provider.family<ChatState?, String>((ref, bareJid) {
  final transientState = ref.watch(transientStateProvider);
  return transientState.getChatState(bareJid);
});

/// 便捷 Provider：用户是否正在输入
final isUserTypingProvider = Provider.family<bool, String>((ref, bareJid) {
  final transientState = ref.watch(transientStateProvider);
  return transientState.isTyping(bareJid);
});
