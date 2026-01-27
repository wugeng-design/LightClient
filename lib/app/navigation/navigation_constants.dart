import 'package:flutter/material.dart';
import '../../core/core.dart';
import '../../features/home/presentation/pages/home_page.dart';
import '../../features/workspace/presentation/pages/workspace_page.dart';
// IM v2 入口 (2025-11-27 切换)
import '../../features/im_v2/presentation/pages/conversation_list_page.dart';
import '../../features/profile/presentation/pages/profile_page.dart';

/// 导航配置常量 - 集中管理所有导航相关的数据
///
/// 4-Tab 结构:
/// - 首页: 小节列表
/// - 消息: IM入口
/// - 工作台/学习: 角色判断显示不同文案
/// - 我的: 个人中心
class NavigationConstants {
  NavigationConstants._(); // 禁止实例化

  /// 导航页面列表 - 按Tab顺序排列
  ///
  /// 注意: 工作台/学习页面目前使用同一个 WorkspacePage
  /// 后续 Phase 3 会根据角色显示不同内容
  static const List<Widget> pages = [
    HomePage(),
    ConversationListPage(), // IM v2
    WorkspacePage(), // 老师: 工作台, 学生: 学习
    ProfilePage(),
  ];

  /// 获取移动端Tab项配置 - 支持国际化和角色判断
  ///
  /// [showWorkspace] - true 显示"工作台", false 显示"学习"
  /// 显示"学习"的角色：学员（student）、班长（classMonitor）
  /// 其他所有角色显示"工作台"
  static List<TabItemData> getTabItems(BuildContext context, {required bool showWorkspace}) {
    final l10n = AppLocalizations.of(context);
    return [
      TabItemData(
        icon: Icons.home_outlined,
        selectedIcon: Icons.home,
        label: l10n.tabHome,
        svgAsset: 'assets/workspace_icons/nav_home_unselected.svg',
        svgAssetSelected: 'assets/workspace_icons/nav_home_selected.svg',
      ),
      TabItemData(
        icon: Icons.message_outlined,
        selectedIcon: Icons.message,
        label: l10n.tabMessages,
        svgAsset: 'assets/workspace_icons/nav_messages_unselected.svg',
        svgAssetSelected: 'assets/workspace_icons/nav_messages_selected.svg',
      ),
      TabItemData(
        icon: Icons.dashboard_outlined,
        selectedIcon: Icons.dashboard,
        label: showWorkspace ? l10n.tabWorkspace : l10n.tabStudy,
        svgAsset: showWorkspace
            ? 'assets/workspace_icons/nav_workspace_unselected.svg'
            : 'assets/workspace_icons/nav_study_unselected.svg',
        svgAssetSelected: showWorkspace
            ? 'assets/workspace_icons/nav_workspace_selected.svg'
            : 'assets/workspace_icons/nav_study_selected.svg',
      ),
      TabItemData(
        icon: Icons.person_outline,
        selectedIcon: Icons.person,
        label: l10n.tabProfile,
        svgAsset: 'assets/workspace_icons/nav_profile_unselected.svg',
        svgAssetSelected: 'assets/workspace_icons/nav_profile_selected.svg',
      ),
    ];
  }

  /// 获取桌面端导航项配置 - 支持国际化和角色判断
  ///
  /// [showWorkspace] - true 显示"工作台", false 显示"学习"
  /// 显示"学习"的角色：学员（student）、班长（classMonitor）
  /// 其他所有角色显示"工作台"
  static List<NavItemData> getNavItems(BuildContext context, {required bool showWorkspace}) {
    final l10n = AppLocalizations.of(context);
    final workspaceLabel = showWorkspace ? l10n.tabWorkspace : l10n.tabStudy;
    return [
      NavItemData(
        icon: Icons.home_outlined,
        selectedIcon: Icons.home,
        label: l10n.tabHome,
        tooltip: l10n.tabHome,
      ),
      NavItemData(
        icon: Icons.message_outlined,
        selectedIcon: Icons.message,
        label: l10n.tabMessages,
        tooltip: l10n.tabMessages,
      ),
      NavItemData(
        icon: Icons.dashboard_outlined,
        selectedIcon: Icons.dashboard,
        label: workspaceLabel,
        tooltip: workspaceLabel,
      ),
      NavItemData(
        icon: Icons.person_outline,
        selectedIcon: Icons.person,
        label: l10n.tabProfile,
        tooltip: l10n.tabProfile,
      ),
    ];
  }
}

/// Tab项数据模型 - 移动端使用
class TabItemData {
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final int badgeCount; // 0 表示不显示, >0 显示数字, -1 显示红点

  /// SVG 图标路径（可选，优先使用）
  final String? svgAsset;
  final String? svgAssetSelected;

  const TabItemData({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    this.badgeCount = 0,
    this.svgAsset,
    this.svgAssetSelected,
  });

  /// 复制并修改 badgeCount
  TabItemData copyWithBadge(int count) {
    return TabItemData(
      icon: icon,
      selectedIcon: selectedIcon,
      label: label,
      badgeCount: count,
      svgAsset: svgAsset,
      svgAssetSelected: svgAssetSelected,
    );
  }
}

/// 导航项数据模型 - 桌面端使用
class NavItemData {
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final String tooltip;
  final int badgeCount; // 0 表示不显示, >0 显示数字, -1 显示红点

  const NavItemData({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.tooltip,
    this.badgeCount = 0,
  });

  /// 复制并修改 badgeCount
  NavItemData copyWithBadge(int count) {
    return NavItemData(
      icon: icon,
      selectedIcon: selectedIcon,
      label: label,
      tooltip: tooltip,
      badgeCount: count,
    );
  }
}
