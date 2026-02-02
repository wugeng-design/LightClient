import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:photo_view/photo_view.dart';

import '../../../../core/core.dart';
import '../../../../shared/di/shared_dependency_injection.dart';
import '../../../../shared/services/file_preview_service.dart';
import '../../../../shared/widgets/media/audio_player_widget.dart';
import '../../../../shared/widgets/video_player/video_player.dart';
import '../../domain/entities/document.dart';
import '../widgets/file_type_icon.dart';

/// 资料中心文档列表状态
enum _DocumentListStatus { initial, loading, loaded, error }

/// 资料中心文档列表 State
class _DocumentListState {
  const _DocumentListState({
    required this.status,
    this.documents = const [],
    this.total = 0,
    this.page = 1,
    this.hasMore = false,
    this.error,
  });

  final _DocumentListStatus status;
  final List<Document> documents;
  final int total;
  final int page;
  final bool hasMore;
  final String? error;

  _DocumentListState copyWith({
    _DocumentListStatus? status,
    List<Document>? documents,
    int? total,
    int? page,
    bool? hasMore,
    String? error,
  }) {
    return _DocumentListState(
      status: status ?? this.status,
      documents: documents ?? this.documents,
      total: total ?? this.total,
      page: page ?? this.page,
      hasMore: hasMore ?? this.hasMore,
      error: error,
    );
  }
}

/// 资料中心文档列表 Provider（使用 family 为每个 parentId 创建独立状态）
final _documentListProvider = StateNotifierProvider.autoDispose
    .family<_DocumentListNotifier, _DocumentListState, int?>((ref, parentId) {
  return _DocumentListNotifier(ref, parentId);
});

class _DocumentListNotifier extends StateNotifier<_DocumentListState> {
  _DocumentListNotifier(this._ref, this._parentId)
      : super(const _DocumentListState(status: _DocumentListStatus.initial));

  final Ref _ref;
  final int? _parentId;

  /// 加载文档列表
  Future<void> loadDocuments({bool refresh = false}) async {
    try {
      if (!mounted) return;

      if (refresh) {
        state = const _DocumentListState(status: _DocumentListStatus.loading);
      } else if (state.status == _DocumentListStatus.initial) {
        state = const _DocumentListState(status: _DocumentListStatus.loading);
      }

      final repository = _ref.read(documentRepositoryProvider);
      final response = await repository.getDocuments(
        parentId: _parentId,
        page: 1,
        pageSize: 50,
      );

      if (!mounted) return;

      state = _DocumentListState(
        status: _DocumentListStatus.loaded,
        documents: response.items,
        total: response.total,
        page: response.page,
        hasMore: response.hasNextPage,
      );
    } catch (e) {
      if (!mounted) return;
      state = _DocumentListState(
        status: _DocumentListStatus.error,
        error: e.toString(),
      );
    }
  }

  /// 加载更多
  Future<void> loadMore() async {
    if (!mounted) return;
    if (!state.hasMore) return;
    if (state.status == _DocumentListStatus.loading) return;

    try {
      final repository = _ref.read(documentRepositoryProvider);
      final response = await repository.getDocuments(
        parentId: _parentId,
        page: state.page + 1,
        pageSize: 50,
      );

      if (!mounted) return;

      state = state.copyWith(
        documents: [...state.documents, ...response.items],
        page: response.page,
        hasMore: response.hasNextPage,
      );
    } catch (e) {
      // 加载更多失败不影响现有数据
      debugPrint('加载更多失败: $e');
    }
  }
}

/// 资料中心页面
///
/// 功能：
/// - 显示授权的文档资料列表
/// - 支持文件夹导航
/// - 点击文件可下载
///
/// API: GET /api/v1/documents
class ResourceCenterPage extends ConsumerStatefulWidget {
  const ResourceCenterPage({
    super.key,
    this.parentId,
    this.title,
  });

  /// 父文件夹ID，null表示根目录
  final int? parentId;

  /// 页面标题，null时使用默认标题
  final String? title;

  @override
  ConsumerState<ResourceCenterPage> createState() => _ResourceCenterPageState();
}

