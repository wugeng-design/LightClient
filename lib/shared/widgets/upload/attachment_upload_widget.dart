import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as path;
import '../../services/upload_service.dart';
import '../overlay/overlay.dart';

/// 附件信息
class AttachmentInfo {
  AttachmentInfo({
    this.file,
    required this.name,
    required this.size,
    this.uploadProgress = 0.0,
    this.isUploading = false,
    this.isUploaded = false,
    this.uploadedUrl,
    this.md5,
    this.error,
  });

  /// 本地文件（从草稿恢复时可能为 null）
  final File? file;
  final String name;
  final int size;
  double uploadProgress;
  bool isUploading;
  bool isUploaded;
  String? uploadedUrl;
  String? md5;
  String? error;

  /// 是否有本地文件（用于判断是否可以重新上传）
  bool get hasLocalFile => file != null;
}

/// 附件上传组件
///
/// 功能:
/// - 多文件选择
/// - 文件列表显示
/// - 上传进度显示
/// - 文件删除
/// - 文件类型图标
/// - 文件大小显示
class AttachmentUploadWidget extends StatefulWidget {
  const AttachmentUploadWidget({
    super.key,
    required this.uploadService,
    this.maxFiles = 10,
    this.allowMultiple = true,
    this.allowedExtensions,
    this.onFilesChanged,
    this.fileType = FileType.any,
  });

  /// 上传服务
  final UploadService uploadService;

  /// 最大文件数
  final int maxFiles;

  /// 允许多选
  final bool allowMultiple;

  /// 允许的文件扩展名
  final List<String>? allowedExtensions;

  /// 文件变化回调
  final void Function(List<AttachmentInfo> files)? onFilesChanged;

  /// 文件类型
  final FileType fileType;

  @override
  State<AttachmentUploadWidget> createState() => _AttachmentUploadWidgetState();
}

class _AttachmentUploadWidgetState extends State<AttachmentUploadWidget> {
  final List<AttachmentInfo> _attachments = [];

  /// 选择文件
  Future<void> _pickFiles() async {
    if (_attachments.length >= widget.maxFiles) {
      AppToast.warning(context, '最多只能上传 ${widget.maxFiles} 个文件');
      return;
    }

    try {
      final result = await FilePicker.platform.pickFiles(
        type: widget.fileType,
        allowMultiple: widget.allowMultiple,
        allowedExtensions: widget.allowedExtensions,
      );

      if (result == null || result.files.isEmpty) {
        return;
      }

      // 检查文件数量限制
      final remainingSlots = widget.maxFiles - _attachments.length;
      final filesToAdd = result.files.take(remainingSlots).toList();

      if (result.files.length > remainingSlots) {
        AppToast.warning(context, '最多只能添加 $remainingSlots 个文件,已自动限制');
      }

      // 添加文件到列表
      setState(() {
        for (final platformFile in filesToAdd) {
          // 防御性检查：确保 path 存在
          final filePath = platformFile.path;
          if (filePath == null || filePath.isEmpty) {
            continue; // 跳过无效文件
          }
          final file = File(filePath);
          _attachments.add(
            AttachmentInfo(
              file: file,
              name: platformFile.name,
              size: platformFile.size,
            ),
          );
        }
      });

      widget.onFilesChanged?.call(_attachments);

      // 自动开始上传
      _uploadAll();
    } catch (e) {
      AppToast.error(context, '选择文件失败: ${e.toString()}');
    }
  }

  /// 上传所有未上传的文件
  Future<void> _uploadAll() async {
    for (var i = 0; i < _attachments.length; i++) {
      final attachment = _attachments[i];
      if (!attachment.isUploaded && !attachment.isUploading) {
        await _uploadFile(i);
      }
    }
  }

