import 'package:flutter/material.dart';

/// BottomSheet 统一标题栏组件
///
/// 特点：
/// - 标题居中
/// - 右侧关闭按钮
/// - 底部分割线
/// - 统一的文字样式
///
/// 使用方式：
/// ```dart
/// Column(
///   children: [
///     BottomSheetTitle(
///       title: '选择班级',
///       onClose: () => Navigator.pop(context),
///     ),
///     // 内容...
///   ],
/// )
/// ```
class BottomSheetTitle extends StatelessWidget {
  const BottomSheetTitle({
    super.key,
    required this.title,
    this.onClose,
    this.showCloseButton = true,
    this.height = 56.0,
  });

  /// 标题文本
  final String title;

  /// 关闭回调
  final VoidCallback? onClose;

  /// 是否显示关闭按钮
  final bool showCloseButton;

  /// 标题栏高度
  final double height;

  // 设计规范颜色
  static const _textDark = Color(0xFF222222);
  static const _textGray = Color(0xFF666666);
  static const _borderColor = Color(0xFFF2F2F2);

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: _borderColor, width: 1),
        ),
      ),
      child: Row(
        children: [
          // 左侧占位，保持标题居中
          if (showCloseButton) const SizedBox(width: 40),
          // 标题居中
          Expanded(
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: _textDark,
              ),
            ),
          ),
          // 关闭按钮靠右
          if (showCloseButton)
            GestureDetector(
              onTap: onClose,
              child: const SizedBox(
                width: 40,
                height: 40,
                child: Icon(
                  Icons.close,
                  size: 24,
                  color: _textGray,
                ),
              ),
            )
          else
            const SizedBox(width: 40),
        ],
      ),
    );
  }
}
