import 'package:flutter/material.dart';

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
          InkWell(onTap: onTap, child: content)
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
                            return '请输入$label';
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

  String _formatTime(DateTime? time) {
    if (time == null) return '请选择';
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
                onTap: onStartTap,
                child: Text(
                  _formatTime(startTime),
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
                onTap: onEndTap,
                child: Text(
                  _formatTime(endTime),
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
class HomeworkFormAttachmentRow extends StatelessWidget {
  const HomeworkFormAttachmentRow({
    super.key,
    required this.label,
    required this.uploadService,
    required this.maxFiles,
    required this.onFilesChanged,
  });

  final String label;
  final UploadService uploadService;
  final int maxFiles;
  final void Function(List<AttachmentInfo> files) onFilesChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w400,
              color: HomeworkFormColors.textDark,
            ),
          ),
          const SizedBox(height: 12),
          AttachmentUploadWidget(
            uploadService: uploadService,
            maxFiles: maxFiles,
            allowMultiple: false,
            onFilesChanged: onFilesChanged,
          ),
        ],
      ),
    );
  }
}
