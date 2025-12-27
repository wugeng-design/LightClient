import 'package:flutter/widgets.dart';

import 'video_player_state.dart';
import 'video_source.dart';

/// 视频播放器控制器接口
///
/// 定义与引擎无关的播放控制 API，所有引擎实现都必须遵循此接口。
///
/// 使用方式：
/// ```dart
/// final controller = WebViewVideoPlayerController();
/// await controller.initialize(VideoSource.hls(url));
/// await controller.play();
/// // ...
/// await controller.dispose();
/// ```
abstract class VideoPlayerController {
  /// 当前状态流
  ///
  /// 订阅此流以获取所有状态变化事件
  Stream<VideoPlayerState> get stateStream;

  /// 当前状态快照
  VideoPlayerState get state;

  /// 是否已初始化
  bool get isInitialized;

  /// 是否已释放
  bool get isDisposed;

  // === 生命周期方法 ===

  /// 初始化播放器
  ///
  /// [source] 视频源
  /// [autoPlay] 是否自动播放
  /// [initialPosition] 初始播放位置
  Future<void> initialize(
    VideoSource source, {
    bool autoPlay = false,
    Duration? initialPosition,
  });

  /// 释放播放器资源
  Future<void> dispose();

  // === 播放控制 ===

  /// 开始播放
  Future<void> play();

  /// 暂停播放
  Future<void> pause();

  /// 切换播放/暂停
  Future<void> togglePlay() async {
    if (state.isPlaying) {
      await pause();
    } else {
      await play();
    }
  }

  /// 跳转到指定位置
  Future<void> seek(Duration position);

  /// 快进
  ///
  /// [seconds] 快进秒数，默认 10 秒
  Future<void> forward([int seconds = 10]) async {
    final newPosition = state.position + Duration(seconds: seconds);
    final clampedPosition = newPosition > state.duration
        ? state.duration
        : newPosition;
    await seek(clampedPosition);
  }

  /// 快退
  ///
  /// [seconds] 快退秒数，默认 10 秒
  Future<void> rewind([int seconds = 10]) async {
    final newPosition = state.position - Duration(seconds: seconds);
    final clampedPosition = newPosition < Duration.zero
        ? Duration.zero
        : newPosition;
    await seek(clampedPosition);
  }

  // === 音量控制 ===

  /// 设置音量
  ///
  /// [volume] 音量值 (0.0 - 1.0)
  Future<void> setVolume(double volume);

  /// 静音
  Future<void> mute() => setVolume(0.0);

  /// 取消静音（恢复到默认音量）
  Future<void> unmute() => setVolume(1.0);

  // === 播放速度 ===

  /// 设置播放速度
  ///
  /// [speed] 播放速度 (0.5 - 2.0)
  Future<void> setSpeed(double speed);

  // === 清晰度 ===

  /// 切换清晰度
  ///
  /// [quality] 清晰度名称
  Future<void> setQuality(String quality);

  // === 引擎特定 ===

  /// 获取引擎特定的渲染 Widget
  ///
  /// 某些引擎（如 WebView）需要返回特定的 Widget 用于渲染
  /// 如果引擎不需要特定 Widget，返回 null
  Widget? get engineWidget;
}

/// 视频播放器控制器基类
///
/// 提供通用的状态管理逻辑，引擎实现类继承此类
abstract class BaseVideoPlayerController implements VideoPlayerController {
  VideoPlayerState _state = const VideoPlayerState();
  bool _isDisposed = false;

  @override
  VideoPlayerState get state => _state;

  @override
  bool get isInitialized => _state.isInitialized;

  @override
  bool get isDisposed => _isDisposed;

  /// 更新状态并通知监听器
  @protected
  void updateState(VideoPlayerState newState) {
    if (_isDisposed) return;
    _state = newState;
    onStateChanged(newState);
  }

  /// 状态变化回调，子类实现以通知流
  @protected
  void onStateChanged(VideoPlayerState state);

  /// 标记为已释放
  @protected
  void markDisposed() {
    _isDisposed = true;
  }

  @override
  Widget? get engineWidget => null;

  @override
  Future<void> setQuality(String quality) async {
    // 默认实现为空，子类可覆盖
  }

  // === 带默认实现的方法 ===

  @override
  Future<void> togglePlay() async {
    if (state.isPlaying) {
      await pause();
    } else {
      await play();
    }
  }

  @override
  Future<void> forward([int seconds = 10]) async {
    final newPosition = state.position + Duration(seconds: seconds);
    final clampedPosition =
        newPosition > state.duration ? state.duration : newPosition;
    await seek(clampedPosition);
  }

  @override
  Future<void> rewind([int seconds = 10]) async {
    final newPosition = state.position - Duration(seconds: seconds);
    final clampedPosition =
        newPosition < Duration.zero ? Duration.zero : newPosition;
    await seek(clampedPosition);
  }

  @override
  Future<void> mute() => setVolume(0.0);

  @override
  Future<void> unmute() => setVolume(1.0);
}
