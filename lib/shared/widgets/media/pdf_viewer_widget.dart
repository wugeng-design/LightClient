import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:crypto/crypto.dart';
import 'dart:convert';

import '../../../core/http/http_client_adapter_io.dart'
    if (dart.library.html) '../../../core/http/http_client_adapter_stub.dart';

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

  /// 生成缓存文件名
  String _getCacheFileName() {
    final hash = md5.convert(utf8.encode(_effectiveCacheKey)).toString();
    return 'pdf_$hash.pdf';
  }

  /// 判断是否为本地文件路径
  bool _isLocalFilePath(String path) {
    return path.startsWith('/') || path.startsWith('file://');
  }

  Future<void> _loadPdf() async {
    setState(() {
      _isDownloading = true;
      _downloadProgress = 0.0;
      _error = null;
    });

    try {
      // 🔧 优先检查是否为本地文件路径（IM 发送的本地文件）
      if (_isLocalFilePath(widget.pdfUrl)) {
        final localPath = widget.pdfUrl.startsWith('file://')
            ? widget.pdfUrl.replaceFirst('file://', '')
            : widget.pdfUrl;
        final localFile = File(localPath);
        if (await localFile.exists()) {
          debugPrint('[PdfViewer] 使用本地文件: $localPath');
          if (mounted) {
            setState(() {
              _localFilePath = localPath;
              _isDownloading = false;
            });
          }
          return;
        } else {
          debugPrint('[PdfViewer] 本地文件不存在: $localPath');
          throw Exception('本地文件不存在');
        }
      }

      // 检查自定义缓存目录
      final cacheDir = await getTemporaryDirectory();
      final cacheFileName = _getCacheFileName();
      final cacheFile = File('${cacheDir.path}/pdf_cache/$cacheFileName');

      // 如果缓存存在，直接使用
      if (await cacheFile.exists()) {
        final fileSize = await cacheFile.length();
        if (fileSize > 1024) { // 文件至少 1KB
          debugPrint('[PdfViewer] 使用缓存: ${cacheFile.path}');
          if (mounted) {
            setState(() {
              _localFilePath = cacheFile.path;
              _isDownloading = false;
            });
          }
          return;
        } else {
          // 文件太小，可能损坏，删除重新下载
          await cacheFile.delete();
        }
      }

      // 创建缓存目录
      await cacheFile.parent.create(recursive: true);

      debugPrint('[PdfViewer] 开始下载: ${widget.pdfUrl}');

      // 使用 Dio 下载，支持进度回调
      final dio = Dio();
      dio.httpClientAdapter = createTrustAllCertAdapter();

      await dio.download(
        widget.pdfUrl,
        cacheFile.path,
        onReceiveProgress: (received, total) {
          if (total != -1 && mounted) {
            setState(() {
              _downloadProgress = received / total;
            });
          }
        },
      );

      debugPrint('[PdfViewer] 下载完成: ${cacheFile.path}');

      // 验证文件是否为有效的 PDF（检查文件头）
      final validationResult = await _validatePdfFile(cacheFile);
      if (!validationResult.isValid) {
        // 删除无效文件
        await cacheFile.delete();
        throw Exception(validationResult.errorMessage);
      }

      if (mounted) {
        setState(() {
          _localFilePath = cacheFile.path;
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

  /// 验证文件是否为有效的 PDF
  ///
  /// PDF 文件应以 %PDF- 开头
  /// 返回 (isValid, errorMessage)
  Future<({bool isValid, String errorMessage})> _validatePdfFile(File file) async {
    try {
      final fileSize = await file.length();
      final bytes = await file.openRead(0, 200).first;
      final header = String.fromCharCodes(bytes.take(200));

      // 检查是否为有效的 PDF
      if (header.startsWith('%PDF-')) {
        return (isValid: true, errorMessage: '');
      }

      // 检查是否为服务器处理中的响应
      if (header.contains('thumbnail processing') || header.contains('please wait')) {
        debugPrint('[PdfViewer] ⏳ 文件正在处理中');
        return (isValid: false, errorMessage: '文件正在处理中，请稍后重试');
      }

      // 检查是否为 JSON 错误响应
      if (header.startsWith('{') && header.contains('error')) {
        debugPrint('[PdfViewer] ❌ 服务器返回错误: $header');
        return (isValid: false, errorMessage: '服务器处理失败，请稍后重试');
      }

      // 其他无效情况
      debugPrint('[PdfViewer] ❌ 无效的 PDF 文件');
      debugPrint('[PdfViewer] 文件大小: $fileSize bytes');
      debugPrint('[PdfViewer] 文件内容前200字节: $header');
      return (isValid: false, errorMessage: '文件格式无效，请重试');
    } catch (e) {
      debugPrint('[PdfViewer] 验证 PDF 失败: $e');
      return (isValid: false, errorMessage: '文件验证失败');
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
