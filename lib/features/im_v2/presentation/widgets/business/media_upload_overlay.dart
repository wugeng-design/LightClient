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
class MediaUploadOverlay extends ConsumerStatefulWidget {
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
  ConsumerState<MediaUploadOverlay> createState() => _MediaUploadOverlayState();
}

class _MediaUploadOverlayState extends ConsumerState<MediaUploadOverlay>
    with SingleTickerProviderStateMixin {
  /// 当前显示的进度（用于平滑动画）
  double _displayProgress = 0.0;

  /// 是否正在淡出（完成状态）
  bool _isFadingOut = false;

  /// 淡出动画控制器
  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    _fadeAnimation = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(parent: _fadeController, curve: Curves.easeOut),
    );
    _fadeController.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() {
          _isFadingOut = false;
        });
      }
    });
  }

  @override
  void dispose() {
    _fadeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 使用 select 精确订阅单个任务，避免不必要的重建
    final uploadTask = ref.watch(
      uploadTasksProvider.select((tasks) => tasks[widget.uploadTaskId]),
    );

    // 没有上传任务，不显示遮罩
    if (uploadTask == null && !_isFadingOut) {
      return const SizedBox.shrink();
    }

    final status = uploadTask != null
        ? _parseStatus(uploadTask.status)
        : UploadTaskStatus.completed;

    // 🔧 优化：进度 >= 100% 或状态 completed 时，立即开始淡出动画
    // 避免进度100%但状态还是uploading时播放按钮不显示的问题
    final shouldFadeOut = status == UploadTaskStatus.completed ||
        (uploadTask != null && uploadTask.progress >= 1.0);

    if (shouldFadeOut && !_isFadingOut) {
      // 先显示100%，然后淡出
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() {
            _displayProgress = 1.0;
            _isFadingOut = true;
          });
          _fadeController.forward(from: 0.0);
        }
      });
    }

    // 淡出完成后不显示
    if (_isFadingOut && _fadeController.isCompleted) {
      return const SizedBox.shrink();
    }

    final colors = ImDesignTokens.colorSchemeOf(context);

    Widget content = Positioned.fill(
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

    // 淡出动画
    if (_isFadingOut) {
      return FadeTransition(
        opacity: _fadeAnimation,
        child: content,
      );
    }

    return content;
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
    UploadTask? task,
    UploadTaskStatus status,
  ) {
    switch (status) {
      case UploadTaskStatus.pending:
      case UploadTaskStatus.processing:
        // 准备中也显示进度（0%）
        return _buildUploadingState(colors, task?.progress ?? 0.0);

      case UploadTaskStatus.uploading:
        return _buildUploadingState(colors, task?.progress ?? 0.0);

      case UploadTaskStatus.paused:
        return _buildPausedState();

      case UploadTaskStatus.failed:
        return _buildFailedState(context, colors, task?.errorMessage);

      case UploadTaskStatus.completed:
        // 完成状态显示100%进度
        return _buildUploadingState(colors, 1.0);
    }
  }

  /// 上传中状态（圆形进度条 + 百分比数字）
  Widget _buildUploadingState(ImColorScheme colors, double targetProgress) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: _displayProgress, end: targetProgress),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
      onEnd: () {
        _displayProgress = targetProgress;
      },
      builder: (context, animatedProgress, child) {
        final percentage = (animatedProgress * 100).toInt();
        return SizedBox(
          width: 56,
          height: 56,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // 圆形进度条
              SizedBox(
                width: 56,
                height: 56,
                child: CircularProgressIndicator(
                  value: animatedProgress > 0.01 ? animatedProgress : null,
                  strokeWidth: 3,
                  backgroundColor: Colors.white24,
                  color: Colors.white,
                ),
              ),
              // 百分比文字
              Text(
                '$percentage%',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 暂停状态（上传中断：显示重试图标，点击重新上传）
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
          Icons.refresh, // 使用刷新图标，表示"点击重新上传"
          color: Colors.white,
          size: 28,
        ),
      ),
    );

    if (widget.onResume != null) {
      return GestureDetector(
        onTap: widget.onResume,
        child: icon,
      );
    }
    return icon;
  }

  /// 失败状态（微信风格：红色圆圈 + 白色感叹号）
  Widget _buildFailedState(
      BuildContext context, ImColorScheme colors, String? errorMessage) {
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

    if (widget.onRetry != null) {
      return GestureDetector(
        onTap: widget.onRetry,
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
        return TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0.0, end: uploadTask.progress),
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
          builder: (context, progress, child) {
            return SizedBox(
              width: size,
              height: size,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                value: progress > 0.01 ? progress : null,
                color: Colors.white70,
              ),
            );
          },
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
