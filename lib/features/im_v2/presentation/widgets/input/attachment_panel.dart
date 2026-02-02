/// 附件选择面板
///
/// Phase 19: 媒体消息支持
///
/// 职责：纯 UI 组件
/// - 显示附件选项网格
/// - 处理用户点击交互
///
/// 数据模型：attachment_models.dart
/// 文件选择：attachment_picker.dart
/// 布局计算：attachment_grid_layout.dart
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../../shared/widgets/overlay/overlay.dart';
import '../../theme/im_design_tokens.dart';
import 'attachment_models.dart';
import 'attachment_picker.dart';
import 'attachment_grid_layout.dart';

/// 附件选择面板
///
/// 用于选择要发送的附件类型（图片、拍照、视频、文件）
class AttachmentPanel extends StatefulWidget {
  const AttachmentPanel({
    super.key,
    required this.onAttachmentSelected,
    this.onMultipleImagesSelected,
  });

  /// 附件选择回调（单文件：拍照、视频、文件）
  final OnAttachmentSelected onAttachmentSelected;

  /// 多图选择回调（相册多选）
  ///
  /// 如果提供此回调，相册选择将支持多选（最多9张）
  /// 如果不提供，相册选择仍为单选
  final OnMultipleAttachmentsSelected? onMultipleImagesSelected;

  @override
  State<AttachmentPanel> createState() => _AttachmentPanelState();
}

class _AttachmentPanelState extends State<AttachmentPanel> {
  final AttachmentPicker _picker = AttachmentPicker();
  bool _isLoading = false;

