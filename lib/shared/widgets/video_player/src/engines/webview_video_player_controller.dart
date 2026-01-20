import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../core/video_player_controller.dart';
import '../core/video_player_state.dart';
import '../core/video_source.dart';

/// WebView 视频播放器控制器
///
/// 使用 InAppWebView 嵌入 HTML5 video 播放器：
/// - iOS/macOS: 原生 HLS 支持 (WKWebView)
/// - Android: hls.js 回退
///
/// 优点：
/// - 启动快 (~2-3s vs Native ~10s)
/// - 利用浏览器引擎优化
///
/// 限制：
/// - 不支持本地文件播放
/// - 控制能力有限（依赖 JS 桥接）
class WebViewVideoPlayerController extends BaseVideoPlayerController {
  WebViewVideoPlayerController();

  final _stateController = StreamController<VideoPlayerState>.broadcast();
  InAppWebViewController? _webViewController;
  String? _videoUrl;
  String? _coverUrl;
  bool _autoPlay = false;
  Duration? _initialPosition;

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

    _autoPlay = autoPlay;
    _initialPosition = initialPosition;

    updateState(state.toLoading());

    try {
      // 解析视频源
      final resolvedSource = await _resolveVideoSource(source);
      _videoUrl = resolvedSource.url;
      _coverUrl = resolvedSource.coverUrl;

      if (_videoUrl == null || _videoUrl!.isEmpty) {
        throw Exception('无法获取视频 URL');
      }

      _log('视频源解析完成: $_videoUrl');

      // WebView 会在 build 时创建，这里只标记初始化完成
      updateState(state.copyWith(status: VideoPlayerStatus.ready));
    } catch (e) {
      _log('初始化失败: $e');
      updateState(state.toError(e.toString()));
    }
  }

  /// 解析视频源获取实际 URL
  Future<_ResolvedSource> _resolveVideoSource(VideoSource source) async {
    return switch (source) {
      UrlVideoSource(:final url, :final coverUrl) =>
        _ResolvedSource(url: url, coverUrl: coverUrl),
      HlsVideoSource(:final m3u8Url, :final coverUrl) =>
        _ResolvedSource(url: m3u8Url, coverUrl: coverUrl),
      FileVideoSource() =>
        throw UnsupportedError('WebView 引擎不支持本地文件播放，请使用 MediaKit'),
      LessonVideoSource() =>
        throw UnsupportedError('LessonVideoSource 需要外部解析后传入 URL'),
    };
  }

  @override
  Future<void> play() async {
    if (!isInitialized || isDisposed) return;
    await _webViewController?.evaluateJavascript(
      source: 'document.getElementById("player").play();',
    );
    updateState(state.copyWith(status: VideoPlayerStatus.playing));
  }

  @override
  Future<void> pause() async {
    if (!isInitialized || isDisposed) return;
    await _webViewController?.evaluateJavascript(
      source: 'document.getElementById("player").pause();',
    );
    updateState(state.copyWith(status: VideoPlayerStatus.paused));
  }

  @override
  Future<void> seek(Duration position) async {
    if (!isInitialized || isDisposed) return;
    final seconds = position.inMilliseconds / 1000;
    await _webViewController?.evaluateJavascript(
      source: 'document.getElementById("player").currentTime = $seconds;',
    );
    updateState(state.copyWith(position: position));
  }

  @override
  Future<void> setVolume(double volume) async {
    if (!isInitialized || isDisposed) return;
    final clampedVolume = volume.clamp(0.0, 1.0);
    await _webViewController?.evaluateJavascript(
      source: 'document.getElementById("player").volume = $clampedVolume;',
    );
    updateState(state.copyWith(volume: clampedVolume));
  }

  @override
  Future<void> setSpeed(double speed) async {
    if (!isInitialized || isDisposed) return;
    final clampedSpeed = speed.clamp(0.5, 2.0);
    await _webViewController?.evaluateJavascript(
      source: 'document.getElementById("player").playbackRate = $clampedSpeed;',
    );
    updateState(state.copyWith(speed: clampedSpeed));
  }

  @override
  Future<void> dispose() async {
    markDisposed();
    _webViewController = null;
    await _stateController.close();
  }

  @override
  Widget? get engineWidget {
    if (_videoUrl == null) return null;

    final htmlContent = _generateVideoHtml(
      _videoUrl!,
      _coverUrl,
      _autoPlay,
      _initialPosition,
    );

    return InAppWebView(
      initialData: InAppWebViewInitialData(
        data: htmlContent,
        mimeType: 'text/html',
        encoding: 'utf-8',
      ),
      initialSettings: InAppWebViewSettings(
        mediaPlaybackRequiresUserGesture: false,
        allowsInlineMediaPlayback: true,
        javaScriptEnabled: true,
        transparentBackground: true,
      ),
      onWebViewCreated: _onWebViewCreated,
      onLoadStart: (_, __) => _log('WebView 开始加载'),
      onLoadStop: (_, __) => _log('WebView 加载完成'),
    );
  }

  void _onWebViewCreated(InAppWebViewController controller) {
    _webViewController = controller;
    _log('WebView 创建完成');

    // 注册 JS 回调
    controller.addJavaScriptHandler(
      handlerName: 'onLog',
      callback: (args) {
        final msg = args.isNotEmpty ? args[0].toString() : '';
        _log('JS: $msg');
      },
    );

    controller.addJavaScriptHandler(
      handlerName: 'onReady',
      callback: (args) {
        final loadTime = args.isNotEmpty ? args[0] : 0;
        _log('视频就绪！加载耗时: ${loadTime}ms');
        if (!isDisposed) {
          updateState(state.copyWith(status: VideoPlayerStatus.ready));
        }
      },
    );

    controller.addJavaScriptHandler(
      handlerName: 'onProgress',
      callback: (args) {
        if (args.isNotEmpty && !isDisposed) {
          final positionMs = args[0] as int;
          updateState(state.copyWith(
            position: Duration(milliseconds: positionMs),
          ));
        }
      },
    );

    controller.addJavaScriptHandler(
      handlerName: 'onDuration',
      callback: (args) {
        if (args.isNotEmpty && !isDisposed) {
          final durationMs = args[0] as int;
          updateState(state.copyWith(
            duration: Duration(milliseconds: durationMs),
          ));
        }
      },
    );

    controller.addJavaScriptHandler(
      handlerName: 'onPlaying',
      callback: (_) {
        if (!isDisposed) {
          updateState(state.copyWith(status: VideoPlayerStatus.playing));
        }
      },
    );

    controller.addJavaScriptHandler(
      handlerName: 'onPaused',
      callback: (_) {
        if (!isDisposed) {
          updateState(state.copyWith(status: VideoPlayerStatus.paused));
        }
      },
    );

    controller.addJavaScriptHandler(
      handlerName: 'onEnded',
      callback: (_) {
        if (!isDisposed) {
          updateState(state.copyWith(status: VideoPlayerStatus.completed));
        }
      },
    );

    controller.addJavaScriptHandler(
      handlerName: 'onError',
      callback: (args) {
        final error = args.isNotEmpty ? args[0].toString() : 'Unknown';
        _log('播放错误: $error');
        if (!isDisposed) {
          updateState(state.toError(error));
        }
      },
    );
  }

  void _log(String message) {
    final now = DateTime.now();
    final timestamp =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}.${now.millisecond.toString().padLeft(3, '0')}';
    debugPrint('🎬 [WebView] [$timestamp] $message');
  }

  /// 生成 HTML5 视频播放器页面
  String _generateVideoHtml(
    String videoUrl,
    String? coverUrl,
    bool autoPlay,
    Duration? initialPosition,
  ) {
    final initialSeconds = initialPosition?.inSeconds ?? 0;

    return '''
<!DOCTYPE html>
<html>
<head>
  <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">
  <style>
    * { margin: 0; padding: 0; box-sizing: border-box; }
    html, body {
      width: 100%;
      height: 100%;
      background: #000;
      overflow: hidden;
    }
    video {
      width: 100%;
      height: 100%;
      object-fit: contain;
      background: #000;
    }
    /* 隐藏字幕按钮 */
    video::-webkit-media-text-track-container,
    video::-webkit-media-text-track-display {
      display: none !important;
    }
  </style>
</head>
<body>
  <video
    id="player"
    controls
    controlslist="noplaybackrate"
    disablepictureinpicture
    playsinline
    ${autoPlay ? 'autoplay' : ''}
    ${coverUrl != null ? 'poster="$coverUrl"' : ''}
  >
    <!-- 禁用字幕轨道 -->
  </video>
  <script>
    const video = document.getElementById('player');
    const videoUrl = '$videoUrl';
    const startTime = Date.now();
    const autoPlay = $autoPlay;
    const initialSeconds = $initialSeconds;

    function reportReady() {
      const loadTime = Date.now() - startTime;
      window.flutter_inappwebview.callHandler('onReady', loadTime);
    }

    video.addEventListener('loadedmetadata', function() {
      window.flutter_inappwebview.callHandler('onDuration', Math.floor(video.duration * 1000));
      if (initialSeconds > 0) {
        video.currentTime = initialSeconds;
      }
      // 禁用所有字幕轨道
      for (var i = 0; i < video.textTracks.length; i++) {
        video.textTracks[i].mode = 'disabled';
      }
    });

    video.addEventListener('timeupdate', function() {
      window.flutter_inappwebview.callHandler('onProgress', Math.floor(video.currentTime * 1000));
    });

    video.addEventListener('playing', function() {
      window.flutter_inappwebview.callHandler('onPlaying');
    });

    video.addEventListener('pause', function() {
      window.flutter_inappwebview.callHandler('onPaused');
    });

    video.addEventListener('ended', function() {
      window.flutter_inappwebview.callHandler('onEnded');
    });

    video.addEventListener('error', function(e) {
      window.flutter_inappwebview.callHandler('onError', video.error?.message || 'Unknown error');
    });

    // 检测原生 HLS 支持（Safari/WKWebView）
    const nativeHlsSupported = video.canPlayType('application/vnd.apple.mpegurl') !== '';

    if (nativeHlsSupported) {
      video.src = videoUrl;
      video.addEventListener('canplay', function() {
        reportReady();
        if (autoPlay) {
          video.play().catch(e => {
            window.flutter_inappwebview.callHandler('onLog', 'Autoplay blocked: ' + e.message);
          });
        }
      });
      video.load();
    } else {
      // 非 Safari 浏览器动态加载 hls.js
      const script = document.createElement('script');
      script.src = 'https://cdn.jsdelivr.net/npm/hls.js@latest';
      script.onload = function() {
        if (Hls.isSupported()) {
          const hls = new Hls({
            enableWorker: true,
            lowLatencyMode: true,
            maxBufferLength: 10,
            startLevel: 0,
          });

          hls.loadSource(videoUrl);
          hls.attachMedia(video);

          hls.on(Hls.Events.MANIFEST_PARSED, function() {
            if (initialSeconds > 0) {
              video.currentTime = initialSeconds;
            }
            if (autoPlay) {
              video.play().catch(e => {
                window.flutter_inappwebview.callHandler('onLog', 'Autoplay blocked: ' + e.message);
              });
            }
          });

          hls.on(Hls.Events.FRAG_LOADED, function(event, data) {
            if (data.frag.sn === 0) {
              reportReady();
            }
          });

          hls.on(Hls.Events.ERROR, function(event, data) {
            if (data.fatal) {
              window.flutter_inappwebview.callHandler('onError', data.type + ': ' + data.details);
            }
          });
        } else {
          window.flutter_inappwebview.callHandler('onError', 'HLS not supported');
        }
      };
      script.onerror = function() {
        window.flutter_inappwebview.callHandler('onError', 'Failed to load hls.js');
      };
      document.head.appendChild(script);
    }
  </script>
</body>
</html>
''';
  }
}

/// 解析后的视频源
class _ResolvedSource {
  const _ResolvedSource({required this.url, this.coverUrl});

  final String url;
  final String? coverUrl;
}
