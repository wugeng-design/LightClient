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
import 'package:cached_network_image/cached_network_image.dart';

import 'package:arise_edx/shared/widgets/media/attachment_viewer_page.dart';

import '../../../../domain/entities/im_message.dart';
import '../../../../domain/utils/message_format_parser.dart';
import '../../../pages/media/image_preview_page.dart';
import '../../../theme/im_design_tokens.dart';
import '../../../theme/message_styles.dart';
import '../message_detail_overlay.dart';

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
    return GestureDetector(
      onDoubleTap: () {
        showMessageDetailOverlay(context: context, text: message.text);
      },
      child: Column(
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
                    colors.textPrimary, // 统一使用黑色文字
                  ),
                ),
              ),
              // 状态图标（仅发送方）- 已禁用
              // if (isSentByMe) ...[
              //   const SizedBox(width: 4),
              //   _buildStatusIcon(colors),
              // ],
            ],
          ),
        ),
        // 引用区域（在消息下方，间距 4px）
        const SizedBox(height: 4),
        GestureDetector(
          onTap: () {
            // 点击引用区域：根据消息类型打开不同的预览
            final original = originalMessage;

            if (original != null && !original.isRetracted) {
              // 图片消息：打开图片预览
              if (original.contentType == MessageContentType.image) {
                final imageUrl = original.media?.fileUrl ?? original.media?.thumbnailUrl;
                if (imageUrl != null && imageUrl.isNotEmpty) {
                  // 获取本地文件路径，避免重复下载
                  final localFilePath = original.media?.localFilePath;

                  // 🔍 调试日志：检查引用图片的路径信息
                  debugPrint('[ReplyBubble] 点击引用的图片消息');
                  debugPrint('[ReplyBubble] 消息 ID: ${original.id}');
                  debugPrint('[ReplyBubble] imageUrl: $imageUrl');
                  debugPrint('[ReplyBubble] localFilePath: $localFilePath');

                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => ImagePreviewPage(
                        imageUrl: imageUrl,
                        heroTag: 'reply_image_${original.id}',
                        fileName: original.media?.fileName,
                        localFilePath: localFilePath,  // 传递本地文件路径，复用已下载的图片
                        messageId: original.id,  // 传递消息 ID 用于清理无效的本地路径
                      ),
                    ),
                  );
                  return;
                }
              }

              // 视频消息：打开视频播放器
              if (original.contentType == MessageContentType.video) {
                final videoUrl = original.media?.fileUrl;
                if (videoUrl != null && videoUrl.isNotEmpty) {
                  // 获取本地文件路径，避免重复下载
                  final localFilePath = original.media?.localFilePath;

                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => AttachmentViewerPage(
                        url: videoUrl,
                        filename: original.media?.fileName ?? 'video.mp4',
                        fileSize: original.media?.fileSize,
                        localFilePath: localFilePath,  // 传递本地文件路径，复用已下载的视频
                        messageId: original.id,
                      ),
                    ),
                  );
                  return;
                }
              }

              // 文件消息：打开文件查看器
              if (original.contentType == MessageContentType.file) {
                final fileUrl = original.media?.fileUrl;
                if (fileUrl != null && fileUrl.isNotEmpty) {
                  // 获取本地文件路径，避免重复下载
                  final localFilePath = original.media?.localFilePath;

                  // 🔍 调试日志：检查引用文件的路径信息
                  debugPrint('[ReplyBubble] 点击引用的文件消息');
                  debugPrint('[ReplyBubble] 消息 ID: ${original.id}');
                  debugPrint('[ReplyBubble] 文件名: ${original.media?.fileName}');
                  debugPrint('[ReplyBubble] fileUrl: $fileUrl');
                  debugPrint('[ReplyBubble] localFilePath: $localFilePath');

                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => AttachmentViewerPage(
                        url: fileUrl,
                        filename: original.media?.fileName ?? 'file',
                        fileSize: original.media?.fileSize,
                        localFilePath: localFilePath,  // 传递本地文件路径，复用已下载的文件
                        messageId: original.id,
                      ),
                    ),
                  );
                  return;
                }
              }

              // 其他类型：显示文本内容
              final displayText = ImMessageFormatParser.getPlainText(original.body);
              if (displayText.isNotEmpty) {
                showMessageDetailOverlay(context: context, text: displayText);
              }
            } else {
              // 使用 fallback 数据
              if (fallbackBody != null && fallbackBody.isNotEmpty) {
                showMessageDetailOverlay(context: context, text: fallbackBody);
              }
            }
          },
          child: Container(
            constraints: BoxConstraints(
              maxWidth: maxWidth,
              maxHeight: 28, // Figma 设计稿：引用气泡高度最高 28px
            ),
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
        return _buildImageQuote(colors, senderName: senderName, original: original);
      case MessageContentType.video:
        return _buildVideoQuote(colors, senderName: senderName, original: original);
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
  /// 显示图片缩略图 + 发送者名称
  Widget _buildImageQuote(
    ImColorScheme colors, {
    String? senderName,
    ImMessage? original,
  }) {
    // Figma 设计稿：引用文字颜色 #666666
    const textColor = Color(0xFF666666);

    // 获取图片 URL（优先缩略图，其次原图）
    final imageUrl = original?.media?.thumbnailUrl ?? original?.media?.fileUrl;

    // 如果有图片 URL，显示缩略图
    if (imageUrl != null && imageUrl.isNotEmpty) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 发送者名称
          if (senderName != null)
            Text(
              '$senderName：',
              style: const TextStyle(
                fontSize: 14,
                color: textColor,
                height: 1.57,
              ),
            ),
          // 图片缩略图
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: CachedNetworkImage(
              imageUrl: imageUrl,
              width: 32,
              height: 32,
              fit: BoxFit.cover,
              placeholder: (context, url) => Container(
                width: 32,
                height: 32,
                color: colors.surfaceVariant,
                child: const Icon(Icons.image, size: 16, color: Colors.grey),
              ),
              errorWidget: (context, url, error) => Container(
                width: 32,
                height: 32,
                color: colors.surfaceVariant,
                child: const Icon(Icons.broken_image, size: 16, color: Colors.grey),
              ),
            ),
          ),
        ],
      );
    }

    // 没有图片 URL 时，显示文字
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

  /// 构建视频类型的引用
  ///
  /// 显示视频缩略图 + 发送者名称 + 播放图标
  Widget _buildVideoQuote(
    ImColorScheme colors, {
    String? senderName,
    ImMessage? original,
  }) {
    // Figma 设计稿：引用文字颜色 #666666
    const textColor = Color(0xFF666666);

    // 获取视频缩略图 URL
    final thumbnailUrl = original?.media?.thumbnailUrl;

    // 如果有缩略图 URL，显示缩略图
    if (thumbnailUrl != null && thumbnailUrl.isNotEmpty) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 发送者名称
          if (senderName != null)
            Text(
              '$senderName：',
              style: const TextStyle(
                fontSize: 14,
                color: textColor,
                height: 1.57,
              ),
            ),
          // 视频缩略图 + 播放图标
          Stack(
            alignment: Alignment.center,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: CachedNetworkImage(
                  imageUrl: thumbnailUrl,
                  width: 32,
                  height: 32,
                  fit: BoxFit.cover,
                  placeholder: (context, url) => Container(
                    width: 32,
                    height: 32,
                    color: colors.surfaceVariant,
                    child: const Icon(Icons.videocam, size: 16, color: Colors.grey),
                  ),
                  errorWidget: (context, url, error) => Container(
                    width: 32,
                    height: 32,
                    color: colors.surfaceVariant,
                    child: const Icon(Icons.videocam, size: 16, color: Colors.grey),
                  ),
                ),
              ),
              // 播放图标
              Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.5),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.play_arrow,
                  size: 12,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ],
      );
    }

    // 没有缩略图时，显示文字
    final displayText = senderName != null ? '$senderName：[视频]' : '[视频]';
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

}
