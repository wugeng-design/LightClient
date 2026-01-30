/// 视频消息渲染组件
///
/// Phase 19: 媒体消息支持
///
/// 功能：
/// - 视频封面预览（从 metadata.thumbnailUrl 读取）
/// - 接收视频时自动预下载到本地缓存
/// - 下载进度显示
/// - 下载完成后显示播放按钮
/// - 时长显示（优先 metadata，其次从本地缓存获取）
/// - 点击跳转 AttachmentViewerPage 直接播放本地缓存
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

import '../../../core/logging/im_logger.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart' as chat_core;
import 'package:path_provider/path_provider.dart';
import 'package:crypto/crypto.dart';

import 'package:arise_edx/shared/widgets/media/attachment_viewer_page.dart';
import 'package:arise_edx/core/http/http_client_adapter_io.dart'
    if (dart.library.html) 'package:arise_edx/core/http/http_client_adapter_stub.dart';
import '../../../data/features/media/processing/video_processor.dart';
import '../../theme/im_design_tokens.dart';
import '../../theme/message_styles.dart';
import '../business/media_upload_overlay.dart';

/// 视频消息 Widget
///
/// 用于替代 flutter_chat_ui 的默认 VideoMessage 渲染
///
/// 功能:
/// - 视频封面占位图
/// - 接收视频时自动预下载（WiFi 下自动，移动网络需手动触发）
/// - 下载进度显示
/// - 下载完成后显示播放按钮
/// - 时长显示（优先 SIMS metadata，其次从本地缓存获取）
/// - 点击跳转 AttachmentViewerPage 直接播放本地缓存
class ImVideoMessageWidget extends StatefulWidget {
  const ImVideoMessageWidget({
    super.key,
    required this.message,
    required this.isSentByMe,
    this.conversationBareJid,
    this.uploadTaskId,
    this.onCancelUpload,
    this.onRetryUpload,
    this.onResumeUpload,
  });

  final chat_core.VideoMessage message;
  final bool isSentByMe;

  /// 会话 bareJid（用于按会话聚合元数据缓存）
  final String? conversationBareJid;

  /// 上传任务 ID（等于 message.id，客户端生成的 UUID）
  /// 用于 Phase 20 媒体消息乐观更新，追踪上传进度
  final String? uploadTaskId;

  /// 取消上传回调
  final VoidCallback? onCancelUpload;

  /// 重试上传回调
  final VoidCallback? onRetryUpload;

  /// 继续上传回调（暂停后继续）
  final VoidCallback? onResumeUpload;

  @override
  State<ImVideoMessageWidget> createState() => _ImVideoMessageWidgetState();
}

class _ImVideoMessageWidgetState extends State<ImVideoMessageWidget> {
  /// 从本地缓存获取的时长（毫秒）
  int? _cachedDurationMs;
  bool _checkedCache = false;

  /// 下载状态
  bool _isDownloading = false;
  double _downloadProgress = 0.0;
  String? _localCachePath; // 本地缓存路径
  bool _downloadFailed = false;
  CancelToken? _cancelToken;

  /// 从 metadata 获取缩略图 URL（远程）
  String? get _thumbnailUrl =>
      widget.message.metadata?['thumbnailUrl'] as String?;

  /// 从 metadata 获取本地缩略图路径（发送中显示）
  String? get _localThumbnailPath =>
      widget.message.metadata?['localThumbnailPath'] as String?;

  /// 从 metadata 获取视频时长（毫秒）
  int? get _metadataDurationMs =>
      widget.message.metadata?['duration'] as int?;

  /// 最终使用的时长（优先 metadata，其次缓存）
  int? get _durationMs => _metadataDurationMs ?? _cachedDurationMs;

  /// 获取视频 URL
  String get _videoUrl {
    final fileUrl = widget.message.metadata?['fileUrl'] as String?;
    return (fileUrl?.isNotEmpty == true) ? fileUrl! : widget.message.source;
  }

  /// 是否需要下载（HTTPS 视频）
  bool get _needsDownload {
    final url = _videoUrl;
    if (url.startsWith('file://') || url.startsWith('/')) {
      return false;
    }
    return url.startsWith('https://') || url.startsWith('http://');
  }

