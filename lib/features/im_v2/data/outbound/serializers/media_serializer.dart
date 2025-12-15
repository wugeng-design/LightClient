/// 媒体消息序列化辅助
///
/// 职责：为媒体消息生成 fallback body
///
/// 注意：OOB 和 SIMS 的 XML 序列化已迁移到 whixp Message API
/// - makeOob() - XEP-0066
/// - makeSims() - XEP-0385
library;

import 'package:arise_edx/features/im_v2/domain/entities/im_message.dart';

/// 媒体消息序列化辅助类
class MediaSerializer {
  /// 生成媒体消息的 fallback body
  ///
  /// 根据 XEP-0066 (Out of Band Data) 规范，body 应该包含 URL
  /// 这样不支持 OOB/SIMS 扩展的第三方客户端也能显示可点击的链接
  String generateFallbackBody(ImMessage message) {
    final contentType = message.contentType;
    final fileUrl = message.media?.fileUrl;

    // 如果有 URL，直接返回 URL（兼容第三方客户端）
    if (fileUrl != null && fileUrl.isNotEmpty) {
      return fileUrl;
    }

    // 没有 URL 时的 fallback（不应该发生）
    switch (contentType) {
      case MessageContentType.image:
        return '[图片] ${message.media?.fileName ?? ''}';
      case MessageContentType.audio:
        return '[语音] ${_formatDuration(message.media?.mediaDuration)}';
      case MessageContentType.video:
        return '[视频] ${message.media?.fileName ?? ''}';
      case MessageContentType.file:
        return '[文件] ${message.media?.fileName ?? ''}';
      default:
        return message.body;
    }
  }

  /// 格式化时长
  String _formatDuration(int? milliseconds) {
    if (milliseconds == null) return '';
    final seconds = milliseconds ~/ 1000;
    final minutes = seconds ~/ 60;
    final remainingSeconds = seconds % 60;
    return '$minutes:${remainingSeconds.toString().padLeft(2, '0')}';
  }
}
