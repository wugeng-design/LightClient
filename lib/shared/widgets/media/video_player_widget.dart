import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:chewie/chewie.dart';
import 'package:video_player/video_player.dart';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:crypto/crypto.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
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
  bool _isDownloading = false;
  double _downloadProgress = 0.0;
  String? _error;
  bool _usedCache = false; // 是否使用了缓存文件
  bool _hasRetriedCorruptedFile = false; // 是否已尝试过修复损坏文件

  @override
  void initState() {
    super.initState();
    _initializePlayer();
  }

  /// 生成视频缓存文件名
  ///
  /// 优先使用 cacheKey（稳定），否则使用 URL hash
  /// Presigned URL 每次都不同，使用 cacheKey 可确保缓存命中
  ///
  /// 注意：cacheKey 可能是完整 URL（如 attachment_r2://...），
  /// 需要 hash 转换才能作为合法文件名（URL 包含 ://?= 等非法字符）
  String _getCacheFileName(String url) {
    final String hash;
    if (widget.cacheKey != null && widget.cacheKey!.isNotEmpty) {
      // cacheKey 可能是完整 URL，需要 hash 才能用作文件名
      hash = md5.convert(utf8.encode(widget.cacheKey!)).toString();
    } else {
      // fallback: 使用 URL hash（不推荐用于 presigned URL）
      hash = md5.convert(utf8.encode(url)).toString();
    }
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

  /// 检查是否使用 WiFi 连接
  Future<bool> _isWifiConnected() async {
    try {
      final results = await Connectivity().checkConnectivity();
      return results.contains(ConnectivityResult.wifi) ||
          results.contains(ConnectivityResult.ethernet);
    } catch (e) {
      return true; // 检测失败时默认允许
    }
  }

  /// 显示非 WiFi 网络下载提示
  Future<bool> _showMobileDataWarning() async {
    if (!mounted) return false;

    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('流量提示'),
        content: const Text('当前使用移动数据网络，下载视频可能消耗较多流量。\n\n建议连接 WiFi 后再播放。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('继续下载'),
          ),
        ],
      ),
    );

    return result ?? false;
  }

  /// 下载视频到本地缓存
  ///
  /// [forceDownload] 为 true 时强制重新下载，忽略缓存
  Future<String> _downloadVideo(String url, {bool forceDownload = false}) async {
    final cacheDir = await getTemporaryDirectory();
    final fileName = _getCacheFileName(url);
    final localPath = '${cacheDir.path}/video_cache/$fileName';
    final file = File(localPath);

    // 强制下载时先删除旧缓存
    if (forceDownload && await file.exists()) {
      debugPrint('🎬 VideoPlayerWidget: 强制重新下载，删除旧缓存');
      await file.delete();
    }

    // 如果已缓存，验证文件有效性
    if (await file.exists()) {
      final fileSize = await file.length();
      // 视频文件至少应该大于 10KB，否则可能是损坏的
      if (fileSize > 10 * 1024) {
        debugPrint('🎬 VideoPlayerWidget: 使用缓存 $localPath (${fileSize ~/ 1024}KB)');
        _usedCache = true;
        return localPath;
      } else {
        // 文件太小，可能是损坏的，删除重新下载
        debugPrint('🎬 VideoPlayerWidget: 缓存文件无效 (${fileSize}B)，重新下载');
        await file.delete();
      }
    }

    _usedCache = false;

    // 需要下载，检查网络状态
    final isWifi = await _isWifiConnected();
    if (!isWifi) {
      // 非 WiFi 网络，提示用户
      final shouldContinue = await _showMobileDataWarning();
      if (!shouldContinue) {
        throw Exception('用户取消下载');
      }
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

    // 验证下载的文件
    final downloadedFile = File(localPath);
    final downloadedSize = await downloadedFile.length();
    if (downloadedSize < 10 * 1024) {
      // 文件太小，下载可能失败
      await downloadedFile.delete();
      throw Exception('下载的视频文件无效 (${downloadedSize}B)');
    }

    debugPrint('🎬 VideoPlayerWidget: 下载完成 $localPath (${downloadedSize ~/ 1024}KB)');

    if (mounted) {
      setState(() {
        _isDownloading = false;
      });
    }

    return localPath;
  }

  /// 设置 Chewie 控制器（从 _initializePlayer 提取，避免重复代码）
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

  Future<void> _initializePlayer({bool forceRedownload = false}) async {
    try {
      String videoSource = widget.videoUrl;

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

      // 如果是 HTTPS，先下载到本地（解决自签名证书问题）
      if (_needsDownload(widget.videoUrl)) {
        videoSource = await _downloadVideo(widget.videoUrl, forceDownload: forceRedownload);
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

      _setupChewieController();
    } catch (e) {
      debugPrint('🎬 VideoPlayerWidget: 播放初始化失败 $e');

      // 检测文件损坏错误（OSStatus -12848 等）
      final errorStr = e.toString();
      final isCorruptedError = errorStr.contains('-12848') ||
          errorStr.contains('已损坏') ||
          errorStr.contains('corrupted') ||
          errorStr.contains('无法打开');

      // 如果使用了缓存且是损坏错误，自动清理缓存重试一次
      if (_usedCache && isCorruptedError && !_hasRetriedCorruptedFile) {
        debugPrint('🎬 VideoPlayerWidget: 检测到缓存文件损坏，自动清理并重新下载');
        _hasRetriedCorruptedFile = true;
        // 重置状态
        setState(() {
          _isDownloading = false;
          _downloadProgress = 0.0;
        });
        // 强制重新下载
        _initializePlayer(forceRedownload: true);
        return;
      }

      setState(() {
        _error = errorStr;
      });
    }
  }

  /// 显示重试选项对话框
  Future<void> _showRetryDialog() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('视频加载失败'),
        content: const Text('是否清除缓存重新下载？\n\n清除缓存会重新下载视频文件，可能消耗较多流量。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('直接重试'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('清除缓存'),
          ),
        ],
      ),
    );

    if (result == null || !mounted) return;

    setState(() {
      _error = null;
      _isInitialized = false;
    });

    _initializePlayer(forceRedownload: result);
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
                  // 如果使用了缓存且是 HTTPS 视频，弹出对话框让用户选择
                  if (_usedCache && _needsDownload(widget.videoUrl)) {
                    _showRetryDialog();
                  } else {
                    // 没有使用缓存，直接重试
                    setState(() {
                      _error = null;
                      _isInitialized = false;
                    });
                    _initializePlayer();
                  }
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
