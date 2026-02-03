import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:photo_view/photo_view.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:path_provider/path_provider.dart';
import 'package:dio/dio.dart';
import 'package:open_file/open_file.dart';
import '../../services/file_preview_service.dart';
import 'package:crypto/crypto.dart';
import 'dart:convert';
import '../overlay/overlay.dart';
import 'pdf_viewer_widget.dart';
import 'video_player_widget.dart';
import 'audio_player_widget.dart';
import '../../di/shared_dependency_injection.dart';
import '../../../features/im_v2/presentation/providers/message/messages_provider.dart';

/// 附件预览页
///
/// 功能:
/// - 图片预览(缩放、拖拽)
/// - PDF 内置查看
/// - 视频内置播放
/// - 音频内置播放
/// - 文件下载
/// - 下载进度显示
/// - 下载后打开文件
///
/// 对象存储支持:
/// - 通过 [md5] 参数获取临时访问链接
/// - 自动从 URL 解析 md5（如果未提供）
class AttachmentViewerPage extends ConsumerStatefulWidget {
  const AttachmentViewerPage({
    super.key,
    required this.url,
    required this.filename,
    this.fileSize,
    this.md5,
    this.localFilePath,
    this.messageId,
    this.onLocalFileNotFound,
  });

  /// 原始文件 URL
  final String url;

  /// 文件名
  final String filename;

  /// 文件大小（字节）
  final int? fileSize;

  /// 文件 MD5（用于获取临时访问链接）
  ///
  /// 场景1：Lesson 附件直接传入 md5
  /// 场景2：IM 文件消息从 URL 中解析
  final String? md5;

  /// 本地文件路径（发送的媒体消息）
  ///
  /// 如果提供且文件存在，优先使用本地文件播放/显示，避免：
  /// - 服务器处理延迟导致的加载失败
  /// - 不必要的网络请求
  final String? localFilePath;

  /// 消息 ID（可选）
  ///
  /// 用于当本地文件不存在时清理数据库中的 localFilePath。
  /// 传入此参数后，组件会在检测到本地文件不存在时自动清理数据库。
  final String? messageId;

  /// 本地文件不存在回调
  ///
  /// 当 localFilePath 指定的文件不存在时触发，
  /// 调用方可以在此回调中清理数据库中的 localFilePath。
  final VoidCallback? onLocalFileNotFound;

  @override
  ConsumerState<AttachmentViewerPage> createState() => _AttachmentViewerPageState();
}

class _AttachmentViewerPageState extends ConsumerState<AttachmentViewerPage> {
  bool _isDownloading = false;
  double _downloadProgress = 0.0;
  String? _downloadedPath;
  String? _error;

  /// 临时访问 URL（从对象存储 API 获取）
  String? _accessUrl;

  /// 是否正在加载临时 URL
  bool _isLoadingAccessUrl = true;

  @override
  void initState() {
    super.initState();
    _loadAccessUrl();
  }

