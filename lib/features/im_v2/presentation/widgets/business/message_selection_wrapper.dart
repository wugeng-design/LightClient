/// 消息选择包装组件 - Phase 21
///
/// 在多选模式下为消息气泡添加复选框和点击区域
import 'package:flutter/material.dart';

import '../../theme/im_design_tokens.dart';

/// 消息选择包装组件
///
/// 包装消息气泡，在多选模式下显示复选框
class MessageSelectionWrapper extends StatelessWidget {
  const MessageSelectionWrapper({
    super.key,
    required this.messageId,
    required this.isSelectionMode,
    required this.isSelected,
    required this.isSentByMe,
    required this.onToggleSelection,
    required this.child,
    this.canSelect = true,
  });

  /// 消息 ID
  final String messageId;

  /// 是否处于多选模式
  final bool isSelectionMode;

  /// 当前消息是否被选中
  final bool isSelected;

  /// 是否是自己发送的消息
  final bool isSentByMe;

  /// 切换选中状态回调
  final VoidCallback onToggleSelection;

  /// 消息气泡子组件
  final Widget child;

  /// Phase R19 Bugfix: 消息是否可以被选中（未发送成功的消息不可选）
  final bool canSelect;

  @override
  Widget build(BuildContext context) {
    if (!isSelectionMode) {
      return child;
    }

    final colors = ImDesignTokens.colorSchemeOf(context);

    return GestureDetector(
      // Phase R19 Bugfix: 不可选的消息不响应点击
      onTap: canSelect ? onToggleSelection : null,
      behavior: HitTestBehavior.opaque,
      child: Container(
        color: isSelected ? colors.primary.withValues(alpha: 0.1) : null,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // 复选框统一在左侧，方便点选
            const SizedBox(width: 8),
            _buildCheckbox(colors),
            const SizedBox(width: 8),
            // 消息气泡（保持原有对齐方式）
            Expanded(
              child: Align(
                alignment: isSentByMe ? Alignment.centerRight : Alignment.centerLeft,
                child: child,
              ),
            ),
            const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }

  /// 构建复选框
  Widget _buildCheckbox(ImColorScheme colors) {
    // Phase R19 Bugfix: 不可选的消息显示禁用状态
    if (!canSelect) {
      return Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: colors.textTertiary.withValues(alpha: 0.2),
          border: Border.all(
            color: colors.textTertiary.withValues(alpha: 0.3),
            width: 2,
          ),
        ),
      );
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isSelected ? colors.primary : Colors.transparent,
        border: Border.all(
          color: isSelected ? colors.primary : colors.textTertiary,
          width: 2,
        ),
      ),
      child: isSelected
          ? const Icon(
              Icons.check,
              size: 16,
              color: Colors.white,
            )
          : null,
    );
  }
}
