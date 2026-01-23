/// 文件消息渲染组件
///
/// Phase 19: 媒体消息支持
///
/// 功能：
/// - 文件类型图标
/// - 文件名 + 大小显示
/// - 点击跳转到 AttachmentViewerPage 下载/预览
import 'package:flutter/material.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart' as chat_core;

import 'package:arise_edx/shared/widgets/media/attachment_viewer_page.dart';
import '../../../core/utils/file_icon_utils.dart';
import '../../theme/im_design_tokens.dart';
import '../../theme/message_styles.dart';

/// 文件消息 Widget
///
/// 用于替代 flutter_chat_ui 的默认 FileMessage 渲染
///
/// 功能:
/// - 文件类型图标（根据扩展名）
/// - 文件名 + 大小显示
/// - 点击跳转 AttachmentViewerPage 下载/预览
class ImFileMessageWidget extends StatelessWidget {
  const ImFileMessageWidget({
    super.key,
    required this.message,
    required this.isSentByMe,
  });

  final chat_core.FileMessage message;
  final bool isSentByMe;

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);
    final iconType = FileIconUtils.getIconType(message.name);

    return GestureDetector(
      onTap: () => _onTap(context),
      child: Container(
        constraints: const BoxConstraints(minWidth: 200, maxWidth: 280),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSentByMe
              ? colors.messageBubbleSent
              : colors.messageBubbleReceived,
          borderRadius: isSentByMe
              ? MessageStyles.bubbleRadiusSent
              : MessageStyles.bubbleRadiusReceived,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 文件图标
            _buildFileIcon(colors, iconType),
            const SizedBox(width: 12),
            // 文件信息
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 文件名
                  Text(
                    message.name,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: colors.textPrimary,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  // 文件大小
                  Text(
                    _formatFileSize(message.size),
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            // 下载/打开图标
            Icon(
              Icons.download_outlined,
              color: colors.primary,
              size: 24,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFileIcon(ImColorScheme colors, FileIconType iconType) {
    final (icon, color) = _getIconAndColor(iconType, colors);

    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(
        icon,
        color: color,
        size: 24,
      ),
    );
  }

  (IconData, Color) _getIconAndColor(FileIconType type, ImColorScheme colors) {
    switch (type) {
      case FileIconType.pdf:
        return (Icons.picture_as_pdf, Colors.red);
      case FileIconType.word:
        return (Icons.description, Colors.blue);
      case FileIconType.excel:
        return (Icons.table_chart, Colors.green);
      case FileIconType.powerpoint:
        return (Icons.slideshow, Colors.orange);
      case FileIconType.text:
        return (Icons.article, Colors.grey);
      case FileIconType.archive:
        return (Icons.folder_zip, Colors.amber);
      case FileIconType.code:
        return (Icons.code, Colors.purple);
      case FileIconType.generic:
        return (Icons.insert_drive_file, colors.textSecondary);
    }
  }

  String _formatFileSize(int? bytes) {
    if (bytes == null) return '未知大小';

    if (bytes < 1024) {
      return '$bytes B';
    } else if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    } else if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    } else {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
    }
  }

  void _onTap(BuildContext context) {
    // 获取 metadata 中的本地文件路径和远程 URL
    final localFilePath = message.metadata?['localFilePath'] as String?;
    final fileUrl = message.metadata?['fileUrl'] as String?;

    // URL 优先级：
    // 1. 如果 source 是远程 URL，直接使用
    // 2. 如果 source 是本地路径，用 fileUrl 作为远程备选
    final isSourceRemote = message.source.startsWith('http://') ||
        message.source.startsWith('https://');
    final effectiveUrl = isSourceRemote ? message.source : (fileUrl ?? message.source);

    // 本地文件路径：
    // 1. 如果 source 是本地路径，使用 source
    // 2. 否则使用 metadata 中的 localFilePath
    final effectiveLocalPath = !isSourceRemote ? message.source : localFilePath;

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => AttachmentViewerPage(
          url: effectiveUrl,
          filename: message.name,
          fileSize: message.size,
          localFilePath: effectiveLocalPath,
          messageId: message.id,
        ),
      ),
    );
  }
}
