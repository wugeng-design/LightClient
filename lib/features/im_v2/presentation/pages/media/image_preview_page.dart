/// 图片全屏预览页面
///
/// 功能：
/// - 全屏显示图片
/// - 支持手势缩放（双指捏合）
/// - 支持双击放大
/// - Hero 动画过渡
/// - 长按保存图片
/// - 顶部操作栏（保存、分享等）
///
/// 对象存储支持:
/// - 通过 [md5] 参数获取临时访问链接
/// - 自动从 URL 解析 md5（如果未提供）
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/im_logger.dart';
import 'package:photo_view/photo_view.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:share_plus/share_plus.dart';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import '../../../../../shared/widgets/overlay/overlay.dart';
import '../../../../../shared/di/shared_dependency_injection.dart';

/// 图片全屏预览页面
class ImagePreviewPage extends ConsumerStatefulWidget {
  final String imageUrl;
  final String heroTag;
  final String? fileName;

  /// 文件 MD5（用于获取临时访问链接）
  final String? md5;

  const ImagePreviewPage({
    super.key,
    required this.imageUrl,
    required this.heroTag,
    this.fileName,
    this.md5,
  });

  @override
  ConsumerState<ImagePreviewPage> createState() => _ImagePreviewPageState();
}

class _ImagePreviewPageState extends ConsumerState<ImagePreviewPage> {
  bool _isLoading = false;
  bool _showAppBar = true;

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
        widget.imageUrl,
        md5: widget.md5,
      );

      if (mounted) {
        setState(() {
          _accessUrl = accessUrl;
          _isLoadingAccessUrl = false;
        });
      }
    } catch (e) {
      imLogWarn('获取临时 URL 失败: $e', tag: 'ImagePreview');
      if (mounted) {
        setState(() {
          // 失败时使用原始 URL
          _accessUrl = widget.imageUrl;
          _isLoadingAccessUrl = false;
        });
      }
    }
  }

  /// 获取有效的图片 URL
  String get _effectiveUrl => _accessUrl ?? widget.imageUrl;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: _showAppBar
          ? AppBar(
              backgroundColor: Colors.black54,
              elevation: 0,
              iconTheme: const IconThemeData(color: Colors.white),
              actions: [
                // 保存按钮
                IconButton(
                  icon: _isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor:
                                AlwaysStoppedAnimation<Color>(Colors.white),
                          ),
                        )
                      : const Icon(Icons.download),
                  onPressed: _isLoading ? null : _saveImage,
                  tooltip: '保存图片',
                ),
                // 分享按钮
                IconButton(
                  icon: const Icon(Icons.share),
                  onPressed: _shareImage,
                  tooltip: '分享',
                ),
              ],
            )
          : null,
      body: _isLoadingAccessUrl
          ? const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(color: Colors.white),
                  SizedBox(height: 16),
                  Text(
                    '正在获取访问链接...',
                    style: TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            )
          : GestureDetector(
        onTap: () {
          setState(() {
            _showAppBar = !_showAppBar;
          });
        },
        child: Center(
          child: Hero(
            tag: widget.heroTag,
            child: PhotoView(
              imageProvider: CachedNetworkImageProvider(_effectiveUrl),
              minScale: PhotoViewComputedScale.contained,
              maxScale: PhotoViewComputedScale.covered * 3,
              initialScale: PhotoViewComputedScale.contained,
              backgroundDecoration: const BoxDecoration(color: Colors.black),
              loadingBuilder: (context, event) => Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(
                      value: event == null
                          ? null
                          : event.cumulativeBytesLoaded /
                              (event.expectedTotalBytes ?? 1),
                      valueColor:
                          const AlwaysStoppedAnimation<Color>(Colors.white),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      event == null
                          ? '加载中...'
                          : '${(event.cumulativeBytesLoaded / 1024).toStringAsFixed(0)} KB',
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
              ),
              errorBuilder: (context, error, stackTrace) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.broken_image,
                    size: 60,
                    color: Colors.white54,
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    '图片加载失败',
                    style: TextStyle(color: Colors.white70),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () {
                      setState(() {});
                    },
                    child: const Text('点击重试'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 保存图片到本地
  Future<void> _saveImage() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final tempDir = await getTemporaryDirectory();
      final fileName = widget.fileName ??
          'image_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final filePath = '${tempDir.path}/$fileName';

      final dio = Dio();
      await dio.download(_effectiveUrl, filePath);

      if (mounted) {
        final shouldShare = await AppAlert.confirm(
          context,
          title: '保存成功',
          content: '图片已保存到本地',
          confirmText: '分享',
          cancelText: '关闭',
        );
        if (shouldShare && mounted) {
          await _shareImageFile(filePath);
        }
      }

      imLogSuccess('图片保存成功: $filePath', tag: 'ImagePreview');
    } catch (e) {
      imLogError('保存图片失败', tag: 'ImagePreview', error: e);
      if (mounted) {
        AppToast.error(context, '保存失败: $e');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  /// 分享图片
  Future<void> _shareImage() async {
    try {
      final tempDir = await getTemporaryDirectory();
      final fileName = widget.fileName ??
          'image_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final filePath = '${tempDir.path}/$fileName';

      final dio = Dio();
      await dio.download(_effectiveUrl, filePath);

      await _shareImageFile(filePath);
    } catch (e) {
      imLogError('分享图片失败', tag: 'ImagePreview', error: e);
      if (mounted) {
        AppToast.error(context, '分享失败: $e');
      }
    }
  }

  /// 分享图片文件
  Future<void> _shareImageFile(String filePath) async {
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(filePath)],
          text: '分享图片',
        ),
      );
    } catch (e) {
      imLogError('分享文件失败', tag: 'ImagePreview', error: e);
    }
  }
}
