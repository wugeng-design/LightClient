import 'dart:io';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:crypto/crypto.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'dart:convert';

import '../../../core/http/http_client_adapter_io.dart'
    if (dart.library.html) '../../../core/http/http_client_adapter_stub.dart';

/// 音频播放器组件
///
/// 功能:
/// - 音频播放/暂停
/// - 自动下载到本地缓存后播放（解决自签名 SSL 问题）
/// - 进度条拖拽
/// - 播放速度控制
/// - 显示播放时间
/// - 损坏文件自动检测和重试
class AudioPlayerWidget extends StatefulWidget {
  const AudioPlayerWidget({
    super.key,
    required this.audioUrl,
    this.cacheKey,
    this.localFilePath,
    this.autoPlay = false,
    this.showSpeed = true,
  });

  /// 音频 URL
  final String audioUrl;

  /// 缓存 key（用于 presigned URL 场景）
  final String? cacheKey;

  /// 本地文件路径（发送的媒体消息）
  final String? localFilePath;

  /// 自动播放
  final bool autoPlay;

  /// 显示速度控制
  final bool showSpeed;

  @override
  State<AudioPlayerWidget> createState() => _AudioPlayerWidgetState();
}

class _AudioPlayerWidgetState extends State<AudioPlayerWidget> {
  late AudioPlayer _audioPlayer;
  bool _isInitialized = false;
  bool _isDownloading = false;
  double _downloadProgress = 0.0;
  String? _error;
  bool _usedCache = false;
  bool _hasRetriedCorruptedFile = false;

