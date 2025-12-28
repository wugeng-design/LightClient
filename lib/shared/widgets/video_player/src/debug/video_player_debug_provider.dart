import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/video_player_engine.dart';

/// 视频播放器调试设置 Provider
///
/// 用于开发测试时切换播放器引擎：
/// - auto: 自动选择（默认）
/// - webview: 强制使用 WebView 引擎
/// - mediaKit: 强制使用 MediaKit 引擎
final videoPlayerDebugEngineProvider =
    StateProvider<VideoPlayerEngine>((ref) => VideoPlayerEngine.auto);

/// 是否显示调试信息
final videoPlayerDebugShowInfoProvider = StateProvider<bool>((ref) => false);
