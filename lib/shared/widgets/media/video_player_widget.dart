import 'dart:io';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:chewie/chewie.dart';
import 'package:video_player/video_player.dart';
import 'package:path_provider/path_provider.dart';
import 'package:crypto/crypto.dart';

/// 视频播放器组件
///
/// 功能:
/// - 支持网络视频流式播放（无需下载）
/// - 支持本地文件播放
/// - 播放控制(播放、暂停、进度条)
/// - 全屏支持（点击全屏按钮自动横屏）
/// - 倍速播放
/// - 记录观看进度(可选)
class VideoPlayerWidget extends StatefulWidget {
  const VideoPlayerWidget({
    super.key,
    required this.videoUrl,
    this.cacheKey,
    this.localFilePath,
    this.onProgressChanged,
    this.onLocalFileNotFound,
    this.initialPosition,
    this.autoPlay = false,
    this.showControls = true,
    this.aspectRatio,
    this.allowFullScreen = true,
    this.allowPlaybackSpeedChanging = true,
    this.conversationId,
  });

  /// 视频 URL
  final String videoUrl;

  /// 缓存 key（用于 presigned URL 场景）
  ///
  /// Presigned URL 每次请求都不同（签名、时间戳），不能直接用于缓存
  /// 传入稳定的 cacheKey（如文件 md5）可确保缓存命中
  final String? cacheKey;

  /// 本地文件路径（发送的媒体消息）
  ///
  /// 如果提供且文件存在，优先使用本地文件播放，避免：
  /// - 服务器处理延迟导致的加载失败
  /// - 不必要的网络请求
  final String? localFilePath;

  /// 会话 ID（用于按会话聚合元数据缓存）
  final String? conversationId;

  /// 进度变化回调 (秒)
  final void Function(Duration position)? onProgressChanged;

  /// 本地文件不存在回调
  ///
  /// 当 localFilePath 指定的文件不存在时触发，
  /// 父组件可以在此回调中清理数据库中的 localFilePath，
  /// 避免下次仍尝试加载不存在的本地文件。
  final VoidCallback? onLocalFileNotFound;

  /// 初始播放位置 (秒)
  final Duration? initialPosition;

  /// 自动播放
  final bool autoPlay;

  /// 显示控制栏
  final bool showControls;

  /// 宽高比 (null 时自动)
  final double? aspectRatio;

  /// 允许全屏
  final bool allowFullScreen;

  /// 允许倍速播放
  final bool allowPlaybackSpeedChanging;

  @override
  State<VideoPlayerWidget> createState() => _VideoPlayerWidgetState();
}

