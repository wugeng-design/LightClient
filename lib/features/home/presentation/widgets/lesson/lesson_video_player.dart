import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../../../../core/core.dart';
import '../../../../../shared/data/models/video_dto.dart';
import '../../../../../shared/di/shared_dependency_injection.dart';

/// 录播课视频播放器（基于 media_kit_video）
///
/// 功能:
/// - 使用 media_kit_video 实现在线视频播放
/// - 通过 getVideoUrlByMd5 获取视频信息
/// - 支持多清晰度选择（流畅/标清/高清/超清）
/// - 播放控制(播放、暂停、进度条)
/// - 全屏支持
/// - 倍速播放
/// - 记录观看进度(可选)
class LessonVideoPlayer extends ConsumerStatefulWidget {
  const LessonVideoPlayer({
    super.key,
    required this.detail,
    required this.theme,
    this.onProgressChanged,
    this.initialPosition,
    this.autoPlay = false,
    this.preferredQuality,
  });

  /// 课程详情（包含视频文件信息）
  final Lesson detail;

  /// 主题扩展
  final AppThemeExtension theme;

  /// 进度变化回调 (秒)
  final void Function(Duration position)? onProgressChanged;

  /// 初始播放位置 (秒)
  final Duration? initialPosition;

  /// 自动播放
  final bool autoPlay;

  /// 首选清晰度（流畅/标清/高清/超清）
  final String? preferredQuality;

  @override
  ConsumerState<LessonVideoPlayer> createState() => _LessonVideoPlayerState();
}

class _LessonVideoPlayerState extends ConsumerState<LessonVideoPlayer> {
  late final Player _player;
  VideoController? _videoController;

  VideoDto? _videoInfo;
  VideoOutputDto? _currentOutput;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    // 配置播放器优化 HLS 加载
    _player = Player(
      configuration: PlayerConfiguration(
        // 增大缓冲区以应对 HLS 分段加载
        bufferSize: 64 * 1024 * 1024, // 64MB 缓冲
        // 日志级别（调试用）- debug 模式查看详细日志
        logLevel: MPVLogLevel.debug,
      ),
    );
    _videoController = VideoController(_player);

    // 配置 mpv 选项优化 HLS 播放
    _configurePlayerForHLS();

