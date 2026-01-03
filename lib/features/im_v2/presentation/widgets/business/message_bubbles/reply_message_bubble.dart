/// 回复消息气泡组件
///
/// Phase 14.3: 消息回复功能
/// 🔧 优化：根据原消息实时状态和类型渲染引用区域
///
/// 显示带有引用内容的回复消息：
/// - 引用区域：根据原消息类型显示不同样式（图片缩略图/文本/已删除/已撤回）
/// - 回复内容：显示当前消息的内容
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart' as chat_core;

import '../../../../domain/entities/im_message.dart';
import '../../../theme/im_design_tokens.dart';
import '../../../utils/time_formatter.dart';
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
              child: _buildQuotedContent(
                colors,
                fallbackSenderName: fallbackSenderName,
                fallbackBody: fallbackBody,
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
        final body = original.body.length > 100
            ? '${original.body.substring(0, 100)}...'
            : original.body;
        return _buildTextQuote(colors, senderName: senderName, body: body);
    }
  }

  /// 构建文本类型的引用
  Widget _buildTextQuote(
    ImColorScheme colors, {
    String? senderName,
    required String body,
    bool isDeleted = false,
    bool isRetracted = false,
  }) {
    final textColor = (isDeleted || isRetracted)
        ? colors.textTertiary
        : colors.textSecondary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (senderName != null)
          Text(
            senderName,
            style: TextStyle(
              color: colors.primary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        const SizedBox(height: 2),
        Text(
          body,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: textColor,
            fontSize: 13,
            fontStyle: (isDeleted || isRetracted) ? FontStyle.italic : FontStyle.normal,
          ),
        ),
      ],
    );
  }

  /// 构建图片类型的引用（带缩略图）
  Widget _buildImageQuote(ImColorScheme colors, {String? senderName}) {
    final thumbnailUrl = originalMessage?.media?.thumbnailUrl;
    final fileUrl = originalMessage?.media?.fileUrl;
    final imageUrl = thumbnailUrl?.isNotEmpty == true ? thumbnailUrl : fileUrl;

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 缩略图
        if (imageUrl != null && imageUrl.isNotEmpty)
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: CachedNetworkImage(
              imageUrl: imageUrl,
              width: 40,
              height: 40,
              fit: BoxFit.cover,
              // 磁盘缓存：存储压缩后的图片（80px 满足 2x 屏幕）
              maxWidthDiskCache: 80,
              maxHeightDiskCache: 80,
              // 内存缓存：进一步限制内存占用
              memCacheWidth: 80,
              memCacheHeight: 80,
              placeholder: (_, __) => Container(
                width: 40,
                height: 40,
                color: colors.surfaceVariant,
                child: Icon(Icons.image, size: 20, color: colors.textTertiary),
              ),
              errorWidget: (_, __, ___) => Container(
                width: 40,
                height: 40,
                color: colors.surfaceVariant,
                child: Icon(Icons.broken_image, size: 20, color: colors.textTertiary),
              ),
            ),
          ),
        if (imageUrl != null && imageUrl.isNotEmpty)
          const SizedBox(width: 8),
        // 文本信息
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (senderName != null)
                Text(
                  senderName,
                  style: TextStyle(
                    color: colors.primary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              const SizedBox(height: 2),
              Text(
                '[图片]',
                style: TextStyle(
                  color: colors.textSecondary,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ],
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
