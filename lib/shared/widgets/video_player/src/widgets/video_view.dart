import 'package:flutter/material.dart';

import '../core/video_player_controller.dart';
import '../core/video_player_state.dart';

/// 视频渲染视图
///
/// 负责显示视频内容，根据控制器状态自动切换显示：
/// - 封面图（未播放时）
/// - 引擎渲染内容（播放时）
/// - 黑色背景（无内容时）
class VideoView extends StatelessWidget {
  const VideoView({
    super.key,
    required this.controller,
    this.coverUrl,
    this.aspectRatio = 16 / 9,
    this.backgroundColor = Colors.black,
    this.showCoverWhenPaused = false,
  });

  /// 视频播放器控制器
  final VideoPlayerController controller;

  /// 封面图 URL
  final String? coverUrl;

  /// 宽高比
  final double aspectRatio;

  /// 背景色
  final Color backgroundColor;

  /// 暂停时是否显示封面图
  final bool showCoverWhenPaused;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: aspectRatio,
      child: Container(
        color: backgroundColor,
        child: StreamBuilder<VideoPlayerState>(
          stream: controller.stateStream,
          initialData: controller.state,
          builder: (context, snapshot) {
            final state = snapshot.data ?? controller.state;
            return _buildContent(state);
          },
        ),
      ),
    );
  }

  Widget _buildContent(VideoPlayerState state) {
    // 未初始化或正在加载时显示封面
    if (!state.isInitialized || state.isLoading) {
      return _buildCover();
    }

    // 暂停时根据配置决定是否显示封面
    if (state.isPaused && showCoverWhenPaused) {
      return Stack(
        fit: StackFit.expand,
        children: [
          _buildEngineWidget(),
          _buildCover(opacity: 0.3),
        ],
      );
    }

    // 播放时显示引擎内容
    return _buildEngineWidget();
  }

  Widget _buildEngineWidget() {
    final engineWidget = controller.engineWidget;
    if (engineWidget != null) {
      return engineWidget;
    }
    // 引擎无特定 Widget 时显示黑色背景
    return const SizedBox.expand();
  }

  Widget _buildCover({double opacity = 1.0}) {
    if (coverUrl == null || coverUrl!.isEmpty) {
      return const SizedBox.expand();
    }

    return Opacity(
      opacity: opacity,
      child: Image.network(
        coverUrl!,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => const SizedBox.expand(),
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return const Center(
            child: CircularProgressIndicator(
              color: Colors.white54,
              strokeWidth: 2,
            ),
          );
        },
      ),
    );
  }
}
