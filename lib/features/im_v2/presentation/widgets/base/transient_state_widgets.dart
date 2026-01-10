/// 瞬态状态 Widget
///
/// 封装 ValueNotifier 监听，提供便捷的 UI 组件
///
/// 使用示例：
/// ```dart
/// // 显示输入状态
/// ChatStateIndicator(
///   conversationId: 'user@server',
///   builder: (context, state) {
///     if (state == ChatState.composing) {
///       return Text('对方正在输入...');
///     }
///     return SizedBox.shrink();
///   },
/// )
///
/// // 显示在线状态
/// PresenceIndicator(
///   userBareJid: 'user@server',
///   builder: (context, presence) {
///     return Icon(
///       Icons.circle,
///       size: 8,
///       color: presence.isOnline ? Colors.green : Colors.grey,
///     );
///   },
/// )
/// ```
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:arise_edx/features/im_v2/domain/entities/chat_state.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_presence.dart';
import 'package:arise_edx/features/im_v2/presentation/providers/conversation/transient_state_provider.dart';

/// 聊天状态指示器
///
/// 监听指定会话的输入状态，只有该会话的状态变化时才重建
class ChatStateIndicator extends ConsumerWidget {
  /// 会话 ID（bareJid）
  final String conversationId;

  /// 构建器
  final Widget Function(BuildContext context, ChatState state) builder;

  const ChatStateIndicator({
    super.key,
    required this.conversationId,
    required this.builder,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 获取 ValueNotifier
    final notifier = ref.watch(chatStateNotifierProvider(conversationId));

    // 使用 ValueListenableBuilder 监听变化
    return ValueListenableBuilder<ChatState>(
      valueListenable: notifier,
      builder: (context, state, _) => builder(context, state),
    );
  }
}

/// 在线状态指示器
///
/// 监听指定用户的在线状态，只有该用户的状态变化时才重建
class PresenceIndicator extends ConsumerWidget {
  /// 用户 JID（bareJid）
  final String userBareJid;

  /// 构建器
  final Widget Function(BuildContext context, ImPresence presence) builder;

  const PresenceIndicator({
    super.key,
    required this.userBareJid,
    required this.builder,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 获取 ValueNotifier
    final notifier = ref.watch(presenceNotifierProvider(userBareJid));

    // 使用 ValueListenableBuilder 监听变化
    return ValueListenableBuilder<ImPresence>(
      valueListenable: notifier,
      builder: (context, presence, _) => builder(context, presence),
    );
  }
}

/// 输入中指示器
///
/// 简化版本：只在对方输入时显示内容
class TypingIndicator extends ConsumerWidget {
  /// 会话 ID（bareJid）
  final String conversationId;

  /// 显示的内容（当对方正在输入时）
  final Widget child;

  const TypingIndicator({
    super.key,
    required this.conversationId,
    required this.child,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.watch(chatStateNotifierProvider(conversationId));

    return ValueListenableBuilder<ChatState>(
      valueListenable: notifier,
      builder: (context, state, _) {
        if (state == ChatState.composing) {
          return child;
        }
        return const SizedBox.shrink();
      },
    );
  }
}

/// 在线状态点
///
/// 简化版本：显示绿色/灰色在线状态点
class OnlineStatusDot extends ConsumerWidget {
  /// 用户 JID（bareJid）
  final String userBareJid;

  /// 点大小
  final double size;

  /// 在线颜色
  final Color onlineColor;

  /// 离线颜色
  final Color offlineColor;

  const OnlineStatusDot({
    super.key,
    required this.userBareJid,
    this.size = 8.0,
    this.onlineColor = Colors.green,
    this.offlineColor = Colors.grey,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.watch(presenceNotifierProvider(userBareJid));

    return ValueListenableBuilder<ImPresence>(
      valueListenable: notifier,
      builder: (context, presence, _) {
        return Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: presence.isOnline ? onlineColor : offlineColor,
          ),
        );
      },
    );
  }
}
