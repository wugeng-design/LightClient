import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/themes/themes.dart';
import 'bottom_navigation_bar.dart';
import 'badge_dot.dart';

/// 底部导航项组件
///
/// 功能职责：
/// - 显示单个导航标签
/// - 支持选中/未选中状态
/// - 支持徽章显示
///
/// 设计规范：
/// - 图标尺寸：24px
/// - 文字尺寸：12px
/// - 间距：图标到文字 2px
/// - 内边距：top 6, bottom 8, horizontal 12
class BottomNavigationItem extends ConsumerWidget {
  const BottomNavigationItem({
    super.key,
    required this.data,
    required this.isSelected,
    required this.onTap,
  });

  final BottomNavigationItemData data;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = AppTheme.of(ref);

    // 根据选中状态确定颜色
    final color = isSelected ? theme.primary : theme.textSecondary;

    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.only(
          top: 6,
          bottom: 8,
          left: 12,
          right: 12,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // 图标（可能带徽章）
            _buildIcon(theme, color),

            const SizedBox(height: 2),

            // 标签文字
            Text(
              data.label,
              style: AppTypography.labelSmall.copyWith(
                color: color,
                letterSpacing: 0.4,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIcon(AppThemeExtension theme, Color color) {
    Widget iconWidget = Icon(
      data.icon,
      size: AppDimensions.bottomNavIconSize,
      color: color,
    );

    // 如果有徽章，用 Stack 包裹
    if (data.showBadgeDot || (data.badgeCount != null && data.badgeCount! > 0)) {
      return SizedBox(
        width: AppDimensions.bottomNavIconSize,
        height: AppDimensions.bottomNavIconSize,
        child: Stack(
          children: [
            iconWidget,
            if (data.showBadgeDot)
              const Positioned(
                right: 0,
                top: 0,
                child: BadgeDot(),
              ),
            if (data.badgeCount != null && data.badgeCount! > 0)
              Positioned(
                right: -4,
                top: -4,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: theme.accentRed,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: theme.surface,
                      width: 1,
                    ),
                  ),
                  constraints: const BoxConstraints(
                    minWidth: 16,
                    minHeight: 16,
                  ),
                  child: Text(
                    data.badgeCount! > 99 ? '99+' : '${data.badgeCount}',
                    style: TextStyle(
                      color: theme.textOnPrimary,
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return iconWidget;
  }
}