  /// 是否已有本地文件（发送的消息或已下载）
  bool get _hasLocalFile {
    final localFilePath =
        widget.message.metadata?['localFilePath'] as String?;
    if (localFilePath != null && localFilePath.isNotEmpty) {
      return true;
    }
    return _localCachePath != null;
  }

  @override
  void initState() {
    super.initState();
    // 如果 metadata 没有时长，尝试从本地缓存获取
    if (_metadataDurationMs == null) {
      _tryGetDurationFromCache();
    }
    // 检查是否已缓存，未缓存则自动下载
    _checkAndDownload();
  }

  @override
  void dispose() {
    _cancelToken?.cancel();
    super.dispose();
  }

  /// 检查缓存状态并启动下载
  Future<void> _checkAndDownload() async {
    // 发送的消息有本地文件，不需要下载
    final localFilePath =
        widget.message.metadata?['localFilePath'] as String?;
    if (localFilePath != null && localFilePath.isNotEmpty) {
      final file = File(localFilePath.startsWith('file://')
          ? localFilePath.substring(7)
          : localFilePath);
      if (await file.exists()) {
        if (mounted) {
          setState(() {
            _localCachePath = file.path;
          });
        }
        return;
      }
    }

    // 检查是否已有缓存
    final cachedPath = await _getCachedFilePath();
    if (cachedPath != null) {
      if (mounted) {
        setState(() {
          _localCachePath = cachedPath;
        });
      }
      return;
    }

    // 🔧 自己发送的消息不自动下载
    // 发送消息的视频应该已经在本地，如果找不到也不应该显示下载进度
    // 这种情况下直接显示播放按钮，点击时从远程 URL 播放
    if (widget.isSentByMe) {
      imLog('自己发送的视频消息，跳过自动下载', tag: 'VideoMessage');
      return;
    }

    // 需要下载：WiFi 下自动下载（仅接收的消息）
    if (_needsDownload) {
      final isWifi = await _isWifiConnected();
      if (isWifi) {
        _startDownload();
      }
    }
  }

  /// 获取已缓存的文件路径（如果存在）
  Future<String?> _getCachedFilePath() async {
    final url = _videoUrl;
    if (url.isEmpty) return null;

    final cacheDir = await getTemporaryDirectory();
    final hash = _getCacheHash(url);
    final ext = url.split('.').last.split('?').first;
    final localPath = '${cacheDir.path}/video_cache/video_$hash.$ext';
    final file = File(localPath);

    if (await file.exists()) {
      final size = await file.length();
      // 文件大于 10KB 才认为有效
      if (size > 10 * 1024) {
        return localPath;
      }
    }
    return null;
  }

