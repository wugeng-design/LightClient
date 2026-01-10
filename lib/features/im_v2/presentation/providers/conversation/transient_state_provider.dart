/// 瞬态状态 Provider
///
/// 职责：
/// - 提供瞬态状态的 Riverpod 接口
/// - ChatState（正在输入...）
/// - Presence（在线状态）
/// - SystemError（系统错误通知）
///
/// v19 重构：
/// - 移除 EventBus 订阅（已迁移到 EventDispatcher）
/// - 使用 TransientStateManager 的 ValueNotifier 作为数据源
/// - UI 可直接使用 ValueListenableBuilder 订阅
///
/// 架构位置：
/// ```
/// ReceiveCoordinator → EventDispatcher → TransientStateManager
///                                              ↓
///                                     ValueNotifier<ChatState>
///                                     ValueNotifier<ImPresence>
///                                              ↓
///                                    UI (ValueListenableBuilder)
/// ```
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/state/transient_state_manager.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import 'package:arise_edx/features/im_v2/domain/entities/chat_state.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_presence.dart';
import '../connection/im_module_provider.dart' show imEventBusRequiredProvider, imTransientStateManagerProvider;

// ===========================================================================
// ValueNotifier 方式（推荐）- 精准订阅，只刷新相关 UI
// ===========================================================================

/// 获取会话的输入状态 ValueNotifier
///
/// 使用 ValueListenableBuilder 订阅，只有该会话的 UI 会重建：
/// ```dart
/// ValueListenableBuilder<ChatState>(
///   valueListenable: ref.watch(chatStateNotifierProvider(conversationId)),
///   builder: (context, state, _) {
///     if (state == ChatState.composing) {
///       return Text('对方正在输入...');
///     }
///     return SizedBox.shrink();
///   },
/// )
/// ```
final chatStateNotifierProvider =
    Provider.family<ValueNotifier<ChatState>, String>((ref, conversationId) {
  final manager = ref.watch(imTransientStateManagerProvider);
  if (manager == null) {
    throw StateError('ImModuleManager 未初始化');
  }
  return manager.chatStateOf(conversationId);
});

/// 获取用户的在线状态 ValueNotifier
///
/// 使用 ValueListenableBuilder 订阅，只有该用户的 UI 会重建：
/// ```dart
/// ValueListenableBuilder<ImPresence>(
///   valueListenable: ref.watch(presenceNotifierProvider(userBareJid)),
///   builder: (context, presence, _) {
///     return Icon(
///       Icons.circle,
///       size: 8,
///       color: presence.isOnline ? Colors.green : Colors.grey,
///     );
///   },
/// )
/// ```
final presenceNotifierProvider =
    Provider.family<ValueNotifier<ImPresence>, String>((ref, userBareJid) {
  final manager = ref.watch(imTransientStateManagerProvider);
  if (manager == null) {
    throw StateError('ImModuleManager 未初始化');
  }
  return manager.presenceOf(userBareJid);
});

// ===========================================================================
// 兼容层 - 保留旧 API（逐步迁移）
// ===========================================================================

/// 瞬态状态数据（兼容旧 API）
///
/// 注意：推荐使用 ValueNotifier 方式（chatStateNotifierProvider/presenceNotifierProvider）
/// 这个类保留是为了兼容现有代码，后续会逐步迁移
class ImTransientState {
  final TransientStateManager _manager;

  /// 最近的系统错误（用于显示 toast/snackbar）
  final SystemError? lastError;

  /// 错误计数（用于 UI 显示 badge）
  final int errorCount;

  const ImTransientState._({
    required TransientStateManager manager,
    this.lastError,
    this.errorCount = 0,
  }) : _manager = manager;

  /// 获取用户的聊天状态
  ChatState? getChatState(String userBareJid) => _manager.getChatState(userBareJid);

  /// 获取用户的在线状态
  ImPresence? getPresence(String userBareJid) => _manager.getPresence(userBareJid);

  /// 用户是否正在输入
  bool isTyping(String userBareJid) => _manager.isTyping(userBareJid);

  /// 用户是否在线
  bool isOnline(String userBareJid) => _manager.isOnline(userBareJid);

  ImTransientState copyWith({
    SystemError? lastError,
    int? errorCount,
  }) {
    return ImTransientState._(
      manager: _manager,
      lastError: lastError,
      errorCount: errorCount ?? this.errorCount,
    );
  }
}

/// 瞬态状态 Provider（兼容旧 API）
///
/// 注意：推荐使用 ValueNotifier 方式
/// - chatStateNotifierProvider(conversationId) + ValueListenableBuilder
/// - presenceNotifierProvider(userBareJid) + ValueListenableBuilder
final transientStateProvider =
    StateNotifierProvider<TransientStateNotifier, ImTransientState>((ref) {
  final manager = ref.watch(imTransientStateManagerProvider);
  if (manager == null) {
    throw StateError('ImModuleManager 未初始化');
  }
  final eventBus = ref.watch(imEventBusRequiredProvider);
  return TransientStateNotifier(manager, eventBus);
});

/// 瞬态状态 Notifier（兼容旧 API）
///
/// v19: 只处理 SystemError，ChatState/Presence 已迁移到 TransientStateManager
class TransientStateNotifier extends StateNotifier<ImTransientState> {
  /// 系统错误订阅（仍需要 EventBus）
  StreamSubscription<SystemError>? _errorSubscription;

  TransientStateNotifier(TransientStateManager manager, EventBus eventBus)
      : super(ImTransientState._(manager: manager)) {
    // 只订阅 SystemError，ChatState/Presence 由 EventDispatcher 直接更新 TransientStateManager
    _errorSubscription = eventBus.on<SystemError>().listen(_handleSystemError);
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

  @override
  void dispose() {
    _errorSubscription?.cancel();
    super.dispose();
  }
}

// ===========================================================================
// 响应式 Providers（使用 StreamProvider 监听 ValueNotifier 变化）
// ===========================================================================

/// 便捷 Provider：获取特定用户的在线状态（响应式）
///
/// 使用 StreamProvider 监听 ValueNotifier 变化，自动更新 UI
final userPresenceProvider =
    StreamProvider.family<ImPresence, String>((ref, bareJid) {
  final notifier = ref.watch(presenceNotifierProvider(bareJid));
  return _valueNotifierToStream(notifier);
});

/// 便捷 Provider：获取特定用户的聊天状态（响应式）
///
/// 使用 StreamProvider 监听 ValueNotifier 变化，自动更新 UI
final userChatStateProvider =
    StreamProvider.family<ChatState, String>((ref, bareJid) {
  final notifier = ref.watch(chatStateNotifierProvider(bareJid));
  return _valueNotifierToStream(notifier);
});

/// 便捷 Provider：用户是否正在输入（响应式）
///
/// 使用 StreamProvider 监听 ValueNotifier 变化，自动更新 UI
final isUserTypingProvider = Provider.family<bool, String>((ref, bareJid) {
  final stateAsync = ref.watch(userChatStateProvider(bareJid));
  return stateAsync.valueOrNull == ChatState.composing;
});

/// 将 ValueNotifier 转换为 Stream
Stream<T> _valueNotifierToStream<T>(ValueNotifier<T> notifier) {
  late final StreamController<T> controller;
  void listener() => controller.add(notifier.value);

  controller = StreamController<T>(
    onListen: () {
      // 立即发送当前值
      controller.add(notifier.value);
      notifier.addListener(listener);
    },
    onCancel: () {
      notifier.removeListener(listener);
    },
  );

  return controller.stream;
}
