import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/core.dart';
import 'navigation_constants.dart';

/// Tab导航组件 - 基于 Figma 设计规范
///
/// Figma 设计规范 (node 1267:8802):
/// - Tab 项: paddingTop: 6px, paddingBottom: 8px, paddingX: 12px
/// - 图标容器: 24x24px
/// - 实际图标: 20x20px (居中)
/// - 文字: 12px, 高度 16px
class TabNavigation extends ConsumerWidget {
  // Tab导航配置常量 - 基于 Figma 设计规范
  // 总高度 = paddingTop(6) + iconContainer(24) + gap(2) + textHeight(16) + paddingBottom(8) = 56
  static const double _tabHeight = 56.0;
  static const double _iconSize = 20.0; // Figma: 20x20px
  static const double _iconContainerSize = 24.0; // Figma: 24x24px
  static const double _fontSize = 12.0; // Figma: 12px
  static const double _paddingTop = 6.0; // Figma: pt-6
  static const double _paddingBottom = 8.0; // Figma: pb-8
  static const double _paddingHorizontal = 12.0; // Figma: px-12
  static const double _iconTextGap = 2.0; // 图标与文字间距

  final int currentIndex;
  final ValueChanged<int> onTabChanged;

  const TabNavigation({super.key, required this.currentIndex, required this.onTabChanged});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = AppTheme.of(ref);
    final user = ref.watch(currentUserProvider);
    final unreadCount = ref.watch(unreadMessageCountProvider);

    // 判断是否显示"工作台"
    // 显示"学习"的角色：学员（student）、班长（classMonitor）
    // 其他所有角色显示"工作台"
    final showWorkspace = user != null &&
        !user.isStudent &&
        // ignore: deprecated_member_use
        !user.hasRole(UserRole.classMonitor);

    // 获取底部安全区高度（Android 手势导航栏、iPhone Home 指示器等）
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    // 获取 Tab 项并为消息 Tab 添加 Badge
    var tabItems = NavigationConstants.getTabItems(context, showWorkspace: showWorkspace);
    if (unreadCount > 0) {
      // 消息 Tab 是第二个 (index 1)
      tabItems = [
        tabItems[0],
        tabItems[1].copyWithBadge(unreadCount),
        tabItems[2],
        tabItems[3],
      ];
    }

    return Container(
      // 总高度 = Tab 高度 + 底部安全区高度
      height: _tabHeight + bottomPadding,
      decoration: BoxDecoration(
        color: theme.surface,
        border: Border(top: BorderSide(color: theme.border, width: 1)),
        boxShadow: [BoxShadow(color: theme.shadow.withValues(alpha: 0.1), blurRadius: 8, offset: const Offset(0, -2))],
      ),
      // 内容顶部对齐，避免被底部安全区遮挡
      alignment: Alignment.topCenter,
      child: Container(
        height: _tabHeight, // Tab 内容区域使用固定高度
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: List.generate(tabItems.length, (index) {
            final tab = tabItems[index];
            final isSelected = index == currentIndex;

            return GestureDetector(
              onTap: () => onTabChanged(index),
              behavior: HitTestBehavior.opaque,
              child: Container(
                // Figma 设计: paddingTop: 6px, paddingBottom: 8px, paddingX: 12px
                padding: const EdgeInsets.only(
                  top: _paddingTop,
                  bottom: _paddingBottom,
                  left: _paddingHorizontal,
                  right: _paddingHorizontal,
                ),
                decoration: BoxDecoration(
                  color: isSelected ? theme.primary.withValues(alpha: 0.1) : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Figma: 图标容器 24x24px, 实际图标 20x20px 居中
                    SizedBox(
                      width: _iconContainerSize,
                      height: _iconContainerSize,
                      child: Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.center,
                        children: [
                          Icon(
                            isSelected ? tab.selectedIcon : tab.icon,
                            size: _iconSize, // Figma: 20px
                            color: isSelected ? theme.primary : theme.textSecondary,
                          ),
                          // Badge 显示
                          if (tab.badgeCount > 0)
                            Positioned(
                              right: -6,
                              top: -4,
                              child: Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: tab.badgeCount > 9 ? 4 : 5,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFD5D60),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                constraints: const BoxConstraints(minWidth: 16, minHeight: 12),
                                child: Text(
                                  tab.badgeCount > 99 ? '99+' : '${tab.badgeCount}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    SizedBox(height: _iconTextGap),
                    // Figma: 文字 12px, 高度 16px
                    SizedBox(
                      height: 16,
                      child: Text(
                        tab.label,
                        style: TextStyle(
                          fontSize: _fontSize, // Figma: 12px
                          fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                          color: isSelected ? theme.primary : theme.textSecondary,
                          height: 1.33, // 16px / 12px = 1.33
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}
