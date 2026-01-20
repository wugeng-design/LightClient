import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/core.dart';
import '../../../../../shared/data/models/video_dto.dart';
import '../../../../../shared/di/shared_dependency_injection.dart';
import '../core/video_player_engine.dart';
import '../core/video_player_overlay.dart';
import '../core/video_source.dart';
import '../debug/video_player_debug_provider.dart';
import 'video_player_widget.dart';

/// 录播课视频播放器
///
/// 封装 [VideoPlayerWidget]，自动处理 Lesson -> 视频 URL 的解析：
/// 1. 从 Lesson 获取 videoFile.md5
/// 2. 调用 API 获取视频信息（多清晰度流）
/// 3. 选择最佳清晰度
/// 4. 传递给 VideoPlayerWidget 播放
///
/// 使用：
/// ```dart
/// LessonVideoPlayerWidget(
///   lesson: lesson,
///   autoPlay: true,
///   overlay: VideoPlayerOverlay.full(),
/// )
/// ```
class LessonVideoPlayerWidget extends ConsumerStatefulWidget {
  const LessonVideoPlayerWidget({
    super.key,
    required this.lesson,
    this.engine = VideoPlayerEngine.auto,
    this.overlay = const FullVideoPlayerOverlay(),
    this.autoPlay = false,
    this.initialPosition,
    this.preferredQuality,
    this.onProgress,
  });

  /// 课程信息
  final Lesson lesson;

  /// 引擎选择
  final VideoPlayerEngine engine;

  /// 控制栏配置
  final VideoPlayerOverlay overlay;

  /// 是否自动播放
  final bool autoPlay;

  /// 初始播放位置
  final Duration? initialPosition;

  /// 首选清晰度（流畅/标清/高清/超清）
  final String? preferredQuality;

  /// 播放进度回调
  final void Function(Duration position)? onProgress;

  @override
  ConsumerState<LessonVideoPlayerWidget> createState() =>
      _LessonVideoPlayerWidgetState();
}

