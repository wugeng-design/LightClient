/// 富文本消息气泡
///
/// 功能：
/// - 渲染 @提及（高亮 + 点击跳转）
/// - 渲染链接（高亮 + 点击打开）
/// - 渲染粗体、代码块
/// - 支持回复预览
/// - 支持已编辑标记
/// - 支持长消息折叠（默认显示 2 行，点击展开/收起）
library;

import 'package:flutter/material.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart' as chat_core;

import '../../../theme/im_design_tokens.dart';
import '../../../theme/message_styles.dart';
import '../../../utils/message_text_renderer.dart';
import '../message_failed_indicator.dart';

/// 长消息折叠的默认行数
const int _kDefaultMaxLines = 2;

/// 富文本消息气泡
///
/// 用于替代默认的 SimpleTextMessage，支持 @提及、链接等富文本渲染
class RichTextMessageBubble extends StatefulWidget {
  const RichTextMessageBubble({
    super.key,
    required this.message,
    required this.isSentByMe,
    this.onMentionTap,
    this.onRetry,
    this.maxCollapsedLines = _kDefaultMaxLines,
  });

  /// 消息数据
  final chat_core.TextMessage message;

  /// 是否是自己发送的
  final bool isSentByMe;

  /// @提及点击回调
  final void Function(String mentionedBareJid, String displayName)? onMentionTap;

  /// 重试回调（消息发送失败时）
  final VoidCallback? onRetry;

  /// 折叠时显示的最大行数
  final int maxCollapsedLines;

  @override
  State<RichTextMessageBubble> createState() => _RichTextMessageBubbleState();
}

class _RichTextMessageBubbleState extends State<RichTextMessageBubble> {
  /// 是否已展开
  bool _isExpanded = false;

  /// 是否需要折叠（文本超过最大行数）
  bool _needsCollapse = false;

  bool get _isEdited => widget.message.metadata?['isEdited'] == true;
  bool get _isFailed =>
      widget.message.resolvedStatus == chat_core.MessageStatus.error;
  bool get _isOnlyEmoji => widget.message.metadata?['isOnlyEmoji'] == true;

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);

    return Container(
      constraints: MessageStyles.bubbleConstraints,
      padding: _isOnlyEmoji
          ? MessageStyles.bubblePaddingEmoji
          : MessageStyles.bubblePadding,
      decoration: _isOnlyEmoji
          ? null
          : MessageStyles.bubble(
              widget.isSentByMe
                  ? colors.messageBubbleSent
                  : colors.messageBubbleReceived,
              radius: widget.isSentByMe
                  ? MessageStyles.bubbleRadiusSent
                  : MessageStyles.bubbleRadiusReceived,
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
    // 纯 Emoji 消息使用大字体，不折叠
    if (_isOnlyEmoji) {
      return Text(
        widget.message.text,
        style: MessageStyles.emojiText,
      );
    }

    // 富文本消息
    final textColor = widget.isSentByMe ? colors.onPrimary : colors.textPrimary;
    final baseStyle = MessageStyles.bodyText(textColor);

    // 使用 LayoutBuilder 检测是否需要折叠
    return LayoutBuilder(
      builder: (context, constraints) {
        // 创建 TextPainter 计算文本行数
        final textSpan = TextSpan(
          text: widget.message.text,
          style: baseStyle,
        );
        final textPainter = TextPainter(
          text: textSpan,
          maxLines: widget.maxCollapsedLines + 1, // 多算一行用于判断是否溢出
          textDirection: TextDirection.ltr,
        );
        textPainter.layout(maxWidth: constraints.maxWidth);

        // 判断是否需要折叠
        _needsCollapse = textPainter.didExceedMaxLines;

        if (!_needsCollapse) {
          // 不需要折叠，直接显示完整内容
          return MessageTextRenderer.build(
            text: widget.message.text,
            context: context,
            isSentByMe: widget.isSentByMe,
            baseTextStyle: baseStyle,
            onMentionTap: widget.onMentionTap,
          );
        }

        // 需要折叠
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // 消息内容（展开或折叠）
            if (_isExpanded)
              MessageTextRenderer.build(
                text: widget.message.text,
                context: context,
                isSentByMe: widget.isSentByMe,
                baseTextStyle: baseStyle,
                onMentionTap: widget.onMentionTap,
              )
            else
              MessageTextRenderer.build(
                text: widget.message.text,
                context: context,
                isSentByMe: widget.isSentByMe,
                baseTextStyle: baseStyle,
                onMentionTap: widget.onMentionTap,
                maxLines: widget.maxCollapsedLines,
                overflow: TextOverflow.ellipsis,
              ),
            // 展开/收起按钮
            const SizedBox(height: 4),
            GestureDetector(
              onTap: () {
                setState(() {
                  _isExpanded = !_isExpanded;
                });
              },
              child: Text(
                _isExpanded ? '收起' : '展开全文',
                style: TextStyle(
                  color: widget.isSentByMe
                      ? colors.onPrimary.withValues(alpha: 0.8)
                      : colors.primary,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// 构建状态行（微信风格：不显示时间，只显示状态图标）
  Widget _buildTimeAndStatus(BuildContext context, ImColorScheme colors) {
    // 微信风格：不在气泡中显示时间，时间通过分隔线集中显示
    final secondaryColor = widget.isSentByMe
        ? colors.onPrimary.withValues(alpha: 0.7)
        : colors.textSecondary;

    // 如果没有需要显示的内容（接收方消息且未编辑），返回空
    if (!widget.isSentByMe && !_isEdited) {
      return const SizedBox.shrink();
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        // 已编辑标记
        if (_isEdited) ...[
          Text(
            '已编辑',
            style: MessageStyles.editedText(secondaryColor),
          ),
          if (widget.isSentByMe) const SizedBox(width: 4),
        ],
        // 状态图标（仅发送方显示）
        if (widget.isSentByMe) _buildStatusIcon(colors),
      ],
    );
  }

  Widget _buildStatusIcon(ImColorScheme colors) {
    if (_isFailed) {
      return MessageFailedIndicator(
        onRetry: widget.onRetry ?? () {},
        size: 14,
      );
    }

    final status = widget.message.resolvedStatus;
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
