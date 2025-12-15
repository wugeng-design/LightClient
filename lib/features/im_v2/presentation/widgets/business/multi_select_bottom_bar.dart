/// 多选模式底部操作栏 - Phase 21
///
/// 在多选模式下替代输入框显示，提供：
/// - 转发按钮
/// - 删除按钮
/// - 遮挡键盘区域，防止误触
import 'package:flutter/material.dart';

import '../../theme/im_design_tokens.dart';

/// 多选模式底部操作栏
///
/// 显示在底部，遮挡键盘区域
class MultiSelectBottomBar extends StatelessWidget {
  const MultiSelectBottomBar({
    super.key,
    required this.selectedCount,
    required this.onForwardPressed,
    required this.onDeletePressed,
  });

  /// 已选中的消息数量
  final int selectedCount;

  /// 转发按钮回调
  final VoidCallback? onForwardPressed;

  /// 删除按钮回调
  final VoidCallback? onDeletePressed;

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);
    final bottomPadding = MediaQuery.of(context).padding.bottom;
    final hasSelection = selectedCount > 0;

    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(
          top: BorderSide(
            color: colors.divider,
            width: 0.5,
          ),
        ),
      ),
      // 适配底部安全区域
      padding: EdgeInsets.only(bottom: bottomPadding),
      child: SafeArea(
        top: false,
        child: Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              // 转发按钮
              _ActionButton(
                icon: Icons.shortcut_outlined,
                label: '转发',
                onPressed: hasSelection ? onForwardPressed : null,
                colors: colors,
              ),
              // 删除按钮
              _ActionButton(
                icon: Icons.delete_outline,
                label: '删除',
                onPressed: hasSelection ? onDeletePressed : null,
                isDestructive: true,
                colors: colors,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 操作按钮
class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    required this.colors,
    this.isDestructive = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final ImColorScheme colors;
  final bool isDestructive;

  @override
  Widget build(BuildContext context) {
    final isEnabled = onPressed != null;
    final color = isEnabled
        ? (isDestructive ? colors.error : colors.textPrimary)
        : colors.textTertiary;

    return Expanded(
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          height: 48,
          alignment: Alignment.center,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 22, color: color),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 15,
                  color: color,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
