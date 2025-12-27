import 'package:flutter/material.dart';

import '../../../../../core/core.dart';
import '../../../../../shared/widgets/common/file_type_icon.dart';
import '../../../../../shared/widgets/media/attachment_viewer_page.dart';

/// 附件列表组件
class LessonAttachmentsList extends StatelessWidget {
  const LessonAttachmentsList({
    super.key,
    required this.attachments,
    required this.theme,
  });

  final List<Attachment> attachments;
  final AppThemeExtension theme;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: attachments.map((attachment) {
        return _buildAttachmentItem(context, attachment);
      }).toList(),
    );
  }

  Widget _buildAttachmentItem(BuildContext context, Attachment attachment) {
    return InkWell(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => AttachmentViewerPage(
              url: attachment.fullpath,
              filename: attachment.filename,
              fileSize: attachment.size,
              md5: attachment.md5,
            ),
          ),
        );
      },
      borderRadius: BorderRadius.circular(8),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: theme.surface,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            // 文件图标
            FileTypeIcon.fromFileName(attachment.filename, size: 40),
            const SizedBox(width: 12),

            // 文件信息
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    attachment.filename,
                    style: AppTypography.bodyMedium.copyWith(
                      color: theme.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _formatFileSize(attachment.size),
                    style: AppTypography.bodySmall.copyWith(
                      color: theme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),

            // 箭头图标
            Icon(
              Icons.chevron_right,
              color: theme.textSecondary,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  /// 格式化文件大小
  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)}KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)}MB';
  }
}
