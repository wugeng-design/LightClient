import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_localizations.dart';
import '../../../../shared/services/upload_service.dart';
import '../../../../shared/widgets/upload/attachment_upload_widget.dart';

/// 作业表单颜色常量
class HomeworkFormColors {
  static const textDark = Color(0xFF222222);
  static const textSecondary = Color(0xFF999999);
  static const primaryBlue = Color(0xFF166FFF);
  static const background = Color(0xFFF6F7FB);
  static const dividerColor = Color(0xFFF2F2F2);
}

/// 表单行 - 选择器类型
class HomeworkFormSelectorRow extends StatelessWidget {
  const HomeworkFormSelectorRow({
    super.key,
    required this.label,
    required this.value,
    required this.placeholder,
    this.onTap,
    this.isRequired = false,
    this.showDivider = false,
  });

  final String label;
  final String? value;
  final String placeholder;
  final VoidCallback? onTap;
  final bool isRequired;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          if (isRequired)
            const Text(
              '*',
              style: TextStyle(color: Colors.red, fontSize: 13),
            ),
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w400,
              color: HomeworkFormColors.textDark,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              value ?? placeholder,
              style: TextStyle(
                fontSize: 14,
                color: value != null
                    ? HomeworkFormColors.textDark
                    : HomeworkFormColors.textSecondary,
              ),
              textAlign: TextAlign.right,
            ),
          ),
          // 只有可点击时才显示箭头
          if (onTap != null) ...[
            const SizedBox(width: 4),
            const Icon(
              Icons.chevron_right,
              color: HomeworkFormColors.textSecondary,
              size: 20,
            ),
          ],
        ],
      ),
    );

    return Column(
      children: [
        if (onTap != null)
          InkWell(
            onTap: () {
              // 点击选择器时取消输入框焦点
              FocusManager.instance.primaryFocus?.unfocus();
              onTap?.call();
            },
            child: content,
          )
        else
          content,
        if (showDivider)
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            height: 1,
            color: HomeworkFormColors.dividerColor,
          ),
      ],
    );
  }
}

/// 表单行 - 输入框类型
class HomeworkFormInputRow extends StatelessWidget {
  const HomeworkFormInputRow({
    super.key,
    required this.label,
    required this.controller,
    required this.placeholder,
    this.isRequired = false,
    this.showDivider = false,
  });

  final String label;
  final TextEditingController controller;
  final String placeholder;
  final bool isRequired;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            children: [
              if (isRequired)
                const Text(
                  '*',
                  style: TextStyle(color: Colors.red, fontSize: 13),
                ),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w400,
                  color: HomeworkFormColors.textDark,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: TextFormField(
                  controller: controller,
                  style: const TextStyle(
                    fontSize: 14,
                    color: HomeworkFormColors.textDark,
                  ),
                  textAlign: TextAlign.right,
                  decoration: InputDecoration(
                    hintText: placeholder,
                    hintStyle: const TextStyle(
                      fontSize: 14,
                      color: HomeworkFormColors.textSecondary,
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                  validator: isRequired
                      ? (value) {
                          if (value == null || value.isEmpty) {
                            return AppLocalizations.of(context).pleaseEnterLabel(label);
                          }
                          return null;
                        }
                      : null,
                ),
              ),
            ],
          ),
        ),
        if (showDivider)
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            height: 1,
            color: HomeworkFormColors.dividerColor,
          ),
      ],
    );
  }
}

/// 表单行 - 时间选择类型
class HomeworkFormTimeRow extends StatelessWidget {
  const HomeworkFormTimeRow({
    super.key,
    required this.label,
    required this.startTime,
    required this.endTime,
    required this.onStartTap,
    required this.onEndTap,
    this.isRequired = false,
    this.showDivider = false,
  });

  final String label;
  final DateTime? startTime;
  final DateTime? endTime;
  final VoidCallback onStartTap;
  final VoidCallback onEndTap;
  final bool isRequired;
  final bool showDivider;

