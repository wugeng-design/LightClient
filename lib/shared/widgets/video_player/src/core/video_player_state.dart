import 'package:flutter/foundation.dart';

/// 视频播放器状态枚举
enum VideoPlayerStatus {
  /// 未初始化
  idle,

  /// 加载中（获取视频信息/缓冲）
  loading,

  /// 就绪（可以播放）
  ready,

  /// 播放中
  playing,

  /// 已暂停
  paused,

  /// 缓冲中
  buffering,

  /// 播放完成
  completed,

  /// 错误
  error,
}

/// 视频播放器状态
///
/// 不可变状态类，包含播放器的所有状态信息
@immutable
class VideoPlayerState {
  const VideoPlayerState({
    this.status = VideoPlayerStatus.idle,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.bufferedPosition = Duration.zero,
    this.volume = 1.0,
    this.speed = 1.0,
    this.errorMessage,
    this.coverUrl,
    this.currentQuality,
    this.availableQualities = const [],
  });

  /// 播放器状态
  final VideoPlayerStatus status;

  /// 当前播放位置
  final Duration position;

  /// 视频总时长
  final Duration duration;

  /// 已缓冲位置
  final Duration bufferedPosition;

  /// 音量 (0.0 - 1.0)
  final double volume;

  /// 播放速度 (0.5 - 2.0)
  final double speed;

  /// 错误信息
  final String? errorMessage;

  /// 封面图 URL
  final String? coverUrl;

  /// 当前清晰度
  final String? currentQuality;

  /// 可用清晰度列表
  final List<String> availableQualities;

  // === 便捷状态判断 ===

  /// 是否正在播放
  bool get isPlaying => status == VideoPlayerStatus.playing;

  /// 是否已暂停
  bool get isPaused => status == VideoPlayerStatus.paused;

  /// 是否正在加载
  bool get isLoading => status == VideoPlayerStatus.loading;

  /// 是否正在缓冲
  bool get isBuffering => status == VideoPlayerStatus.buffering;

  /// 是否已就绪（可以播放）
  bool get isReady => status == VideoPlayerStatus.ready;

  /// 是否已完成
  bool get isCompleted => status == VideoPlayerStatus.completed;

  /// 是否有错误
  bool get hasError => status == VideoPlayerStatus.error;

  /// 是否已初始化（非 idle 状态）
  bool get isInitialized => status != VideoPlayerStatus.idle;

  /// 播放进度百分比 (0.0 - 1.0)
  double get progress {
    if (duration.inMilliseconds == 0) return 0.0;
    return position.inMilliseconds / duration.inMilliseconds;
  }

  /// 缓冲进度百分比 (0.0 - 1.0)
  double get bufferedProgress {
    if (duration.inMilliseconds == 0) return 0.0;
    return bufferedPosition.inMilliseconds / duration.inMilliseconds;
  }

  // === 复制方法 ===

  VideoPlayerState copyWith({
    VideoPlayerStatus? status,
    Duration? position,
    Duration? duration,
    Duration? bufferedPosition,
    double? volume,
    double? speed,
    String? errorMessage,
    String? coverUrl,
    String? currentQuality,
    List<String>? availableQualities,
  }) {
    return VideoPlayerState(
      status: status ?? this.status,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      bufferedPosition: bufferedPosition ?? this.bufferedPosition,
      volume: volume ?? this.volume,
      speed: speed ?? this.speed,
      errorMessage: errorMessage ?? this.errorMessage,
      coverUrl: coverUrl ?? this.coverUrl,
      currentQuality: currentQuality ?? this.currentQuality,
      availableQualities: availableQualities ?? this.availableQualities,
    );
  }

  /// 创建加载中状态
  VideoPlayerState toLoading() => copyWith(
        status: VideoPlayerStatus.loading,
        errorMessage: null,
      );

  /// 创建就绪状态
  VideoPlayerState toReady({Duration? duration}) => copyWith(
        status: VideoPlayerStatus.ready,
        duration: duration,
        errorMessage: null,
      );

  /// 创建播放中状态
  VideoPlayerState toPlaying() => copyWith(
        status: VideoPlayerStatus.playing,
        errorMessage: null,
      );

  /// 创建暂停状态
  VideoPlayerState toPaused() => copyWith(
        status: VideoPlayerStatus.paused,
      );

  /// 创建缓冲状态
  VideoPlayerState toBuffering() => copyWith(
        status: VideoPlayerStatus.buffering,
      );

  /// 创建完成状态
  VideoPlayerState toCompleted() => copyWith(
        status: VideoPlayerStatus.completed,
      );

  /// 创建错误状态
  VideoPlayerState toError(String message) => copyWith(
        status: VideoPlayerStatus.error,
        errorMessage: message,
      );

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is VideoPlayerState &&
        other.status == status &&
        other.position == position &&
        other.duration == duration &&
        other.bufferedPosition == bufferedPosition &&
        other.volume == volume &&
        other.speed == speed &&
        other.errorMessage == errorMessage &&
        other.coverUrl == coverUrl &&
        other.currentQuality == currentQuality &&
        listEquals(other.availableQualities, availableQualities);
  }

  @override
  int get hashCode => Object.hash(
        status,
        position,
        duration,
        bufferedPosition,
        volume,
        speed,
        errorMessage,
        coverUrl,
        currentQuality,
        Object.hashAll(availableQualities),
      );

  @override
  String toString() => 'VideoPlayerState('
      'status: $status, '
      'position: $position, '
      'duration: $duration, '
      'volume: $volume, '
      'speed: $speed'
      ')';
}