class _LessonVideoPlayerWidgetState
    extends ConsumerState<LessonVideoPlayerWidget> {
  VideoDto? _videoInfo;
  VideoOutputDto? _selectedOutput;
  bool _isLoading = true;
  String? _error;

  // 进度上报相关
  Timer? _autoReportTimer;
  int _lastReportedPosition = 0;
  int _watchDurationSinceLastReport = 0;
  DateTime? _lastProgressTime;

  /// 自动上报间隔（秒）
  static const int _autoReportIntervalSeconds = 30;

  @override
  void initState() {
    super.initState();
    _loadVideoInfo();
  }

  @override
  void didUpdateWidget(covariant LessonVideoPlayerWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 课程变化时重新加载
    final oldMd5 = oldWidget.lesson.videoFile?.md5;
    final newMd5 = widget.lesson.videoFile?.md5;
    if (oldMd5 != newMd5 && newMd5 != null && newMd5.isNotEmpty) {
      _stopAutoReport();
      _loadVideoInfo();
    }
  }

  @override
  void dispose() {
    _stopAutoReport();
    // 退出前上报最后的进度
    _flushProgress();
    super.dispose();
  }

  /// 停止自动上报
  void _stopAutoReport() {
    _autoReportTimer?.cancel();
    _autoReportTimer = null;
  }

  /// 处理播放进度更新
  void _onVideoProgress(Duration position) {
    // 启动自动上报（如果还没启动）
    _autoReportTimer ??= Timer.periodic(
      Duration(seconds: _autoReportIntervalSeconds),
      (_) => _doReport(),
    );

    // 计算观看时长增量
    final now = DateTime.now();
    if (_lastProgressTime != null) {
      final delta = now.difference(_lastProgressTime!).inSeconds;
      // 只计算合理的增量（避免暂停后恢复时的大跳跃）
      if (delta > 0 && delta <= 2) {
        _watchDurationSinceLastReport += delta;
      }
    }
    _lastProgressTime = now;
    _lastReportedPosition = position.inSeconds;

    // 调用外部回调
    widget.onProgress?.call(position);
  }

  /// 执行进度上报
  Future<void> _doReport() async {
    if (_watchDurationSinceLastReport <= 0) return;

    final totalDuration = (_videoInfo?.duration ?? widget.lesson.duration).toInt();
    if (totalDuration <= 0) return;

    try {
      final progressService = ref.read(progressReportServiceProvider);
      await progressService.reportVideoProgress(
        lessonId: widget.lesson.id,
        watchDuration: _watchDurationSinceLastReport,
        currentPosition: _lastReportedPosition,
        totalDuration: totalDuration,
      );

      // 重置累计时长
      _watchDurationSinceLastReport = 0;
    } catch (e) {
      debugPrint('🎬 LessonVideoPlayer: 进度上报失败: $e');
    }
  }

  /// 退出前立即上报
  void _flushProgress() {
    if (_watchDurationSinceLastReport > 0) {
      final progressService = ref.read(progressReportServiceProvider);
      progressService.flushPendingReport(lessonId: widget.lesson.id);
    }
  }

  Future<void> _loadVideoInfo() async {
    final videoMd5 = widget.lesson.videoFile?.md5;
    if (videoMd5 == null || videoMd5.isEmpty) {
      // 初始化时可能没有视频信息，保持加载状态等待真实数据
      // didUpdateWidget 会在 lesson 更新时重新触发加载
      setState(() {
        _isLoading = true;
        _error = null;
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      // 调用 API 获取视频信息
      final datasource = ref.read(lessonRemoteDatasourceProvider);
      final videoInfo = await datasource.getVideoUrlByMd5(md5: videoMd5);

      if (!mounted) return;

      // 检查视频状态
      final status = videoInfo.status ?? '';
      if (status != 'completed') {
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

      // 选择清晰度
      final selectedOutput = _selectQuality(videoInfo.outputs!);

      setState(() {
        _videoInfo = videoInfo;
        _selectedOutput = selectedOutput;
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '加载视频失败: $e';
          _isLoading = false;
        });
      }
    }
  }

  String _getStatusMessage(String status) {
    return switch (status) {
      'processing' => '视频正在转码中，请稍后再试',
      'failed' => '视频转码失败',
      'pending' => '视频等待转码中，请稍后再试',
      'Normal' => '视频已就绪', // 兼容旧版本状态码
      _ => '视频状态异常: $status',
    };
  }

  /// 选择播放清晰度
  /// 优先级: 用户指定 > HLS > 高清 > 标清 > 流畅 > 第一个
  VideoOutputDto _selectQuality(List<VideoOutputDto> outputs) {
    VideoOutputDto? selected;

    // 用户指定清晰度
    if (widget.preferredQuality != null) {
      selected = outputs
          .where((o) => o.profileName == widget.preferredQuality)
          .firstOrNull;
    }

    // 优先 HLS 格式（启动更快）
    selected ??= outputs.where((o) => o.format == 'hls').firstOrNull ??
        outputs.where((o) => o.profileName == '高清').firstOrNull ??
        outputs.where((o) => o.profileName == '标清').firstOrNull ??
        outputs.where((o) => o.profileName == '流畅').firstOrNull ??
        outputs.first;

    debugPrint(
      '🎬 LessonVideoPlayer: 选择清晰度 ${selected.profileName} '
      '(${selected.resolution}) [${selected.format?.toUpperCase() ?? "unknown"}]',
    );

    return selected;
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return _buildError();
    }

    if (_isLoading) {
      return _buildLoading();
    }

    final videoUrl = _selectedOutput?.url;
    if (videoUrl == null || videoUrl.isEmpty) {
      return _buildError(message: '无法获取视频地址');
    }

    // 调试模式：优先使用调试设置的引擎
    final debugEngine = ref.watch(videoPlayerDebugEngineProvider);
    final effectiveEngine = debugEngine != VideoPlayerEngine.auto
        ? debugEngine
        : widget.engine;

    debugPrint('🎬 LessonVideoPlayer: 使用引擎 ${effectiveEngine.displayName}');

    // 使用统一的 VideoPlayerWidget
    return VideoPlayerWidget(
      source: VideoSource.hls(videoUrl, coverUrl: _videoInfo?.coverUrl),
      engine: effectiveEngine,
      overlay: widget.overlay,
      autoPlay: widget.autoPlay,
      initialPosition: widget.initialPosition,
      coverUrl: _videoInfo?.coverUrl,
      title: widget.lesson.name,
      onProgress: _onVideoProgress, // 使用内部方法处理进度上报
    );
  }

  Widget _buildLoading() {
    final coverUrl = _videoInfo?.coverUrl;

    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Container(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 封面图
            if (coverUrl != null && coverUrl.isNotEmpty)
              Image.network(
                coverUrl,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
            // 加载指示器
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
      ),
    );
  }

  Widget _buildError({String? message}) {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Container(
        color: Colors.black87,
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
                if ((message ?? _error) != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    message ?? _error!,
                    style: const TextStyle(color: Colors.white70, fontSize: 11),
                    textAlign: TextAlign.center,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                const SizedBox(height: 12),
                TextButton(
                  onPressed: _loadVideoInfo,
                  child:
                      const Text('重试', style: TextStyle(color: Colors.white)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
