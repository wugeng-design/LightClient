import 'package:flutter/material.dart';

import '../core/video_player_state.dart';

/// 视频加载状态覆盖层
///
/// 显示加载中、缓冲中、错误等状态
class VideoLoadingOverlay extends StatelessWidget {
  const VideoLoadingOverlay({
    super.key,
    required this.state,
    this.coverUrl,
    this.onRetry,
    this.loadingText = '加载中...',
    this.bufferingText = '缓冲中...',
  });

  /// 当前播放器状态
  final VideoPlayerState state;

  /// 封面图 URL
  final String? coverUrl;

  /// 重试回调
  final VoidCallback? onRetry;

  /// 加载中文案
  final String loadingText;

  /// 缓冲中文案
  final String bufferingText;

  @override
  Widget build(BuildContext context) {
    // 只在特定状态下显示覆盖层
    if (!_shouldShow) {
      return const SizedBox.shrink();
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        // 背景（封面图或半透明黑色）
        _buildBackground(),
        // 状态指示器
        _buildIndicator(),
      ],
    );
  }

  bool get _shouldShow {
    return state.isLoading || state.isBuffering || state.hasError;
  }

  Widget _buildBackground() {
    return Container(
      color: Colors.black.withValues(alpha: 0.6),
      child: coverUrl != null && coverUrl!.isNotEmpty
          ? Opacity(
              opacity: 0.3,
              child: Image.network(
                coverUrl!,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const SizedBox.expand(),
              ),
            )
          : null,
    );
  }

  Widget _buildIndicator() {
    if (state.hasError) {
      return _buildError();
    }

    if (state.isLoading) {
      return _buildLoading(loadingText);
    }

    if (state.isBuffering) {
      return _buildLoading(bufferingText);
    }

    return const SizedBox.shrink();
  }

  Widget _buildLoading(String text) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(
            color: Colors.white,
            strokeWidth: 3,
          ),
          const SizedBox(height: 16),
          Text(
            text,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline,
              size: 48,
              color: Colors.white,
            ),
            const SizedBox(height: 16),
            const Text(
              '视频加载失败',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w500,
              ),
            ),
            if (state.errorMessage != null) ...[
              const SizedBox(height: 8),
              Text(
                state.errorMessage!,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 12,
                ),
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            if (onRetry != null) ...[
              const SizedBox(height: 20),
              TextButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh, color: Colors.white),
                label: const Text(
                  '重试',
                  style: TextStyle(color: Colors.white),
                ),
                style: TextButton.styleFrom(
                  backgroundColor: Colors.white24,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
