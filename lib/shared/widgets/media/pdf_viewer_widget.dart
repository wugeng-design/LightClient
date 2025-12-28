import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:pdfrx/pdfrx.dart';

/// PDF 查看器组件
///
/// 功能:
/// - 支持网络 PDF 加载
/// - 自定义缓存 key（解决 presigned URL 缓存问题）
/// - 缩放、拖拽、翻页
/// - 页码显示
/// - 全屏支持
class PdfViewerWidget extends StatefulWidget {
  const PdfViewerWidget({
    super.key,
    required this.pdfUrl,
    this.cacheKey,
    this.initialPage = 1,
    this.showPageIndicator = true,
  });

  /// PDF URL
  final String pdfUrl;

  /// 缓存 key（用于 presigned URL 场景）
  ///
  /// Presigned URL 每次请求都不同（签名、时间戳），不能直接用于缓存
  /// 传入稳定的 cacheKey 可确保缓存命中
  final String? cacheKey;

  /// 初始页码
  final int initialPage;

  /// 显示页码指示器
  final bool showPageIndicator;

  @override
  State<PdfViewerWidget> createState() => _PdfViewerWidgetState();
}

class _PdfViewerWidgetState extends State<PdfViewerWidget> {
  final PdfViewerController _controller = PdfViewerController();
  int _currentPage = 1;
  int _totalPages = 0;
  bool _isDownloading = false;
  double _downloadProgress = 0.0;
  String? _localFilePath;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadPdf();
  }

  /// 获取有效的缓存 key
  String get _effectiveCacheKey {
    if (widget.cacheKey != null && widget.cacheKey!.isNotEmpty) {
      return 'pdf_${widget.cacheKey}';
    }
    // fallback: 使用 URL（不推荐用于 presigned URL）
    return 'pdf_${widget.pdfUrl}';
  }

  Future<void> _loadPdf() async {
    setState(() {
      _isDownloading = true;
      _downloadProgress = 0.0;
      _error = null;
    });

    try {
      // 先检查缓存是否存在
      final cachedFile = await DefaultCacheManager().getFileFromCache(_effectiveCacheKey);
      if (cachedFile != null) {
        debugPrint('[PdfViewer] 使用缓存: ${cachedFile.file.path}');
        if (mounted) {
          setState(() {
            _localFilePath = cachedFile.file.path;
            _isDownloading = false;
          });
        }
        return;
      }

      // 无缓存，下载并缓存
      // 使用 getSingleFile 会自动下载和缓存
      final file = await DefaultCacheManager().getSingleFile(
        widget.pdfUrl,
        key: _effectiveCacheKey,
      );

      if (mounted) {
        setState(() {
          _localFilePath = file.path;
          _isDownloading = false;
        });
      }
    } catch (e) {
      debugPrint('[PdfViewer] 下载失败: $e');
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isDownloading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    // PdfViewerController in pdfrx 2.2.16 doesn't need manual disposal
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return _buildError();
    }

    if (_isDownloading || _localFilePath == null) {
      return _buildDownloading();
    }

    return Stack(
      children: [
        // PDF 查看器（使用本地文件）
        PdfViewer.file(
          _localFilePath!,
          controller: _controller,
          initialPageNumber: widget.initialPage,
          params: PdfViewerParams(
            // pdfrx 2.2.16: Use onViewerReady and onPageChanged
            onViewerReady: (document, controller) {
              if (mounted) {
                setState(() {
                  _currentPage = controller.pageNumber ?? widget.initialPage;
                  _totalPages = document.pages.length;
                });
              }
            },
            onPageChanged: (pageNumber) {
              if (mounted && pageNumber != null) {
                setState(() {
                  _currentPage = pageNumber;
                });
              }
            },
            // pdfrx 2.2.16: errorBannerBuilder replaces onError callback
            errorBannerBuilder: (context, error, stackTrace, documentRef) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  setState(() {
                    _error = error.toString();
                  });
                }
              });
              return Container(); // Return empty container as we handle errors in our own UI
            },
          ),
        ),

        // 页码指示器
        if (widget.showPageIndicator && _totalPages > 0)
          Positioned(
            bottom: 16,
            right: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black87,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                '$_currentPage / $_totalPages',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildDownloading() {
    final downloadedMB = (_downloadProgress * 100).toStringAsFixed(0);

    return Container(
      color: Colors.grey.shade200,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 64,
              height: 64,
              child: CircularProgressIndicator(
                value: _downloadProgress > 0 ? _downloadProgress : null,
                strokeWidth: 4,
                backgroundColor: Colors.grey.shade300,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              '正在下载 PDF...',
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey.shade700,
              ),
            ),
            if (_downloadProgress > 0) ...[
              const SizedBox(height: 8),
              Text(
                '$downloadedMB%',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: Colors.grey.shade600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildError() {
    return Container(
      color: Colors.grey.shade100,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 64, color: Colors.red),
              const SizedBox(height: 16),
              const Text(
                'PDF 加载失败',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 8),
              Text(
                _error ?? '',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: _loadPdf,
                child: const Text('重试'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
