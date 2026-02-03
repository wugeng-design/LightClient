/// 图片消息气泡组件
///
/// Phase 19: 媒体消息支持 - 接收端图片显示
/// Phase 20: 媒体消息乐观更新 - 上传进度显示
///
/// 功能：
/// - 显示图片缩略图/原图
/// - 接收图片时自动预下载到本地缓存
/// - 下载进度显示
/// - 加载占位符和错误状态
/// - 点击查看大图
/// - 显示发送状态
/// - 显示上传进度（乐观更新）
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart' as chat_core;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:crypto/crypto.dart';

import 'package:arise_edx/core/http/http_client_adapter_io.dart'
    if (dart.library.html) 'package:arise_edx/core/http/http_client_adapter_stub.dart';
import '../../../../../../core/i18n/app_localizations.dart';
import '../../../../core/logging/im_logger.dart';
import '../../../pages/media/image_preview_page.dart';
import '../../../theme/im_design_tokens.dart';
import '../../../theme/message_styles.dart';
import '../media_upload_overlay.dart';

/// 图片消息气泡
class ImageMessageBubble extends StatefulWidget {
  const ImageMessageBubble({
    super.key,
    required this.message,
    required this.isSentByMe,
    this.uploadTaskId,
    this.onTap,
    this.onCancelUpload,
    this.onRetryUpload,
    this.onResumeUpload,
    this.onLocalFileNotFound,
  });

  /// 图片消息
  final chat_core.ImageMessage message;

  /// 是否是自己发送的消息
  final bool isSentByMe;

  /// 上传任务 ID（等于 message.id，客户端生成的 UUID）
  /// 用于 Phase 20 媒体消息乐观更新，追踪上传进度
  /// 注意：这不是 MAM stanzaId（那是服务器分配的）
  final String? uploadTaskId;

  /// 点击回调（查看大图）
  final VoidCallback? onTap;

  /// 取消上传回调
  final VoidCallback? onCancelUpload;

  /// 重试上传回调
  final VoidCallback? onRetryUpload;

  /// 继续上传回调（暂停后继续）
  final VoidCallback? onResumeUpload;

  /// 本地文件不存在回调
  ///
  /// 当预览页面检测到 localFilePath 对应的文件不存在时触发，
  /// 用于清理数据库中的 localFilePath，避免下次仍尝试加载不存在的文件。
  final VoidCallback? onLocalFileNotFound;

  /// 默认尺寸（当图片没有宽高信息时使用，如 OOB 消息）
  static const double _defaultSize = 180.0;

  // ===========================================================================
  // 尺寸缓存（会话级别，避免重复计算）
  // ===========================================================================

  /// 显示尺寸缓存：messageId -> Size
  ///
  /// 缓存键包含屏幕宽度，确保横竖屏切换时重新计算
  static final Map<String, Size> _sizeCache = {};

  /// 清除缓存（退出会话时调用）
  static void clearCache() => _sizeCache.clear();

  @override
  State<ImageMessageBubble> createState() => _ImageMessageBubbleState();
}

class _ImageMessageBubbleState extends State<ImageMessageBubble> {
  /// 下载状态
  bool _isDownloading = false;
  double _downloadProgress = 0.0;
  String? _localCachePath;
  bool _downloadFailed = false;
  CancelToken? _cancelToken;

  /// 动态检测到的图片尺寸（用于修复旧消息尺寸错误）
  Size? _detectedSize;

  /// 获取图片 URL
  String get _imageUrl {
    final fileUrl = widget.message.metadata?['fileUrl'] as String?;
    return (fileUrl?.isNotEmpty == true) ? fileUrl! : widget.message.source;
  }

  /// 是否需要下载（网络图片）
  bool get _needsDownload {
    final url = _imageUrl;
    if (url.isEmpty) return false;
    if (url.startsWith('file://') || url.startsWith('/')) {
      return false;
    }
    return url.startsWith('https://') || url.startsWith('http://');
  }

