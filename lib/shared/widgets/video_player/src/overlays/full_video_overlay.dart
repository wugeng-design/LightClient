import 'dart:async';

import 'package:flutter/material.dart';

import '../core/video_player_controller.dart';
import '../core/video_player_overlay.dart';
import '../core/video_player_state.dart';

/// 完整视频控制栏
///
/// 包含：
/// - 顶部：返回按钮、标题
/// - 中央：播放/暂停按钮、快进快退
/// - 底部：进度条、时间、清晰度、倍速、全屏
class FullVideoOverlay extends StatefulWidget {
  const FullVideoOverlay({
    super.key,
    required this.controller,
    required this.config,
    this.title,
    this.onBack,
    this.onFullscreen,
  });

  final VideoPlayerController controller;
  final FullVideoPlayerOverlay config;
  final String? title;
  final VoidCallback? onBack;
  final VoidCallback? onFullscreen;

  @override
  State<FullVideoOverlay> createState() => _FullVideoOverlayState();
}

class _FullVideoOverlayState extends State<FullVideoOverlay> {
  bool _visible = true;
  Timer? _hideTimer;
  double _currentSpeed = 1.0;

  static const _speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

  @override
  void initState() {
    super.initState();
    _startHideTimer();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  void _startHideTimer() {
    _hideTimer?.cancel();
    _hideTimer = Timer(widget.config.autoHideDuration, () {
      if (mounted && widget.controller.state.isPlaying) {
        setState(() => _visible = false);
      }
    });
  }

  void _showControls() {
    setState(() => _visible = true);
    _startHideTimer();
  }

  void _toggleVisibility() {
    if (_visible) {
      setState(() => _visible = false);
      _hideTimer?.cancel();
    } else {
      _showControls();
    }
  }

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

        return GestureDetector(
          onTap: _toggleVisibility,
          behavior: HitTestBehavior.opaque,
          child: AnimatedOpacity(
            opacity: _visible ? 1.0 : 0.0,
            duration: const Duration(milliseconds: 200),
            child: IgnorePointer(
              ignoring: !_visible,
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black54,
                      Colors.transparent,
                      Colors.transparent,
                      Colors.black54,
                    ],
                    stops: [0.0, 0.2, 0.8, 1.0],
                  ),
                ),
                child: Column(
                  children: [
                    _buildTopBar(),
                    const Spacer(),
                    _buildCenterControls(state),
                    const Spacer(),
                    _buildBottomBar(state),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTopBar() {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          children: [
            if (widget.onBack != null)
              IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: widget.onBack,
              ),
            if (widget.title != null)
              Expanded(
                child: Text(
                  widget.title!,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCenterControls(VideoPlayerState state) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // 快退
        IconButton(
          icon: const Icon(Icons.replay_10, color: Colors.white, size: 36),
          onPressed: () {
            widget.controller.rewind(10);
            _showControls();
          },
        ),
        const SizedBox(width: 32),
        // 播放/暂停
        GestureDetector(
          onTap: () {
            widget.controller.togglePlay();
            _showControls();
          },
          child: Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(32),
            ),
            child: Icon(
              state.isPlaying ? Icons.pause : Icons.play_arrow,
              color: Colors.white,
              size: 40,
            ),
          ),
        ),
        const SizedBox(width: 32),
        // 快进
        IconButton(
          icon: const Icon(Icons.forward_10, color: Colors.white, size: 36),
          onPressed: () {
            widget.controller.forward(10);
            _showControls();
          },
        ),
      ],
    );
  }

  Widget _buildBottomBar(VideoPlayerState state) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 进度条
            if (widget.config.showProgressBar) _buildProgressBar(state),
            const SizedBox(height: 8),
            // 控制按钮行
            Row(
              children: [
                // 时间
                Text(
                  '${_formatDuration(state.position)} / ${_formatDuration(state.duration)}',
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
                const Spacer(),
                // 倍速选择
                if (widget.config.showSpeedSelector)
                  _buildSpeedButton(),
                // 全屏按钮
                if (widget.config.showFullscreenButton && widget.onFullscreen != null)
                  IconButton(
                    icon: const Icon(Icons.fullscreen, color: Colors.white),
                    onPressed: widget.onFullscreen,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProgressBar(VideoPlayerState state) {
    final progress = state.duration.inMilliseconds > 0
        ? state.position.inMilliseconds / state.duration.inMilliseconds
        : 0.0;

    return GestureDetector(
      onHorizontalDragStart: (_) => _hideTimer?.cancel(),
      onHorizontalDragEnd: (_) => _startHideTimer(),
      onHorizontalDragUpdate: (details) {
        final box = context.findRenderObject() as RenderBox;
        final width = box.size.width - 32; // padding
        final ratio = (details.localPosition.dx / width).clamp(0.0, 1.0);
        final position = Duration(
          milliseconds: (state.duration.inMilliseconds * ratio).round(),
        );
        widget.controller.seek(position);
      },
      onTapDown: (details) {
        final box = context.findRenderObject() as RenderBox;
        final width = box.size.width - 32;
        final ratio = (details.localPosition.dx / width).clamp(0.0, 1.0);
        final position = Duration(
          milliseconds: (state.duration.inMilliseconds * ratio).round(),
        );
        widget.controller.seek(position);
        _showControls();
      },
      child: Container(
        height: 24,
        alignment: Alignment.center,
        child: Stack(
          alignment: Alignment.centerLeft,
          children: [
            // 背景轨道
            Container(
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            // 缓冲进度
            FractionallySizedBox(
              widthFactor: state.bufferedProgress.clamp(0.0, 1.0),
              child: Container(
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white38,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            // 播放进度
            FractionallySizedBox(
              widthFactor: progress.clamp(0.0, 1.0),
              child: Container(
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            // 拖动手柄
            FractionallySizedBox(
              widthFactor: progress.clamp(0.0, 1.0),
              alignment: Alignment.centerLeft,
              child: Align(
                alignment: Alignment.centerRight,
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSpeedButton() {
    return PopupMenuButton<double>(
      initialValue: _currentSpeed,
      onSelected: (speed) {
        setState(() => _currentSpeed = speed);
        widget.controller.setSpeed(speed);
        _showControls();
      },
      itemBuilder: (context) => _speeds
          .map((speed) => PopupMenuItem(
                value: speed,
                child: Text(
                  '${speed}x',
                  style: TextStyle(
                    fontWeight:
                        speed == _currentSpeed ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
              ))
          .toList(),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Text(
          '${_currentSpeed}x',
          style: const TextStyle(color: Colors.white, fontSize: 12),
        ),
      ),
    );
  }

  String _formatDuration(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);

    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }
}
