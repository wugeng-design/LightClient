/// 图片消息气泡组件
///
/// Phase 19: 媒体消息支持 - 接收端图片显示
/// Phase 20: 媒体消息乐观更新 - 上传进度显示
///
/// 功能：
/// - 显示图片缩略图/原图
/// - 加载占位符和错误状态
/// - 点击查看大图
/// - 显示发送状态
/// - 显示上传进度（乐观更新）
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart' as chat_core;
import 'package:cached_network_image/cached_network_image.dart';

import '../../../../../../core/i18n/app_localizations.dart';
import '../../../theme/im_design_tokens.dart';
import '../media_upload_overlay.dart';

/// 图片消息气泡
class ImageMessageBubble extends StatelessWidget {
  const ImageMessageBubble({
    super.key,
    required this.message,
    required this.isSentByMe,
    this.uploadTaskId,
    this.onTap,
    this.onCancelUpload,
    this.onRetryUpload,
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

  /// 最大宽度比例（微信约 55%）
  static const double _maxWidthRatio = 0.55;

  /// 最大高度（微信约 240-280）
  static const double _maxHeight = 280.0;

  /// 最小尺寸（用于 clamp）
  static const double _minSize = 100.0;

  /// 默认尺寸（当图片没有宽高信息时使用，如 OOB 消息）
  static const double _defaultSize = 180.0;

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);
    final screenWidth = MediaQuery.of(context).size.width;
    final maxWidth = screenWidth * _maxWidthRatio;

    // 计算显示尺寸
    final displaySize = _calculateDisplaySize(maxWidth);

    // 注意：不要在这里设置 margin 和 alignment
    // flutter_chat_ui 的 ChatMessage 组件已经处理了消息的对齐和间距
    //
    // 使用 SizedBox 固定尺寸，防止上传进度更新时布局跳动
    return SizedBox(
      width: displaySize.width,
      height: displaySize.height,
      child: GestureDetector(
        onTap: onTap ?? () => _showFullImage(context),
        child: Stack(
          children: [
            // 图片容器
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: _buildImage(colors, displaySize),
            ),
            // Phase 20: 上传进度遮罩（乐观更新）
            if (uploadTaskId != null && isSentByMe)
              MediaUploadOverlay(
                uploadTaskId: uploadTaskId!,
                onCancel: onCancelUpload,
                onRetry: onRetryUpload,
              ),
            // 发送状态指示器（上传完成后显示）
            if (isSentByMe && uploadTaskId == null) _buildStatusIndicator(colors, displaySize),
          ],
        ),
      ),
    );
  }

  /// 计算显示尺寸
  Size _calculateDisplaySize(double maxWidth) {
    // 没有尺寸信息时使用默认尺寸（如 OOB 消息）
    final width = message.width ?? _defaultSize;
    final height = message.height ?? _defaultSize;

    // 计算缩放比例
    double scale = 1.0;

    if (width > maxWidth) {
      scale = maxWidth / width;
    }

    final scaledHeight = height * scale;
    if (scaledHeight > _maxHeight) {
      scale = _maxHeight / height;
    }

    final displayWidth = (width * scale).clamp(_minSize, maxWidth);
    final displayHeight = (height * scale).clamp(_minSize, _maxHeight);

    return Size(displayWidth, displayHeight);
  }

  /// 列表缩略图最大尺寸（限制内存占用）
  static const int _thumbnailMaxSize = 400;

  /// 构建图片
  Widget _buildImage(ImColorScheme colors, Size displaySize) {
    final imageUrl = message.source;

    if (imageUrl.isEmpty) {
      return _buildErrorPlaceholder(colors, displaySize);
    }

    // 本地文件（发送中的图片）
    if (imageUrl.startsWith('/') || imageUrl.startsWith('file://')) {
      return _buildLocalImage(colors, displaySize, imageUrl);
    }

    // 网络图片 - 使用 memCacheWidth/Height 限制内存中图片尺寸
    // 即使原图很大，内存中也只保留缩略图尺寸，大幅节省内存
    return CachedNetworkImage(
      imageUrl: imageUrl,
      width: displaySize.width,
      height: displaySize.height,
      fit: BoxFit.cover,
      memCacheWidth: _thumbnailMaxSize,
      memCacheHeight: _thumbnailMaxSize,
      placeholder: (context, url) =>
          _buildLoadingPlaceholder(colors, displaySize),
      errorWidget: (context, url, error) =>
          _buildErrorPlaceholder(colors, displaySize),
    );
  }

  /// 构建本地图片
  Widget _buildLocalImage(
      ImColorScheme colors, Size displaySize, String path) {
    final filePath = path.startsWith('file://') ? path.substring(7) : path;
    return Image.file(
      File(filePath),
      width: displaySize.width,
      height: displaySize.height,
      fit: BoxFit.cover,
      cacheWidth: _thumbnailMaxSize,
      cacheHeight: _thumbnailMaxSize,
      errorBuilder: (context, error, stackTrace) {
        return _buildErrorPlaceholder(colors, displaySize);
      },
    );
  }

  /// 构建加载占位符
  Widget _buildLoadingPlaceholder(ImColorScheme colors, Size displaySize) {
    return Container(
      width: displaySize.width,
      height: displaySize.height,
      color: colors.messageBubbleReceived,
      child: Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: colors.textTertiary,
          ),
        ),
      ),
    );
  }

  /// 构建错误占位符
  Widget _buildErrorPlaceholder(ImColorScheme colors, Size displaySize) {
    return Container(
      width: displaySize.width,
      height: displaySize.height,
      color: colors.messageBubbleReceived,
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
              style: TextStyle(
                fontSize: 12,
                color: colors.textTertiary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 构建状态指示器
  Widget _buildStatusIndicator(ImColorScheme colors, Size displaySize) {
    final status = message.status;
    if (status == null) return const SizedBox.shrink();

    IconData icon;
    Color color = Colors.white70;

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
        icon = Icons.check;
      case chat_core.MessageStatus.delivered:
        icon = Icons.done_all;
      case chat_core.MessageStatus.seen:
        icon = Icons.done_all;
        color = colors.primary;
      case chat_core.MessageStatus.error:
        icon = Icons.error_outline;
        color = colors.error;
    }

    return Positioned(
      right: 8,
      bottom: 8,
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: Colors.black26,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Icon(
          icon,
          size: 14,
          color: color,
        ),
      ),
    );
  }

  /// 显示大图预览
  void _showFullImage(BuildContext context) {
    if (message.source.isEmpty) return;

    // 优先使用 metadata 中的原图 URL，否则使用 source（可能是缩略图）
    final fileUrl = message.metadata?['fileUrl'] as String?;
    final fullImageUrl = fileUrl?.isNotEmpty == true ? fileUrl! : message.source;

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => _FullImageView(
          imageUrl: fullImageUrl,
          heroTag: 'image_${message.id}',
        ),
      ),
    );
  }
}