class _ResourceCenterPageState extends ConsumerState<ResourceCenterPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(_documentListProvider(widget.parentId).notifier).loadDocuments(
            refresh: true,
          );
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(_documentListProvider(widget.parentId));

    return Scaffold(
      backgroundColor: theme.background,
      appBar: AppBar(
        title: Text(
          widget.title ?? l10n.workspaceResourceCenter,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w500,
            color: theme.textPrimary,
          ),
        ),
        backgroundColor: theme.surface,
        foregroundColor: theme.textPrimary,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios, size: 20, color: theme.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(
            height: 1,
            color: theme.divider,
          ),
        ),
      ),
      body: _buildContent(context, state, theme, l10n),
    );
  }

  Widget _buildContent(
    BuildContext context,
    _DocumentListState state,
    AppThemeExtension theme,
    AppLocalizations l10n,
  ) {
    // 加载中
    if (state.status == _DocumentListStatus.loading ||
        state.status == _DocumentListStatus.initial) {
      return Center(
        child: CircularProgressIndicator(color: theme.primary),
      );
    }

    // 错误状态
    if (state.status == _DocumentListStatus.error) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 48, color: theme.error),
            const SizedBox(height: 16),
            Text(
              l10n.loadFailed,
              style: AppTypography.bodyLarge.copyWith(color: theme.textSecondary),
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: () => ref
                  .read(_documentListProvider(widget.parentId).notifier)
                  .loadDocuments(refresh: true),
              child: Text(l10n.retry),
            ),
          ],
        ),
      );
    }

    // 空状态
    if (state.documents.isEmpty) {
      return Center(
        child: Text(
          '暂无资料',
          style: AppTypography.bodyLarge.copyWith(color: theme.textSecondary),
        ),
      );
    }

    // 文档列表
    return RefreshIndicator(
      color: theme.primary,
      onRefresh: () async {
        await ref
            .read(_documentListProvider(widget.parentId).notifier)
            .loadDocuments(refresh: true);
      },
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: state.documents.length,
        itemBuilder: (context, index) {
          final document = state.documents[index];
          final isFirst = index == 0;
          final isLast = index == state.documents.length - 1;

          return _buildDocumentItem(
            context: context,
            theme: theme,
            document: document,
            isFirst: isFirst,
            isLast: isLast,
          );
        },
      ),
    );
  }

  Widget _buildDocumentItem({
    required BuildContext context,
    required AppThemeExtension theme,
    required Document document,
    required bool isFirst,
    required bool isLast,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: theme.surface,
        borderRadius: BorderRadius.only(
          topLeft: isFirst ? const Radius.circular(8) : Radius.zero,
          topRight: isFirst ? const Radius.circular(8) : Radius.zero,
          bottomLeft: isLast ? const Radius.circular(8) : Radius.zero,
          bottomRight: isLast ? const Radius.circular(8) : Radius.zero,
        ),
      ),
      child: Column(
        children: [
          InkWell(
            onTap: () => _onDocumentTap(context, document),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
              child: Row(
                children: [
                  // 图标
                  if (document.isFolder)
                    const Icon(
                      Icons.folder,
                      color: Color(0xFFFFC107),
                      size: 40,
                    )
                  else
                    FileTypeIcon(
                      extension: _getFileExtension(document),
                      size: 40,
                    ),
                  const SizedBox(width: 12),
                  // 名称和文件大小
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          // 文件夹显示名称，文件显示完整文件名
                          document.isFolder
                              ? document.name
                              : (document.file?.filename ?? document.name),
                          style: AppTypography.bodyMedium.copyWith(
                            color: theme.textPrimary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (document.isFile && document.file != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            document.file!.formattedSize,
                            style: AppTypography.bodySmall.copyWith(
                              color: theme.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  // 箭头（仅文件夹显示）
                  if (document.isFolder)
                    Icon(Icons.chevron_right, color: theme.textSecondary, size: 16),
                ],
              ),
            ),
          ),
          if (!isLast)
            Divider(
              height: 1,
              color: theme.border,
              indent: 48,
              endIndent: 12,
            ),
        ],
      ),
    );
  }

  /// 点击文档项
  void _onDocumentTap(BuildContext context, Document document) {
    if (document.isFolder) {
      // 进入子文件夹
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ResourceCenterPage(
            parentId: document.id,
            title: document.name,
          ),
        ),
      );
    } else {
      final ext = _getFileExtension(document);
      // 视频文件直接播放，不走下载逻辑
      if (_isVideo(ext)) {
        _playVideo(context, document);
      } else if (_isAudio(ext)) {
        // 音频文件在线播放
        _playAudio(context, document);
      } else {
        // 其他文件下载
        _downloadFile(context, document);
      }
    }
  }

  /// 获取文件扩展名
  String _getFileExtension(Document document) {
    final filename = document.file?.filename ?? document.name;
    final parts = filename.split('.');
    return parts.length > 1 ? parts.last.toLowerCase() : '';
  }

  /// 判断是否为可预览的图片
  bool _isPreviewableImage(String ext) {
    return ['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp'].contains(ext);
  }

  /// 判断是否为 PDF
  bool _isPdf(String ext) => ext == 'pdf';

  /// 判断是否为视频文件
  bool _isVideo(String ext) {
    return ['mp4', 'mov', 'avi', 'mkv', 'webm', 'm4v', 'flv'].contains(ext);
  }

  /// 判断是否为音频文件
  bool _isAudio(String ext) {
    return ['mp3', 'wav', 'aac', 'flac', 'm4a', 'ogg', 'wma'].contains(ext);
  }

  /// 播放视频文件
  void _playVideo(BuildContext context, Document document) {
    final filename = document.file?.filename ?? document.name;
    final md5 = document.file?.md5;

    // 直接进入播放页面，在播放页内部处理加载逻辑
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _VideoPlayerPage(
          title: filename,
          md5: (md5 != null && md5.isNotEmpty) ? md5 : null,
          documentId: (md5 == null || md5.isEmpty) ? document.id : null,
        ),
      ),
    );
  }

  /// 播放音频文件（下载后播放）
  Future<void> _playAudio(BuildContext context, Document document) async {
    final filename = document.file?.filename ?? document.name;

    try {
      if (!context.mounted) return;

      // 使用文档缓存目录（持久化存储，不会被系统清理）
      final cacheDir = await getApplicationDocumentsDirectory();
      final filePath = '${cacheDir.path}/document_cache/${document.id}_$filename';
      final file = File(filePath);

      // 检查本地缓存是否存在
      if (await file.exists()) {
        // 本地文件已存在，直接播放
        debugPrint('📁 使用本地缓存: $filePath');
        if (!context.mounted) return;
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => _AudioPlayerPage(
              filePath: filePath,
              title: filename,
            ),
          ),
        );
        return;
      }

      // 本地不存在，需要下载
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => _DownloadProgressDialog(
          filename: filename,
        ),
      );

      // 创建缓存目录
      await file.parent.create(recursive: true);

      // 获取下载链接
      final repository = ref.read(documentRepositoryProvider);
      final url = await repository.getDownloadUrl(document.id);

      // 下载文件
      final dio = Dio();
      await dio.download(
        url,
        filePath,
        onReceiveProgress: (received, total) {
          // 进度更新（可扩展为实时进度显示）
        },
      );

      // 关闭下载进度对话框
      if (context.mounted) {
        Navigator.of(context).pop();
      }

      if (!context.mounted) return;

      // 进入音频播放页面
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => _AudioPlayerPage(
            filePath: filePath,
            title: filename,
          ),
        ),
      );
    } catch (e) {
      // 关闭可能存在的对话框
      if (context.mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('加载失败: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  /// 打开文件（下载后预览/播放）
  Future<void> _downloadFile(BuildContext context, Document document) async {
    final ext = _getFileExtension(document);
    final filename = document.file?.filename ?? document.name;

    try {
      if (!context.mounted) return;

      // 使用文档缓存目录（持久化存储，不会被系统清理）
      final cacheDir = await getApplicationDocumentsDirectory();
      final filePath = '${cacheDir.path}/document_cache/${document.id}_$filename';
      final file = File(filePath);

      // 检查本地缓存是否存在
      if (await file.exists()) {
        // 本地文件已存在，直接打开
        debugPrint('📁 使用本地缓存: $filePath');
        if (!context.mounted) return;
        await _openLocalFile(context, filePath, ext, filename);
        return;
      }

      // 本地不存在，需要下载
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => _DownloadProgressDialog(
          filename: filename,
        ),
      );

      // 创建缓存目录
      await file.parent.create(recursive: true);

      // 获取下载链接
      final repository = ref.read(documentRepositoryProvider);
      final url = await repository.getDownloadUrl(document.id);

      // 下载文件
      final dio = Dio();
      await dio.download(
        url,
        filePath,
        onReceiveProgress: (received, total) {
          // 进度更新（可扩展为实时进度显示）
        },
      );

      // 关闭下载进度对话框
      if (context.mounted) {
        Navigator.of(context).pop();
      }

      if (!context.mounted) return;

      // 打开本地文件
      await _openLocalFile(context, filePath, ext, filename);
    } catch (e) {
      // 关闭可能存在的对话框
      if (context.mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('加载失败: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  /// 打开本地文件（根据文件类型选择打开方式）
  Future<void> _openLocalFile(
    BuildContext context,
    String filePath,
    String ext,
    String filename,
  ) async {
    if (_isPdf(ext)) {
      // 本地 PDF 预览
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => _PdfViewerPage(
            filePath: filePath,
            title: filename,
          ),
        ),
      );
    } else if (_isPreviewableImage(ext)) {
      // 本地图片预览
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => _ImageViewerPage(
            filePath: filePath,
            title: filename,
          ),
        ),
      );
    } else {
      // 其他文件使用系统预览器打开
      final result = await FilePreviewService.openFile(filePath);
      if (!result.success && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result.message),
            backgroundColor: Colors.orange,
          ),
        );
      }
    }
  }
}

