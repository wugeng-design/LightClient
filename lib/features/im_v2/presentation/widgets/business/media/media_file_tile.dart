/// 文件列表项
///
/// 显示文件名、大小和时间
import 'package:flutter/material.dart';

import '../../../../domain/entities/im_message.dart';
import '../../../theme/im_design_tokens.dart';
import '../../../utils/time_formatter.dart';

/// 文件列表项
class MediaFileTile extends StatelessWidget {
  const MediaFileTile({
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
    final fileName = message.media?.fileName ?? 'Unknown file';
    final fileSize = message.media?.fileSize;
    final mimeType = message.media?.mimeType;

    return ListTile(
      leading: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: colors.background,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Center(
          child: Icon(
            _getFileIcon(mimeType),
            color: colors.primary,
          ),
        ),
      ),
      title: Text(
        fileName,
        style: TextStyle(
          fontSize: 15,
          color: colors.textPrimary,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        '${_formatFileSize(fileSize)} - ${TimeFormatter.formatMessageTime(message.timestamp)}',
        style: TextStyle(
          fontSize: 13,
          color: colors.textSecondary,
        ),
      ),
      trailing: Icon(
        Icons.chevron_right,
        color: colors.textTertiary,
      ),
      onTap: onTap,
    );
  }

  IconData _getFileIcon(String? mimeType) {
    if (mimeType == null) return Icons.insert_drive_file_outlined;

    if (mimeType.startsWith('application/pdf')) {
      return Icons.picture_as_pdf_outlined;
    } else if (mimeType.contains('word') || mimeType.contains('document')) {
      return Icons.description_outlined;
    } else if (mimeType.contains('excel') || mimeType.contains('spreadsheet')) {
      return Icons.table_chart_outlined;
    } else if (mimeType.contains('powerpoint') || mimeType.contains('presentation')) {
      return Icons.slideshow_outlined;
    } else if (mimeType.startsWith('text/')) {
      return Icons.article_outlined;
    } else if (mimeType.contains('zip') || mimeType.contains('rar') || mimeType.contains('compressed')) {
      return Icons.folder_zip_outlined;
    }
    return Icons.insert_drive_file_outlined;
  }

  String _formatFileSize(int? size) {
    if (size == null) return '';

    if (size < 1024) {
      return '$size B';
    } else if (size < 1024 * 1024) {
      return '${(size / 1024).toStringAsFixed(1)} KB';
    } else if (size < 1024 * 1024 * 1024) {
      return '${(size / (1024 * 1024)).toStringAsFixed(1)} MB';
    } else {
      return '${(size / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
    }
  }
}
