/// 上传进度指示器
///
/// 显示文件上传的进度信息
/// 支持环形和紧凑型两种样式
library;

import 'package:flutter/material.dart';

import '../../../core/utils/format_utils.dart';

/// 上传进度指示器（环形样式）
///
/// 在消息气泡或独立位置显示文件上传进度
class UploadProgressIndicator extends StatelessWidget {
  /// 上传进度 (0.0 - 1.0)
  final double progress;

  /// 文件名
  final String? fileName;

  /// 指示器大小
  final double size;

  /// 是否显示百分比文本
  final bool showPercentage;

  /// 是否显示文件名
  final bool showFileName;

  /// 线条粗细
  final double strokeWidth;

  /// 进度条颜色
  final Color? progressColor;

  /// 背景颜色
  final Color? backgroundColor;

  /// 取消回调
  final VoidCallback? onCancel;

  const UploadProgressIndicator({
    super.key,
    required this.progress,
    this.fileName,
    this.size = 60.0,
    this.showPercentage = true,
    this.showFileName = true,
    this.strokeWidth = 4.0,
    this.progressColor,
    this.backgroundColor,
    this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final effectiveProgressColor = progressColor ?? theme.primaryColor;
    final effectiveBackgroundColor = backgroundColor ?? Colors.grey[300]!;

    return Container(
      padding: const EdgeInsets.all(12.0),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(12.0),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 4.0,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 环形进度指示器
          Stack(
            alignment: Alignment.center,
            children: [
              // 背景圆环
              SizedBox(
                width: size,
                height: size,
                child: CircularProgressIndicator(
                  value: 1.0,
                  strokeWidth: strokeWidth,
                  valueColor:
                      AlwaysStoppedAnimation<Color>(effectiveBackgroundColor),
                ),
              ),
              // 进度圆环
              SizedBox(
                width: size,
                height: size,
                child: CircularProgressIndicator(
                  value: progress.clamp(0.0, 1.0),
                  strokeWidth: strokeWidth,
                  valueColor:
                      AlwaysStoppedAnimation<Color>(effectiveProgressColor),
                ),
              ),
              // 百分比文本
              if (showPercentage)
                Text(
                  '${(progress * 100).toInt()}%',
                  style: TextStyle(
                    fontSize: size * 0.25,
                    fontWeight: FontWeight.bold,
                    color: theme.textTheme.bodyLarge?.color,
                  ),
                ),
            ],
          ),
          // 文件名
          if (showFileName && fileName != null) ...[
            const SizedBox(height: 8.0),
            Text(
              fileName!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: Colors.grey[600],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          // 取消按钮
          if (onCancel != null) ...[
            const SizedBox(height: 8.0),
            TextButton.icon(
              onPressed: onCancel,
              icon: const Icon(Icons.cancel, size: 16),
              label: const Text('取消'),
              style: TextButton.styleFrom(
                foregroundColor: Colors.red,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 紧凑型上传进度指示器
///
/// 适合在消息列表中内联显示
class CompactUploadProgress extends StatelessWidget {
  /// 上传进度 (0.0 - 1.0)
  final double progress;

  /// 文件名
  final String fileName;

  /// 文件大小（字节）
  final int? fileSize;

  /// 已上传字节数
  final int? uploadedBytes;

  /// 取消回调
  final VoidCallback? onCancel;

  const CompactUploadProgress({
    super.key,
    required this.progress,
    required this.fileName,
    this.fileSize,
    this.uploadedBytes,
    this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(12.0),
      decoration: BoxDecoration(
        color: Colors.grey[100],
        borderRadius: BorderRadius.circular(12.0),
        border: Border.all(color: Colors.grey[300]!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // 文件信息行
          Row(
            children: [
              Icon(
                _getFileIcon(fileName),
                size: 24,
                color: theme.primaryColor,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fileName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w500,
                        fontSize: 14,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (fileSize != null)
                      Text(
                        '${FormatUtils.formatBytes(uploadedBytes ?? 0)} / ${FormatUtils.formatBytes(fileSize!)}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey[600],
                        ),
                      ),
                  ],
                ),
              ),
              // 百分比和取消按钮
              Text(
                '${(progress * 100).toInt()}%',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: theme.primaryColor,
                ),
              ),
              if (onCancel != null)
                IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: onCancel,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  color: Colors.grey,
                ),
            ],
          ),
          const SizedBox(height: 8),
          // 线性进度条
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress.clamp(0.0, 1.0),
              minHeight: 6,
              backgroundColor: Colors.grey[300],
              valueColor: AlwaysStoppedAnimation<Color>(theme.primaryColor),
            ),
          ),
        ],
      ),
    );
  }

  /// 根据文件扩展名获取图标
  IconData _getFileIcon(String fileName) {
    final ext = fileName.toLowerCase().split('.').last;

    if (['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'svg'].contains(ext)) {
      return Icons.image;
    } else if (['mp4', 'mov', 'avi', 'mkv'].contains(ext)) {
      return Icons.videocam;
    } else if (['mp3', 'm4a', 'wav'].contains(ext)) {
      return Icons.audiotrack;
    } else if (['pdf'].contains(ext)) {
      return Icons.picture_as_pdf;
    } else if (['doc', 'docx'].contains(ext)) {
      return Icons.description;
    } else if (['xls', 'xlsx'].contains(ext)) {
      return Icons.table_chart;
    } else if (['ppt', 'pptx'].contains(ext)) {
      return Icons.slideshow;
    } else if (['zip', 'rar', '7z', 'tar', 'gz'].contains(ext)) {
      return Icons.folder_zip;
    } else {
      return Icons.attach_file;
    }
  }
}

/// 上传状态模型
class UploadStatus {
  final String id;
  final String fileName;
  final int fileSize;
  int uploadedBytes;
  bool isUploading;
  String? errorMessage;

  UploadStatus({
    required this.id,
    required this.fileName,
    required this.fileSize,
    this.uploadedBytes = 0,
    this.isUploading = true,
    this.errorMessage,
  });

  double get progress => fileSize > 0 ? uploadedBytes / fileSize : 0.0;

  bool get isCompleted => uploadedBytes >= fileSize && errorMessage == null;

  bool get hasFailed => errorMessage != null;
}
