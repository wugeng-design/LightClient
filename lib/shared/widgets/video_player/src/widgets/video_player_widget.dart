import 'package:flutter/material.dart';

import '../core/video_player_controller.dart';
import '../core/video_player_engine.dart';
import '../core/video_player_overlay.dart';
import '../core/video_player_state.dart';
import '../core/video_source.dart';
import '../engines/media_kit_video_player_controller.dart';
import '../engines/webview_video_player_controller.dart';
import '../overlays/full_video_overlay.dart';
import '../overlays/minimal_video_overlay.dart';
import 'video_loading_overlay.dart';
import 'video_view.dart';

/// 统一视频播放器组件
///
/// 自动选择最佳引擎，提供统一的播放体验：
/// ```dart
/// VideoPlayerWidget(
///   source: VideoSource.hls('https://example.com/video.m3u8'),
///   autoPlay: true,
///   overlay: VideoPlayerOverlay.full(),
/// )
/// ```
class VideoPlayerWidget extends StatefulWidget {
  const VideoPlayerWidget({
    super.key,
    required this.source,
    this.engine = VideoPlayerEngine.auto,
    this.overlay = const FullVideoPlayerOverlay(),
    this.autoPlay = false,
    this.initialPosition,
    this.aspectRatio = 16 / 9,
    this.coverUrl,
    this.title,
    this.onProgress,
    this.onStateChanged,
    this.onControllerReady,
    this.onBack,
    this.onFullscreen,
  });

  /// 视频源
  final VideoSource source;

  /// 引擎选择
  final VideoPlayerEngine engine;

  /// 控制栏配置
  final VideoPlayerOverlay overlay;

  /// 是否自动播放
  final bool autoPlay;

  /// 初始播放位置
  final Duration? initialPosition;

  /// 宽高比
  final double aspectRatio;

  /// 封面图 URL（覆盖 source 中的封面）
  final String? coverUrl;

  /// 视频标题（完整控制栏顶部显示）
  final String? title;

  /// 播放进度回调
  final void Function(Duration position)? onProgress;

  /// 状态变化回调
  final void Function(VideoPlayerState state)? onStateChanged;

  /// 控制器就绪回调
  final void Function(VideoPlayerController controller)? onControllerReady;

  /// 返回按钮回调
  final VoidCallback? onBack;

  /// 全屏按钮回调
  final VoidCallback? onFullscreen;

  @override
  State<VideoPlayerWidget> createState() => _VideoPlayerWidgetState();
}

class _VideoPlayerWidgetState extends State<VideoPlayerWidget> {
  VideoPlayerController? _controller;
  bool _isInitializing = false;

  String? get _effectiveCoverUrl => widget.coverUrl ?? widget.source.coverUrl;

  @override
  void initState() {
    super.initState();
    // 不在 initState 中调用 _initializeController
    // 因为 _selectEngine 需要 Theme.of(context)，必须在 didChangeDependencies 后才能使用
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 首次或依赖变化时初始化控制器
    if (_controller == null && !_isInitializing) {
      _initializeController();
    }
  }

  @override
  void didUpdateWidget(covariant VideoPlayerWidget oldWidget) {
    super.didUpdateWidget(oldWidget);

    // 视频源变化时重新初始化
    if (_sourceChanged(oldWidget.source, widget.source)) {
      _disposeController();
      _initializeController();
    }
  }

  bool _sourceChanged(VideoSource oldSource, VideoSource newSource) {
    // 简单比较，实际可能需要更复杂的逻辑
    return oldSource.toString() != newSource.toString();
  }

  Future<void> _initializeController() async {
    if (_isInitializing) return;
    _isInitializing = true;

    try {
      // 选择引擎
      final engine = _selectEngine();
      _controller = _createController(engine);

      // 监听状态变化
      _controller!.stateStream.listen((state) {
        widget.onStateChanged?.call(state);

        // 进度回调
        if (state.isPlaying) {
          widget.onProgress?.call(state.position);
        }
      });

      // 初始化
      await _controller!.initialize(
        widget.source,
        autoPlay: widget.autoPlay,
        initialPosition: widget.initialPosition,
      );

      if (mounted) {
        setState(() {});
        widget.onControllerReady?.call(_controller!);
      }
    } catch (e) {
      debugPrint('VideoPlayerWidget: 初始化失败 $e');
    } finally {
      _isInitializing = false;
    }
  }

