/// 媒体上传进度遮罩
///
/// Phase 20: 媒体消息乐观更新
///
/// 显示在媒体消息气泡上方的上传状态：
/// - pending/processing: 等待处理
/// - uploading: 圆形进度 + 百分比 + 取消按钮
/// - failed: 错误图标 + 重试按钮
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/i18n/app_localizations.dart';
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
  });

  /// 上传任务 ID（等于 message.id，客户端生成的 UUID）
  final String uploadTaskId;

  /// 取消上传回调
  final VoidCallback? onCancel;

  /// 重试上传回调
  final VoidCallback? onRetry;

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
        return _buildProcessingState(context, colors);

      case UploadTaskStatus.uploading:
        return _buildUploadingState(colors, task.progress);

      case UploadTaskStatus.failed:
        return _buildFailedState(context, colors, task.errorMessage);

      case UploadTaskStatus.completed:
        return const SizedBox.shrink();
    }
  }

  /// 等待/处理中状态
  Widget _buildProcessingState(BuildContext context, ImColorScheme colors) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(
          width: 36,
          height: 36,
          child: CircularProgressIndicator(
            strokeWidth: 3,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          AppLocalizations.of(context).preparing,
          style: TextStyle(
            color: Colors.white,
            fontSize: 12,
          ),
        ),
      ],
    );
  }

  /// 上传中状态（带进度）
  Widget _buildUploadingState(ImColorScheme colors, double progress) {
    final percentage = (progress * 100).toInt();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 进度圆环 + 取消按钮
        SizedBox(
          width: 56,
          height: 56,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // 进度圆环
              SizedBox(
                width: 56,
                height: 56,
                child: CircularProgressIndicator(
                  value: progress,
                  strokeWidth: 3,
                  backgroundColor: Colors.white24,
                  color: Colors.white,
                ),
              ),
              // 取消按钮
              if (onCancel != null)
                IconButton(
                  onPressed: onCancel,
                  icon: const Icon(
                    Icons.close,
                    color: Colors.white,
                    size: 24,
                  ),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '$percentage%',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  /// 失败状态
  Widget _buildFailedState(BuildContext context, ImColorScheme colors, String? errorMessage) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 重试按钮
        if (onRetry != null)
          IconButton(
            onPressed: onRetry,
            icon: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: colors.error,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.refresh,
                color: Colors.white,
                size: 28,
              ),
            ),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          )
        else
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: colors.error,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.error_outline,
              color: Colors.white,
              size: 28,
            ),
          ),
        const SizedBox(height: 8),
        Text(
          AppLocalizations.of(context).sendFailed,
          style: TextStyle(
            color: Colors.white,
            fontSize: 12,
          ),
        ),
        if (errorMessage != null && errorMessage.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            errorMessage,
            style: TextStyle(
              color: Colors.white70,
              fontSize: 10,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ],
    );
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
