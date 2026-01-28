/// 媒体上传进度遮罩
///
/// Phase 20: 媒体消息乐观更新
///
/// 显示在媒体消息气泡上方的上传状态：
/// - pending/processing/uploading: 圆形进度
/// - paused: 播放按钮（点击继续上传）
/// - failed: 错误图标 + 重试按钮
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/media/upload_providers.dart';
import '../../../data/infrastructure/database/daos/upload_tasks_dao.dart';
import '../../../data/infrastructure/database/app_database.dart';
import '../../theme/im_design_tokens.dart';

/// 媒体上传遮罩
///
/// 使用方式：
/// ```dart
/// Stack(
///   children: [
///     ImageMessageBubble(...),
///     MediaUploadOverlay(
///       uploadTaskId: message.id,  // 客户端生成的 UUID，不是 MAM stanzaId
///       onCancel: () => cancelUpload(messageId),
///       onRetry: () => retryUpload(messageId),
///     ),
///   ],
/// )
/// ```
class MediaUploadOverlay extends ConsumerWidget {
  const MediaUploadOverlay({
    super.key,
    required this.uploadTaskId,
    this.onCancel,
    this.onRetry,
    this.onResume,
  });

  /// 上传任务 ID（等于 message.id，客户端生成的 UUID）
  final String uploadTaskId;

  /// 取消上传回调
  final VoidCallback? onCancel;

  /// 重试上传回调
  final VoidCallback? onRetry;

  /// 继续上传回调（暂停状态点击继续）
  final VoidCallback? onResume;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 使用 select 精确订阅单个任务，避免不必要的重建
    final uploadTask = ref.watch(
      uploadTasksProvider.select((tasks) => tasks[uploadTaskId]),
    );

    // 没有上传任务，不显示遮罩
    if (uploadTask == null) {
      return const SizedBox.shrink();
    }

    // 已完成，不显示遮罩
    final status = _parseStatus(uploadTask.status);
    if (status == UploadTaskStatus.completed) {
      return const SizedBox.shrink();
    }

    final colors = ImDesignTokens.colorSchemeOf(context);

    return Positioned.fill(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Container(
          color: Colors.black.withValues(alpha: 0.5),
          child: Center(
            child: _buildContent(context, colors, uploadTask, status),
          ),
        ),
      ),
    );
  }

  /// 解析状态字符串
  UploadTaskStatus _parseStatus(String statusName) {
    return UploadTaskStatus.values.firstWhere(
      (s) => s.name == statusName,
      orElse: () => UploadTaskStatus.pending,
    );
  }

  /// 构建内容
  Widget _buildContent(
    BuildContext context,
    ImColorScheme colors,
    UploadTask task,
    UploadTaskStatus status,
  ) {
    switch (status) {
      case UploadTaskStatus.pending:
      case UploadTaskStatus.processing:
        // 准备中也显示进度（0%）
        return _buildUploadingState(colors, task.progress);

      case UploadTaskStatus.uploading:
        return _buildUploadingState(colors, task.progress);

      case UploadTaskStatus.paused:
        return _buildPausedState();

      case UploadTaskStatus.failed:
        return _buildFailedState(context, colors, task.errorMessage);

      case UploadTaskStatus.completed:
        return const SizedBox.shrink();
    }
  }

  /// 上传中状态（带进度）
  Widget _buildUploadingState(ImColorScheme colors, double progress) {
    return SizedBox(
      width: 56,
      height: 56,
      child: CircularProgressIndicator(
        value: progress, // 0% 时显示空圆环
        strokeWidth: 3,
        backgroundColor: Colors.white24,
        color: Colors.white,
      ),
    );
  }

  /// 暂停状态（微信风格：半透明圆圈 + 暂停图标，点击继续上传）
  Widget _buildPausedState() {
    final icon = Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.5),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: const Center(
        child: Icon(
          Icons.pause,
          color: Colors.white,
          size: 28,
        ),
      ),
    );

    if (onResume != null) {
      return GestureDetector(
        onTap: onResume,
        child: icon,
      );
    }
    return icon;
  }

  /// 失败状态（微信风格：红色圆圈 + 白色感叹号）
  Widget _buildFailedState(BuildContext context, ImColorScheme colors, String? errorMessage) {
    // 微信风格：红色圆圈内白色感叹号，点击重试
    final icon = Container(
      width: 32,
      height: 32,
      decoration: const BoxDecoration(
        color: Colors.red,
        shape: BoxShape.circle,
      ),
      child: const Center(
        child: Text(
          '!',
          style: TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
            height: 1.0,
          ),
        ),
      ),
    );

    if (onRetry != null) {
      return GestureDetector(
        onTap: onRetry,
        child: icon,
      );
    }
    return icon;
  }
}

/// 简化版上传状态指示器（用于小尺寸场景）
///
/// 只显示小图标，不显示文字
class MediaUploadIndicator extends ConsumerWidget {
  const MediaUploadIndicator({
    super.key,
    required this.uploadTaskId,
    this.size = 16.0,
  });

  /// 上传任务 ID（等于 message.id，客户端生成的 UUID）
  final String uploadTaskId;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uploadTask = ref.watch(
      uploadTasksProvider.select((tasks) => tasks[uploadTaskId]),
    );

    if (uploadTask == null) {
      return const SizedBox.shrink();
    }

    final status = UploadTaskStatus.values.firstWhere(
      (s) => s.name == uploadTask.status,
      orElse: () => UploadTaskStatus.pending,
    );

    switch (status) {
      case UploadTaskStatus.pending:
      case UploadTaskStatus.processing:
      case UploadTaskStatus.uploading:
        return SizedBox(
          width: size,
          height: size,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            value: status == UploadTaskStatus.uploading ? uploadTask.progress : null,
            color: Colors.white70,
          ),
        );

      case UploadTaskStatus.paused:
        return Icon(
          Icons.pause,
          size: size,
          color: Colors.white70,
        );

      case UploadTaskStatus.failed:
        return Icon(
          Icons.error_outline,
          size: size,
          color: Colors.red,
        );

      case UploadTaskStatus.completed:
        return const SizedBox.shrink();
    }
  }
}
