import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_file/open_file.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:photo_view/photo_view.dart';

import '../../../../core/core.dart';
import '../../../../shared/di/shared_dependency_injection.dart';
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

  /// 播放视频文件
  Future<void> _playVideo(BuildContext context, Document document) async {
    try {
      // 获取视频下载链接
      final repository = ref.read(documentRepositoryProvider);
      final url = await repository.getDownloadUrl(document.id);
      final filename = document.file?.filename ?? document.name;

      if (!context.mounted) return;

      // 打开视频播放页面
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => _VideoPlayerPage(
            videoUrl: url,
            title: filename,
            md5: document.file?.md5,
          ),
        ),
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('加载视频失败: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  /// 下载并打开文件
  Future<void> _downloadFile(BuildContext context, Document document) async {
    final ext = _getFileExtension(document);
    final filename = document.file?.filename ?? document.name;

    try {
      // 显示下载进度对话框
      if (!context.mounted) return;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => _DownloadProgressDialog(
          filename: filename,
        ),
      );

      // 获取下载链接
      final repository = ref.read(documentRepositoryProvider);
      final url = await repository.getDownloadUrl(document.id);

      // 下载文件到临时目录
      final tempDir = await getTemporaryDirectory();
      final filePath = '${tempDir.path}/$filename';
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

      // 根据文件类型打开
      if (!context.mounted) return;

      if (_isPdf(ext)) {
        // 应用内打开 PDF
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => _PdfViewerPage(
              filePath: filePath,
              title: filename,
            ),
          ),
        );
      } else if (_isPreviewableImage(ext)) {
        // 应用内打开图片
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => _ImageViewerPage(
              filePath: filePath,
              title: filename,
            ),
          ),
        );
      } else {
        // 其他文件类型使用系统应用打开
        final result = await OpenFile.open(filePath);
        if (result.type != ResultType.done && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('无法打开此文件类型'),
              backgroundColor: Colors.orange,
            ),
          );
        }
      }
    } catch (e) {
      // 关闭可能存在的对话框
      if (context.mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('下载失败: $e'),
            backgroundColor: Colors.red,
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
    return AlertDialog(
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(
            '正在下载...',
            style: const TextStyle(fontSize: 16),
          ),
          const SizedBox(height: 8),
          Text(
            filename,
            style: const TextStyle(fontSize: 12, color: Colors.grey),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

/// PDF 查看器页面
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
      body: PdfViewer.file(filePath),
    );
  }
}

/// 图片查看器页面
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
        imageProvider: FileImage(File(filePath)),
        minScale: PhotoViewComputedScale.contained,
        maxScale: PhotoViewComputedScale.covered * 3,
        backgroundDecoration: const BoxDecoration(color: Colors.black),
      ),
    );
  }
}

/// 视频播放器页面
class _VideoPlayerPage extends ConsumerWidget {
  const _VideoPlayerPage({
    required this.videoUrl,
    required this.title,
    this.md5,
  });

  final String videoUrl;
  final String title;
  final String? md5;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = AppTheme.of(ref);

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: theme.surface,
        foregroundColor: theme.textPrimary,
        title: Text(
          title,
          style: const TextStyle(fontSize: 16),
        ),
        centerTitle: true,
        elevation: 0,
      ),
      body: Column(
        children: [
          // 视频播放器
          VideoPlayerWidget(
            source: VideoSource.url(videoUrl),
            engine: VideoPlayerEngine.auto,
            overlay: const FullVideoPlayerOverlay(),
            autoPlay: true,
            title: title,
          ),
          // 视频信息区域
          Expanded(
            child: Container(
              color: theme.surface,
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTypography.bodyLarge.copyWith(
                      color: theme.textPrimary,
                      height: 1.2,
                    ),
                  ),
                  if (md5 != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      'MD5: $md5',
                      style: AppTypography.bodySmall.copyWith(
                        color: theme.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
