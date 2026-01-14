/// 图片全屏预览页面
///
/// 功能：
/// - 全屏显示图片
/// - 支持手势缩放（双指捏合）
/// - 支持双击放大
/// - Hero 动画过渡
/// - 长按保存图片
/// - 顶部操作栏（保存、分享等）
/// - 优先加载本地文件（服务器处理可能有延迟）
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/im_logger.dart';
import 'package:photo_view/photo_view.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:share_plus/share_plus.dart';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import '../../../../../shared/widgets/overlay/overlay.dart';
import '../../providers/message/messages_provider.dart';

/// 图片全屏预览页面
class ImagePreviewPage extends ConsumerStatefulWidget {
  final String imageUrl;
  final String heroTag;
  final String? fileName;

  /// 本地文件路径（可选）
  ///
  /// 如果提供且文件存在，优先从本地加载，避免服务器处理延迟导致的加载失败
  final String? localFilePath;

  /// 消息 ID（可选）
  ///
  /// 用于当本地文件不存在时清理数据库中的 localFilePath。
  /// 传入此参数后，组件会在检测到本地文件不存在时自动清理数据库。
  final String? messageId;

  /// 本地文件不存在回调（已废弃，保留兼容性）
  ///
  /// 推荐使用 messageId 参数，让组件自动处理清理。
  final VoidCallback? onLocalFileNotFound;

  const ImagePreviewPage({
    super.key,
    required this.imageUrl,
    required this.heroTag,
    this.fileName,
    this.localFilePath,
    this.messageId,
    this.onLocalFileNotFound,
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

  /// 是否使用本地文件
  bool _useLocalFile = false;

  /// 本地文件加载失败后回退到远程
  bool _localFileFailed = false;

  @override
  void initState() {
    super.initState();
    _loadAccessUrl();
  }

  /// 初始化 URL
  /// 优先检查本地文件是否存在，存在则使用本地文件
  Future<void> _loadAccessUrl() async {
    // 检查本地文件是否存在
    if (widget.localFilePath != null && widget.localFilePath!.isNotEmpty) {
      final localPath = widget.localFilePath!.startsWith('file://')
          ? widget.localFilePath!.substring(7)
          : widget.localFilePath!;
      final localFile = File(localPath);
      if (await localFile.exists()) {
        imLog('📷 使用本地文件: $localPath', tag: 'ImagePreview');
        if (mounted) {
          setState(() {
            _useLocalFile = true;
            _isLoadingAccessUrl = false;
          });
        }
        return;
      } else {
        imLog('📷 本地文件不存在，使用远程URL: ${widget.imageUrl}', tag: 'ImagePreview');
        // 清理数据库中的 localFilePath（如果有 messageId）
        _clearLocalFilePathInDb();
        // 兼容：调用旧的回调（如果有）
        widget.onLocalFileNotFound?.call();
      }
    }

    // 使用远程 URL
    if (mounted) {
      setState(() {
        _accessUrl = widget.imageUrl;
        _isLoadingAccessUrl = false;
      });
    }
  }

  /// 获取有效的图片 URL
  String get _effectiveUrl => _accessUrl ?? widget.imageUrl;

  /// 获取本地文件路径（去除 file:// 前缀）
  String get _localPath {
    final path = widget.localFilePath ?? '';
    return path.startsWith('file://') ? path.substring(7) : path;
  }

  /// 获取图片 Provider（优先本地，失败回退远程）
  ImageProvider get _imageProvider {
    if (_useLocalFile && !_localFileFailed) {
      return FileImage(File(_localPath));
    }
    return CachedNetworkImageProvider(_effectiveUrl);
  }

  /// 本地文件加载失败时回退到远程
  void _onLocalFileError() {
    if (_useLocalFile && !_localFileFailed) {
      imLog('📷 本地文件加载失败，回退到远程URL', tag: 'ImagePreview');
      setState(() {
        _localFileFailed = true;
      });
    }
  }

  /// 清理数据库中的 localFilePath
  ///
  /// 当本地文件不存在时调用，避免下次仍尝试加载不存在的文件。
  Future<void> _clearLocalFilePathInDb() async {
    final messageId = widget.messageId;
    if (messageId == null) return;

    try {
      final messagesDao = ref.read(messagesDaoProvider);
      await messagesDao.clearLocalFilePath(messageId);
      imLog('🗑️ ImagePreviewPage: 已清理本地文件路径 - ID: $messageId', tag: 'ImagePreview');
    } catch (e) {
      imLogWarn('清理本地文件路径失败: $e', tag: 'ImagePreview');
    }
  }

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
              imageProvider: _imageProvider,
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
              errorBuilder: (context, error, stackTrace) {
                // 本地文件加载失败时，尝试回退到远程URL
                if (_useLocalFile && !_localFileFailed) {
                  // 延迟触发状态更新，避免在build中直接setState
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    _onLocalFileError();
                  });
                  return const Center(
                    child: CircularProgressIndicator(color: Colors.white),
                  );
                }
                return Column(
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
                );
              },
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
      String filePath;

      // 优先使用本地文件（如果存在）
      if (_useLocalFile && !_localFileFailed) {
        final localFile = File(_localPath);
        if (await localFile.exists()) {
          filePath = _localPath;
          imLog('📷 使用本地文件保存: $filePath', tag: 'ImagePreview');
        } else {
          // 本地文件不存在，下载远程文件
          filePath = await _downloadToTemp();
        }
      } else {
        // 下载远程文件
        filePath = await _downloadToTemp();
      }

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

  /// 下载远程图片到临时目录
  Future<String> _downloadToTemp() async {
    final tempDir = await getTemporaryDirectory();
    final fileName = widget.fileName ??
        'image_${DateTime.now().millisecondsSinceEpoch}.jpg';
    final filePath = '${tempDir.path}/$fileName';

    final dio = Dio();
    await dio.download(_effectiveUrl, filePath);
    return filePath;
  }

  /// 分享图片
  Future<void> _shareImage() async {
    try {
      String filePath;

      // 优先使用本地文件（如果存在）
      if (_useLocalFile && !_localFileFailed) {
        final localFile = File(_localPath);
        if (await localFile.exists()) {
          filePath = _localPath;
          imLog('📷 使用本地文件分享: $filePath', tag: 'ImagePreview');
        } else {
          // 本地文件不存在，下载远程文件
          filePath = await _downloadToTemp();
        }
      } else {
        // 下载远程文件
        filePath = await _downloadToTemp();
      }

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
