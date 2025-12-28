/// 统一视频播放器组件
///
/// 提供跨平台的视频播放能力，支持多引擎和多场景：
///
/// ## 引擎
/// - **WebView**: 在线流媒体（iOS/macOS/Android），启动快 (~3s)
/// - **MediaKit**: 离线播放 + 桌面端，格式支持广
///
/// ## 使用方式
///
/// ### 基础用法
/// ```dart
/// VideoPlayer(
///   source: VideoSource.hls('https://example.com/video.m3u8'),
///   autoPlay: true,
/// )
/// ```
///
/// ### 录播课场景
/// ```dart
/// VideoPlayer(
///   source: VideoSource.lesson(lesson),
///   overlay: VideoPlayerOverlay.full(),
///   onProgress: (position) => saveProgress(position),
/// )
/// ```
///
/// ### IM 视频消息
/// ```dart
/// VideoPlayer(
///   source: VideoSource.url(videoUrl),
///   overlay: VideoPlayerOverlay.minimal(),
/// )
/// ```
///
/// ### 离线视频
/// ```dart
/// VideoPlayer(
///   source: VideoSource.file(localPath),
///   engine: VideoPlayerEngine.mediaKit,
/// )
/// ```
library;

// Core types
export 'src/core/core.dart';

// Engines
export 'src/engines/engines.dart';

// Widgets
export 'src/widgets/widgets.dart';

// Overlays
export 'src/overlays/overlays.dart';

// Debug tools
export 'src/debug/debug.dart';