/// 下载进度对话框
class _DownloadProgressDialog extends StatelessWidget {
  const _DownloadProgressDialog({required this.filename});

  final String filename;

  @override
  Widget build(BuildContext context) {
    const textDark = Color(0xFF222222);
    const textSecondary = Color(0xFF666666);

    return Dialog(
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
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              const Text(
                '正在下载...',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  color: textDark,
                  height: 1.375,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                filename,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w400,
                  color: textSecondary,
                  height: 1.57,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// PDF 查看器页面（本地文件预览）
class _PdfViewerPage extends StatelessWidget {
  const _PdfViewerPage({
    required this.filePath,
    required this.title,
  });

  final String filePath;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          title,
          style: const TextStyle(fontSize: 16),
        ),
        centerTitle: true,
      ),
      // 加载本地 PDF 文件
      body: PdfViewer.file(filePath),
    );
  }
}

/// 图片查看器页面（本地文件预览）
class _ImageViewerPage extends StatelessWidget {
  const _ImageViewerPage({
    required this.filePath,
    required this.title,
  });

  final String filePath;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          title,
          style: const TextStyle(fontSize: 16, color: Colors.white),
        ),
        centerTitle: true,
      ),
      body: PhotoView(
        // 加载本地图片文件
        imageProvider: FileImage(File(filePath)),
        minScale: PhotoViewComputedScale.contained,
        maxScale: PhotoViewComputedScale.covered * 3,
        backgroundDecoration: const BoxDecoration(color: Colors.black),
        errorBuilder: (context, error, stackTrace) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: Colors.white, size: 48),
              const SizedBox(height: 16),
              Text(
                '图片加载失败',
                style: const TextStyle(color: Colors.white),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 音频播放器页面（本地文件播放）
class _AudioPlayerPage extends StatelessWidget {
  const _AudioPlayerPage({
    required this.filePath,
    required this.title,
  });

  final String filePath;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          title,
          style: const TextStyle(fontSize: 16),
        ),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const Spacer(),
            // 音频图标
            Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Icon(
                Icons.audiotrack,
                size: 60,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(height: 24),
            // 文件名
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 32),
            // 音频播放器（使用本地文件路径）
            AudioPlayerWidget(
              audioUrl: 'file://$filePath',
              autoPlay: true,
              showSpeed: false,
            ),
            const Spacer(flex: 2),
          ],
        ),
      ),
    );
  }
}