  /// 生成缓存 hash
  String _getCacheHash(String url) {
    // 优先使用 cacheKey（稳定）
    final cacheKey = widget.message.metadata?['cacheKey'] as String?;
    if (cacheKey != null && cacheKey.isNotEmpty) {
      return md5.convert(utf8.encode(cacheKey)).toString();
    }
    return md5.convert(utf8.encode(url)).toString();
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

  /// 开始下载视频
  Future<void> _startDownload() async {
    if (_isDownloading) return;

    final url = _videoUrl;
    if (url.isEmpty) return;

    setState(() {
      _isDownloading = true;
      _downloadProgress = 0.0;
      _downloadFailed = false;
    });

    try {
      final cacheDir = await getTemporaryDirectory();
      final hash = _getCacheHash(url);
      final ext = url.split('.').last.split('?').first;
      final localPath = '${cacheDir.path}/video_cache/video_$hash.$ext';
      final file = File(localPath);

      // 创建目录
      await file.parent.create(recursive: true);

      imLog('开始下载视频: $url', tag: 'VideoMessage');

      final dio = Dio();
      dio.httpClientAdapter = createTrustAllCertAdapter();
      _cancelToken = CancelToken();

      await dio.download(
        url,
        localPath,
        cancelToken: _cancelToken,
        onReceiveProgress: (received, total) {
          if (total != -1 && mounted) {
            setState(() {
              _downloadProgress = received / total;
            });
          }
        },
      );

      // 验证下载的文件
      final downloadedSize = await file.length();
      if (downloadedSize < 10 * 1024) {
        await file.delete();
        throw Exception('下载的视频文件无效 (${downloadedSize}B)');
      }

      imLog('视频下载完成: $localPath (${downloadedSize ~/ 1024}KB)',
          tag: 'VideoMessage');

      if (mounted) {
        setState(() {
          _isDownloading = false;
          _localCachePath = localPath;
        });
      }
    } catch (e) {
      if (e is DioException && e.type == DioExceptionType.cancel) {
        imLog('视频下载已取消', tag: 'VideoMessage');
      } else {
        imLogWarn('视频下载失败: $e', tag: 'VideoMessage');
      }
      if (mounted) {
        setState(() {
          _isDownloading = false;
          _downloadFailed = true;
        });
      }
    }
  }

  /// 获取按会话聚合的元数据缓存文件路径
  Future<File> _getMetadataCacheFile() async {
    final cacheDir = await getTemporaryDirectory();
    // 按会话 bareJid 分组，没有时用 "unknown"
    final conversationBareJid = widget.conversationBareJid ?? 'unknown';
    // 用 hash 避免 JID 中的特殊字符问题
    final fileKey =
        md5.convert(utf8.encode(conversationBareJid)).toString().substring(0, 8);
    return File('${cacheDir.path}/video_metadata/$fileKey.json');
  }

  /// 从元数据缓存读取时长
  Future<int?> _readMetadataCache(String hash) async {
    try {
      final cacheFile = await _getMetadataCacheFile();
      if (await cacheFile.exists()) {
        final content = await cacheFile.readAsString();
        final data = jsonDecode(content) as Map<String, dynamic>;
        final entry = data[hash] as Map<String, dynamic>?;
        return entry?['durationMs'] as int?;
      }
    } catch (e) {
      imLogWarn('读取元数据缓存失败: $e', tag: 'VideoMessage');
    }
    return null;
  }

  /// 保存元数据到缓存
  Future<void> _writeMetadataCache(String hash, int durationMs) async {
    try {
      final cacheFile = await _getMetadataCacheFile();
      await cacheFile.parent.create(recursive: true);

      Map<String, dynamic> data = {};

      // 读取现有数据
      if (await cacheFile.exists()) {
        final content = await cacheFile.readAsString();
        data = jsonDecode(content) as Map<String, dynamic>;
      }

      // 添加新条目
      data[hash] = {
        'durationMs': durationMs,
        'cachedAt': DateTime.now().toIso8601String(),
      };

      // 写回文件
      await cacheFile.writeAsString(jsonEncode(data));
      imLog('元数据已缓存到会话 ${widget.conversationBareJid}',
          tag: 'VideoMessage');
    } catch (e) {
      imLogWarn('保存元数据缓存失败: $e', tag: 'VideoMessage');
    }
  }

  /// 尝试从本地缓存获取视频时长
  Future<void> _tryGetDurationFromCache() async {
    if (_checkedCache) return;
    _checkedCache = true;

    final videoUrl = widget.message.source;
    if (videoUrl.isEmpty) return;

    final hash = md5.convert(utf8.encode(videoUrl)).toString();

    try {
      // 1. 优先从元数据缓存读取（快速）
      final cachedDuration = await _readMetadataCache(hash);
      if (cachedDuration != null && mounted) {
        setState(() {
          _cachedDurationMs = cachedDuration;
        });
        imLog('从元数据缓存获取时长 ${cachedDuration}ms', tag: 'VideoMessage');
        return;
      }

      // 2. 如果有视频文件缓存，从视频获取并保存元数据
      final cacheDir = await getTemporaryDirectory();
      final ext = videoUrl.split('.').last.split('?').first;
      final localPath = '${cacheDir.path}/video_cache/video_$hash.$ext';
      final file = File(localPath);

      if (await file.exists()) {
        imLog('从视频文件获取时长', tag: 'VideoMessage');
        final info = await VideoProcessor.getVideoInfo(localPath);
        if (info != null && info.duration != null && mounted) {
          // ⚠️ VideoCompress 返回的 duration 已经是毫秒，不要再乘 1000！
          final durationMs = info.duration!.toInt();
          setState(() {
            _cachedDurationMs = durationMs;
          });
          // 保存到元数据缓存，下次直接读取
          await _writeMetadataCache(hash, durationMs);
          imLog('视频时长 ${durationMs}ms', tag: 'VideoMessage');
        }
      }
    } catch (e) {
      imLogWarn('获取缓存时长失败: $e', tag: 'VideoMessage');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);

    // 计算尺寸
    final width = widget.message.width ?? 200;
    final height = widget.message.height ?? 150;
    final aspectRatio = width / height;

    return GestureDetector(
      onTap: () => _onTap(context),
      child: Container(
        constraints: const BoxConstraints(
          maxWidth: 240,
          maxHeight: 320,
        ),
        child: AspectRatio(
          aspectRatio: aspectRatio.clamp(0.5, 2.0),
          child: Container(
            decoration: BoxDecoration(
              color: colors.surfaceVariant,
              borderRadius: widget.isSentByMe
                  ? MessageStyles.bubbleRadiusSent
                  : MessageStyles.bubbleRadiusReceived,
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                // 封面图（优先使用缩略图，否则显示占位符）
                _buildThumbnail(colors),
                // 下载进度或播放按钮（始终存在，上传时被遮罩覆盖，遮罩淡出后自然显示）
                _buildCenterOverlay(colors),
                // 时长标签
                if (_durationMs != null || widget.message.text != null)
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: _buildDurationLabel(colors),
                  ),
                // Phase 20: 上传进度遮罩（乐观更新）
                if (widget.uploadTaskId != null && widget.isSentByMe)
                  MediaUploadOverlay(
                    uploadTaskId: widget.uploadTaskId!,
                    onCancel: widget.onCancelUpload,
                    onRetry: widget.onRetryUpload,
                    onResume: widget.onResumeUpload,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 视频缩略图最大尺寸
  static const int _thumbnailMaxSize = 400;

  /// 构建缩略图
  ///
  /// 🔧 优化：自己发送的消息优先使用本地缩略图，避免切换到远程 URL 时白屏
  /// 优先级（发送）：本地缩略图 > 远程缩略图 > 占位符
  /// 优先级（接收）：远程缩略图 > 占位符
  Widget _buildThumbnail(ImColorScheme colors) {
    // 🔧 自己发送的消息：优先使用本地缩略图（避免上传完成后切换到远程 URL 导致白屏）
    if (widget.isSentByMe &&
        _localThumbnailPath != null &&
        _localThumbnailPath!.isNotEmpty) {
      final file = File(_localThumbnailPath!);
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.file(
          file,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          cacheWidth: _thumbnailMaxSize,
          gaplessPlayback: true, // 防止重建时闪烁
          errorBuilder: (context, error, stackTrace) {
            // 本地缩略图加载失败，fallback 到远程缩略图
            if (_thumbnailUrl != null && _thumbnailUrl!.isNotEmpty) {
              return _buildRemoteThumbnail(colors);
            }
            return _buildThumbnailPlaceholder(colors);
          },
        ),
      );
    }

    // 远程缩略图（接收的消息，或发送消息无本地缩略图时）
    if (_thumbnailUrl != null && _thumbnailUrl!.isNotEmpty) {
      return _buildRemoteThumbnail(colors);
    }

    // 本地缩略图（fallback）
    if (_localThumbnailPath != null && _localThumbnailPath!.isNotEmpty) {
      final file = File(_localThumbnailPath!);
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.file(
          file,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          cacheWidth: _thumbnailMaxSize,
          gaplessPlayback: true,
          errorBuilder: (context, error, stackTrace) =>
              _buildThumbnailPlaceholder(colors),
        ),
      );
    }

    // 无缩略图时显示占位符
    return _buildThumbnailPlaceholder(colors);
  }

  /// 构建远程缩略图
  Widget _buildRemoteThumbnail(ImColorScheme colors) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: CachedNetworkImage(
        imageUrl: _thumbnailUrl!,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        maxWidthDiskCache: _thumbnailMaxSize,
        memCacheWidth: _thumbnailMaxSize,
        placeholder: (context, url) => _buildThumbnailPlaceholder(colors),
        errorWidget: (context, url, error) =>
            _buildThumbnailPlaceholder(colors),
      ),
    );
  }

  Widget _buildThumbnailPlaceholder(ImColorScheme colors) {
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceVariant,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Center(
        child: Icon(
          Icons.videocam_outlined,
          size: 48,
          color: colors.textTertiary,
        ),
      ),
    );
  }

  /// 构建中心覆盖层（下载进度或播放按钮）
  ///
  /// 🔧 使用 AnimatedSwitcher 平滑过渡，避免下载完成时白屏闪烁
  Widget _buildCenterOverlay(ImColorScheme colors) {
    Widget child;
    String key;

    // 🔧 下载进度达到 100% 时直接显示播放按钮，避免文件验证期间的白屏
    if (_isDownloading && _downloadProgress < 1.0) {
      child = _buildDownloadProgress(colors);
      key = 'downloading';
    } else if (_downloadFailed && !_hasLocalFile) {
      child = _buildRetryButton(colors);
      key = 'failed';
    } else if (_hasLocalFile || (_isDownloading && _downloadProgress >= 1.0)) {
      // 已有本地文件，或下载 100% 但还在验证中
      child = _buildPlayButton(colors);
      key = 'play';
    } else if (_needsDownload && !widget.isSentByMe) {
      // 🔧 仅接收的消息显示下载按钮，发送的消息直接显示播放按钮
      child = _buildDownloadButton(colors);
      key = 'download';
    } else {
      child = _buildPlayButton(colors);
      key = 'play';
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      child: KeyedSubtree(
        key: ValueKey(key),
        child: child,
      ),
    );
  }

  Widget _buildDownloadProgress(ImColorScheme colors) {
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.5),
        shape: BoxShape.circle,
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: 40,
            height: 40,
            child: CircularProgressIndicator(
              value: _downloadProgress > 0 ? _downloadProgress : null,
              strokeWidth: 3,
              color: Colors.white,
            ),
          ),
          Text(
            '${(_downloadProgress * 100).toInt()}%',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDownloadButton(ImColorScheme colors) {
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.5),
        shape: BoxShape.circle,
      ),
      child: const Icon(
        Icons.download_rounded,
        color: Colors.white,
        size: 32,
      ),
    );
  }

  Widget _buildRetryButton(ImColorScheme colors) {
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.5),
        shape: BoxShape.circle,
      ),
      child: const Icon(
        Icons.refresh_rounded,
        color: Colors.white,
        size: 32,
      ),
    );
  }

  Widget _buildPlayButton(ImColorScheme colors) {
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.5),
        shape: BoxShape.circle,
      ),
      child: const Icon(
        Icons.play_arrow,
        color: Colors.white,
        size: 32,
      ),
    );
  }

  Widget _buildDurationLabel(ImColorScheme colors) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        _formatDuration(),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
        ),
      ),
    );
  }

  /// 格式化时长
  String _formatDuration() {
    // 优先使用 metadata 中的时长（毫秒）
    if (_durationMs != null && _durationMs! > 0) {
      final seconds = (_durationMs! / 1000).round();
      final minutes = seconds ~/ 60;
      final remainingSeconds = seconds % 60;
      return '$minutes:${remainingSeconds.toString().padLeft(2, '0')}';
    }

    // 兼容：text 字段可能包含时长信息
    if (widget.message.text != null && widget.message.text!.isNotEmpty) {
      return widget.message.text!;
    }
    return '';
  }

  void _onTap(BuildContext context) {
    // 正在下载：不响应点击
    if (_isDownloading) {
      return;
    }

    // 🔧 自己发送的消息：直接播放（不触发下载）
    // 发送的视频应该可以从远程 URL 直接播放
    if (widget.isSentByMe) {
      // 继续执行下面的播放逻辑
    }
    // 下载失败或未下载：触发下载（仅接收的消息）
    else if (_downloadFailed || (!_hasLocalFile && _needsDownload)) {
      _startDownload();
      return;
    }

    // 获取文件名
    final filename = widget.message.name ?? 'video.mp4';

    // 确定本地文件路径
    String? localFilePath = _localCachePath;
    if (localFilePath == null) {
      final metaLocalPath =
          widget.message.metadata?['localFilePath'] as String?;
      if (metaLocalPath != null && metaLocalPath.isNotEmpty) {
        localFilePath = metaLocalPath.startsWith('file://')
            ? metaLocalPath.substring(7)
            : metaLocalPath;
      }
    }

    // 跳转到视频播放页面
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => AttachmentViewerPage(
          url: _videoUrl,
          filename: filename,
          fileSize: widget.message.size,
          localFilePath: localFilePath,
          messageId: widget.message.id,
        ),
      ),
    );
  }
}
