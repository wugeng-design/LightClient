import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../core/video_player_controller.dart';
import '../core/video_player_state.dart';
import '../core/video_source.dart';

/// MediaKit 视频播放器控制器
///
/// 基于 media_kit (mpv) 实现，支持：
/// - 本地文件播放（离线视频）
/// - 桌面端播放 (Windows, Linux)
/// - 广泛的格式支持
///
/// 优点：
/// - 格式支持广泛
/// - 本地文件支持
/// - 跨平台一致性
///
/// 缺点：
/// - HLS 启动较慢 (~8-10s)
/// - 包体积较大
class MediaKitVideoPlayerController extends BaseVideoPlayerController {
  MediaKitVideoPlayerController();

  final _stateController = StreamController<VideoPlayerState>.broadcast();

  Player? _player;
  VideoController? _videoController;
  StreamSubscription<Duration>? _positionSubscription;
  StreamSubscription<Duration>? _durationSubscription;
  StreamSubscription<bool>? _playingSubscription;
  StreamSubscription<bool>? _bufferingSubscription;
  StreamSubscription<bool>? _completedSubscription;

  @override
  Stream<VideoPlayerState> get stateStream => _stateController.stream;

  @override
  void onStateChanged(VideoPlayerState state) {
    if (!_stateController.isClosed) {
      _stateController.add(state);
    }
  }

  @override
  Future<void> initialize(
    VideoSource source, {
    bool autoPlay = false,
    Duration? initialPosition,
  }) async {
    if (isDisposed) return;

    updateState(state.toLoading());

    try {
      // 创建播放器
      _player = Player(
        configuration: const PlayerConfiguration(
          bufferSize: 64 * 1024 * 1024, // 64MB 缓冲
          logLevel: MPVLogLevel.warn,
        ),
      );
      _videoController = VideoController(_player!);

      // 配置流媒体优化
      await _configureForStreaming();

      // 解析视频源
      final media = await _resolveVideoSource(source);

      _log('开始加载视频: ${media.uri}');

      // 监听播放状态
      _setupListeners();

      // 打开媒体
      await _player!.open(media);

      // 跳转到初始位置
      if (initialPosition != null) {
        await _player!.seek(initialPosition);
      }

      // 自动播放
      if (autoPlay) {
        await _player!.play();
      }

      updateState(state.copyWith(status: VideoPlayerStatus.ready));

      _log('视频初始化完成');
    } catch (e) {
      _log('初始化失败: $e');
      updateState(state.toError(e.toString()));
    }
  }

  /// 配置流媒体优化参数
  Future<void> _configureForStreaming() async {
    final nativePlayer = _player?.platform;
    if (nativePlayer is NativePlayer) {
      try {
        // 平衡启动速度和播放流畅性
        await nativePlayer.setProperty('cache-secs', '10');
        await nativePlayer.setProperty('demuxer-readahead-secs', '10');
        await nativePlayer.setProperty('demuxer-lavf-probesize', '500000');
        await nativePlayer.setProperty('demuxer-lavf-analyzeduration', '1');
        _log('已配置流媒体优化参数');
      } catch (e) {
        _log('配置流媒体参数失败: $e');
      }
    }
  }

  /// 解析视频源
  Future<Media> _resolveVideoSource(VideoSource source) async {
    return switch (source) {
      UrlVideoSource(:final url) => Media(url),
      HlsVideoSource(:final m3u8Url) => Media(_optimizeCloudflareUrl(m3u8Url)),
      FileVideoSource(:final filePath) => _resolveLocalFile(filePath),
      LessonVideoSource() =>
        throw UnsupportedError('LessonVideoSource 需要外部解析后传入 URL'),
    };
  }

  /// 解析本地文件
  Media _resolveLocalFile(String filePath) {
    final file = File(filePath);
    if (!file.existsSync()) {
      throw Exception('文件不存在: $filePath');
    }
    return Media('file://$filePath');
  }

  /// 优化 Cloudflare Stream URL
  String _optimizeCloudflareUrl(String url) {
    if (url.contains('cloudflarestream.com')) {
      final separator = url.contains('?') ? '&' : '?';
      return '$url${separator}clientBandwidthHint=10';
    }
    return url;
  }

  /// 设置状态监听
  void _setupListeners() {
    final player = _player;
    if (player == null) return;

    _positionSubscription = player.stream.position.listen((position) {
      if (!isDisposed) {
        updateState(state.copyWith(position: position));
      }
    });

    _durationSubscription = player.stream.duration.listen((duration) {
      if (!isDisposed) {
        updateState(state.copyWith(duration: duration));
      }
    });

    _playingSubscription = player.stream.playing.listen((playing) {
      if (!isDisposed) {
        updateState(state.copyWith(
          status: playing ? VideoPlayerStatus.playing : VideoPlayerStatus.paused,
        ));
      }
    });

    _bufferingSubscription = player.stream.buffering.listen((buffering) {
      if (!isDisposed && buffering) {
        updateState(state.copyWith(status: VideoPlayerStatus.buffering));
      }
    });

    _completedSubscription = player.stream.completed.listen((completed) {
      if (!isDisposed && completed) {
        updateState(state.copyWith(status: VideoPlayerStatus.completed));
      }
    });
  }

  @override
  Future<void> play() async {
    if (!isInitialized || isDisposed) return;
    await _player?.play();
  }

  @override
  Future<void> pause() async {
    if (!isInitialized || isDisposed) return;
    await _player?.pause();
  }

  @override
  Future<void> seek(Duration position) async {
    if (!isInitialized || isDisposed) return;
    await _player?.seek(position);
  }

  @override
  Future<void> setVolume(double volume) async {
    if (!isInitialized || isDisposed) return;
    final clampedVolume = volume.clamp(0.0, 1.0);
    await _player?.setVolume(clampedVolume * 100); // media_kit 使用 0-100
    updateState(state.copyWith(volume: clampedVolume));
  }

  @override
  Future<void> setSpeed(double speed) async {
    if (!isInitialized || isDisposed) return;
    final clampedSpeed = speed.clamp(0.5, 2.0);
    await _player?.setRate(clampedSpeed);
    updateState(state.copyWith(speed: clampedSpeed));
  }

  @override
  Future<void> dispose() async {
    markDisposed();

    await _positionSubscription?.cancel();
    await _durationSubscription?.cancel();
    await _playingSubscription?.cancel();
    await _bufferingSubscription?.cancel();
    await _completedSubscription?.cancel();

    await _player?.dispose();
    _player = null;
    _videoController = null;

    await _stateController.close();
  }

  @override
  Widget? get engineWidget {
    if (_videoController == null) return null;

    // 使用 MediaKit 自带的自适应控件
    return Video(
      controller: _videoController!,
      controls: AdaptiveVideoControls,
    );
  }

  /// 获取不带控件的视频 Widget
  ///
  /// 用于自定义控件场景（如缩略图预览）
  Widget? get engineWidgetWithoutControls {
    if (_videoController == null) return null;

    return Video(
      controller: _videoController!,
      controls: NoVideoControls,
    );
  }

  void _log(String message) {
    final now = DateTime.now();
    final timestamp =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}.${now.millisecond.toString().padLeft(3, '0')}';
    debugPrint('🎬 [MediaKit] [$timestamp] $message');
  }
}
