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
    _player = Player();
    _videoController = VideoController(_player);
    _initializeVideo();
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

  /// 选择播放清晰度
  void _selectQuality(List<VideoOutputDto> outputs) {
    // 优先级: 用户指定 > 高清 > 标清 > 流畅 > 第一个可用
    VideoOutputDto? selected;

    if (widget.preferredQuality != null) {
      selected = outputs
          .where((o) => o.profileName == widget.preferredQuality)
          .firstOrNull;
    }

    selected ??=
        outputs.where((o) => o.profileName == '高清').firstOrNull ??
        outputs.where((o) => o.profileName == '标清').firstOrNull ??
        outputs.where((o) => o.profileName == '流畅').firstOrNull ??
        outputs.first;

    setState(() {
      _currentOutput = selected;
    });

    debugPrint(
      '🎬 LessonVideoPlayer: 选择清晰度 ${selected?.profileName} (${selected?.resolution})',
    );
  }

  /// 播放视频
  Future<void> _playVideo(String url) async {
    try {
      await _player.open(Media(url));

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

      debugPrint('🎬 LessonVideoPlayer: 播放开始 $url');
    } catch (e) {
      debugPrint('🎬 LessonVideoPlayer: 播放失败 $e');
      setState(() {
        _error = '播放失败: ${e.toString()}';
        _isLoading = false;
      });
    }
  }

  /// 切换清晰度
  Future<void> _switchQuality(VideoOutputDto output) async {
    if (_currentOutput?.profileName == output.profileName) return;
    final url = output.url;
    if (url == null || url.isEmpty) return;

    // 记录当前播放位置
    final currentPosition = _player.state.position;

    setState(() {
      _currentOutput = output;
      _isLoading = true;
    });

    try {
      await _player.open(Media(url));
      await _player.seek(currentPosition);
      await _player.play();

      setState(() {
        _isLoading = false;
      });

      debugPrint('🎬 LessonVideoPlayer: 切换清晰度 ${output.profileName}');
    } catch (e) {
      debugPrint('🎬 LessonVideoPlayer: 切换清晰度失败 $e');
      setState(() {
        _error = '切换清晰度失败: ${e.toString()}';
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

        // 清晰度选择器
        /*         // if (_videoInfo?.outputs != null && _videoInfo!.outputs!.length > 1)
        //   _buildQualitySelector(), */
      ],
    );
  }

  /// 清晰度选择器
  /* Widget _buildQualitySelector() {
    return Container(
      color: Colors.black87,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          const Text(
            '清晰度:',
            style: TextStyle(color: Colors.white70, fontSize: 14),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _videoInfo!.outputs!.map((output) {
                  final isSelected =
                      _currentOutput?.profileName == output.profileName;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(
                        '${output.profileName} (${output.resolution})',
                        style: TextStyle(
                          fontSize: 12,
                          color: isSelected ? Colors.white : Colors.white70,
                        ),
                      ),
                      selected: isSelected,
                      onSelected: (_) => _switchQuality(output),
                      backgroundColor: Colors.grey.shade800,
                      selectedColor: Theme.of(context).colorScheme.primary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }
 */

  /// 加载中视图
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
