import 'package:flutter/material.dart';

import '../core/video_source.dart';
import 'video_player_fullscreen.dart';

/// 视频缩略图组件
///
/// 用于 IM 视频消息等场景：
/// - 显示视频封面图
/// - 中央播放按钮
/// - 可选时长显示
/// - 点击进入全屏播放
///
/// ```dart
/// VideoThumbnail(
///   source: VideoSource.url(videoUrl),
///   coverUrl: thumbnailUrl,
///   duration: Duration(seconds: 120),
///   onTap: () => openFullscreen(),
/// )
/// ```
class VideoThumbnail extends StatelessWidget {
  const VideoThumbnail({
    super.key,
    required this.source,
    this.coverUrl,
    this.duration,
    this.width,
    this.height,
    this.aspectRatio = 16 / 9,
    this.borderRadius = 8.0,
    this.onTap,
    this.autoOpenFullscreen = true,
  });

  /// 视频源
  final VideoSource source;

  /// 封面图 URL
  final String? coverUrl;

  /// 视频时长
  final Duration? duration;

  /// 宽度（如果不指定则自适应）
  final double? width;

  /// 高度（如果不指定则根据宽高比计算）
  final double? height;

  /// 宽高比
  final double aspectRatio;

  /// 圆角
  final double borderRadius;

  /// 点击回调（如果为 null 且 autoOpenFullscreen 为 true，则自动打开全屏）
  final VoidCallback? onTap;

  /// 是否自动打开全屏播放（当 onTap 为 null 时生效）
  final bool autoOpenFullscreen;

  String? get _effectiveCoverUrl => coverUrl ?? source.coverUrl;

  @override
  Widget build(BuildContext context) {
    Widget child = AspectRatio(
      aspectRatio: aspectRatio,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.black,
          borderRadius: BorderRadius.circular(borderRadius),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 封面图
            _buildCover(),
            // 播放按钮
            _buildPlayButton(),
            // 时长标签
            if (duration != null) _buildDurationLabel(),
          ],
        ),
      ),
    );

    // 固定尺寸
    if (width != null || height != null) {
      child = SizedBox(
        width: width,
        height: height,
        child: child,
      );
    }

    // 点击处理
    return GestureDetector(
      onTap: () => _handleTap(context),
      child: child,
    );
  }

  void _handleTap(BuildContext context) {
    if (onTap != null) {
      onTap!();
    } else if (autoOpenFullscreen) {
      VideoPlayerFullScreen.open(
        context,
        source: source,
        coverUrl: _effectiveCoverUrl,
      );
    }
  }

  Widget _buildCover() {
    if (_effectiveCoverUrl == null || _effectiveCoverUrl!.isEmpty) {
      return Container(
        color: Colors.grey.shade900,
        child: const Center(
          child: Icon(
            Icons.videocam,
            color: Colors.white38,
            size: 48,
          ),
        ),
      );
    }

    return Image.network(
      _effectiveCoverUrl!,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => Container(
        color: Colors.grey.shade900,
        child: const Center(
          child: Icon(
            Icons.broken_image,
            color: Colors.white38,
            size: 48,
          ),
        ),
      ),
      loadingBuilder: (context, child, loadingProgress) {
        if (loadingProgress == null) return child;
        return Container(
          color: Colors.grey.shade900,
          child: const Center(
            child: CircularProgressIndicator(
              color: Colors.white38,
              strokeWidth: 2,
            ),
          ),
        );
      },
    );
  }

  Widget _buildPlayButton() {
    return Center(
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(24),
        ),
        child: const Icon(
          Icons.play_arrow,
          color: Colors.white,
          size: 32,
        ),
      ),
    );
  }

  Widget _buildDurationLabel() {
    return Positioned(
      right: 8,
      bottom: 8,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          _formatDuration(duration!),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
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