  String _formatTime(BuildContext context, DateTime? time) {
    if (time == null) return AppLocalizations.of(context).pleaseSelect;
    return '${time.month}/${time.day} ${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              if (isRequired)
                const Text(
                  '*',
                  style: TextStyle(color: Colors.red, fontSize: 13),
                ),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w400,
                  color: HomeworkFormColors.textDark,
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: () {
                  FocusManager.instance.primaryFocus?.unfocus();
                  onStartTap();
                },
                child: Text(
                  _formatTime(context, startTime),
                  style: TextStyle(
                    fontSize: 14,
                    color: startTime != null
                        ? HomeworkFormColors.textDark
                        : HomeworkFormColors.textSecondary,
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  '-',
                  style: TextStyle(color: HomeworkFormColors.textSecondary),
                ),
              ),
              GestureDetector(
                onTap: () {
                  FocusManager.instance.primaryFocus?.unfocus();
                  onEndTap();
                },
                child: Text(
                  _formatTime(context, endTime),
                  style: TextStyle(
                    fontSize: 14,
                    color: endTime != null
                        ? HomeworkFormColors.textDark
                        : HomeworkFormColors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              const Icon(
                Icons.chevron_right,
                color: HomeworkFormColors.textSecondary,
                size: 20,
              ),
            ],
          ),
        ),
        if (showDivider)
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            height: 1,
            color: HomeworkFormColors.dividerColor,
          ),
      ],
    );
  }
}

/// 表单行 - 附件上传类型
///
/// 基于 Figma 设计稿 (1295:13920)
/// - 标签在上方
/// - 带边框的上传按钮（白底、#D9D9D9 边框、8px 圆角、44px 高度）
/// - 云上传图标 + "上传附件" 蓝色文字
/// - 按钮下方有格式提示文字
class HomeworkFormAttachmentRow extends StatefulWidget {
  const HomeworkFormAttachmentRow({
    super.key,
    required this.label,
    required this.uploadService,
    required this.maxFiles,
    required this.onFilesChanged,
    this.hint,
  });

  final String label;
  final UploadService uploadService;
  final int maxFiles;
  final void Function(List<AttachmentInfo> files) onFilesChanged;
  final String? hint;

  @override
  State<HomeworkFormAttachmentRow> createState() =>
      _HomeworkFormAttachmentRowState();
}

class _HomeworkFormAttachmentRowState extends State<HomeworkFormAttachmentRow> {
  final GlobalKey<_AttachmentUploadContentState> _uploadKey =
      GlobalKey<_AttachmentUploadContentState>();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 标签
          Text(
            widget.label,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w400,
              color: HomeworkFormColors.textDark,
            ),
          ),
          const SizedBox(height: 8),
          // 上传区域
          _AttachmentUploadContent(
            key: _uploadKey,
            uploadService: widget.uploadService,
            maxFiles: widget.maxFiles,
            onFilesChanged: widget.onFilesChanged,
            hint: widget.hint ?? AppLocalizations.of(context).attachmentFormatHint,
          ),
        ],
      ),
    );
  }
}

/// 附件上传内容组件 - 匹配 Figma 设计
class _AttachmentUploadContent extends StatefulWidget {
  const _AttachmentUploadContent({
    super.key,
    required this.uploadService,
    required this.maxFiles,
    required this.onFilesChanged,
    required this.hint,
  });

  final UploadService uploadService;
  final int maxFiles;
  final void Function(List<AttachmentInfo> files) onFilesChanged;
  final String hint;

  @override
  State<_AttachmentUploadContent> createState() =>
      _AttachmentUploadContentState();
}