class _VideoPlayerWidgetState extends State<VideoPlayerWidget> {
  late VideoPlayerController _videoPlayerController;
  ChewieController? _chewieController;
  bool _isInitialized = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initializePlayer();
  }

  /// 保存视频元数据到缓存（供消息列表使用）
  ///
  /// 按会话聚合存储到 video_metadata/<conversationHash>.json
  Future<void> _saveMetadataCache(String url, Duration duration) async {
    try {
      final urlHash = md5.convert(utf8.encode(url)).toString();
      final cacheDir = await getTemporaryDirectory();

      // 按会话 ID 分组
      final conversationId = widget.conversationId ?? 'unknown';
      final fileKey = md5.convert(utf8.encode(conversationId)).toString().substring(0, 8);
      final cacheFile = File('${cacheDir.path}/video_metadata/$fileKey.json');
      await cacheFile.parent.create(recursive: true);

      Map<String, dynamic> data = {};

      // 读取现有数据
      if (await cacheFile.exists()) {
        final content = await cacheFile.readAsString();
        data = jsonDecode(content) as Map<String, dynamic>;
      }

      // 添加新条目
      data[urlHash] = {
        'durationMs': duration.inMilliseconds,
        'cachedAt': DateTime.now().toIso8601String(),
      };

      // 写回文件
      await cacheFile.writeAsString(jsonEncode(data));
      debugPrint('🎬 VideoPlayerWidget: 元数据已缓存到会话 $conversationId');
    } catch (e) {
      debugPrint('🎬 VideoPlayerWidget: 保存元数据缓存失败 $e');
    }
  }

  /// 设置 Chewie 控制器
  void _setupChewieController() {
    // 跳转到初始位置
    if (widget.initialPosition != null) {
      _videoPlayerController.seekTo(widget.initialPosition!);
    }

    _chewieController = ChewieController(
      videoPlayerController: _videoPlayerController,
      autoPlay: widget.autoPlay,
      looping: false,
      showControls: widget.showControls,
      aspectRatio: widget.aspectRatio ?? _videoPlayerController.value.aspectRatio,

      // 全屏配置
      allowFullScreen: widget.allowFullScreen,
      allowedScreenSleep: false, // 播放时保持屏幕常亮
      deviceOrientationsAfterFullScreen: [
        DeviceOrientation.portraitUp, // 退出全屏后恢复竖屏
      ],
      deviceOrientationsOnEnterFullScreen: [
        DeviceOrientation.landscapeLeft, // 进入全屏时横屏
        DeviceOrientation.landscapeRight,
      ],

      // 倍速配置
      allowPlaybackSpeedChanging: widget.allowPlaybackSpeedChanging,
      playbackSpeeds: widget.allowPlaybackSpeedChanging
          ? [0.5, 0.75, 1.0, 1.25, 1.5, 2.0]
          : [1.0],

      // 样式配置
      materialProgressColors: ChewieProgressColors(
        playedColor: Theme.of(context).colorScheme.primary,
        handleColor: Theme.of(context).colorScheme.primary,
        bufferedColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.3),
        backgroundColor: Colors.grey.shade300,
      ),

      // 加载占位符
      placeholder: Container(
        color: Colors.black,
        child: const Center(
          child: CircularProgressIndicator(color: Colors.white),
        ),
      ),

      // 错误处理
      errorBuilder: (context, errorMessage) {
        return Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 64, color: Colors.white),
              const SizedBox(height: 16),
              Text(
                '视频播放失败',
                style: const TextStyle(color: Colors.white),
              ),
              const SizedBox(height: 8),
              Text(
                errorMessage,
                style: const TextStyle(color: Colors.white70, fontSize: 12),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        );
      },
    );

    // 监听播放进度
    if (widget.onProgressChanged != null) {
      _videoPlayerController.addListener(() {
        if (_videoPlayerController.value.isPlaying) {
          widget.onProgressChanged!(_videoPlayerController.value.position);
        }
      });
    }

    // 保存视频元数据到缓存（供消息列表显示时长）
    final duration = _videoPlayerController.value.duration;
    if (duration.inMilliseconds > 0) {
      _saveMetadataCache(widget.videoUrl, duration);
    }

    setState(() {
      _isInitialized = true;
    });
  }

  Future<void> _initializePlayer() async {
    try {
      // 优先使用本地文件（发送的媒体消息）
      // 避免服务器处理延迟导致的加载失败
      if (widget.localFilePath != null && widget.localFilePath!.isNotEmpty) {
        final localPath = widget.localFilePath!.startsWith('file://')
            ? widget.localFilePath!.substring(7)
            : widget.localFilePath!;
        final localFile = File(localPath);
        if (await localFile.exists()) {
          debugPrint('🎬 VideoPlayerWidget: 优先使用本地文件 $localPath');
          _videoPlayerController = VideoPlayerController.file(localFile);
          await _videoPlayerController.initialize();
          if (!mounted) return;
          _setupChewieController();
          return;
        } else {
          debugPrint('🎬 VideoPlayerWidget: 本地文件不存在，使用远程URL');
          // 通知父组件清理数据库中的 localFilePath
          widget.onLocalFileNotFound?.call();
        }
      }

      // 本地文件路径
      if (widget.videoUrl.startsWith('/')) {
        _videoPlayerController = VideoPlayerController.file(File(widget.videoUrl));
      } else {
        // 网络 URL - 流式播放（支持 HTTP 和 HTTPS）
        debugPrint('🎬 VideoPlayerWidget: 流式播放 ${widget.videoUrl}');
        _videoPlayerController = VideoPlayerController.networkUrl(
          Uri.parse(widget.videoUrl),
        );
      }

      await _videoPlayerController.initialize();

      if (!mounted) return;

      _setupChewieController();
    } catch (e) {
      debugPrint('🎬 VideoPlayerWidget: 播放初始化失败 $e');
      setState(() {
        _error = e.toString();
      });
    }
  }

  @override
  void dispose() {
    _chewieController?.dispose();
    // 只有在已初始化时才 dispose（避免访问未初始化的 late 字段）
    if (_isInitialized) {
      _videoPlayerController.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return _buildError();
    }

    if (!_isInitialized) {
      return _buildLoading();
    }

    return AspectRatio(
      aspectRatio: widget.aspectRatio ?? _videoPlayerController.value.aspectRatio,
      child: Chewie(controller: _chewieController!),
    );
  }

  Widget _buildLoading() {
    return Container(
      color: Colors.black,
      height: 226,
      child: const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: Colors.white),
            SizedBox(height: 12),
            Text(
              '加载中...',
              style: TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildError() {
    return Container(
      color: Colors.black87,
      height: 226,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.white),
              const SizedBox(height: 12),
              const Text(
                '视频加载失败',
                style: TextStyle(color: Colors.white, fontSize: 14),
              ),
              if (_error != null && _error!.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  _error!,
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              const SizedBox(height: 12),
              TextButton(
                onPressed: () {
                  setState(() {
                    _error = null;
                    _isInitialized = false;
                  });
                  _initializePlayer();
                },
                child: const Text('重试', style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