  /// 是否已有本地文件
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
    _checkAndDownload();
    _checkAndDetectDimensions();
  }

  /// 动态检测图片实际尺寸
  ///
  /// 始终检测，以修复任何可能的尺寸错误（如 EXIF 旋转问题）
  Future<void> _checkAndDetectDimensions() async {
    // 等待本地缓存路径就绪
    await Future.delayed(const Duration(milliseconds: 200));

    String? imagePath = _localCachePath;
    if (imagePath == null) {
      final localFilePath = widget.message.metadata?['localFilePath'] as String?;
      if (localFilePath != null && localFilePath.isNotEmpty) {
        imagePath = localFilePath.startsWith('file://')
            ? localFilePath.substring(7)
            : localFilePath;
      }
    }
    if (imagePath == null) {
      final source = widget.message.source;
      if (source.startsWith('/') || source.startsWith('file://')) {
        imagePath = source.startsWith('file://') ? source.substring(7) : source;
      }
    }

    if (imagePath == null) return;

    final file = File(imagePath);
    if (!await file.exists()) return;

    try {
      // 使用 Flutter 的图片解码器获取实际尺寸（会正确处理 EXIF 旋转）
      final bytes = await file.readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final image = frame.image;
      final actualWidth = image.width;
      final actualHeight = image.height;
      image.dispose();

      if (mounted && actualWidth > 0 && actualHeight > 0) {
        // 检查是否与消息中的尺寸不同
        final msgWidth = widget.message.width ?? 0;
        final msgHeight = widget.message.height ?? 0;
        if (actualWidth != msgWidth || actualHeight != msgHeight) {
          imLog('🔧 检测到尺寸差异: 消息=${msgWidth}x$msgHeight, 实际=${actualWidth}x$actualHeight',
              tag: 'ImageMessage');
          setState(() {
            _detectedSize = Size(actualWidth.toDouble(), actualHeight.toDouble());
          });
        }
      }
    } catch (e) {
      imLogWarn('动态检测图片尺寸失败: $e', tag: 'ImageMessage');
    }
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

    // 本地文件路径（source 是本地路径）
    final source = widget.message.source;
    if (source.startsWith('/') || source.startsWith('file://')) {
      final path = source.startsWith('file://') ? source.substring(7) : source;
      final file = File(path);
      if (await file.exists()) {
        if (mounted) {
          setState(() {
            _localCachePath = path;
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

    // 需要下载：WiFi 下自动下载
    if (_needsDownload) {
      final isWifi = await _isWifiConnected();
      if (isWifi) {
        _startDownload();
      }
    }
  }

  /// 获取已缓存的文件路径
  Future<String?> _getCachedFilePath() async {
    final url = _imageUrl;
    if (url.isEmpty) return null;

    final cacheDir = await getTemporaryDirectory();
    final hash = _getCacheHash(url);
    final ext = _getExtension(url);
    final localPath = '${cacheDir.path}/image_cache/image_$hash.$ext';
    final file = File(localPath);

    if (await file.exists()) {
      final size = await file.length();
      // 文件大于 1KB 才认为有效
      if (size > 1024) {
        return localPath;
      }
    }
    return null;
  }

  /// 生成缓存 hash
  String _getCacheHash(String url) {
    final cacheKey = widget.message.metadata?['cacheKey'] as String?;
    if (cacheKey != null && cacheKey.isNotEmpty) {
      return md5.convert(utf8.encode(cacheKey)).toString();
    }
    return md5.convert(utf8.encode(url)).toString();
  }

  /// 获取文件扩展名
  String _getExtension(String url) {
    try {
      final ext = url.split('.').last.split('?').first.toLowerCase();
      if (['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp'].contains(ext)) {
        return ext;
      }
    } catch (_) {}
    return 'jpg';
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

  /// 开始下载图片
  Future<void> _startDownload() async {
    if (_isDownloading) return;

    final url = _imageUrl;
    if (url.isEmpty) return;

    setState(() {
      _isDownloading = true;
      _downloadProgress = 0.0;
      _downloadFailed = false;
    });

    try {
      final cacheDir = await getTemporaryDirectory();
      final hash = _getCacheHash(url);
      final ext = _getExtension(url);
      final localPath = '${cacheDir.path}/image_cache/image_$hash.$ext';
      final file = File(localPath);

      await file.parent.create(recursive: true);

      imLog('开始下载图片: $url', tag: 'ImageMessage');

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

      final downloadedSize = await file.length();
      if (downloadedSize < 1024) {
        await file.delete();
        throw Exception('下载的图片文件无效 (${downloadedSize}B)');
      }

      imLog('图片下载完成: $localPath (${downloadedSize ~/ 1024}KB)',
          tag: 'ImageMessage');

      if (mounted) {
        setState(() {
          _isDownloading = false;
          _localCachePath = localPath;
        });
        // 下载完成后检测尺寸
        _checkAndDetectDimensions();
      }
    } catch (e) {
      if (e is DioException && e.type == DioExceptionType.cancel) {
        imLog('图片下载已取消', tag: 'ImageMessage');
      } else {
        imLogWarn('图片下载失败: $e', tag: 'ImageMessage');
      }
      if (mounted) {
        setState(() {
          _isDownloading = false;
          _downloadFailed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);
    final screenWidth = MediaQuery.of(context).size.width;
    final maxWidth = screenWidth * MessageStyles.imageMaxWidthRatio;

    // 计算显示尺寸（使用缓存）
    final displaySize = _getDisplaySize(maxWidth);

    // 注意：不要在这里设置 margin 和 alignment
    // flutter_chat_ui 的 ChatMessage 组件已经处理了消息的对齐和间距
    //
    // 使用 SizedBox 固定尺寸，防止上传进度更新时布局跳动
    return SizedBox(
      width: displaySize.width,
      height: displaySize.height,
      child: GestureDetector(
        onTap: _onTap,
        child: Stack(
          children: [
            // 图片容器（使用 Hero 实现微信风格的放大动画）
            Hero(
              tag: 'image_${widget.message.id}',
              child: ClipRRect(
                borderRadius: widget.isSentByMe
                    ? MessageStyles.bubbleRadiusSent
                    : MessageStyles.bubbleRadiusReceived,
                child: _buildImage(colors, displaySize),
              ),
            ),
            // 下载进度遮罩
            if (_isDownloading) _buildDownloadOverlay(colors, displaySize),
            // 下载按钮（未下载时）
            if (!_hasLocalFile && _needsDownload && !_isDownloading && !_downloadFailed)
              _buildDownloadButton(colors, displaySize),
            // 重试按钮（下载失败时）
            if (_downloadFailed && !_hasLocalFile)
              _buildRetryButton(colors, displaySize),
            // Phase 20: 上传进度遮罩（乐观更新）
            // 使用 RepaintBoundary 隔离遮罩动画的重绘，防止影响图片
            if (widget.uploadTaskId != null && widget.isSentByMe)
              RepaintBoundary(
                child: MediaUploadOverlay(
                  uploadTaskId: widget.uploadTaskId!,
                  onCancel: widget.onCancelUpload,
                  onRetry: widget.onRetryUpload,
                  onResume: widget.onResumeUpload,
                ),
              ),
            // 发送状态指示器（上传完成后显示）
            // 注意：仅显示发送中的转圈圈，错误指示器已移至消息气泡左侧（参照微信设计）
            if (widget.isSentByMe &&
                widget.uploadTaskId == null &&
                widget.message.status == chat_core.MessageStatus.sending)
              _buildStatusIndicator(colors, displaySize),
          ],
        ),
      ),
    );
  }

  /// 获取显示尺寸（带缓存）
  ///
  /// 缓存键：messageId_maxWidth（支持横竖屏切换）
  /// 如果有动态检测到的尺寸，使用检测值并更新缓存
  Size _getDisplaySize(double maxWidth) {
    final cacheKey = '${widget.message.id}_${maxWidth.toInt()}';

    // 如果有动态检测到的尺寸，重新计算并更新缓存
    if (_detectedSize != null) {
      final size = _calculateDisplaySizeFromDimensions(
        _detectedSize!.width,
        _detectedSize!.height,
        maxWidth,
      );
      ImageMessageBubble._sizeCache[cacheKey] = size;
      return size;
    }

    return ImageMessageBubble._sizeCache
        .putIfAbsent(cacheKey, () => _calculateDisplaySize(maxWidth));
  }

  /// 计算显示尺寸（实际计算逻辑）
  Size _calculateDisplaySize(double maxWidth) {
    // 没有尺寸信息时使用默认尺寸（如 OOB 消息）
    final width = widget.message.width ?? ImageMessageBubble._defaultSize;
    final height = widget.message.height ?? ImageMessageBubble._defaultSize;
    return _calculateDisplaySizeFromDimensions(width.toDouble(), height.toDouble(), maxWidth);
  }

  /// 根据给定尺寸计算显示尺寸
  Size _calculateDisplaySizeFromDimensions(double width, double height, double maxWidth) {
    // 计算缩放比例
    double scale = 1.0;

    if (width > maxWidth) {
      scale = maxWidth / width;
    }

    final scaledHeight = height * scale;
    if (scaledHeight > MessageStyles.imageMaxHeight) {
      scale = MessageStyles.imageMaxHeight / height;
    }

    final displayWidth =
        (width * scale).clamp(MessageStyles.imageMinSize, maxWidth);
    final displayHeight = (height * scale)
        .clamp(MessageStyles.imageMinSize, MessageStyles.imageMaxHeight);

    return Size(displayWidth, displayHeight);
  }

  /// 列表缩略图最大尺寸（限制内存占用）
  static const int _thumbnailMaxSize = 400;

  /// 构建图片
  ///
  /// 🔧 修复：不指定 cacheWidth 和 cacheHeight 同时为相同值
  /// 只约束最大尺寸，让图片自动保持原始比例
  ///
  /// 🔧 优化：优先使用本地文件，避免上传完成后切换到远程 URL 导致闪烁
  Widget _buildImage(ImColorScheme colors, Size displaySize) {
    // 🔍 调试日志：打印图片加载信息
    imLog('🔍 开始加载图片: msgId=${widget.message.id}', tag: 'ImageBubble');

    // 🔧 优先级 1：metadata 中的本地文件路径（上传完成后仍保留）
    // 这样上传完成后不会切换到远程 URL，避免闪烁
    final metadataLocalPath = widget.message.metadata?['localFilePath'] as String?;
    imLog('🔍 metadata localFilePath: $metadataLocalPath', tag: 'ImageBubble');

    if (metadataLocalPath != null && metadataLocalPath.isNotEmpty) {
      final filePath = metadataLocalPath.startsWith('file://')
          ? metadataLocalPath.substring(7)
          : metadataLocalPath;
      final file = File(filePath);
      final exists = file.existsSync();
      imLog('🔍 检查文件存在: $filePath, exists=$exists', tag: 'ImageBubble');

      // 同步检查文件是否存在（避免 async 导致的闪烁）
      if (exists) {
        imLog('✅ 使用 metadata 本地文件', tag: 'ImageBubble');
        return _buildLocalFileImage(colors, displaySize, filePath);
      }
    }

    // 🔧 优先级 2：下载后的本地缓存
    if (_localCachePath != null) {
      imLog('✅ 使用下载缓存: $_localCachePath', tag: 'ImageBubble');
      return _buildLocalFileImage(colors, displaySize, _localCachePath!);
    }

    final imageUrl = widget.message.source;
    imLog('🔍 source: $imageUrl', tag: 'ImageBubble');

    if (imageUrl.isEmpty) {
      imLogWarn('❌ source 为空，显示错误占位符', tag: 'ImageBubble');
      return _buildErrorPlaceholder(colors, displaySize);
    }

    // 🔧 优先级 3：source 是本地路径（发送中的图片）
    if (imageUrl.startsWith('/') || imageUrl.startsWith('file://')) {
      final filePath = imageUrl.startsWith('file://') ? imageUrl.substring(7) : imageUrl;
      imLog('✅ source 是本地路径: $filePath', tag: 'ImageBubble');
      return _buildLocalFileImage(colors, displaySize, filePath);
    }

    // 网络图片：如果正在下载或需要下载，显示占位符
    if (_isDownloading || (_needsDownload && !_hasLocalFile)) {
      imLog('⏳ 显示加载占位符: isDownloading=$_isDownloading, needsDownload=$_needsDownload, hasLocalFile=$_hasLocalFile', tag: 'ImageBubble');
      return _buildLoadingPlaceholder(colors, displaySize);
    }

    // 🔧 优先级 4：网络图片（CachedNetworkImage 作为 fallback）
    return CachedNetworkImage(
      imageUrl: imageUrl,
      width: displaySize.width,
      height: displaySize.height,
      fit: BoxFit.contain, // 使用 contain 保持完整图片比例
      maxWidthDiskCache: _thumbnailMaxSize,
      memCacheWidth: _thumbnailMaxSize, // 只设置宽度
      placeholder: (context, url) =>
          _buildLoadingPlaceholder(colors, displaySize),
      errorWidget: (context, url, error) =>
          _buildErrorPlaceholder(colors, displaySize),
    );
  }

  /// 构建本地文件图片（统一方法，避免代码重复）
  ///
  /// 🔧 关键优化：
  /// - 使用 gaplessPlayback: true 保持旧图片直到新图片准备好
  /// - 背景色防止白屏
  /// - 移除 frameBuilder 动画（每次 rebuild 会重置，导致闪烁）
  Widget _buildLocalFileImage(ImColorScheme colors, Size displaySize, String filePath) {
    return Container(
      width: displaySize.width,
      height: displaySize.height,
      color: colors.messageBubbleReceived, // 背景色防止白屏闪烁
      child: Image.file(
        File(filePath),
        key: ValueKey(filePath), // 使用文件路径作为 key，保持 widget 稳定
        width: displaySize.width,
        height: displaySize.height,
        fit: BoxFit.contain, // 使用 contain 保持完整图片比例
        cacheWidth: _thumbnailMaxSize, // 只设置宽度，高度自动按比例缩放
        gaplessPlayback: true, // 🔧 关键：保持旧图片直到新图片加载完成
        errorBuilder: (context, error, stackTrace) {
          return _buildErrorPlaceholder(colors, displaySize);
        },
      ),
    );
  }

  /// 构建下载进度遮罩
  Widget _buildDownloadOverlay(ImColorScheme colors, Size displaySize) {
    return Positioned.fill(
      child: Container(
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.5),
          borderRadius: widget.isSentByMe
              ? MessageStyles.bubbleRadiusSent
              : MessageStyles.bubbleRadiusReceived,
        ),
        child: Center(
          child: SizedBox(
            width: 48,
            height: 48,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CircularProgressIndicator(
                  value: _downloadProgress > 0 ? _downloadProgress : null,
                  strokeWidth: 3,
                  color: Colors.white,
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
          ),
        ),
      ),
    );
  }

  /// 构建下载按钮
  Widget _buildDownloadButton(ImColorScheme colors, Size displaySize) {
    return Positioned.fill(
      child: Container(
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.3),
          borderRadius: widget.isSentByMe
              ? MessageStyles.bubbleRadiusSent
              : MessageStyles.bubbleRadiusReceived,
        ),
        child: Center(
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.5),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.download_rounded,
              color: Colors.white,
              size: 28,
            ),
          ),
        ),
      ),
    );
  }

  /// 构建重试按钮
  Widget _buildRetryButton(ImColorScheme colors, Size displaySize) {
    return Positioned.fill(
      child: Container(
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.3),
          borderRadius: widget.isSentByMe
              ? MessageStyles.bubbleRadiusSent
              : MessageStyles.bubbleRadiusReceived,
        ),
        child: Center(
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.5),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.refresh_rounded,
              color: Colors.white,
              size: 28,
            ),
          ),
        ),
      ),
    );
  }

  /// 构建加载占位符
  Widget _buildLoadingPlaceholder(ImColorScheme colors, Size displaySize) {
    // 根据消息发送方向选择背景色
    final backgroundColor = widget.isSentByMe
        ? colors.messageBubbleSent
        : colors.messageBubbleReceived;

    return Container(
      width: displaySize.width,
      height: displaySize.height,
      color: backgroundColor,
      child: Center(
        child: Icon(
          Icons.image_outlined,
          size: 48,
          color: colors.textTertiary,
        ),
      ),
    );
  }

  /// 构建错误占位符
  Widget _buildErrorPlaceholder(ImColorScheme colors, Size displaySize) {
    // 根据消息发送方向选择背景色
    final backgroundColor = widget.isSentByMe
        ? colors.messageBubbleSent
        : colors.messageBubbleReceived;

    return Container(
      width: displaySize.width,
      height: displaySize.height,
      color: backgroundColor,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.broken_image_outlined,
            size: 32,
            color: colors.textTertiary,
          ),
          const SizedBox(height: 4),
          Builder(
            builder: (context) => Text(
              AppLocalizations.of(context).imageLoadFailed,
              style: MessageStyles.systemText(colors.textTertiary),
            ),
          ),
        ],
      ),
    );
  }

  /// 构建状态指示器
  ///
  /// 微信风格：图片消息只显示发送中和发送失败状态，不显示已送达/已读
  Widget _buildStatusIndicator(ImColorScheme colors, Size displaySize) {
    final status = widget.message.status;
    if (status == null) return const SizedBox.shrink();

    switch (status) {
      case chat_core.MessageStatus.sending:
        return Positioned(
          right: 8,
          bottom: 8,
          child: SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white70,
            ),
          ),
        );
      case chat_core.MessageStatus.sent:
      case chat_core.MessageStatus.delivered:
      case chat_core.MessageStatus.seen:
        // 微信风格：发送成功后不显示状态图标
        return const SizedBox.shrink();
      case chat_core.MessageStatus.error:
        return Positioned(
          right: 8,
          bottom: 8,
          child: Container(
            padding: MessageStyles.statusIndicatorPadding,
            decoration: MessageStyles.statusIndicator(Colors.black26),
            child: Icon(
              Icons.error_outline,
              size: 14,
              color: colors.error,
            ),
          ),
        );
    }
  }

  /// 从 URL 中提取文件名
  String? _extractFileNameFromUrl(String url) {
    try {
      final uri = Uri.parse(url);
      final pathSegments = uri.pathSegments;
      if (pathSegments.isNotEmpty) {
        return pathSegments.last;
      }
    } catch (_) {
      // ignore
    }
    return null;
  }

  /// 点击处理
  void _onTap() {
    // 正在下载：不响应点击
    if (_isDownloading) {
      return;
    }

    // 下载失败或未下载：触发下载
    if (_downloadFailed || (!_hasLocalFile && _needsDownload)) {
      _startDownload();
      return;
    }

    // 自定义点击回调
    if (widget.onTap != null) {
      widget.onTap!();
      return;
    }

    // 默认：显示大图
    _showFullImage(context);
  }

  /// 显示大图预览
  void _showFullImage(BuildContext context) {
    if (widget.message.source.isEmpty && _localCachePath == null) return;

    // 优先使用 metadata 中的原图 URL，否则使用 source（可能是缩略图）
    final fileUrl = widget.message.metadata?['fileUrl'] as String?;
    final fullImageUrl =
        fileUrl?.isNotEmpty == true ? fileUrl! : widget.message.source;

    // 优先使用已下载的本地缓存
    String? localFilePath = _localCachePath;
    if (localFilePath == null) {
      localFilePath = widget.message.metadata?['localFilePath'] as String?;
    }

    // 从 URL 获取文件名（ImageMessage 没有 name 属性）
    final fileName =
        _extractFileNameFromUrl(fullImageUrl) ?? 'image_${widget.message.id}.jpg';

    // 缩放展开动画 + 背景淡入
    Navigator.of(context).push(
      PageRouteBuilder(
        opaque: false,
        pageBuilder: (context, animation, secondaryAnimation) => ImagePreviewPage(
          imageUrl: fullImageUrl,
          heroTag: 'image_${widget.message.id}',
          fileName: fileName,
          localFilePath: localFilePath,
          messageId: widget.message.id,
          onLocalFileNotFound: widget.onLocalFileNotFound,
          animation: animation, // 传递动画给预览页面控制背景淡入
        ),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          // 背景直接显示，图片缩放在 ImagePreviewPage 内部处理
          return child;
        },
        transitionDuration: const Duration(milliseconds: 300),
        reverseTransitionDuration: const Duration(milliseconds: 250),
      ),
    );
  }
}
