/// 已编辑消息气泡组件
///
/// Phase 14: 编辑过的消息底部显示"已编辑"标签
import 'package:flutter/material.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart' as chat_core;

import '../../../../../../core/i18n/app_localizations.dart';
import '../../../theme/im_design_tokens.dart';
import '../../../utils/time_formatter.dart';
import '../message_failed_indicator.dart';

/// 已编辑消息气泡
///
/// 显示消息内容，底部带"已编辑"标签
class EditedMessageBubble extends StatelessWidget {
  const EditedMessageBubble({
    super.key,
    required this.message,
    required this.isSentByMe,
    this.onRetry,
  });

  /// 消息对象
  final chat_core.TextMessage message;

  /// 是否是自己发送的消息
  final bool isSentByMe;

  /// 重试回调（消息发送失败时）
  final VoidCallback? onRetry;

  bool get _isFailed =>
      message.resolvedStatus == chat_core.MessageStatus.error;

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);

    // 注意：不要在这里设置 margin 和 alignment
    // flutter_chat_ui 的 ChatMessage 组件已经处理了消息的对齐和间距
    return Container(
      constraints: const BoxConstraints(maxWidth: 280),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isSentByMe
            ? colors.messageBubbleSent
            : colors.messageBubbleReceived,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // 消息内容
          Text(
            message.text,
            style: TextStyle(
              color: isSentByMe ? colors.onPrimary : colors.textPrimary,
              fontSize: 15,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 4),
          // 时间和状态
          _buildTimeAndStatus(context, colors),
        ],
      ),
    );
  }

  Widget _buildTimeAndStatus(BuildContext context, ImColorScheme colors) {
    final timeText = message.createdAt != null
        ? TimeFormatter.formatTime(message.createdAt!.toLocal())
        : '';

    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        // 已编辑标记
        Text(
          AppLocalizations.of(context).edited,
          style: TextStyle(
            fontSize: 11,
            fontStyle: FontStyle.italic,
            color: isSentByMe
                ? colors.onPrimary.withValues(alpha: 0.7)
                : colors.textSecondary,
          ),
        ),
        const SizedBox(width: 4),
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