  VideoPlayerEngine _selectEngine() {
    if (widget.engine != VideoPlayerEngine.auto) {
      return widget.engine;
    }

    return VideoPlayerEngineSelector.select(
      platform: Theme.of(context).platform,
      source: widget.source,
    );
  }

  VideoPlayerController _createController(VideoPlayerEngine engine) {
    return switch (engine) {
      VideoPlayerEngine.webview => WebViewVideoPlayerController(),
      VideoPlayerEngine.mediaKit => MediaKitVideoPlayerController(),
      VideoPlayerEngine.auto => WebViewVideoPlayerController(), // 默认 WebView
    };
  }

  Future<void> _disposeController() async {
    await _controller?.dispose();
    _controller = null;
  }

  Future<void> _retry() async {
    _disposeController();
    _initializeController();
  }

  @override
  void dispose() {
    _disposeController();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: widget.aspectRatio,
      child: Container(
        color: Colors.black,
        child: _controller == null
            ? _buildInitialLoading()
            : _buildPlayer(),
      ),
    );
  }

  Widget _buildInitialLoading() {
    return Stack(
      fit: StackFit.expand,
      children: [
        // 封面图
        if (_effectiveCoverUrl != null)
          Image.network(
            _effectiveCoverUrl!,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const SizedBox.expand(),
          ),
        // 加载指示器
        Container(
          color: Colors.black.withValues(alpha: 0.5),
          child: const Center(
            child: CircularProgressIndicator(color: Colors.white),
          ),
        ),
      ],
    );
  }

  Widget _buildPlayer() {
    return StreamBuilder<VideoPlayerState>(
      stream: _controller!.stateStream,
      initialData: _controller!.state,
      builder: (context, snapshot) {
        final state = snapshot.data ?? _controller!.state;

        return Stack(
          fit: StackFit.expand,
          children: [
            // 视频渲染层（引擎已自带控件）
            VideoView(
              controller: _controller!,
              coverUrl: _effectiveCoverUrl,
              aspectRatio: widget.aspectRatio,
            ),

            // 加载/错误覆盖层
            VideoLoadingOverlay(
              state: state,
              coverUrl: _effectiveCoverUrl,
              onRetry: _retry,
            ),

            // 注意：不再渲染 Flutter overlay，使用引擎原生控件
            // WebView: HTML5 video controls
            // MediaKit: AdaptiveVideoControls
          ],
        );
      },
    );
  }

  Widget _buildControlsOverlay(VideoPlayerState state) {
    return switch (widget.overlay) {
      final FullVideoPlayerOverlay config => _buildFullControls(config),
      final MinimalVideoPlayerOverlay config => _buildMinimalControls(config),
      NoVideoPlayerOverlay(:final showPlayButtonOnTap) =>
        showPlayButtonOnTap ? _buildTapToPlay(state) : const SizedBox.shrink(),
      CustomVideoPlayerOverlay(:final builder) =>
        builder(context, _controller!),
    };
  }

  /// 完整控制栏
  Widget _buildFullControls(FullVideoPlayerOverlay config) {
    return FullVideoOverlay(
      controller: _controller!,
      config: config,
      title: widget.title,
      onBack: widget.onBack,
      onFullscreen: widget.onFullscreen,
    );
  }

  /// 简约控制栏
  Widget _buildMinimalControls(MinimalVideoPlayerOverlay config) {
    return MinimalVideoOverlay(
      controller: _controller!,
      config: config,
    );
  }

  /// 点击播放
  Widget _buildTapToPlay(VideoPlayerState state) {
    if (state.isLoading || state.isBuffering || state.hasError) {
      return const SizedBox.shrink();
    }

    return GestureDetector(
      onTap: () => _controller?.togglePlay(),
      behavior: HitTestBehavior.opaque,
      child: Container(
        color: Colors.transparent,
        child: state.isPlaying
            ? const SizedBox.shrink()
            : Center(
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(32),
                  ),
                  child: const Icon(
                    Icons.play_arrow,
                    size: 40,
                    color: Colors.white,
                  ),
                ),
              ),
      ),
    );
  }
}
