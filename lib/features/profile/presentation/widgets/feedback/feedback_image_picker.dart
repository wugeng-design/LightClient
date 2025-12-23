import 'package:flutter/material.dart';

import '../../../../../core/core.dart';

/// 反馈图片选择器组件
class FeedbackImagePicker extends StatelessWidget {
  const FeedbackImagePicker({
    super.key,
    required this.images,
    required this.maxImages,
    required this.isUploading,
    required this.onPickImage,
    required this.onRemoveImage,
    required this.theme,
  });

  final List<String> images;
  final int maxImages;
  final bool isUploading;
  final VoidCallback onPickImage;
  final void Function(String imageUrl) onRemoveImage;
  final AppThemeExtension theme;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        // 已选择的图片
        ...images.map((image) => _FeedbackImageThumbnail(
              imageUrl: image,
              onRemove: () => onRemoveImage(image),
            )),

        // 添加图片按钮或上传中指示器
        if (images.length < maxImages)
          GestureDetector(
            onTap: isUploading ? null : onPickImage,
            child: Container(
              width: 78,
              height: 78,
              decoration: BoxDecoration(
                color: const Color(0xFFFAFAFA),
                border: Border.all(
                  color: const Color(0xFFD9D9D9),
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: isUploading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: Center(
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : Icon(
                      Icons.add,
                      size: 20,
                      color: theme.textSecondary,
                    ),
            ),
          ),
      ],
    );
  }
}

/// 图片缩略图组件
class _FeedbackImageThumbnail extends StatelessWidget {
  const _FeedbackImageThumbnail({
    required this.imageUrl,
    required this.onRemove,
  });

  final String imageUrl;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final hasValidUrl = UrlValidator.isValidNetworkUrl(imageUrl);

    return Stack(
      children: [
        Container(
          width: 78,
          height: 78,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            color: hasValidUrl ? null : Colors.grey[200],
            image: hasValidUrl
                ? DecorationImage(
                    image: NetworkImage(imageUrl),
                    fit: BoxFit.cover,
                    onError: (_, __) {},
                  )
                : null,
          ),
          child: hasValidUrl
              ? null
              : const Icon(Icons.broken_image_outlined, color: Colors.grey),
        ),
        Positioned(
          top: 4,
          right: 4,
          child: GestureDetector(
            onTap: onRemove,
            child: Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.5),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.close,
                size: 14,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
