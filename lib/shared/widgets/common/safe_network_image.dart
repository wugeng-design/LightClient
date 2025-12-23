import 'package:flutter/material.dart';

import '../../../core/utils/url_validator.dart';

/// 安全的网络图片组件
///
/// 特性：
/// - 自动验证 URL 有效性
/// - 无效 URL 显示占位符而非抛出异常
/// - 支持加载中和错误状态自定义
/// - 统一的错误处理
class SafeNetworkImage extends StatelessWidget {
  const SafeNetworkImage({
    super.key,
    required this.imageUrl,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.placeholder,
    this.errorWidget,
    this.borderRadius,
  });

  /// 图片 URL（可能为 null 或无效）
  final String? imageUrl;

  /// 宽度
  final double? width;

  /// 高度
  final double? height;

  /// 填充模式
  final BoxFit fit;

  /// 占位符（URL 无效或加载中时显示）
  final Widget? placeholder;

  /// 错误组件（加载失败时显示）
  final Widget? errorWidget;

  /// 圆角
  final BorderRadius? borderRadius;

  @override
  Widget build(BuildContext context) {
    // URL 无效时直接显示占位符
    if (!UrlValidator.isValidNetworkUrl(imageUrl)) {
      return _buildPlaceholder(context);
    }

    Widget image = Image.network(
      imageUrl!,
      width: width,
      height: height,
      fit: fit,
      loadingBuilder: (context, child, loadingProgress) {
        if (loadingProgress == null) return child;
        return _buildPlaceholder(context);
      },
      errorBuilder: (context, error, stackTrace) {
        return _buildError(context);
      },
    );

    if (borderRadius != null) {
      image = ClipRRect(
        borderRadius: borderRadius!,
        child: image,
      );
    }

    return image;
  }

  Widget _buildPlaceholder(BuildContext context) {
    if (placeholder != null) return placeholder!;

    return Container(
      width: width,
      height: height,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Icon(
        Icons.image_outlined,
        size: _iconSize,
        color: Theme.of(context).colorScheme.outline,
      ),
    );
  }

  Widget _buildError(BuildContext context) {
    if (errorWidget != null) return errorWidget!;

    return Container(
      width: width,
      height: height,
      color: Theme.of(context).colorScheme.errorContainer,
      child: Icon(
        Icons.broken_image_outlined,
        size: _iconSize,
        color: Theme.of(context).colorScheme.error,
      ),
    );
  }

  double get _iconSize {
    if (width != null && height != null) {
      return (width! < height! ? width! : height!) * 0.4;
    }
    return 24;
  }
}

/// 安全的圆形网络图片（头像专用）
class SafeNetworkAvatar extends StatelessWidget {
  const SafeNetworkAvatar({
    super.key,
    required this.imageUrl,
    this.size = 40,
    this.name,
    this.backgroundColor,
    this.textColor,
  });

  /// 图片 URL
  final String? imageUrl;

  /// 头像大小
  final double size;

  /// 用户名（用于生成默认头像）
  final String? name;

  /// 背景色
  final Color? backgroundColor;

  /// 文字颜色
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bgColor =
        backgroundColor ?? theme.primaryColor.withValues(alpha: 0.1);
    final txtColor = textColor ?? theme.primaryColor;

    // URL 无效时显示默认头像
    if (!UrlValidator.isValidNetworkUrl(imageUrl)) {
      return _buildDefaultAvatar(bgColor, txtColor);
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: bgColor,
      ),
      child: ClipOval(
        child: Image.network(
          imageUrl!,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _buildDefaultAvatar(bgColor, txtColor),
        ),
      ),
    );
  }

  Widget _buildDefaultAvatar(Color bgColor, Color txtColor) {
    final displayName =
        name?.isNotEmpty == true ? name![0].toUpperCase() : '?';

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: bgColor,
      ),
      child: Center(
        child: Text(
          displayName,
          style: TextStyle(
            color: txtColor,
            fontSize: size * 0.4,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
