/// 富文本消息气泡
///
/// 功能：
/// - 渲染 @提及（高亮 + 点击跳转）
/// - 渲染链接（高亮 + 点击打开）
/// - 渲染粗体、代码块
/// - 支持回复预览
/// - 支持已编辑标记
library;

import 'package:flutter/material.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart' as chat_core;

import '../../../theme/im_design_tokens.dart';
import '../../../utils/message_text_renderer.dart';
import '../../../utils/time_formatter.dart';
import '../message_failed_indicator.dart';

/// 富文本消息气泡
///
/// 用于替代默认的 SimpleTextMessage，支持 @提及、链接等富文本渲染
class RichTextMessageBubble extends StatelessWidget {
  const RichTextMessageBubble({
    super.key,
    required this.message,
    required this.isSentByMe,
    this.onMentionTap,
    this.onRetry,
  });

  /// 消息数据
  final chat_core.TextMessage message;

  /// 是否是自己发送的
  final bool isSentByMe;

  /// @提及点击回调
  final void Function(String mentionedBareJid, String displayName)? onMentionTap;

  /// 重试回调（消息发送失败时）
  final VoidCallback? onRetry;

  bool get _isEdited => message.metadata?['isEdited'] == true;
  bool get _isFailed =>
      message.resolvedStatus == chat_core.MessageStatus.error;
  bool get _isOnlyEmoji => message.metadata?['isOnlyEmoji'] == true;

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);

    return Container(
      constraints: const BoxConstraints(maxWidth: 280),
      padding: _isOnlyEmoji
          ? const EdgeInsets.symmetric(horizontal: 8, vertical: 4)
          : const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: _isOnlyEmoji
          ? null
          : BoxDecoration(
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
          _buildContent(context, colors),
          const SizedBox(height: 4),
          // 时间和状态
          _buildTimeAndStatus(context, colors),
        ],
      ),
    );
  }

  Widget _buildContent(BuildContext context, ImColorScheme colors) {
    // 纯 Emoji 消息使用大字体
    if (_isOnlyEmoji) {
      return Text(
        message.text,
        style: const TextStyle(fontSize: 48),
      );
    }

    // 富文本消息
    return MessageTextRenderer.build(
      text: message.text,
      context: context,
      isSentByMe: isSentByMe,
      baseTextStyle: TextStyle(
        fontSize: 15,
        color: isSentByMe ? colors.onPrimary : colors.textPrimary,
        height: 1.4,
      ),
      onMentionTap: onMentionTap,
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
        if (_isEdited) ...[
          Text(
            '已编辑',
            style: TextStyle(
              fontSize: 11,
              fontStyle: FontStyle.italic,
              color: isSentByMe
                  ? colors.onPrimary.withValues(alpha: 0.7)
                  : colors.textSecondary,
            ),
          ),
          const SizedBox(width: 4),
        ],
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
