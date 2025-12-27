import 'package:flutter/widgets.dart';

import 'video_player_controller.dart';

/// 视频控制栏配置
///
/// 定义视频播放器的控制栏样式：
/// - [full] - 完整控制栏（录播课场景）
/// - [minimal] - 简约控制栏（视频消息场景）
/// - [none] - 无控制栏（缩略图预览）
/// - [custom] - 自定义控制栏
sealed class VideoPlayerOverlay {
  const VideoPlayerOverlay();

  /// 完整控制栏
  ///
  /// 包含进度条、播放按钮、时间显示、清晰度选择、倍速、全屏等
  const factory VideoPlayerOverlay.full({
    bool showQualitySelector,
    bool showSpeedSelector,
    bool showFullscreenButton,
    bool showProgressBar,
    Duration autoHideDuration,
  }) = FullVideoPlayerOverlay;

  /// 简约控制栏
  ///
  /// 仅包含中央播放按钮和底部细进度条
  const factory VideoPlayerOverlay.minimal({
    bool showProgressBar,
  }) = MinimalVideoPlayerOverlay;

  /// 无控制栏
  ///
  /// 点击显示播放按钮，适合预览场景
  const factory VideoPlayerOverlay.none({
    bool showPlayButtonOnTap,
  }) = NoVideoPlayerOverlay;

  /// 自定义控制栏
  ///
  /// 使用 builder 函数完全自定义控制栏 UI
  const factory VideoPlayerOverlay.custom(
    VideoPlayerOverlayBuilder builder,
  ) = CustomVideoPlayerOverlay;
}

/// 自定义控制栏构建函数
typedef VideoPlayerOverlayBuilder = Widget Function(
  BuildContext context,
  VideoPlayerController controller,
);

/// 完整控制栏配置
class FullVideoPlayerOverlay extends VideoPlayerOverlay {
  const FullVideoPlayerOverlay({
    this.showQualitySelector = true,
    this.showSpeedSelector = true,
    this.showFullscreenButton = true,
    this.showProgressBar = true,
    this.autoHideDuration = const Duration(seconds: 3),
  });

  /// 是否显示清晰度选择器
  final bool showQualitySelector;

  /// 是否显示倍速选择器
  final bool showSpeedSelector;

  /// 是否显示全屏按钮
  final bool showFullscreenButton;

  /// 是否显示进度条
  final bool showProgressBar;

  /// 控制栏自动隐藏时间
  final Duration autoHideDuration;
}

/// 简约控制栏配置
class MinimalVideoPlayerOverlay extends VideoPlayerOverlay {
  const MinimalVideoPlayerOverlay({
    this.showProgressBar = true,
  });

  /// 是否显示进度条
  final bool showProgressBar;
}

/// 无控制栏配置
class NoVideoPlayerOverlay extends VideoPlayerOverlay {
  const NoVideoPlayerOverlay({
    this.showPlayButtonOnTap = true,
  });

  /// 点击时是否显示播放按钮
  final bool showPlayButtonOnTap;
}

/// 自定义控制栏配置
class CustomVideoPlayerOverlay extends VideoPlayerOverlay {
  const CustomVideoPlayerOverlay(this.builder);

  /// 控制栏构建函数
  final VideoPlayerOverlayBuilder builder;
}