/// 全屏图片预览
///
/// 支持双指缩放和平移，放大后可以滑动查看整张图片
class _FullImageView extends StatefulWidget {
  const _FullImageView({
    required this.imageUrl,
    required this.heroTag,
  });

  final String imageUrl;
  final String heroTag;

  @override
  State<_FullImageView> createState() => _FullImageViewState();
}

class _FullImageViewState extends State<_FullImageView> {
  final TransformationController _transformController =
      TransformationController();

  /// 是否为移动平台（支持单击关闭）
  bool get _isMobile => Platform.isAndroid || Platform.isIOS;

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  /// 单击关闭预览（仅移动端，且未缩放时）
  void _handleTap() {
    if (!_isMobile) return;

    // 如果已缩放，单击不关闭
    final currentScale = _transformController.value.getMaxScaleOnAxis();
    if (currentScale > 1.1) return;

    Navigator.of(context).pop();
  }

  /// 双击切换缩放
  void _handleDoubleTap(TapDownDetails details) {
    final position = details.localPosition;
    final currentScale = _transformController.value.getMaxScaleOnAxis();

    if (currentScale > 1.5) {
      // 已放大，恢复原始大小
      _transformController.value = Matrix4.identity();
    } else {
      // 放大到 2.5 倍，以点击位置为中心
      final newMatrix = Matrix4.identity();
      newMatrix.setEntry(0, 3, -position.dx * 1.5); // translateX
      newMatrix.setEntry(1, 3, -position.dy * 1.5); // translateY
      newMatrix.setEntry(0, 0, 2.5); // scaleX
      newMatrix.setEntry(1, 1, 2.5); // scaleY
      _transformController.value = newMatrix;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      // 使用 extendBodyBehindAppBar 让图片延伸到状态栏
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
      ),
      body: GestureDetector(
        onTap: _handleTap,
        onDoubleTapDown: _handleDoubleTap,
        child: InteractiveViewer(
          transformationController: _transformController,
          minScale: 0.5,
          maxScale: 5.0,
          // 允许在缩放时平移超出边界
          boundaryMargin: const EdgeInsets.all(double.infinity),
          child: Center(
            child: Hero(
              tag: widget.heroTag,
              child: CachedNetworkImage(
                imageUrl: widget.imageUrl,
                fit: BoxFit.contain,
                placeholder: (context, url) => const Center(
                  child: CircularProgressIndicator(color: Colors.white),
                ),
                errorWidget: (context, url, error) => const Center(
                  child: Icon(
                    Icons.broken_image_outlined,
                    size: 64,
                    color: Colors.white54,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
