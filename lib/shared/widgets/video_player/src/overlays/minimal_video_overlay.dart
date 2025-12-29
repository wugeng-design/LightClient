import 'package:flutter/material.dart';

import '../core/video_player_controller.dart';
import '../core/video_player_overlay.dart';
import '../core/video_player_state.dart';

/// 简约视频控制栏
///
/// 适用于视频消息等轻量场景：
/// - 中央大播放按钮（点击播放/暂停）
/// - 底部细进度条（可选）
class MinimalVideoOverlay extends StatefulWidget {
  const MinimalVideoOverlay({
    super.key,
    required this.controller,
    required this.config,
  });

  final VideoPlayerController controller;
  final MinimalVideoPlayerOverlay config;

  @override
  State<MinimalVideoOverlay> createState() => _MinimalVideoOverlayState();
}

class _MinimalVideoOverlayState extends State<MinimalVideoOverlay> {
  bool _showPlayButton = true;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<VideoPlayerState>(
      stream: widget.controller.stateStream,
      initialData: widget.controller.state,
      builder: (context, snapshot) {
        final state = snapshot.data ?? widget.controller.state;

        // 加载/错误状态不显示控制栏
        if (state.isLoading || state.isBuffering || state.hasError) {
          return const SizedBox.shrink();
        }

        return Stack(
          children: [
            // 点击区域
            _buildTapArea(state),
            // 进度条
            if (widget.config.showProgressBar)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: _buildProgressBar(state),
              ),
          ],
        );
      },
    );
  }

  Widget _buildTapArea(VideoPlayerState state) {
    return GestureDetector(
      onTap: () {
        if (state.isPlaying) {
          // 播放中点击：暂停并显示按钮
          widget.controller.pause();
          setState(() => _showPlayButton = true);
        } else {
          // 暂停时点击：播放并隐藏按钮
          widget.controller.play();
          setState(() => _showPlayButton = false);
        }
      },
      behavior: HitTestBehavior.opaque,
      child: Container(
        color: Colors.transparent,
        child: Center(
          child: AnimatedOpacity(
            opacity: _shouldShowButton(state) ? 1.0 : 0.0,
            duration: const Duration(milliseconds: 200),
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(28),
              ),
              child: Icon(
                state.isPlaying ? Icons.pause : Icons.play_arrow,
                color: Colors.white,
                size: 32,
              ),
            ),
          ),
        ),
      ),
    );
  }

  bool _shouldShowButton(VideoPlayerState state) {
    // 暂停时始终显示
    if (!state.isPlaying) return true;
    // 播放时根据状态决定
    return _showPlayButton;
  }

  Widget _buildProgressBar(VideoPlayerState state) {
    final progress = state.duration.inMilliseconds > 0
        ? state.position.inMilliseconds / state.duration.inMilliseconds
        : 0.0;

    return SizedBox(
      height: 3,
      child: Stack(
        children: [
          // 背景
          Container(
            color: Colors.white.withValues(alpha: 0.3),
          ),
          // 缓冲进度
          FractionallySizedBox(
            widthFactor: state.bufferedProgress.clamp(0.0, 1.0),
            child: Container(
              color: Colors.white.withValues(alpha: 0.5),
            ),
          ),
          // 播放进度
          FractionallySizedBox(
            widthFactor: progress.clamp(0.0, 1.0),
            child: Container(
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}
