import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:photo_view/photo_view.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:path_provider/path_provider.dart';
import 'package:dio/dio.dart';
import 'package:open_file/open_file.dart';
import '../overlay/overlay.dart';
import 'pdf_viewer_widget.dart';
import 'video_player_widget.dart';
import 'audio_player_widget.dart';
import '../../di/shared_dependency_injection.dart';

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
  Future<void> _loadAccessUrl() async {
    try {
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

  /// 图片预览
  Widget _buildImageViewer() {
    return PhotoView(
      imageProvider: CachedNetworkImageProvider(_effectiveUrl),
      backgroundDecoration: const BoxDecoration(color: Colors.black),
      minScale: PhotoViewComputedScale.contained,
      maxScale: PhotoViewComputedScale.covered * 3,
      loadingBuilder: (context, event) => Center(
        child: CircularProgressIndicator(
          value: event == null ? null : event.cumulativeBytesLoaded / (event.expectedTotalBytes ?? 1),
          color: Colors.white,
        ),
      ),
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
      showPageIndicator: true,
    );
  }

  /// 视频播放
  Widget _buildVideoPlayer() {
    return Center(
      child: VideoPlayerWidget(
        videoUrl: _effectiveUrl,
        autoPlay: false,
        showControls: true,
      ),
    );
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
  Future<void> _openFile() async {
    if (_downloadedPath == null) return;

    try {
      final result = await OpenFile.open(_downloadedPath!);
      if (result.type != ResultType.done && mounted) {
        AppToast.error(context, '无法打开文件: ${result.message}');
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
