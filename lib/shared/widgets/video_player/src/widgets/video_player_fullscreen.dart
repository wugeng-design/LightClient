import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/video_player_overlay.dart';
import '../core/video_source.dart';
import 'video_player_widget.dart';

/// 全屏视频播放页面
///
/// 用于 IM 视频消息的全屏播放：
/// - 自动横屏（可选）
/// - 自动播放
/// - 完整控制栏
/// - 返回按钮关闭
///
/// ```dart
/// // 方式一：静态方法打开
/// VideoPlayerFullScreen.open(
///   context,
///   source: VideoSource.url(videoUrl),
/// );
///
/// // 方式二：路由导航
/// Navigator.push(
///   context,
///   MaterialPageRoute(
///     builder: (_) => VideoPlayerFullScreen(source: source),
///   ),
/// );
/// ```
class VideoPlayerFullScreen extends StatefulWidget {
  const VideoPlayerFullScreen({
    super.key,
    required this.source,
    this.coverUrl,
    this.title,
    this.autoPlay = true,
    this.initialPosition,
    this.forceLandscape = false,
    this.overlay,
  });

  /// 视频源
  final VideoSource source;

  /// 封面图 URL
  final String? coverUrl;

  /// 视频标题
  final String? title;

  /// 是否自动播放
  final bool autoPlay;

  /// 初始播放位置
  final Duration? initialPosition;

  /// 是否强制横屏
  final bool forceLandscape;

  /// 控制栏配置（默认完整控制栏）
  final VideoPlayerOverlay? overlay;

  /// 打开全屏播放页面
  static Future<void> open(
    BuildContext context, {
    required VideoSource source,
    String? coverUrl,
    String? title,
    bool autoPlay = true,
    Duration? initialPosition,
    bool forceLandscape = false,
    VideoPlayerOverlay? overlay,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => VideoPlayerFullScreen(
          source: source,
          coverUrl: coverUrl,
          title: title,
          autoPlay: autoPlay,
          initialPosition: initialPosition,
          forceLandscape: forceLandscape,
          overlay: overlay,
        ),
      ),
    );
  }

  @override
  State<VideoPlayerFullScreen> createState() => _VideoPlayerFullScreenState();
}

class _VideoPlayerFullScreenState extends State<VideoPlayerFullScreen> {
  @override
  void initState() {
    super.initState();
    _enterFullScreen();
  }

  @override
  void dispose() {
    _exitFullScreen();
    super.dispose();
  }

  void _enterFullScreen() {
    // 隐藏系统 UI
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

    // 强制横屏（如果配置）
    if (widget.forceLandscape) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    }
  }

  void _exitFullScreen() {
    // 恢复系统 UI
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: SystemUiOverlay.values,
    );

    // 恢复屏幕方向
    if (widget.forceLandscape) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    }
  }

  void _close() {
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        top: false,
        bottom: false,
        child: VideoPlayerWidget(
          source: widget.source,
          coverUrl: widget.coverUrl,
          title: widget.title,
          autoPlay: widget.autoPlay,
          initialPosition: widget.initialPosition,
          overlay: widget.overlay ?? const FullVideoPlayerOverlay(),
          onBack: _close,
          // 全屏页面内不需要再次全屏按钮
          onFullscreen: null,
        ),
      ),
    );
  }
}