  /// 获取临时访问 URL
  ///
  /// 优化：先检查本地文件是否存在
  /// 1. 优先检查 localFilePath 参数（IM 发送的本地文件）
  /// 2. 再检查缓存文件
  /// 3. 最后调用 API 获取 presigned URL
  Future<void> _loadAccessUrl() async {
    try {
      // 🔍 调试日志：打印初始参数
      debugPrint('[AttachmentViewer] ========== 开始加载文件 ==========');
      debugPrint('[AttachmentViewer] 文件名: ${widget.filename}');
      debugPrint('[AttachmentViewer] URL: ${widget.url}');
      debugPrint('[AttachmentViewer] localFilePath: ${widget.localFilePath}');
      debugPrint('[AttachmentViewer] messageId: ${widget.messageId}');

      // 🔧 优先检查 localFilePath（IM 发送的本地文件）
      if (widget.localFilePath != null && widget.localFilePath!.isNotEmpty) {
        debugPrint('[AttachmentViewer] 🔍 检查本地文件路径...');
        final localFile = File(widget.localFilePath!);
        final exists = await localFile.exists();
        debugPrint('[AttachmentViewer] 本地文件是否存在: $exists');

        if (exists) {
          final fileSize = await localFile.length();
          debugPrint('[AttachmentViewer] ✅ 使用本地文件: ${widget.localFilePath}');
          debugPrint('[AttachmentViewer] 文件大小: ${fileSize} bytes');
          if (mounted) {
            setState(() {
              // 🔧 使用本地文件路径作为 _accessUrl，这样 _effectiveUrl 返回本地路径
              // 图片和 PDF 查看器会检测到本地路径并直接使用，避免不必要的网络下载
              _accessUrl = widget.localFilePath;
              _isLoadingAccessUrl = false;
              _downloadedPath = widget.localFilePath;
            });

            // Office 文件有本地文件时直接打开
            if (_isOfficeFile(widget.filename)) {
              debugPrint('[AttachmentViewer] 📄 Office 文件，直接打开');
              _openAndPop(widget.localFilePath!);
            }
          }
          return;
        } else {
          debugPrint('[AttachmentViewer] ❌ 本地文件不存在: ${widget.localFilePath}');
          // 本地文件不存在，清理数据库并触发回调
          _handleLocalFileNotFound();
        }
      } else {
        debugPrint('[AttachmentViewer] ⚠️ 未提供 localFilePath，将从远程下载');
      }

      // 优化：检查本地是否已有缓存文件
      final hasCached = await _checkLocalCache();
      if (hasCached) {
        debugPrint('[AttachmentViewer] 本地缓存存在，跳过获取 presigned URL');

        // 对于非预览文件，设置 _downloadedPath 以显示"打开文件"按钮
        String? downloadedPath;
        if (!_isPreviewableFile(widget.filename)) {
          final dir = await getApplicationDocumentsDirectory();
          downloadedPath = '${dir.path}/downloads/${widget.filename}';
        }

        if (mounted) {
          setState(() {
            // 使用原始 URL，CachedNetworkImage 会通过 cacheKey 从缓存读取
            _accessUrl = widget.url;
            _isLoadingAccessUrl = false;
            if (downloadedPath != null) {
              _downloadedPath = downloadedPath;
            }
          });

          // Office 文件有缓存时直接打开
          if (_isOfficeFile(widget.filename) && downloadedPath != null) {
            _openAndPop(downloadedPath);
          }
        }
        return;
      }

      // 无缓存，调用 API 获取 presigned URL
      final fileAccessService = ref.read(fileAccessServiceProvider);
      final accessUrl = await fileAccessService.getAccessUrl(
        widget.url,
        md5: widget.md5,
      );

      if (mounted) {
        setState(() {
          _accessUrl = accessUrl;
          _isLoadingAccessUrl = false;
        });

        // Office 文件自动下载并打开
        if (_isOfficeFile(widget.filename)) {
          _downloadAndOpenOfficeFile();
        }
      }
    } catch (e) {
      debugPrint('[AttachmentViewer] 获取临时 URL 失败: $e');
      if (mounted) {
        setState(() {
          // 失败时使用原始 URL
          _accessUrl = widget.url;
          _isLoadingAccessUrl = false;
        });
      }
    }
  }

  /// 打开文件并返回上一页
  Future<void> _openAndPop(String filePath) async {
    // Office 文件使用 open_file 插件直接调用系统应用打开
    // 绕过自定义的 FilePreviewActivity，避免显示"暂不支持"页面
    if (_isOfficeFile(widget.filename)) {
      await _openOfficeFileWithSystem(filePath);
      return;
    }

    final result = await FilePreviewService.openFile(filePath);
    if (result.success && mounted) {
      Navigator.of(context).pop();
    } else if (!result.success && mounted) {
      AppToast.error(context, result.message);
    }
  }

  /// 使用系统应用打开 Office 文件
  Future<void> _openOfficeFileWithSystem(String filePath) async {
    try {
      final result = await OpenFile.open(filePath);
      debugPrint('[AttachmentViewer] OpenFile 结果: ${result.type}');

      if (result.type == ResultType.done) {
        // 打开成功，返回上一页
        if (mounted) {
          Navigator.of(context).pop();
        }
      } else if (result.type == ResultType.noAppToOpen) {
        if (mounted) {
          AppToast.error(context, '没有应用可以打开此文件');
        }
      } else {
        if (mounted) {
          AppToast.error(context, result.message);
        }
      }
    } catch (e) {
      debugPrint('[AttachmentViewer] 打开 Office 文件失败: $e');
      if (mounted) {
        AppToast.error(context, '打开文件失败: $e');
      }
    }
  }

