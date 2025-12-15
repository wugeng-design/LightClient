import 'package:flutter/material.dart';

import '../../../core/utils/url_validator.dart';

/// 通用头像组件
class AvatarWidget extends StatelessWidget {
  final String? imageUrl;
  final String? name;
  final double size;
  final Color? backgroundColor;
  final Color? textColor;
  final VoidCallback? onTap;
  final double? borderRadius; // null = 圆形，非null = 圆角矩形

  const AvatarWidget({
    super.key,
    this.imageUrl,
    this.name,
    this.size = 40.0,
    this.backgroundColor,
    this.textColor,
    this.onTap,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bgColor = backgroundColor ?? theme.primaryColor.withValues(alpha: 0.1);
    final txtColor = textColor ?? theme.primaryColor;

    Widget avatar = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bgColor,
        shape: borderRadius == null ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: borderRadius != null ? BorderRadius.circular(borderRadius!) : null,
      ),
      child: UrlValidator.isValidNetworkUrl(imageUrl)
          ? ClipRRect(
              borderRadius: borderRadius != null
                  ? BorderRadius.circular(borderRadius!)
                  : BorderRadius.circular(size / 2), // 圆形效果
              child: Image.network(
                imageUrl!,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => _buildDefaultAvatar(txtColor),
              ),
            )
          : _buildDefaultAvatar(txtColor),
    );

    if (onTap != null) {
      avatar = GestureDetector(onTap: onTap, child: avatar);
    }

    return avatar;
  }

  Widget _buildDefaultAvatar(Color textColor) {
    final displayName = name?.isNotEmpty == true ? name![0].toUpperCase() : '?';

    return Center(
      child: Text(
        displayName,
        style: TextStyle(color: textColor, fontSize: size * 0.4, fontWeight: FontWeight.w500),
      ),
    );
  }
}

/// 通用头像列表组件
class AvatarListWidget extends StatelessWidget {
  final List<String> imageUrls;
  final double size;
  final int maxVisible;
  final double overlap;

  const AvatarListWidget({
    super.key,
    required this.imageUrls,
    this.size = 32.0,
    this.maxVisible = 3,
    this.overlap = 0.3,
  });


  @override
  Widget build(BuildContext context) {
    if (imageUrls.isEmpty) return const SizedBox.shrink();

    final visibleUrls = imageUrls.take(maxVisible).toList();
    final remainingCount = imageUrls.length - maxVisible;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (int i = 0; i < visibleUrls.length; i++) ...[
          if (i > 0) SizedBox(width: size * overlap),
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
            ),
            child: ClipOval(
              child: UrlValidator.isValidNetworkUrl(visibleUrls[i])
                  ? Image.network(
                      visibleUrls[i],
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => Container(
                        color: Colors.grey[300],
                        child: const Icon(Icons.person, color: Colors.grey),
                      ),
                    )
                  : Container(
                      color: Colors.grey[300],
                      child: const Icon(Icons.person, color: Colors.grey),
                    ),
            ),
          ),
        ],
        if (remainingCount > 0) ...[
          SizedBox(width: size * overlap),
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: Colors.grey[400],
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
            ),
            child: Center(
              child: Text(
                '+$remainingCount',
                style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w500),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
