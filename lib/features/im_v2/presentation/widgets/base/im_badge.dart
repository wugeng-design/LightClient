import 'package:flutter/material.dart';
import '../../theme/im_design_tokens.dart';

/// IM 未读角标组件
///
/// 功能:
/// - 显示未读消息数字角标
/// - 显示未读红点（showDot = true）
/// - 支持最大数字显示（如 99+）
/// - 自动隐藏（count == null/0）
///
/// 显示逻辑:
/// - showDot == true → 红点（优先级最高）
/// - count == null/0 → 隐藏
/// - count > 0 → 显示数字
class ImBadge extends StatelessWidget {
  const ImBadge({
    super.key,
    this.count,
    this.showDot = false,
    this.maxCount = 99,
  });

  /// 未读数（null 或 0 时隐藏）
  final int? count;

  /// 是否显示红点（优先级高于 count）
  final bool showDot;

  /// 最大显示数（默认99，超过显示 "99+"）
  final int maxCount;

  /// 命名构造函数：数字角标
  const ImBadge.count({
    super.key,
    required this.count,
    this.maxCount = 99,
  }) : showDot = false;

  /// 命名构造函数：红点
  const ImBadge.dot({
    super.key,
  })  : count = null,
        showDot = true,
        maxCount = 99;

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);

    // 红点模式（优先级最高）
    if (showDot) {
      return _buildDot(colors);
    }

    // 数字角标模式
    if (count != null && count! > 0) {
      return _buildCountBadge(colors);
    }

    // 不显示（count == null 或 0）
    return const SizedBox.shrink();
  }

  /// 构建红点
  Widget _buildDot(ImColorScheme colors) {
    return Container(
      width: ImDesignTokens.badgeDotSize,
      height: ImDesignTokens.badgeDotSize,
      decoration: BoxDecoration(
        color: colors.unreadDot,
        shape: BoxShape.circle,
      ),
    );
  }

  /// 构建数字角标
  Widget _buildCountBadge(ImColorScheme colors) {
    final displayText = _getDisplayText();

    return Container(
      height: ImDesignTokens.badgeSize,
      padding: const EdgeInsets.symmetric(
        horizontal: ImDesignTokens.spacing4,
      ),
      constraints: const BoxConstraints(
        minWidth: ImDesignTokens.badgeSize, // 最小宽度等于高度（保持圆形）
      ),
      decoration: BoxDecoration(
        color: colors.unreadBadge,
        borderRadius: ImDesignTokens.borderRadiusRound,
      ),
      alignment: Alignment.center,
      child: Text(
        displayText,
        style: const TextStyle(
          color: Colors.white,
          fontSize: ImDesignTokens.fontSizeCaption,
          fontWeight: ImDesignTokens.fontWeightMedium,
          height: 1.0, // 行高为1，避免垂直方向额外空间
        ),
        textAlign: TextAlign.center,
      ),
    );
  }

  /// 获取显示文本
  String _getDisplayText() {
    if (count == null) return '';
    if (count! <= maxCount) return count.toString();
    return '$maxCount+';
  }
}