  /// Office 文件自动下载并打开
  Future<void> _downloadAndOpenOfficeFile() async {
    setState(() {
      _isDownloading = true;
      _downloadProgress = 0.0;
      _error = null;
    });

    try {
      final dir = await getApplicationDocumentsDirectory();
      final savePath = '${dir.path}/downloads/${widget.filename}';

      // 创建目录
      final file = File(savePath);
      if (!await file.parent.exists()) {
        await file.parent.create(recursive: true);
      }

      // 下载文件
      final dio = Dio();
      await dio.download(
        _effectiveUrl,
        savePath,
        onReceiveProgress: (received, total) {
          if (total != -1 && mounted) {
            setState(() {
              _downloadProgress = received / total;
            });
          }
        },
      );

      if (mounted) {
        setState(() {
          _isDownloading = false;
          _downloadedPath = savePath;
        });

        // 下载完成后自动打开文件并返回
        _openAndPop(savePath);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isDownloading = false;
          _error = '下载失败: ${e.toString()}';
        });
      }
    }
  }

  /// 判断是否为可预览的文件类型
  bool _isPreviewableFile(String filename) {
    return _isImageFile(filename) ||
        _isPdfFile(filename) ||
        _isVideoFile(filename) ||
        _isAudioFile(filename);
  }

  /// 检查本地缓存是否存在
  ///
  /// 根据文件类型检查不同的缓存位置：
  /// - 图片：flutter_cache_manager 缓存
  /// - PDF：flutter_cache_manager 缓存（PdfViewerWidget 使用）
  /// - 视频：video_cache 目录
  /// - 通用文件：Documents/downloads 目录（用户手动下载）
  Future<bool> _checkLocalCache() async {
    final filename = widget.filename.toLowerCase();

    // 1. 图片：检查 CachedNetworkImage 的缓存
    if (_isImageFile(filename)) {
      try {
        final cacheFile = await DefaultCacheManager().getFileFromCache(_cacheKey);
        return cacheFile != null;
      } catch (e) {
        debugPrint('[AttachmentViewer] 检查图片缓存失败: $e');
        return false;
      }
    }

    // 2. PDF：检查 pdf_cache 目录
    // PdfViewerWidget 使用 pdf_cache/<hash>.pdf 格式缓存
    if (_isPdfFile(filename)) {
      try {
        final cacheDir = await getTemporaryDirectory();
        // 与 PdfViewerWidget._getCacheFileName 保持一致
        final pdfCacheKey = 'pdf_$_cacheKey';
        final hash = md5.convert(utf8.encode(pdfCacheKey)).toString();
        final cacheFile = File('${cacheDir.path}/pdf_cache/pdf_$hash.pdf');
        return await cacheFile.exists();
      } catch (e) {
        debugPrint('[AttachmentViewer] 检查 PDF 缓存失败: $e');
        return false;
      }
    }

    // 3. 视频：检查 VideoPlayerWidget 的缓存目录
    if (_isVideoFile(filename)) {
      try {
        final cacheDir = await getTemporaryDirectory();
        // 与 VideoPlayerWidget._getCacheFileName 保持一致
        final hash = md5.convert(utf8.encode(_cacheKey)).toString();
        final ext = filename.split('.').last;
        final cacheFileName = 'video_$hash.$ext';
        final cacheFile = File('${cacheDir.path}/video_cache/$cacheFileName');
        return await cacheFile.exists();
      } catch (e) {
        debugPrint('[AttachmentViewer] 检查视频缓存失败: $e');
        return false;
      }
    }

    // 4. 其他文件（音频、文档等）：检查用户下载目录
    // 用户手动下载的文件保存在 Documents/downloads/
    try {
      final dir = await getApplicationDocumentsDirectory();
      final downloadedFile = File('${dir.path}/downloads/${widget.filename}');
      return await downloadedFile.exists();
    } catch (e) {
      debugPrint('[AttachmentViewer] 检查下载缓存失败: $e');
      return false;
    }
  }

  /// 获取有效的文件 URL
  String get _effectiveUrl => _accessUrl ?? widget.url;

  @override
  Widget build(BuildContext context) {
    final isImage = _isImageFile(widget.filename);
    final isPdf = _isPdfFile(widget.filename);
    final isVideo = _isVideoFile(widget.filename);
    final isAudio = _isAudioFile(widget.filename);
    final canPreview = isImage || isPdf || isVideo || isAudio;

    return Scaffold(
      backgroundColor: canPreview ? Colors.black : Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: canPreview ? Colors.black87 : null,
        foregroundColor: canPreview ? Colors.white : null,
        title: Text(
          widget.filename,
          style: const TextStyle(fontSize: 14),
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          // 下载完成后显示"打开文件"按钮
          if (_downloadedPath != null && !canPreview)
            IconButton(
              icon: const Icon(Icons.open_in_new),
              tooltip: '打开文件',
              onPressed: _openFile,
            ),
          if (!canPreview)
            IconButton(
              icon: const Icon(Icons.download),
              tooltip: '下载',
              onPressed: _isDownloading ? null : _downloadFile,
            ),
        ],
      ),
      body: _buildContent(),
      bottomNavigationBar: _isDownloading ? _buildProgressBar() : null,
    );
  }

  Widget _buildContent() {
    // 显示加载临时 URL 的状态
    if (_isLoadingAccessUrl) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('正在获取访问链接...'),
          ],
        ),
      );
    }

    if (_error != null) {
      return _buildError();
    }

    // 根据文件类型显示不同的预览
    if (_isImageFile(widget.filename)) {
      return _buildImageViewer();
    }

    if (_isPdfFile(widget.filename)) {
      return _buildPdfViewer();
    }

    if (_isVideoFile(widget.filename)) {
      return _buildVideoPlayer();
    }

    if (_isAudioFile(widget.filename)) {
      return _buildAudioPlayer();
    }

    return _buildFileInfo();
  }

  /// 获取稳定的缓存 key
  ///
  /// Presigned URL 每次都不同（签名、时间戳），不能直接作为缓存 key
  /// 组合 url + size + md5 作为缓存 key，任一属性变化都认为是不同文件
  String get _cacheKey {
    // 组合多个属性，确保唯一性
    // - url: 文件路径标识
    // - size: 文件大小（防止同路径文件被替换）
    // - md5: 文件内容哈希（双重保险）
    final size = widget.fileSize ?? 0;
    final md5 = widget.md5 ?? '';
    return 'attachment_${widget.url}_${size}_$md5';
  }

  /// 判断是否为本地文件路径
  bool _isLocalFilePath(String path) {
    return path.startsWith('/') || path.startsWith('file://');
  }

  /// 图片预览
  Widget _buildImageViewer() {
    // 🔧 支持本地文件路径（IM 发送的本地图片）
    final ImageProvider imageProvider;
    if (_isLocalFilePath(_effectiveUrl)) {
      final localPath = _effectiveUrl.startsWith('file://')
          ? _effectiveUrl.replaceFirst('file://', '')
          : _effectiveUrl;
      imageProvider = FileImage(File(localPath));
    } else {
      imageProvider = CachedNetworkImageProvider(
        _effectiveUrl,
        cacheKey: _cacheKey,
      );
    }

    return PhotoView(
      imageProvider: imageProvider,
      backgroundDecoration: const BoxDecoration(color: Colors.black),
      minScale: PhotoViewComputedScale.contained,
      maxScale: PhotoViewComputedScale.covered * 3,
      loadingBuilder: (context, event) {
        final bytesLoaded = event?.cumulativeBytesLoaded ?? 0;
        final totalBytes = event?.expectedTotalBytes;
        final progress = totalBytes != null && totalBytes > 0
            ? bytesLoaded / totalBytes
            : null;

        // 格式化大小显示
        String formatSize(int bytes) {
          if (bytes < 1024) return '$bytes B';
          if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
          return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
        }

        final loadedStr = formatSize(bytesLoaded);
        final totalStr = totalBytes != null ? formatSize(totalBytes) : '?';

        return Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 64,
                height: 64,
                child: CircularProgressIndicator(
                  value: progress,
                  strokeWidth: 4,
                  color: Colors.white,
                  backgroundColor: Colors.white24,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                '正在加载图片...',
                style: TextStyle(color: Colors.white70, fontSize: 14),
              ),
              const SizedBox(height: 8),
              Text(
                '$loadedStr / $totalStr',
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
              if (progress != null) ...[
                const SizedBox(height: 4),
                Text(
                  '${(progress * 100).toStringAsFixed(0)}%',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
        );
      },
      errorBuilder: (context, error, stackTrace) => Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.broken_image_outlined, size: 64, color: Colors.white54),
            const SizedBox(height: 16),
            const Text('图片加载失败', style: TextStyle(color: Colors.white)),
          ],
        ),
      ),
    );
  }

  /// PDF 预览
  Widget _buildPdfViewer() {
    return PdfViewerWidget(
      pdfUrl: _effectiveUrl,
      cacheKey: _cacheKey, // 使用稳定的缓存 key
      showPageIndicator: true,
    );
  }

  /// 视频播放
  Widget _buildVideoPlayer() {
    // 有本地文件时自动播放（预加载成功或已下载）
    final hasLocalFile = (widget.localFilePath != null && widget.localFilePath!.isNotEmpty) ||
        (_downloadedPath != null && _downloadedPath!.isNotEmpty);

    return Center(
      child: VideoPlayerWidget(
        videoUrl: _effectiveUrl,
        cacheKey: _cacheKey, // 使用稳定的原始 URL 作为缓存 key
        localFilePath: widget.localFilePath, // 优先使用本地文件
        onLocalFileNotFound: _handleLocalFileNotFound, // 本地文件不存在时清理数据库
        autoPlay: hasLocalFile, // 有本地文件时自动播放
        showControls: true,
      ),
    );
  }

  /// 处理本地文件不存在的情况
  ///
  /// 同时清理数据库（如果有 messageId）和调用外部回调（如果有）
  void _handleLocalFileNotFound() {
    // 清理数据库中的 localFilePath（如果有 messageId）
    _clearLocalFilePathInDb();
    // 兼容：调用外部回调（如果有）
    widget.onLocalFileNotFound?.call();
  }

  /// 清理数据库中的 localFilePath
  Future<void> _clearLocalFilePathInDb() async {
    final messageId = widget.messageId;
    if (messageId == null) return;

    try {
      final messagesDao = ref.read(messagesDaoProvider);
      await messagesDao.clearLocalFilePath(messageId);
      debugPrint('🗑️ AttachmentViewerPage: 已清理本地文件路径 - ID: $messageId');
    } catch (e) {
      debugPrint('清理本地文件路径失败: $e');
    }
  }

  /// 音频播放
  Widget _buildAudioPlayer() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // 音频图标
            Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.music_note,
                size: 64,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(height: 32),

            // 文件名
            Text(
              widget.filename,
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 32),

            // 音频播放器
            AudioPlayerWidget(
              audioUrl: _effectiveUrl,
              autoPlay: false,
              showSpeed: true,
            ),
          ],
        ),
      ),
    );
  }

  /// 文件信息显示
  Widget _buildFileInfo() {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              _getFileIcon(widget.filename),
              size: 80,
              color: colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 24),
            Text(
              widget.filename,
              style: TextStyle(
                color: colorScheme.onSurface,
                fontSize: 18,
                fontWeight: FontWeight.w500,
              ),
              textAlign: TextAlign.center,
            ),
            if (widget.fileSize != null) ...[
              const SizedBox(height: 8),
              Text(
                _formatFileSize(widget.fileSize!),
                style: TextStyle(
                  color: colorScheme.onSurfaceVariant,
                  fontSize: 14,
                ),
              ),
            ],
            const SizedBox(height: 32),
            // 下载完成后显示"打开文件"按钮，否则显示"下载文件"按钮
            if (_downloadedPath != null)
              ElevatedButton.icon(
                onPressed: _openFile,
                icon: const Icon(Icons.open_in_new),
                label: const Text('打开文件'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                ),
              )
            else
              ElevatedButton.icon(
                onPressed: _isDownloading ? null : _downloadFile,
                icon: const Icon(Icons.download),
                label: Text(_isDownloading ? '下载中...' : '下载文件'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// 下载进度条
  Widget _buildProgressBar() {
    return Container(
      color: Colors.black87,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Text('下载中...', style: TextStyle(color: Colors.white)),
              const Spacer(),
              Text(
                '${(_downloadProgress * 100).toStringAsFixed(0)}%',
                style: const TextStyle(color: Colors.white),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: _downloadProgress,
            backgroundColor: Colors.grey.shade700,
            valueColor: AlwaysStoppedAnimation<Color>(
              Theme.of(context).colorScheme.primary,
            ),
          ),
        ],
      ),
    );
  }

  /// 错误显示
  Widget _buildError() {
    final colorScheme = Theme.of(context).colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline,
              size: 64,
              color: colorScheme.error,
            ),
            const SizedBox(height: 16),
            Text(
              _error ?? '未知错误',
              style: TextStyle(color: colorScheme.onSurface),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () {
                setState(() => _error = null);
              },
              child: const Text('返回'),
            ),
          ],
        ),
      ),
    );
  }

  /// 下载文件
  Future<void> _downloadFile() async {
    setState(() {
      _isDownloading = true;
      _downloadProgress = 0.0;
      _error = null;
    });

    try {
      final dir = await getApplicationDocumentsDirectory();
      final savePath = '${dir.path}/downloads/${widget.filename}';

      // 创建目录
      final file = File(savePath);
      if (!await file.parent.exists()) {
        await file.parent.create(recursive: true);
      }

      // 下载文件
      final dio = Dio();
      await dio.download(
        _effectiveUrl,
        savePath,
        onReceiveProgress: (received, total) {
          if (total != -1) {
            setState(() {
              _downloadProgress = received / total;
            });
          }
        },
      );

      if (mounted) {
        setState(() {
          _isDownloading = false;
          _downloadedPath = savePath;
        });

        AppToast.success(context, '下载完成');

        // 图片类型自动打开
        if (_isImageFile(widget.filename)) {
          await _openFile();
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isDownloading = false;
          _error = '下载失败: ${e.toString()}';
        });
      }
    }
  }

  /// 打开文件
  ///
  /// iOS: 使用自定义预览器（隐藏分享按钮）
  /// Android: 使用系统应用打开
  Future<void> _openFile() async {
    if (_downloadedPath == null) return;

    try {
      // 使用 FilePreviewService，iOS 上会使用自定义预览器（无分享按钮）
      final result = await FilePreviewService.openFile(_downloadedPath!);
      if (!result.success && mounted) {
        AppToast.error(context, result.message);
      }
    } catch (e) {
      if (mounted) {
        AppToast.error(context, '打开文件失败: ${e.toString()}');
      }
    }
  }

  /// 判断是否为图片文件
  bool _isImageFile(String filename) {
    final ext = filename.toLowerCase().split('.').last;
    return ['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp'].contains(ext);
  }

  /// 判断是否为 PDF 文件
  bool _isPdfFile(String filename) {
    final ext = filename.toLowerCase().split('.').last;
    return ext == 'pdf';
  }

  /// 判断是否为视频文件
  bool _isVideoFile(String filename) {
    final ext = filename.toLowerCase().split('.').last;
    return ['mp4', 'avi', 'mov', 'mkv', 'webm'].contains(ext);
  }

  /// 判断是否为 Office 文件（PPT、Word、Excel）
  bool _isOfficeFile(String filename) {
    final ext = filename.toLowerCase().split('.').last;
    return ['ppt', 'pptx', 'doc', 'docx', 'xls', 'xlsx'].contains(ext);
  }

  /// 判断是否为音频文件
  bool _isAudioFile(String filename) {
    final ext = filename.toLowerCase().split('.').last;
    return ['mp3', 'm4a', 'wav', 'aac', 'ogg'].contains(ext);
  }

  /// 获取文件图标
  IconData _getFileIcon(String filename) {
    final ext = filename.toLowerCase().split('.').last;
    switch (ext) {
      case 'pdf':
        return Icons.picture_as_pdf;
      case 'doc':
      case 'docx':
        return Icons.description;
      case 'xls':
      case 'xlsx':
        return Icons.table_chart;
      case 'ppt':
      case 'pptx':
        return Icons.slideshow;
      case 'mp4':
      case 'avi':
      case 'mov':
        return Icons.video_file;
      case 'mp3':
      case 'm4a':
      case 'wav':
        return Icons.audio_file;
      case 'zip':
      case 'rar':
        return Icons.folder_zip;
      default:
        return Icons.insert_drive_file;
    }
  }

  /// 格式化文件大小
  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
}
