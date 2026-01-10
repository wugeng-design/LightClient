/// 聊天输入状态同步 Mixin
///
/// Phase 12.1.3.4: 输入状态同步（composing/paused）
///
/// 功能：
/// - 发送本地输入状态到对方 (XEP-0085)
/// - 监听对方输入状态
/// - 提供 onTypingStateChanged 回调给 MessageInputArea
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/entities/chat_state.dart';
import '../../providers/infrastructure/coordinator_providers.dart';
import 'chat_detail_base.dart';

/// 输入状态同步 Mixin
///
/// 使用方式：
/// ```dart
/// class _ChatDetailPageState extends ChatDetailStateBase<ChatDetailPage>
///     with ChatTypingStateMixin {
///   // ...
/// }
/// ```
mixin ChatTypingStateMixin<T extends ConsumerStatefulWidget>
    on ChatDetailStateBase<T> {
  // ===========================================================================
  // 公开方法
  // ===========================================================================

  /// 输入状态变化处理
  ///
  /// 通过 SendCoordinator 发送 ChatState 到对方
  ///
  /// [isTyping] true=正在输入(composing), false=暂停(paused)
  void onTypingStateChanged(bool isTyping) {
    final sendCoordinator = ref.read(sendCoordinatorProvider);
    final chatState = isTyping ? ChatState.composing : ChatState.paused;
    final type = isGroupChat ? 'groupchat' : 'chat';

    sendCoordinator.sendChatState(
      conversationId,
      chatState,
      type: type,
    );
  }
}
