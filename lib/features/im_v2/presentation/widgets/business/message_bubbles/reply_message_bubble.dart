/// 回复消息气泡组件
///
/// Phase 14.3: 消息回复功能
/// Figma 设计稿：引用区域在消息下方，格式「发送者：消息内容」
///
/// 显示带有引用内容的回复消息：
/// - 消息气泡：显示当前消息的内容
/// - 引用区域：在气泡下方，显示被回复消息的预览
import 'package:flutter/material.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart' as chat_core;

import '../../../../domain/entities/im_message.dart';
import '../../../../domain/utils/message_format_parser.dart';
import '../../../theme/im_design_tokens.dart';
import '../../../theme/message_styles.dart';
import '../message_failed_indicator.dart';

/// 回复消息气泡
///
/// 展示带引用的消息样式，包含被回复消息的预览和实际回复内容
/// 支持根据原消息类型渲染不同样式
class ReplyMessageBubble extends StatelessWidget {
  const ReplyMessageBubble({
    super.key,
    required this.message,
    required this.isSentByMe,
    this.originalMessage,
    this.resolvedSenderName,
    this.onReplyTap,
    this.onRetry,
  });

  /// 消息对象
  final chat_core.TextMessage message;

  /// 是否是自己发送的
  final bool isSentByMe;

  /// 被引用的原消息（用于实时渲染）
  ///
  /// 如果为 null，则使用 metadata 中的 fallback 数据
  final ImMessage? originalMessage;

  /// 🔧 修复：解析后的发送者业务昵称
  ///
  /// 从 ImUserCache 获取的真实业务昵称，而非 XMPP 内部 ID
  /// 优先级：resolvedSenderName > original.senderNickname > fallbackSenderName
  final String? resolvedSenderName;

  /// 点击引用区域的回调（用于跳转到原消息）
  final VoidCallback? onReplyTap;

  /// 重试回调（消息发送失败时）
  final VoidCallback? onRetry;

  bool get _isFailed =>
      message.resolvedStatus == chat_core.MessageStatus.error;

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);
    // Fallback 数据（原消息不存在时使用）
    final fallbackSenderName = message.metadata?['replyToSenderName'] as String?;
    final fallbackBody = message.metadata?['replyToBody'] as String?;

    // 回复消息使用 75% 屏幕宽度
    final maxWidth = MediaQuery.of(context).size.width * MessageStyles.bubbleMaxWidthRatio;
    final bubbleColor = isSentByMe
        ? colors.messageBubbleSent
        : colors.messageBubbleReceived;

    // Figma 设计稿：消息气泡和引用区域是分离的，引用在下方
    return Column(
      crossAxisAlignment: isSentByMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // 消息气泡
        Container(
          constraints: BoxConstraints(maxWidth: maxWidth),
          padding: const EdgeInsets.all(12),
          decoration: MessageStyles.bubble(
            bubbleColor,
            radius: isSentByMe
                ? MessageStyles.bubbleRadiusSent
                : MessageStyles.bubbleRadiusReceived,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start, // 顶对齐
            children: [
              // 回复内容
              Flexible(
                child: Text(
                  message.text,
                  style: MessageStyles.bodyText(
                    isSentByMe ? colors.onPrimary : colors.textPrimary,
                  ),
                ),
              ),
              // 状态图标（仅发送方）
              if (isSentByMe) ...[
                const SizedBox(width: 4),
                _buildStatusIcon(colors),
              ],
            ],
          ),
        ),
        // 引用区域（在消息下方，间距 4px）
        const SizedBox(height: 4),
        GestureDetector(
          onTap: onReplyTap,
          child: Container(
            constraints: BoxConstraints(maxWidth: maxWidth),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFFF2F2F2), // Figma: #F2F2F2
              borderRadius: BorderRadius.circular(4),
            ),
            child: _buildQuotedContent(
              colors,
              fallbackSenderName: fallbackSenderName,
              fallbackBody: fallbackBody,
            ),
          ),
        ),
      ],
    );
  }

  /// 构建引用内容区域
  ///
  /// 根据原消息状态和类型渲染：
  /// - 原消息不存在 → 显示 fallback 或「消息已删除」
  /// - 原消息已撤回 → 显示「消息已撤回」
  /// - 图片消息 → 显示缩略图 + [图片]
  /// - 其他类型 → 显示对应文本
  Widget _buildQuotedContent(
    ImColorScheme colors, {
    String? fallbackSenderName,
    String? fallbackBody,
  }) {
    final original = originalMessage;

    // 原消息不存在
    if (original == null) {
      return _buildTextQuote(
        colors,
        senderName: fallbackSenderName,
        body: fallbackBody ?? '消息已删除',
        isDeleted: fallbackBody == null,
      );
    }

    // 原消息已撤回
    if (original.isRetracted) {
      // 🔧 修复：优先使用解析后的业务昵称
      final senderName = resolvedSenderName ?? original.senderNickname ?? fallbackSenderName;
      return _buildTextQuote(
        colors,
        senderName: senderName,
        body: '消息已撤回',
        isRetracted: true,
      );
    }

    // 根据消息类型渲染
    // 🔧 修复：优先使用解析后的业务昵称
    final senderName = resolvedSenderName ?? original.senderNickname ?? fallbackSenderName;

    switch (original.contentType) {
      case MessageContentType.image:
        return _buildImageQuote(colors, senderName: senderName);
      case MessageContentType.video:
        return _buildTextQuote(colors, senderName: senderName, body: '[视频]');
      case MessageContentType.audio:
        return _buildTextQuote(colors, senderName: senderName, body: '[语音]');
      case MessageContentType.file:
        final fileName = original.media?.fileName ?? '文件';
        return _buildTextQuote(colors, senderName: senderName, body: '[文件] $fileName');
      case MessageContentType.system:
        return _buildTextQuote(colors, senderName: senderName, body: '[系统消息]');
      case MessageContentType.text:
        // 🔧 修复：转换为纯文本，避免暴露 @提及中的 bareJid
        final plainText = ImMessageFormatParser.getPlainText(original.body);
        final body = plainText.length > 100
            ? '${plainText.substring(0, 100)}...'
            : plainText;
        return _buildTextQuote(colors, senderName: senderName, body: body);
    }
  }

  /// 构建文本类型的引用
  ///
  /// Figma 设计稿格式：「发送者：消息内容」
  /// 颜色：#666666，字号 14px
  Widget _buildTextQuote(
    ImColorScheme colors, {
    String? senderName,
    required String body,
    bool isDeleted = false,
    bool isRetracted = false,
  }) {
    final isSpecial = isDeleted || isRetracted;
    // Figma 设计稿：引用文字颜色 #666666
    const textColor = Color(0xFF666666);

    // 格式：「发送者：消息内容」
    final displayText = senderName != null ? '$senderName：$body' : body;

    return Text(
      displayText,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 14, // Figma: 14px
        color: textColor,
        fontStyle: isSpecial ? FontStyle.italic : FontStyle.normal,
        height: 1.57, // Figma: lineHeight 1.57
      ),
    );
  }

  /// 构建图片类型的引用
  ///
  /// Figma 设计稿格式：「发送者：[图片]」
  Widget _buildImageQuote(ImColorScheme colors, {String? senderName}) {
    // Figma 设计稿：引用文字颜色 #666666
    const textColor = Color(0xFF666666);

    // 格式：「发送者：[图片]」
    final displayText = senderName != null ? '$senderName：[图片]' : '[图片]';

    return Text(
      displayText,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 14,
        color: textColor,
        height: 1.57,
      ),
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
