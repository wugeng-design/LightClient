import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/core.dart';
import '../navigation/navigation_constants.dart';
import '../navigation/sidebar_navigation.dart';

/// 桌面端布局 - 固定侧边栏，支持展开/收起
///
/// 适用于平板PC和折叠屏展开状态，使用固定侧边栏导航
/// 支持侧边栏展开/收起切换，提供更好的桌面体验
class DesktopLayout extends ConsumerStatefulWidget {
  final int currentIndex;
  final ValueChanged<int> onTabChanged;

  const DesktopLayout({
    super.key,
    required this.currentIndex,
    required this.onTabChanged,
  });

  @override
  ConsumerState<DesktopLayout> createState() => _DesktopLayoutState();
}

class _DesktopLayoutState extends ConsumerState<DesktopLayout> {
  bool _isSidebarExpanded = true; // 默认展开状态
  static const double _collapsedWidth = 60.0; // 收起时的宽度
  static const double _expandedWidth = 250.0; // 展开时的宽度

  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.of(ref);

    return Scaffold(
      body: Row(
        children: [
          // 固定侧边栏
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            width: _isSidebarExpanded ? _expandedWidth : _collapsedWidth,
            child: SidebarNavigation(
              currentIndex: widget.currentIndex,
              onItemChanged: widget.onTabChanged,
              isExpanded: _isSidebarExpanded,
              onExpandedChanged: (expanded) {
                setState(() {
                  _isSidebarExpanded = expanded;
                });
              },
            ),
          ),

          // 主内容区域
          Expanded(child: _buildMainContent(context, theme)),
        ],
      ),
    );
  }

  /// 构建主内容区域
  Widget _buildMainContent(BuildContext context, AppThemeExtension theme) {
    return Container(
      color: theme.background,
      child: IndexedStack(
        index: widget.currentIndex,
        children: NavigationConstants.pages,
      ),
    );
  }
}