/// 视频播放器页面
class _VideoPlayerPage extends ConsumerStatefulWidget {
  const _VideoPlayerPage({
    required this.title,
    this.md5,
    this.documentId,
  }) : assert(md5 != null || documentId != null, '必须提供 md5 或 documentId');

  final String title;
  final String? md5;
  final int? documentId; // 用于降级方案：通过 documentId 获取下载链接

  @override
  ConsumerState<_VideoPlayerPage> createState() => _VideoPlayerPageState();
}

class _VideoPlayerPageState extends ConsumerState<_VideoPlayerPage> {
  bool _isLoading = false;
  String? _error;
  String? _playUrl;

  @override
  void initState() {
    super.initState();
    _loadVideo();
  }

  /// 加载视频
  Future<void> _loadVideo() async {
    if (widget.md5 != null) {
      await _loadVideoByMd5();
    } else if (widget.documentId != null) {
      await _loadVideoByDocumentId();
    }
  }

  /// 通过 documentId 获取下载链接（降级方案）
  Future<void> _loadVideoByDocumentId() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final repository = ref.read(documentRepositoryProvider);
      final url = await repository.getDownloadUrl(widget.documentId!);

      if (!mounted) return;

      setState(() {
        _playUrl = url;
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '加载视频失败: $e';
          _isLoading = false;
        });
      }
    }
  }

  /// 通过 MD5 获取转码后的视频流
  Future<void> _loadVideoByMd5() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final datasource = ref.read(lessonRemoteDatasourceProvider);
      final videoInfo = await datasource.getVideoUrlByMd5(md5: widget.md5!);

      if (!mounted) return;

      // 检查转码状态
      final status = videoInfo.status ?? '';
      if (status != 'completed') {
        setState(() {
          _error = _getStatusMessage(status);
          _isLoading = false;
        });
        return;
      }

      // 检查是否有可用的输出流
      if (videoInfo.outputs == null || videoInfo.outputs!.isEmpty) {
        setState(() {
          _error = '视频转码中，暂无可播放流';
          _isLoading = false;
        });
        return;
      }

      // 选择播放 URL（优先 HLS）
      final output = videoInfo.outputs!.firstWhere(
        (o) => o.format?.toLowerCase() == 'hls',
        orElse: () => videoInfo.outputs!.first,
      );

      setState(() {
        _playUrl = output.url;
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '加载视频失败: $e';
          _isLoading = false;
        });
      }
    }
  }

  String _getStatusMessage(String status) {
    return switch (status) {
      'processing' => '视频正在转码中，请稍后再试',
      'failed' => '视频转码失败',
      'pending' => '视频等待转码中，请稍后再试',
      _ => '视频状态异常: $status',
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.of(ref);

    return Scaffold(
      backgroundColor: theme.surface,
      appBar: AppBar(
        backgroundColor: theme.surface,
        foregroundColor: theme.textPrimary,
        title: Text(
          widget.title,
          style: const TextStyle(fontSize: 16),
        ),
        centerTitle: true,
        elevation: 0,
      ),
      body: Column(
        children: [
          // 视频播放器
          if (_isLoading)
            // 加载中
            Container(
              height: 250,
              color: Colors.black,
              child: const Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
            )
          else if (_error != null)
            // 错误提示
            Container(
              height: 250,
              color: Colors.black,
              child: Center(
                child: Text(
                  _error!,
                  style: const TextStyle(color: Colors.white),
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else if (_playUrl != null)
            // 播放视频
            VideoPlayerWidget(
              source: VideoSource.url(_playUrl!),
              engine: VideoPlayerEngine.auto,
              overlay: const FullVideoPlayerOverlay(),
              autoPlay: true,
              title: widget.title,
            ),
          // 视频信息区域
          Expanded(
            child: Container(
              width: double.infinity,
              color: theme.surface,
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title,
                    style: AppTypography.bodyLarge.copyWith(
                      color: theme.textPrimary,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
