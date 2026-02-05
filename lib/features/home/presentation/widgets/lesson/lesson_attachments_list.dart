import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/core.dart';
import '../../../../../shared/di/shared_dependency_injection.dart';
import '../../../../../shared/widgets/common/file_type_icon.dart';
import '../../../../../shared/widgets/media/attachment_viewer_page.dart';

/// 附件列表组件
class LessonAttachmentsList extends ConsumerWidget {
  const LessonAttachmentsList({
    super.key,
    required this.attachments,
    required this.theme,
  });

  final List<Attachment> attachments;
  final AppThemeExtension theme;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      children: attachments.map((attachment) {
        return _buildAttachmentItem(context, ref, attachment);
      }).toList(),
    );
  }

  Widget _buildAttachmentItem(BuildContext context, WidgetRef ref, Attachment attachment) {
    return InkWell(
      onTap: () => _openAttachment(context, ref, attachment),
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

  /// 打开附件
  Future<void> _openAttachment(BuildContext context, WidgetRef ref, Attachment attachment) async {
    // 显示加载对话框
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
        child: CircularProgressIndicator(),
      ),
    );

    final l10n = AppLocalizations.of(context);
    try {
      final md5 = attachment.md5;
      if (md5 == null || md5.isEmpty) {
        throw Exception(l10n.fileInfoIncomplete);
      }

      // 使用 provider 获取 service，预先验证能获取到 access-url
      final fileAccessService = ref.read(fileAccessServiceProvider);
      await fileAccessService.getAccessUrl(
        attachment.fullpath,
        md5: md5,
      );

      // 关闭加载对话框
      if (context.mounted) Navigator.pop(context);

      // 获取到 access-url 后直接进入预览页面
      if (context.mounted) {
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
      }
    } catch (e) {
      // 关闭加载对话框
      if (context.mounted) Navigator.pop(context);

      // 显示错误提示
      if (context.mounted) {
        String errorMsg = l10n.loadFailed;
        if (e.toString().contains('thumbnail processing') ||
            e.toString().contains('please wait')) {
          errorMsg = l10n.fileProcessing;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(errorMsg)),
        );
      }
    }
  }

  /// 格式化文件大小
  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)}KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)}MB';
  }
}
