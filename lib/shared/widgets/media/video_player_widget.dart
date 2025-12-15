import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:chewie/chewie.dart';
import 'package:video_player/video_player.dart';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:crypto/crypto.dart';
import 'dart:convert';

import '../../../core/http/http_client_adapter_io.dart'
    if (dart.library.html) '../../../core/http/http_client_adapter_stub.dart';

/// 视频播放器组件
///
/// 功能:
/// - 支持网络视频播放
/// - 自动下载到本地缓存后播放（解决自签名 SSL 问题）
/// - 播放控制(播放、暂停、进度条)
/// - 全屏支持（点击全屏按钮自动横屏）
/// - 倍速播放
/// - 记录观看进度(可选)
class VideoPlayerWidget extends StatefulWidget {
  const VideoPlayerWidget({
    super.key,
    required this.videoUrl,
    this.onProgressChanged,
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

  /// 会话 ID（用于按会话聚合元数据缓存）
  final String? conversationId;

  /// 进度变化回调 (秒)
  final void Function(Duration position)? onProgressChanged;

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
  bool _isDownloading = false;
  double _downloadProgress = 0.0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initializePlayer();
  }

  /// 生成视频缓存文件名（基于 URL hash）
  String _getCacheFileName(String url) {
    final hash = md5.convert(utf8.encode(url)).toString();
    final ext = url.split('.').last.split('?').first;
    return 'video_$hash.$ext';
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

  /// 检查是否需要下载（HTTPS 自签名证书问题）
  bool _needsDownload(String url) {
    // 本地文件不需要下载
    if (url.startsWith('file://') || url.startsWith('/')) {
      return false;
    }
    // HTTPS 需要下载（原生播放器不支持自签名证书）
    if (url.startsWith('https://')) {
      return true;
    }
    // HTTP 可以直接播放
    return false;
  }

  /// 下载视频到本地缓存
  Future<String> _downloadVideo(String url) async {
    final cacheDir = await getTemporaryDirectory();
    final fileName = _getCacheFileName(url);
    final localPath = '${cacheDir.path}/video_cache/$fileName';
    final file = File(localPath);

    // 如果已缓存，直接返回
    if (await file.exists()) {
      debugPrint('🎬 VideoPlayerWidget: 使用缓存 $localPath');
      return localPath;
    }

    // 创建目录
    await file.parent.create(recursive: true);

    // 下载视频
    setState(() {
      _isDownloading = true;
      _downloadProgress = 0.0;
    });

    debugPrint('🎬 VideoPlayerWidget: 开始下载 $url');

    final dio = Dio();
    // 配置信任自签名证书（与项目其他 HTTP 请求一致）
    dio.httpClientAdapter = createTrustAllCertAdapter();

    await dio.download(
      url,
      localPath,
      onReceiveProgress: (received, total) {
        if (total != -1 && mounted) {
          setState(() {
            _downloadProgress = received / total;
          });
        }
      },
    );

    debugPrint('🎬 VideoPlayerWidget: 下载完成 $localPath');

    if (mounted) {
      setState(() {
        _isDownloading = false;
      });
    }

    return localPath;
  }

  Future<void> _initializePlayer() async {
    try {
      String videoSource = widget.videoUrl;

      // 如果是 HTTPS，先下载到本地（解决自签名证书问题）
      if (_needsDownload(widget.videoUrl)) {
        videoSource = await _downloadVideo(widget.videoUrl);
        _videoPlayerController = VideoPlayerController.file(File(videoSource));
      } else if (widget.videoUrl.startsWith('/')) {
        // 本地文件路径
        _videoPlayerController = VideoPlayerController.file(File(widget.videoUrl));
      } else {
        // HTTP 或其他可以直接播放
        _videoPlayerController = VideoPlayerController.networkUrl(
          Uri.parse(widget.videoUrl),
        );
      }

      await _videoPlayerController.initialize();

      if (!mounted) return;

      // 跳转到初始位置
      if (widget.initialPosition != null) {
        await _videoPlayerController.seekTo(widget.initialPosition!);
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
    } catch (e) {
      setState(() {
        _error = e.toString();
      });
    }
  }

  @override
  void dispose() {
    _chewieController?.dispose();
    _videoPlayerController.dispose();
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
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_isDownloading) ...[
              // 下载进度
              SizedBox(
                width: 60,
                height: 60,
                child: CircularProgressIndicator(
                  value: _downloadProgress > 0 ? _downloadProgress : null,
                  color: Colors.white,
                  strokeWidth: 3,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '下载中 ${(_downloadProgress * 100).toInt()}%',
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ] else ...[
              const CircularProgressIndicator(color: Colors.white),
              const SizedBox(height: 12),
              const Text(
                '加载中...',
                style: TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ],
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