  /// 上传单个文件
  Future<void> _uploadFile(int index) async {
    if (index >= _attachments.length) return;

    final attachment = _attachments[index];

    // 如果没有本地文件（从草稿恢复），无法重新上传
    if (attachment.file == null) {
      if (mounted) {
        AppToast.warning(context, '该文件来自草稿，无法重新上传');
      }
      return;
    }

    setState(() {
      attachment.isUploading = true;
      attachment.uploadProgress = 0.0;
      attachment.error = null;
    });

    try {
      final result = await widget.uploadService.uploadAttachment(
        attachment.file!,
        onProgress: (progress) {
          if (mounted) {
            setState(() {
              attachment.uploadProgress = progress;
            });
          }
        },
      );

      if (mounted && result.success) {
        // 上传成功后，获取可访问的 URL
        String? accessUrl;
        if (result.md5 != null && result.md5!.isNotEmpty) {
          accessUrl = await widget.uploadService.getAccessUrl(result.md5!);
        }

        setState(() {
          attachment.isUploading = false;
          attachment.isUploaded = true;
          // 优先使用 accessUrl，否则回退到 fullpath
          attachment.uploadedUrl = accessUrl ?? result.url;
          attachment.md5 = result.md5;
        });
        widget.onFilesChanged?.call(_attachments);
      } else if (mounted) {
        setState(() {
          attachment.isUploading = false;
          attachment.error = result.error ?? '上传失败';
        });
        widget.onFilesChanged?.call(_attachments);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          attachment.isUploading = false;
          attachment.error = e.toString();
        });
      }
    }
  }

  /// 删除文件
  void _removeFile(int index) {
    setState(() {
      _attachments.removeAt(index);
    });
    widget.onFilesChanged?.call(_attachments);
  }

  /// 获取已上传的文件URL列表
  List<String> getUploadedUrls() {
    final urls = <String>[];
    for (final a in _attachments) {
      final url = a.uploadedUrl;
      if (a.isUploaded && url != null && url.isNotEmpty) {
        urls.add(url);
      }
    }
    return urls;
  }

  /// 获取已上传的文件信息列表
  List<Map<String, dynamic>> getUploadedFiles() {
    final files = <Map<String, dynamic>>[];
    for (final a in _attachments) {
      final url = a.uploadedUrl;
      if (a.isUploaded && url != null && url.isNotEmpty) {
        files.add({
          'url': url,
          'filename': a.name,
          'size': a.size,
        });
      }
    }
    return files;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 添加按钮
        OutlinedButton.icon(
          onPressed: _pickFiles,
          icon: const Icon(Icons.attach_file),
          label: const Text('添加附件'),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
        ),

        if (_attachments.isNotEmpty) ...[
          const SizedBox(height: 16),

          // 文件列表
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _attachments.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              return _buildAttachmentCard(index);
            },
          ),
        ],
      ],
    );
  }

  /// 构建附件卡片
  Widget _buildAttachmentCard(int index) {
    final attachment = _attachments[index];
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                // 文件图标
                Icon(
                  _getFileIcon(attachment.name),
                  size: 32,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 12),

                // 文件信息
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        attachment.name,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _formatFileSize(attachment.size),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.textTheme.bodySmall?.color?.withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                  ),
                ),

                // 状态图标
                if (attachment.isUploaded)
                  Icon(
                    Icons.check_circle,
                    color: Colors.green,
                    size: 20,
                  )
                else if (attachment.error != null)
                  Icon(
                    Icons.error,
                    color: Colors.red,
                    size: 20,
                  )
                else if (attachment.isUploading)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),

                const SizedBox(width: 8),

                // 删除按钮
                IconButton(
                  icon: const Icon(Icons.close, size: 20),
                  onPressed: () => _removeFile(index),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  tooltip: '删除',
                ),
              ],
            ),

            // 进度条
            if (attachment.isUploading) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: attachment.uploadProgress,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
              ),
              const SizedBox(height: 4),
              Text(
                '上传中 ${(attachment.uploadProgress * 100).toStringAsFixed(0)}%',
                style: theme.textTheme.bodySmall,
              ),
            ],

            // 错误信息
            if (attachment.error != null) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      attachment.error!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: Colors.red,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _uploadFile(index),
                    child: const Text('重试'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// 获取文件图标
  IconData _getFileIcon(String filename) {
    final ext = path.extension(filename).toLowerCase();
    switch (ext) {
      case '.pdf':
        return Icons.picture_as_pdf;
      case '.doc':
      case '.docx':
        return Icons.description;
      case '.xls':
      case '.xlsx':
        return Icons.table_chart;
      case '.ppt':
      case '.pptx':
        return Icons.slideshow;
      case '.jpg':
      case '.jpeg':
      case '.png':
      case '.gif':
      case '.webp':
      case '.bmp':
        return Icons.image;
      case '.mp4':
      case '.avi':
      case '.mov':
      case '.mkv':
      case '.webm':
        return Icons.video_file;
      case '.mp3':
      case '.m4a':
      case '.wav':
      case '.aac':
      case '.ogg':
        return Icons.audio_file;
      case '.zip':
      case '.rar':
      case '.7z':
        return Icons.folder_zip;
      default:
        return Icons.insert_drive_file;
    }
  }

  /// 格式化文件大小
  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
}
