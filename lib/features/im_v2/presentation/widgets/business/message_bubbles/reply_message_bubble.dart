/// 回复消息气泡组件
///
/// Phase 14.3: 消息回复功能
///
/// 显示带有引用内容的回复消息：
/// - 引用区域：显示被回复消息的发送者和内容
/// - 回复内容：显示当前消息的内容
import 'package:flutter/material.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart' as chat_core;

import '../../../theme/im_design_tokens.dart';
import '../../../utils/time_formatter.dart';
import '../message_failed_indicator.dart';

/// 回复消息气泡
///
/// 展示带引用的消息样式，包含被回复消息的预览和实际回复内容
class ReplyMessageBubble extends StatelessWidget {
  const ReplyMessageBubble({
    super.key,
    required this.message,
    required this.isSentByMe,
    this.onReplyTap,
    this.onRetry,
  });

  /// 消息对象
  final chat_core.TextMessage message;

  /// 是否是自己发送的
  final bool isSentByMe;

  /// 点击引用区域的回调（用于跳转到原消息）
  final VoidCallback? onReplyTap;

  /// 重试回调（消息发送失败时）
  final VoidCallback? onRetry;

  bool get _isFailed =>
      message.resolvedStatus == chat_core.MessageStatus.error;

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);
    final replyToSenderName = message.metadata?['replyToSenderName'] as String?;
    final replyToBody = message.metadata?['replyToBody'] as String?;

    return Container(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.of(context).size.width * 0.75,
      ),
      decoration: BoxDecoration(
        color: isSentByMe
            ? colors.messageBubbleSent
            : colors.messageBubbleReceived,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // 引用区域
          GestureDetector(
            onTap: onReplyTap,
            child: Container(
              margin: const EdgeInsets.only(left: 8, right: 8, top: 8),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: isSentByMe
                    ? colors.messageBubbleSent.withValues(alpha: 0.7)
                    : colors.surfaceVariant,
                borderRadius: BorderRadius.circular(8),
                border: Border(
                  left: BorderSide(
                    color: colors.primary,
                    width: 3,
                  ),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 被回复者名称
                  if (replyToSenderName != null)
                    Text(
                      replyToSenderName,
                      style: TextStyle(
                        color: colors.primary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  const SizedBox(height: 2),
                  // 被回复内容
                  Text(
                    replyToBody ?? '',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // 回复内容
          Padding(
            padding: const EdgeInsets.only(left: 12, right: 12, top: 4, bottom: 4),
            child: Text(
              message.text,
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 16,
              ),
            ),
          ),
          // 时间和状态
          Padding(
            padding: const EdgeInsets.only(left: 12, right: 12, bottom: 8),
            child: _buildTimeAndStatus(colors),
          ),
        ],
      ),
    );
  }

  Widget _buildTimeAndStatus(ImColorScheme colors) {
    final timeText = message.createdAt != null
        ? TimeFormatter.formatTime(message.createdAt!.toLocal())
        : '';

    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        // 时间
        Text(
          timeText,
          style: TextStyle(
            fontSize: 11,
            color: isSentByMe
                ? colors.onPrimary.withValues(alpha: 0.7)
                : colors.textSecondary,
          ),
        ),
        // 状态图标
        if (isSentByMe) ...[
          const SizedBox(width: 4),
          _buildStatusIcon(colors),
        ],
      ],
    );
  }

  Widget _buildStatusIcon(ImColorScheme colors) {
    if (_isFailed) {
      return MessageFailedIndicator(
        onRetry: onRetry ?? () {},
        size: 14,
      );
    }

    final status = message.resolvedStatus;
    IconData icon;
    Color color;

    switch (status) {
      case chat_core.MessageStatus.sending:
        icon = Icons.access_time;
        color = colors.onPrimary.withValues(alpha: 0.5);
      case chat_core.MessageStatus.sent:
        icon = Icons.check;
        color = colors.onPrimary.withValues(alpha: 0.7);
      case chat_core.MessageStatus.delivered:
        icon = Icons.done_all;
        color = colors.onPrimary.withValues(alpha: 0.7);
      case chat_core.MessageStatus.seen:
        icon = Icons.done_all;
        color = Colors.lightBlueAccent;
      default:
        icon = Icons.check;
        color = colors.onPrimary.withValues(alpha: 0.7);
    }

    return Icon(icon, size: 14, color: color);
  }
}
