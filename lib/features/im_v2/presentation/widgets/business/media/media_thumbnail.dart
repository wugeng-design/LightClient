/// 媒体缩略图
///
/// 显示图片/视频/音频的缩略图
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';

import '../../../../domain/entities/im_message.dart';
import '../../../theme/im_design_tokens.dart';

/// 媒体缩略图
class MediaThumbnail extends StatelessWidget {
  const MediaThumbnail({
    super.key,
    required this.message,
    required this.colors,
    required this.onTap,
  });

  final ImMessage message;
  final ImColorScheme colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isImage = message.contentType == MessageContentType.image;
    final isVideo = message.contentType == MessageContentType.video;
    final fileUrl = message.media?.fileUrl;
    final thumbnailUrl = message.media?.thumbnailUrl;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 图片缩略图
            if (isImage && fileUrl != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: CachedNetworkImage(
                  imageUrl: thumbnailUrl ?? fileUrl,
                  fit: BoxFit.cover,
                  // 磁盘缓存：存储压缩后的图片（性能优化）
                  maxWidthDiskCache: 200,
                  maxHeightDiskCache: 200,
                  // 内存缓存：进一步限制内存占用
                  memCacheWidth: 200,
                  memCacheHeight: 200,
                  placeholder: (context, url) => Container(
                    color: colors.background,
                    child: Center(
                      child: Icon(
                        Icons.image_outlined,
                        color: colors.textTertiary,
                      ),
                    ),
                  ),
                  errorWidget: (context, url, error) => Container(
                    color: colors.background,
                    child: Center(
                      child: Icon(
                        Icons.broken_image_outlined,
                        color: colors.textTertiary,
                      ),
                    ),
                  ),
                ),
              )
            else
              Container(
                decoration: BoxDecoration(
                  color: colors.background,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Center(
                  child: Icon(
                    _getMediaIcon(message.contentType),
                    size: 32,
                    color: colors.textTertiary,
                  ),
                ),
              ),
            // 视频播放图标
            if (isVideo)
              Center(
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.5),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.play_arrow,
                    color: Colors.white,
                    size: 24,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  IconData _getMediaIcon(MessageContentType contentType) {
    switch (contentType) {
      case MessageContentType.image:
        return Icons.image_outlined;
      case MessageContentType.video:
        return Icons.videocam_outlined;
      case MessageContentType.audio:
        return Icons.audiotrack_outlined;
      default:
        return Icons.insert_drive_file_outlined;
    }
  }
}