    _initializeVideo();
  }

  /// 配置 mpv 选项以优化流媒体播放
  Future<void> _configurePlayerForHLS() async {
    final nativePlayer = _player.platform;
    if (nativePlayer is NativePlayer) {
      try {
        // === 平衡启动速度和播放流畅性 ===
        // 适中的缓冲（避免卡顿）
        await nativePlayer.setProperty('cache-secs', '10');
        await nativePlayer.setProperty('demuxer-readahead-secs', '10');
        // 较小的探测大小（加快启动）
        await nativePlayer.setProperty('demuxer-lavf-probesize', '500000');
        await nativePlayer.setProperty('demuxer-lavf-analyzeduration', '1');
        _log('已配置流媒体优化参数');
      } catch (e) {
        _log('配置流媒体参数失败: $e');
      }
    }
  }

  /// 优化 Cloudflare Stream URL
  /// 添加 clientBandwidthHint 参数加快启动
  String _optimizeCloudflareUrl(String url) {
    if (url.contains('cloudflarestream.com')) {
      // 添加带宽提示参数，让 CF 立即提供高画质
      final separator = url.contains('?') ? '&' : '?';
      final optimizedUrl = '$url${separator}clientBandwidthHint=10';
      _log('优化 Cloudflare URL: 添加 clientBandwidthHint=10');
      return optimizedUrl;
    }
    return url;
  }

  @override
  void didUpdateWidget(covariant LessonVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 当 videoFile 从 null 变为有值时，重新初始化视频
    final oldMd5 = oldWidget.detail.videoFile?.md5;
    final newMd5 = widget.detail.videoFile?.md5;
    if (oldMd5 != newMd5 && newMd5 != null && newMd5.isNotEmpty) {
      debugPrint('🎬 LessonVideoPlayer: videoFile changed, reinitializing...');
      _initializeVideo();
    }
  }

  /// 初始化视频
  Future<void> _initializeVideo() async {
    try {
      setState(() {
        _isLoading = true;
        _error = null;
      });

      // 检查是否有视频文件
      final videoMd5 = widget.detail.videoFile?.md5;
      if (videoMd5 == null || videoMd5.isEmpty) {
        setState(() {
          _error = '视频文件不存在 (课程: ${widget.detail.videoFile?.toString()})';
          _isLoading = false;
        });
        return;
      }

      // 1. 通过 MD5 获取视频信息
      final datasource = ref.read(lessonRemoteDatasourceProvider);
      final videoInfo = await datasource.getVideoUrlByMd5(md5: videoMd5);

      if (!mounted) return;

      // 检查视频状态
      final status = videoInfo.status ?? '';
      if (status != 'Normal') {
        setState(() {
          _error = _getStatusMessage(status);
          _isLoading = false;
        });
        return;
      }

      // 检查是否有可用的输出流
      if (videoInfo.outputs == null || videoInfo.outputs!.isEmpty) {
        setState(() {
          _error = '视频转码中，暂无可播放流';
          _isLoading = false;
        });
        return;
      }

      setState(() {
        _videoInfo = videoInfo;
      });

      // 2. 选择播放清晰度
      _selectQuality(videoInfo.outputs!);

      // 3. 开始播放
      final playUrl = _currentOutput?.url;
      if (_currentOutput != null && playUrl != null) {
        await _playVideo(playUrl);
      }
    } catch (e) {
      debugPrint('🎬 LessonVideoPlayer: 初始化失败 $e');
      if (mounted) {
        setState(() {
          _error = '加载视频失败: ${e.toString()}';
          _isLoading = false;
        });
      }
    }
  }

  /// 获取视频状态提示信息
  String _getStatusMessage(String status) {
    switch (status) {
      case 'processing':
        return '视频正在转码中，请稍后再试';
      case 'failed':
        return '视频转码失败';
      default:
        return '视频状态异常: $status';
    }
  }

  /// 获取流格式描述
  String _getStreamFormat(String extension, String url) {
    // 根据扩展名判断（优先）
    switch (extension) {
      case 'm3u8':
        return 'HLS (HTTP Live Streaming)';
      case 'mpd':
        return 'DASH (Dynamic Adaptive Streaming)';
      case 'mp4':
        return 'MP4 (Progressive Download)';
      case 'webm':
        return 'WebM';
      case 'mkv':
        return 'MKV (Matroska)';
      case 'flv':
        return 'FLV (Flash Video)';
      case 'ts':
        return 'MPEG-TS';
    }

    // 检查 URL 特征
    if (url.contains('.m3u8')) {
      return 'HLS (HTTP Live Streaming)';
    }
    if (url.contains('.mpd')) {
      return 'DASH (Dynamic Adaptive Streaming)';
    }
    if (url.contains('cloudflarestream.com')) {
      return 'Cloudflare Stream';
    }

    return 'Unknown ($extension)';
  }

  /// 选择播放清晰度
  void _selectQuality(List<VideoOutputDto> outputs) {
    // 优先级: 用户指定 > DASH(性能更好) > 高清 > 标清 > 流畅 > 第一个可用
    VideoOutputDto? selected;

    if (widget.preferredQuality != null) {
      selected = outputs
          .where((o) => o.profileName == widget.preferredQuality)
          .firstOrNull;
    }

    // 优先选择 DASH 格式（启动更快）
    selected ??=
        outputs.where((o) => o.format == 'dash').firstOrNull ??
        outputs.where((o) => o.profileName == '高清').firstOrNull ??
        outputs.where((o) => o.profileName == '标清').firstOrNull ??
        outputs.where((o) => o.profileName == '流畅').firstOrNull ??
        outputs.first;

    setState(() {
      _currentOutput = selected;
    });

    _log('选择清晰度 ${selected.profileName} (${selected.resolution}) [${selected.format?.toUpperCase() ?? "unknown"}]');
  }

  /// 带时间戳的日志
  void _log(String message) {
    final now = DateTime.now();
    final timestamp = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}.${now.millisecond.toString().padLeft(3, '0')}';
    debugPrint('🎬 [$timestamp] $message');
  }

  /// 播放视频
  Future<void> _playVideo(String url) async {
    try {
      // 优化 Cloudflare Stream URL
      final optimizedUrl = _optimizeCloudflareUrl(url);

      // 🔍 打印流信息
      final uri = Uri.parse(url);
      final extension = uri.path.split('.').last.toLowerCase();
      _log('╔══════════════════════════════════════════════════════════════');
      _log('║ 视频流信息');
      _log('╠══════════════════════════════════════════════════════════════');
      _log('║ URL: $optimizedUrl');
      _log('║ Host: ${uri.host}');
      _log('║ Format: ${_getStreamFormat(extension, url)}');
      _log('║ 清晰度: ${_currentOutput?.profileName} (${_currentOutput?.resolution})');
      _log('╚══════════════════════════════════════════════════════════════');

      _log('⏳ 开始 player.open()...');
      final openStart = DateTime.now();
      await _player.open(Media(optimizedUrl));
      final openDuration = DateTime.now().difference(openStart).inMilliseconds;
      _log('✅ player.open() 完成 (耗时 ${openDuration}ms)');

      // 跳转到初始位置
      if (widget.initialPosition != null) {
        await _player.seek(widget.initialPosition!);
      }

      // 自动播放
      if (widget.autoPlay) {
        await _player.play();
      }

      // 监听播放进度
      if (widget.onProgressChanged != null) {
        _player.stream.position.listen((position) {
          widget.onProgressChanged!(position);
        });
      }

      setState(() {
        _isLoading = false;
      });

      _log('🎉 播放就绪');
    } catch (e) {
      _log('❌ 播放失败: $e');
      setState(() {
        _error = '播放失败: ${e.toString()}';
        _isLoading = false;
      });
    }
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return _buildError();
    }

    if (_isLoading) {
      return _buildLoading();
    }

    return Column(
      children: [
        // 视频播放器
        AspectRatio(
          aspectRatio: 16 / 9,
          child: Video(
            controller: _videoController!,
            controls: (state) => AdaptiveVideoControls(state),
          ),
        ),

      ],
    );
  }

  /// 加载中视图
  Widget _buildLoading() {
    // 优先使用视频封面图
    final coverUrl = _videoInfo?.coverUrl;

    return Container(
      color: Colors.black,
      height: 226,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 封面图（如果有）
          if (coverUrl != null && coverUrl.isNotEmpty)
            Image.network(
              coverUrl,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
          // 加载指示器（叠加在封面图上）
          Container(
            color: Colors.black.withValues(alpha: 0.5),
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
          ),
        ],
      ),
    );
  }

  /// 错误视图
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
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              const SizedBox(height: 12),
              TextButton(
                onPressed: _initializeVideo,
                child: const Text('重试', style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
