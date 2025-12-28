import 'package:flutter/foundation.dart';

import 'video_source.dart';

/// 视频播放器引擎类型
///
/// 简化为两个引擎：
/// - [webview] - 在线流媒体（iOS/macOS/Android）
/// - [mediaKit] - 离线播放 + 桌面端
enum VideoPlayerEngine {
  /// WebView 引擎
  ///
  /// 使用浏览器引擎播放 HLS 流：
  /// - iOS/macOS: WKWebView（原生 HLS 支持）
  /// - Android: WebView + hls.js
  ///
  /// 优点：启动快（~3s）
  /// 缺点：不支持离线播放
  webview,

  /// MediaKit 引擎 (libmpv/FFmpeg)
  ///
  /// 使用 libmpv 播放视频：
  /// - 全平台支持
  /// - 格式支持最广
  /// - 支持本地文件
  ///
  /// 优点：功能完整，支持离线
  /// 缺点：启动较慢（~15s），包体积大
  mediaKit,

  /// 自动选择
  ///
  /// 根据平台和视频源自动选择最佳引擎
  auto,
}

/// 引擎选择工具
extension VideoPlayerEngineSelector on VideoPlayerEngine {
  /// 根据平台和视频源选择引擎
  static VideoPlayerEngine select({
    required TargetPlatform platform,
    required VideoSource source,
  }) {
    // 本地文件 → 只能用 MediaKit
    if (source is FileVideoSource) {
      return VideoPlayerEngine.mediaKit;
    }

    // 桌面端 → 只能用 MediaKit（WebView 不支持）
    if (platform == TargetPlatform.windows ||
        platform == TargetPlatform.linux) {
      return VideoPlayerEngine.mediaKit;
    }

    // Web 平台 → 暂不支持，fallback 到 MediaKit
    if (kIsWeb) {
      return VideoPlayerEngine.mediaKit;
    }

    // 移动端/macOS + 在线流 → WebView（启动快）
    return VideoPlayerEngine.webview;
  }

  /// 获取引擎名称
  String get displayName {
    switch (this) {
      case VideoPlayerEngine.webview:
        return 'WebView';
      case VideoPlayerEngine.mediaKit:
        return 'MediaKit';
      case VideoPlayerEngine.auto:
        return 'Auto';
    }
  }

  /// 检查引擎在当前平台是否可用
  bool isAvailable(TargetPlatform platform) {
    switch (this) {
      case VideoPlayerEngine.webview:
        // WebView 仅在移动端和 macOS 可用
        return platform == TargetPlatform.iOS ||
            platform == TargetPlatform.macOS ||
            platform == TargetPlatform.android;
      case VideoPlayerEngine.mediaKit:
        // MediaKit 全平台可用（除了 Web）
        return !kIsWeb;
      case VideoPlayerEngine.auto:
        return true;
    }
  }
}