  /// 获取附件选项列表（需要 context 进行 i18n）
  List<AttachmentOption> _getOptions(BuildContext context) {
    return AttachmentOption.defaultOptions(
      context: context,
      isMobile: AttachmentGridLayout.isMobilePlatform,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);
    final options = _getOptions(context);

    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(
          top: BorderSide(color: colors.divider, width: 0.5),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildHandle(colors),
          _buildOptionsGrid(context, colors, options),
        ],
      ),
    );
  }

  Widget _buildHandle(ImColorScheme colors) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Center(
        child: Container(
          width: 36,
          height: 4,
          decoration: BoxDecoration(
            color: colors.divider,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
    );
  }

  Widget _buildOptionsGrid(BuildContext context, ImColorScheme colors, List<AttachmentOption> options) {
    if (!AttachmentGridLayout.isMobilePlatform) {
      return _buildDesktopGrid(colors, options);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth =
            constraints.maxWidth - 2 * AttachmentGridLayout.horizontalPadding;
        final layout = AttachmentGridLayout.calculateMobileLayout(availableWidth);
        return _buildMobileGrid(colors, layout, options);
      },
    );
  }

  Widget _buildDesktopGrid(ImColorScheme colors, List<AttachmentOption> options) {
    return Padding(
      padding: const EdgeInsets.only(
        left: AttachmentGridLayout.horizontalPadding,
        right: AttachmentGridLayout.horizontalPadding,
        bottom: 16, // 底部内边距
      ),
      child: Align(
        alignment: Alignment.topLeft,
        child: Wrap(
          spacing: AttachmentGridLayout.desktopSpacing,
          runSpacing: AttachmentGridLayout.desktopSpacing * 0.8,
          children: options.map((option) {
            return _buildOptionItem(colors, option);
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildMobileGrid(ImColorScheme colors, GridLayout layout, List<AttachmentOption> options) {
    final pageCount = AttachmentGridLayout.calculatePageCount(
      options.length,
      layout.itemsPerRow,
    );

    // 计算合适的高度：图标(60) + 间距(8) + 文字(24) + 底部内边距(16)
    const contentHeight = 60.0 + 8.0 + 24.0 + 16.0;

    return SizedBox(
      height: contentHeight,
      child: PageView.builder(
        itemCount: pageCount,
        itemBuilder: (context, pageIndex) {
          final (startIndex, endIndex) = AttachmentGridLayout.getPageRange(
            pageIndex,
            options.length,
            layout.itemsPerRow,
          );
          final pageOptions = options.sublist(startIndex, endIndex);

          return Padding(
            padding: const EdgeInsets.only(
              left: AttachmentGridLayout.horizontalPadding,
              right: AttachmentGridLayout.horizontalPadding,
              bottom: 16, // 底部内边距
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.start,
              children: [
                _buildOptionRow(
                  colors,
                  pageOptions.take(layout.itemsPerRow).toList(),
                  layout.spacing,
                ),
                SizedBox(height: layout.spacing * 0.8),
                if (pageOptions.length > layout.itemsPerRow)
                  _buildOptionRow(
                    colors,
                    pageOptions
                        .skip(layout.itemsPerRow)
                        .take(layout.itemsPerRow)
                        .toList(),
                    layout.spacing,
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildOptionRow(
    ImColorScheme colors,
    List<AttachmentOption> rowOptions,
    double spacing,
  ) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.start,
      children: [
        for (int i = 0; i < rowOptions.length; i++) ...[
          _buildOptionItem(colors, rowOptions[i]),
          if (i < rowOptions.length - 1) SizedBox(width: spacing),
        ],
      ],
    );
  }

  Widget _buildOptionItem(ImColorScheme colors, AttachmentOption option) {
    return GestureDetector(
      onTap: () => _onOptionTap(option.type),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: AttachmentGridLayout.itemWidth,
            height: AttachmentGridLayout.itemWidth,
            decoration: BoxDecoration(
              color: const Color(0xFFF6F7FB), // Figma 设计稿背景色
              borderRadius: BorderRadius.circular(8), // Figma 设计稿：8px 圆角
            ),
            child: Center(
              child: SvgPicture.asset(
                option.iconPath,
                width: 36, // Figma 设计稿图标尺寸：36x36
                height: 36,
                colorFilter: const ColorFilter.mode(
                  Color(0xFF666666), // Figma 设计稿图标颜色
                  BlendMode.srcIn,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            option.label,
            style: const TextStyle(
              fontSize: 12, // Figma 设计稿：12px
              color: Color(0xFF666666), // Figma 设计稿文字颜色
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 事件处理
  // ===========================================================================

  Future<void> _onOptionTap(AttachmentType type) async {
    if (_isLoading) return;

    setState(() => _isLoading = true);

    try {
      switch (type) {
        case AttachmentType.image:
          // 如果支持多图选择，使用多图选择；否则单选
          if (widget.onMultipleImagesSelected != null) {
            await _picker.pickMultipleImages(
              maxCount: MultiImageConfig.maxCount,
              onSelected: (files) =>
                  widget.onMultipleImagesSelected!(AttachmentType.image, files),
              onError: _showError,
            );
          } else {
            await _picker.pickImage(
              context: context,
              source: ImageSource.gallery,
              onSelected: (file, type) =>
                  widget.onAttachmentSelected(type, file),
              onError: _showError,
            );
          }
        case AttachmentType.camera:
          // 拍照只能单张
          await _picker.pickImage(
            context: context,
            source: ImageSource.camera,
            onSelected: (file, type) =>
                widget.onAttachmentSelected(type, file),
            onError: _showError,
          );
        case AttachmentType.video:
          await _picker.pickVideo(
            context: context,
            source: ImageSource.gallery,
            onSelected: (file, type) =>
                widget.onAttachmentSelected(type, file),
            onError: _showError,
          );
        case AttachmentType.videoCamera:
          await _picker.pickVideo(
            context: context,
            source: ImageSource.camera,
            onSelected: (file, type) =>
                widget.onAttachmentSelected(type, file),
            onError: _showError,
          );
        case AttachmentType.file:
          await _picker.pickFile(
            onSelected: (file) =>
                widget.onAttachmentSelected(AttachmentType.file, file),
            onError: _showError,
          );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _showError(String message) {
    // 使用全局 Toast，避免第三方选择器返回后 context 失效
    AppToast.globalError(message);
  }
}