class _AttachmentUploadContentState extends State<_AttachmentUploadContent> {
  final List<AttachmentInfo> _attachments = [];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Figma 样式的上传按钮
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: InkWell(
            onTap: () {
              FocusManager.instance.primaryFocus?.unfocus();
              _pickFiles();
            },
            borderRadius: BorderRadius.circular(8),
            child: Container(
              height: 44,
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: const Color(0xFFD9D9D9)),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.cloud_upload_outlined,
                    size: 16,
                    color: HomeworkFormColors.primaryBlue,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    AppLocalizations.of(context).uploadAttachment,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: HomeworkFormColors.primaryBlue,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        // 提示文字
        Center(
          child: Text(
            widget.hint,
            style: const TextStyle(
              fontSize: 10,
              color: HomeworkFormColors.textSecondary,
            ),
          ),
        ),
        // 已选择的文件列表
        if (_attachments.isNotEmpty) ...[
          const SizedBox(height: 12),
          ..._attachments.asMap().entries.map((entry) {
            return _buildAttachmentItem(entry.key, entry.value);
          }),
        ],
      ],
    );
  }

  /// 选择文件
  Future<void> _pickFiles() async {
    final l10n = AppLocalizations.of(context);
    if (_attachments.length >= widget.maxFiles) {
      _showToast(l10n.maxFilesExceeded(widget.maxFiles));
      return;
    }

    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'ppt', 'pptx', 'png', 'jpeg', 'jpg'],
        allowMultiple: false,
      );

      if (result == null || result.files.isEmpty) return;

      final platformFile = result.files.first;
      final filePath = platformFile.path;
      if (filePath == null || filePath.isEmpty) return;

      // 检查文件大小（20MB 限制）
      const maxFileSize = 20 * 1024 * 1024; // 20MB
      if (platformFile.size > maxFileSize) {
        final sizeMB = (platformFile.size / (1024 * 1024)).toStringAsFixed(1);
        _showToast(l10n.fileSizeExceeded(sizeMB));
        return;
      }

      final file = File(filePath);
      final attachment = AttachmentInfo(
        file: file,
        name: platformFile.name,
        size: platformFile.size,
      );

      setState(() {
        _attachments.add(attachment);
      });

      widget.onFilesChanged(_attachments);
      _uploadFile(_attachments.length - 1);
    } catch (e) {
      _showToast(l10n.pickFileFailed(e.toString()));
    }
  }

  /// 上传文件
  Future<void> _uploadFile(int index) async {
    if (index >= _attachments.length) return;

    final attachment = _attachments[index];
    if (attachment.file == null) return;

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
        debugPrint('📎 附件上传成功: md5=${result.md5}, url=${result.url}');

        setState(() {
          attachment.isUploading = false;
          attachment.isUploaded = true;
          // 保存 fullpath 和 md5，预览时再用 md5 获取临时访问 URL
          // 不在上传时获取 accessUrl，因为 presigned URL 有过期时间（1小时）
          attachment.uploadedUrl = result.url;
          attachment.md5 = result.md5;
        });
        widget.onFilesChanged(_attachments);
      } else if (mounted) {
        setState(() {
          attachment.isUploading = false;
          attachment.error = result.error ?? AppLocalizations.of(context).uploadFailed;
        });
        widget.onFilesChanged(_attachments);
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
    widget.onFilesChanged(_attachments);
  }

  /// 构建附件项
  Widget _buildAttachmentItem(int index, AttachmentInfo attachment) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F7FB),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          // 文件图标
          Icon(
            _getFileIcon(attachment.name),
            size: 24,
            color: HomeworkFormColors.primaryBlue,
          ),
          const SizedBox(width: 8),
          // 文件信息
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  attachment.name,
                  style: const TextStyle(
                    fontSize: 13,
                    color: HomeworkFormColors.textDark,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (attachment.isUploading)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: LinearProgressIndicator(
                      value: attachment.uploadProgress,
                      backgroundColor: const Color(0xFFE0E0E0),
                      color: HomeworkFormColors.primaryBlue,
                    ),
                  ),
                if (attachment.error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      attachment.error!,
                      style: const TextStyle(fontSize: 10, color: Colors.red),
                    ),
                  ),
              ],
            ),
          ),
          // 状态/操作
          if (attachment.isUploaded)
            const Icon(Icons.check_circle, color: Colors.green, size: 18)
          else if (attachment.error != null)
            IconButton(
              icon: const Icon(Icons.refresh, size: 18),
              onPressed: () => _uploadFile(index),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
          const SizedBox(width: 8),
          // 删除按钮
          GestureDetector(
            onTap: () => _removeFile(index),
            child: const Icon(
              Icons.close,
              size: 18,
              color: HomeworkFormColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  /// 获取文件图标
  IconData _getFileIcon(String filename) {
    final ext = filename.split('.').last.toLowerCase();
    switch (ext) {
      case 'pdf':
        return Icons.picture_as_pdf;
      case 'ppt':
      case 'pptx':
        return Icons.slideshow;
      case 'png':
      case 'jpeg':
      case 'jpg':
        return Icons.image;
      default:
        return Icons.insert_drive_file;
    }
  }

  void _showToast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }
}
