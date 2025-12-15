import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../../core/core.dart';
import '../../../../../shared/widgets/media/video_player_widget.dart';

/// 录播课视频区域（播放器 + 视频信息）
class LessonVideoSection extends StatelessWidget {
  const LessonVideoSection({
    super.key,
    required this.detail,
    required this.theme,
  });

  final Lesson detail;
  final AppThemeExtension theme;

  @override
  Widget build(BuildContext context) {
    final videoUrl = _getVideoUrl();

    // 无视频时不显示视频区域
    if (videoUrl == null || videoUrl.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      children: [
        _buildVideoCover(videoUrl),
        _buildVideoInfo(),
      ],
    );
  }

  /// 录播课视频播放器
  Widget _buildVideoCover(String videoUrl) {
    return VideoPlayerWidget(
      videoUrl: videoUrl,
      autoPlay: false,
      onProgressChanged: (position) {
        // TODO: 保存观看进度到数据库或服务器
      },
    );
  }

  /// 获取视频 URL，优先使用 videoFile 字段，其次从 attachments 查找
  String? _getVideoUrl() {
    // 优先使用 videoFile 字段（录播课专用字段）
    if (detail.videoFile != null && detail.videoFile!.fullpath.isNotEmpty) {
      return detail.videoFile!.fullpath;
    }

    // 兼容旧数据：从附件中查找视频文件
    final videoAttachment = detail.attachments
        .where((a) => _isVideoFile(a.filename))
        .firstOrNull;

    return videoAttachment?.fullpath;
  }

  /// 判断是否为视频文件
  bool _isVideoFile(String filename) {
    final ext = filename.toLowerCase().split('.').last;
    return ['mp4', 'mov', 'avi', 'mkv', 'webm', 'm4v', 'flv'].contains(ext);
  }

  /// 视频信息区域
  Widget _buildVideoInfo() {
    final videoAttachment = _getVideoAttachment();
    final filename = videoAttachment?.filename ?? '${detail.name}.mp4';
    final fileSize = videoAttachment != null
        ? _formatFileSize(videoAttachment.size)
        : null;

    return Container(
      color: theme.surface,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 视频文件名
          Text(
            filename,
            style: AppTypography.bodyLarge.copyWith(
              color: theme.textPrimary,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 12),

          // 日期和大小标签
          Row(
            children: [
              _buildInfoTag(_formatDate(detail.startTime)),
              if (fileSize != null) ...[
                const SizedBox(width: 8),
                _buildInfoTag(fileSize),
              ],
            ],
          ),
        ],
      ),
    );
  }

  /// 获取视频附件，优先使用 videoFile 字段
  Attachment? _getVideoAttachment() {
    // 优先使用 videoFile 字段
    if (detail.videoFile != null) {
      return detail.videoFile;
    }

    // 兼容旧数据：从 attachments 查找
    try {
      return detail.attachments.firstWhere((a) => _isVideoFile(a.filename));
    } catch (_) {
      return null;
    }
  }

  /// 格式化文件大小
  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  /// 信息标签（日期、大小等）
  Widget _buildInfoTag(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: theme.background,
        border: Border.all(color: theme.border),
        borderRadius: BorderRadius.circular(2),
      ),
      child: Text(
        text,
        style: AppTypography.bodySmall.copyWith(
          color: theme.textSecondary,
          height: 1.2,
        ),
      ),
    );
  }

  /// 格式化日期
  String _formatDate(int timestamp) {
    final date = DateTime.fromMillisecondsSinceEpoch(timestamp * 1000);
    return DateFormat('yyyy-MM-dd').format(date);
  }
}