  // 播放速度选项
  final List<double> _speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];
  double _currentSpeed = 1.0;

  @override
  void initState() {
    super.initState();
    _initializePlayer();
  }

  /// 生成音频缓存文件名
  String _getCacheFileName(String url) {
    final String hash;
    if (widget.cacheKey != null && widget.cacheKey!.isNotEmpty) {
      hash = md5.convert(utf8.encode(widget.cacheKey!)).toString();
    } else {
      hash = md5.convert(utf8.encode(url)).toString();
    }
    final ext = url.split('.').last.split('?').first;
    return 'audio_$hash.$ext';
  }

  /// 检查是否需要下载（HTTPS 自签名证书问题）
  bool _needsDownload(String url) {
    if (url.startsWith('file://') || url.startsWith('/')) {
      return false;
    }
    if (url.startsWith('https://')) {
      return true;
    }
    return false;
  }

  /// 检查是否使用 WiFi 连接
  Future<bool> _isWifiConnected() async {
    try {
      final results = await Connectivity().checkConnectivity();
      return results.contains(ConnectivityResult.wifi) ||
          results.contains(ConnectivityResult.ethernet);
    } catch (e) {
      return true;
    }
  }

  /// 显示非 WiFi 网络下载提示
  ///
  /// 样式与 AppAlert 保持一致（基于 Figma 设计 Frame 377）
  Future<bool> _showMobileDataWarning() async {
    if (!mounted) return false;

    // 主题颜色（与 AppAlert 保持一致）
    const primaryBlue = Color(0xFF166FFF);
    const textDark = Color(0xFF222222);
    const textSecondary = Color(0xFF666666);

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        elevation: 0,
        backgroundColor: Colors.white,
        insetPadding: const EdgeInsets.symmetric(horizontal: 40),
        child: SizedBox(
          width: 284,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // 标题
                const Text(
                  '流量提示',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: textDark,
                    height: 1.375,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                // 内容
                const Text(
                  '当前使用移动数据网络，下载音频可能消耗流量。\n\n建议连接 WiFi 后再播放。',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w400,
                    color: textSecondary,
                    height: 1.57,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                // 按钮行
                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => Navigator.of(ctx).pop(false),
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          height: 44,
                          alignment: Alignment.center,
                          child: const Text(
                            '取消',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                              color: primaryBlue,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => Navigator.of(ctx).pop(true),
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          height: 44,
                          alignment: Alignment.center,
                          child: const Text(
                            '继续下载',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                              color: primaryBlue,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return result ?? false;
  }

  /// 下载音频到本地缓存
  Future<String> _downloadAudio(String url, {bool forceDownload = false}) async {
    final cacheDir = await getTemporaryDirectory();
    final fileName = _getCacheFileName(url);
    final localPath = '${cacheDir.path}/audio_cache/$fileName';
    final file = File(localPath);

    // 强制下载时先删除旧缓存
    if (forceDownload && await file.exists()) {
      debugPrint('🎵 AudioPlayerWidget: 强制重新下载，删除旧缓存');
      await file.delete();
    }

    // 如果已缓存，验证文件有效性
    if (await file.exists()) {
      final fileSize = await file.length();
      // 音频文件至少应该大于 1KB
      if (fileSize > 1024) {
        debugPrint('🎵 AudioPlayerWidget: 使用缓存 $localPath (${fileSize ~/ 1024}KB)');
        _usedCache = true;
        return localPath;
      } else {
        debugPrint('🎵 AudioPlayerWidget: 缓存文件无效 (${fileSize}B)，重新下载');
        await file.delete();
      }
    }

    _usedCache = false;

    // 需要下载，检查网络状态
    final isWifi = await _isWifiConnected();
    if (!isWifi) {
      final shouldContinue = await _showMobileDataWarning();
      if (!shouldContinue) {
        throw Exception('用户取消下载');
      }
    }

    // 创建目录
    await file.parent.create(recursive: true);

    // 下载音频
    setState(() {
      _isDownloading = true;
      _downloadProgress = 0.0;
    });

    debugPrint('🎵 AudioPlayerWidget: 开始下载 $url');

    final dio = Dio();
    dio.httpClientAdapter = createTrustAllCertAdapter();

    await dio.download(
      url,
      localPath,
      onReceiveProgress: (received, total) {
        if (total != -1 && mounted) {
          setState(() {
            _downloadProgress = received / total;
          });
        }
      },
    );

    // 验证下载的文件
    final downloadedFile = File(localPath);
    final downloadedSize = await downloadedFile.length();
    if (downloadedSize < 1024) {
      await downloadedFile.delete();
      throw Exception('下载的音频文件无效 (${downloadedSize}B)');
    }

    debugPrint('🎵 AudioPlayerWidget: 下载完成 $localPath (${downloadedSize ~/ 1024}KB)');

    if (mounted) {
      setState(() {
        _isDownloading = false;
      });
    }

    return localPath;
  }

  Future<void> _initializePlayer({bool forceRedownload = false}) async {
    try {
      _audioPlayer = AudioPlayer();

      String audioSource = widget.audioUrl;

      // 优先使用本地文件
      if (widget.localFilePath != null && widget.localFilePath!.isNotEmpty) {
        final localPath = widget.localFilePath!.startsWith('file://')
            ? widget.localFilePath!.substring(7)
            : widget.localFilePath!;
        final localFile = File(localPath);
        if (await localFile.exists()) {
          debugPrint('🎵 AudioPlayerWidget: 优先使用本地文件 $localPath');
          await _audioPlayer.setFilePath(localPath);

          if (widget.autoPlay) {
            await _audioPlayer.play();
          }

          if (mounted) {
            setState(() {
              _isInitialized = true;
            });
          }
          return;
        } else {
          debugPrint('🎵 AudioPlayerWidget: 本地文件不存在，使用远程URL');
        }
      }

      // 如果是 HTTPS，先下载到本地
      if (_needsDownload(widget.audioUrl)) {
        audioSource = await _downloadAudio(widget.audioUrl, forceDownload: forceRedownload);
        await _audioPlayer.setFilePath(audioSource);
      } else if (widget.audioUrl.startsWith('file://')) {
        // file:// 协议的本地文件 - 立即显示 UI，不等待加载完成
        final filePath = widget.audioUrl.substring(7); // 去掉 'file://' 前缀
        debugPrint('🎵 AudioPlayerWidget: 使用本地文件 (file://) $filePath');
        // 先设置 initialized，让 UI 立即显示
        if (mounted) {
          setState(() {
            _isInitialized = true;
          });
        }
        await _audioPlayer.setFilePath(filePath);
      } else if (widget.audioUrl.startsWith('/')) {
        // 本地文件路径 - 立即显示 UI，不等待加载完成
        debugPrint('🎵 AudioPlayerWidget: 使用本地文件路径 ${widget.audioUrl}');
        // 先设置 initialized，让 UI 立即显示
        if (mounted) {
          setState(() {
            _isInitialized = true;
          });
        }
        await _audioPlayer.setFilePath(widget.audioUrl);
      } else {
        // HTTP 或其他可以直接播放
        await _audioPlayer.setUrl(widget.audioUrl);
      }

      if (widget.autoPlay) {
        await _audioPlayer.play();
      }

      // 对于非本地文件，在这里设置 initialized
      if (mounted && !_isInitialized) {
        setState(() {
          _isInitialized = true;
        });
      }
    } catch (e) {
      debugPrint('🎵 AudioPlayerWidget: 初始化失败 $e');

      // 检测文件损坏错误
      final errorStr = e.toString();
      final isCorruptedError = errorStr.contains('corrupt') ||
          errorStr.contains('invalid') ||
          errorStr.contains('损坏') ||
          errorStr.contains('无法打开') ||
          errorStr.contains('format');

      // 如果使用了缓存且是损坏错误，自动清理缓存重试一次
      if (_usedCache && isCorruptedError && !_hasRetriedCorruptedFile) {
        debugPrint('🎵 AudioPlayerWidget: 检测到缓存文件损坏，自动清理并重新下载');
        _hasRetriedCorruptedFile = true;
        setState(() {
          _isDownloading = false;
          _downloadProgress = 0.0;
        });
        _initializePlayer(forceRedownload: true);
        return;
      }

      if (mounted) {
        setState(() {
          _error = e.toString();
        });
      }
    }
  }

  @override
  void dispose() {
    _audioPlayer.dispose();
    super.dispose();
  }

  Future<void> _togglePlayPause() async {
    if (_audioPlayer.playing) {
      await _audioPlayer.pause();
    } else {
      await _audioPlayer.play();
    }
  }

  Future<void> _changeSpeed(double speed) async {
    await _audioPlayer.setSpeed(speed);
    setState(() {
      _currentSpeed = speed;
    });
  }

  String _formatDuration(Duration? duration) {
    if (duration == null) return '00:00';
    final minutes = duration.inMinutes;
    final seconds = duration.inSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  /// 显示重试选项对话框
  ///
  /// 样式与 AppAlert 保持一致（基于 Figma 设计 Frame 377）
  Future<void> _showRetryDialog() async {
    // 主题颜色（与 AppAlert 保持一致）
    const primaryBlue = Color(0xFF166FFF);
    const textDark = Color(0xFF222222);
    const textSecondary = Color(0xFF666666);

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        elevation: 0,
        backgroundColor: Colors.white,
        insetPadding: const EdgeInsets.symmetric(horizontal: 40),
        child: SizedBox(
          width: 284,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // 标题
                const Text(
                  '音频加载失败',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: textDark,
                    height: 1.375,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                // 内容
                const Text(
                  '是否清除缓存重新下载？\n\n清除缓存会重新下载音频文件。',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w400,
                    color: textSecondary,
                    height: 1.57,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                // 按钮行
                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => Navigator.of(ctx).pop(false),
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          height: 44,
                          alignment: Alignment.center,
                          child: const Text(
                            '直接重试',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                              color: primaryBlue,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => Navigator.of(ctx).pop(true),
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          height: 44,
                          alignment: Alignment.center,
                          child: const Text(
                            '清除缓存',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                              color: primaryBlue,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (result == null || !mounted) return;

    setState(() {
      _error = null;
      _isInitialized = false;
    });

    _initializePlayer(forceRedownload: result);
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return _buildError();
    }

    if (!_isInitialized) {
      return _buildLoading();
    }

    return StreamBuilder<PlayerState>(
      stream: _audioPlayer.playerStateStream,
      builder: (context, snapshot) {
        final playerState = snapshot.data;
        final playing = playerState?.playing ?? false;
        final processingState = playerState?.processingState;

        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 播放按钮和进度时间
              Row(
                children: [
                  // 播放/暂停按钮
                  IconButton(
                    icon: Icon(
                      playing ? Icons.pause_circle : Icons.play_circle,
                      size: 48,
                    ),
                    color: Theme.of(context).colorScheme.primary,
                    onPressed: processingState == ProcessingState.completed
                        ? () {
                            _audioPlayer.seek(Duration.zero);
                            _audioPlayer.play();
                          }
                        : _togglePlayPause,
                  ),

                  const SizedBox(width: 12),

                  // 进度条和时间
                  Expanded(
                    child: Column(
                      children: [
                        // 进度条
                        StreamBuilder<Duration?>(
                          stream: _audioPlayer.positionStream,
                          builder: (context, positionSnapshot) {
                            final position = positionSnapshot.data ?? Duration.zero;
                            final duration = _audioPlayer.duration ?? Duration.zero;
                            final progress = duration.inMilliseconds > 0
                                ? position.inMilliseconds / duration.inMilliseconds
                                : 0.0;

                            return SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                trackHeight: 3,
                                activeTrackColor: Theme.of(context).colorScheme.primary,
                                inactiveTrackColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.2),
                                thumbShape: const RoundSliderThumbShape(
                                  enabledThumbRadius: 6,
                                ),
                              ),
                              child: Slider(
                                value: progress.clamp(0.0, 1.0),
                                onChanged: (value) {
                                  final newPosition = duration * value;
                                  _audioPlayer.seek(newPosition);
                                },
                              ),
                            );
                          },
                        ),

                        // 时间显示
                        StreamBuilder<Duration?>(
                          stream: _audioPlayer.positionStream,
                          builder: (context, positionSnapshot) {
                            final position = positionSnapshot.data;
                            final duration = _audioPlayer.duration;

                            return Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    _formatDuration(position),
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                                  Text(
                                    _formatDuration(duration),
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              // 播放速度控制
              if (widget.showSpeed) ...[
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text('播放速度: ', style: TextStyle(fontSize: 12)),
                    ..._speeds.map((speed) {
                      final isSelected = speed == _currentSpeed;
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: ChoiceChip(
                          label: Text('${speed}x'),
                          selected: isSelected,
                          onSelected: (selected) {
                            if (selected) {
                              _changeSpeed(speed);
                            }
                          },
                          labelStyle: TextStyle(
                            fontSize: 12,
                            color: isSelected
                                ? Theme.of(context).colorScheme.onPrimary
                                : Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                      );
                    }),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildLoading() {
    return Container(
      height: 120,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (_isDownloading) ...[
              SizedBox(
                width: 40,
                height: 40,
                child: CircularProgressIndicator(
                  value: _downloadProgress > 0 ? _downloadProgress : null,
                  strokeWidth: 3,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '下载中 ${(_downloadProgress * 100).toInt()}%',
                style: const TextStyle(fontSize: 12),
              ),
            ] else ...[
              const CircularProgressIndicator(),
              const SizedBox(height: 12),
              const Text('加载音频...', style: TextStyle(fontSize: 12)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildError() {
    return Container(
      height: 120,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 32, color: Colors.red),
            const SizedBox(height: 8),
            const Text('音频加载失败', style: TextStyle(fontSize: 14)),
            const SizedBox(height: 4),
            Text(
              _error ?? '',
              style: const TextStyle(fontSize: 10, color: Colors.grey),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: () {
                if (_usedCache && _needsDownload(widget.audioUrl)) {
                  _showRetryDialog();
                } else {
                  setState(() {
                    _error = null;
                    _isInitialized = false;
                  });
                  _initializePlayer();
                }
              },
              child: const Text('重试'),
            ),
          ],
        ),
      ),
    );
  }
}
