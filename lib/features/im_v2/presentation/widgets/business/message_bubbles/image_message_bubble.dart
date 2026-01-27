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
import '../../../pages/media/image_preview_page.dart';
import '../../../theme/im_design_tokens.dart';
import '../../../theme/message_styles.dart';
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
    this.onLocalFileNotFound,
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

  /// 本地文件不存在回调
  ///
  /// 当预览页面检测到 localFilePath 对应的文件不存在时触发，
  /// 用于清理数据库中的 localFilePath，避免下次仍尝试加载不存在的文件。
  final VoidCallback? onLocalFileNotFound;

  /// 默认尺寸（当图片没有宽高信息时使用，如 OOB 消息）
  static const double _defaultSize = 180.0;

  // ===========================================================================
  // 尺寸缓存（会话级别，避免重复计算）
  // ===========================================================================

  /// 显示尺寸缓存：messageId -> Size
  ///
  /// 缓存键包含屏幕宽度，确保横竖屏切换时重新计算
  static final Map<String, Size> _sizeCache = {};

  /// 清除缓存（退出会话时调用）
  static void clearCache() => _sizeCache.clear();

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);
    final screenWidth = MediaQuery.of(context).size.width;
    final maxWidth = screenWidth * MessageStyles.imageMaxWidthRatio;

    // 计算显示尺寸（使用缓存）
    final displaySize = _getDisplaySize(maxWidth);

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
              borderRadius: isSentByMe
                  ? MessageStyles.bubbleRadiusSent
                  : MessageStyles.bubbleRadiusReceived,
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

  /// 获取显示尺寸（带缓存）
  ///
  /// 缓存键：messageId_maxWidth（支持横竖屏切换）
  Size _getDisplaySize(double maxWidth) {
    final cacheKey = '${message.id}_${maxWidth.toInt()}';
    return _sizeCache.putIfAbsent(cacheKey, () => _calculateDisplaySize(maxWidth));
  }

  /// 计算显示尺寸（实际计算逻辑）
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
    if (scaledHeight > MessageStyles.imageMaxHeight) {
      scale = MessageStyles.imageMaxHeight / height;
    }

    final displayWidth = (width * scale).clamp(MessageStyles.imageMinSize, maxWidth);
    final displayHeight = (height * scale).clamp(MessageStyles.imageMinSize, MessageStyles.imageMaxHeight);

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

    // 网络图片优化策略：
    // 1. maxWidthDiskCache/maxHeightDiskCache: 下载后压缩存储到磁盘
    //    - 只在首次下载时执行压缩
    //    - 后续读取的是已压缩的小图，避免每次解码大图
    // 2. memCacheWidth/memCacheHeight: 进一步限制内存中尺寸
    //    - 在内存中只保留显示所需的尺寸
    return CachedNetworkImage(
      imageUrl: imageUrl,
      width: displaySize.width,
      height: displaySize.height,
      fit: BoxFit.cover,
      // 磁盘缓存：存储压缩后的图片（关键优化）
      maxWidthDiskCache: _thumbnailMaxSize,
      maxHeightDiskCache: _thumbnailMaxSize,
      // 内存缓存：进一步限制内存占用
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
              style: MessageStyles.systemText(colors.textTertiary),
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
        // 发送成功不显示对勾
        return const SizedBox.shrink();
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
        padding: MessageStyles.statusIndicatorPadding,
        decoration: MessageStyles.statusIndicator(Colors.black26),
        child: Icon(
          icon,
          size: 14,
          color: color,
        ),
      ),
    );
  }

  /// 从 URL 中提取文件名
  String? _extractFileNameFromUrl(String url) {
    try {
      final uri = Uri.parse(url);
      final pathSegments = uri.pathSegments;
      if (pathSegments.isNotEmpty) {
        return pathSegments.last;
      }
    } catch (_) {
      // ignore
    }
    return null;
  }

  /// 显示大图预览
  void _showFullImage(BuildContext context) {
    if (message.source.isEmpty) return;

    // 优先使用 metadata 中的原图 URL，否则使用 source（可能是缩略图）
    final fileUrl = message.metadata?['fileUrl'] as String?;
    final fullImageUrl = fileUrl?.isNotEmpty == true ? fileUrl! : message.source;

    // 从 metadata 获取本地文件路径（用于优先加载本地文件）
    final localFilePath = message.metadata?['localFilePath'] as String?;

    // 从 URL 获取文件名（ImageMessage 没有 name 属性）
    final fileName = _extractFileNameFromUrl(fullImageUrl) ?? 'image_${message.id}.jpg';

    // 注：IM 消息暂不使用 MD5 转换，待验证后再启用
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => ImagePreviewPage(
          imageUrl: fullImageUrl,
          heroTag: 'image_${message.id}',
          fileName: fileName,
          localFilePath: localFilePath,
          messageId: message.id, // 用于清理数据库中不存在的本地文件路径
          onLocalFileNotFound: onLocalFileNotFound, // 兼容旧的回调方式
        ),
      ),
    );
  }
}
