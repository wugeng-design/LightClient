import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

/// PDF 查看器组件
///
/// 功能:
/// - 支持网络 PDF 加载
/// - 缩放、拖拽、翻页
/// - 页码显示
/// - 全屏支持
class PdfViewerWidget extends StatefulWidget {
  const PdfViewerWidget({
    super.key,
    required this.pdfUrl,
    this.initialPage = 1,
    this.showPageIndicator = true,
  });

  /// PDF URL
  final String pdfUrl;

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
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadPdf();
  }

  Future<void> _loadPdf() async {
    try {
      setState(() {
        _isLoading = true;
        _error = null;
      });

      // pdfrx 会自动处理加载
      // 这里只是设置初始状态
      await Future.delayed(const Duration(milliseconds: 500));

      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _error = e.toString();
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

    if (_isLoading) {
      return _buildLoading();
    }

    return Stack(
      children: [
        // PDF 查看器
        PdfViewer.uri(
          Uri.parse(widget.pdfUrl),
          controller: _controller,
          initialPageNumber: widget.initialPage, // pdfrx 2.2.16: initialPageNumber is a PdfViewer parameter, not PdfViewerParams
          params: PdfViewerParams(
            // pdfrx 2.2.16: Use onViewerReady and onPageChanged instead of onViewerControllerInitialized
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

  Widget _buildLoading() {
    return Container(
      color: Colors.grey.shade200,
      child: const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('正在加载 PDF...'),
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
