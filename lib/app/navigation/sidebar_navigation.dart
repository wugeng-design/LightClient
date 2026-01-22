import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/config/app_constants.dart';
import '../../core/core.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';
import 'navigation_constants.dart';

/// 侧边栏导航组件 - 桌面端专用
///
/// 功能职责：
/// - 提供桌面端侧边栏导航
/// - 支持展开/收起状态
/// - 根据容器宽度自适应
/// - 集成用户信息和设置
class SidebarNavigation extends ConsumerWidget {
  // 侧边栏配置常量
  static const double _minWidth = 200.0; // 侧边栏最小宽度
  final int currentIndex;
  final ValueChanged<int> onItemChanged;
  final bool isExpanded;
  final ValueChanged<bool> onExpandedChanged;

  const SidebarNavigation({
    super.key,
    required this.currentIndex,
    required this.onItemChanged,
    required this.isExpanded,
    required this.onExpandedChanged,
  });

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

    // 获取用户信息
    final authState = ref.watch(authProvider);
    final username = authState.user?.nickname ?? '用户';
    final avatarUrl = authState.user?.avatar;

    // 获取应用版本
    final versionAsync = ref.watch(appVersionProvider);
    final version = versionAsync.valueOrNull ?? 'v1.0.0';

    // 获取导航项并为消息项添加 Badge
    var navItems = NavigationConstants.getNavItems(context, showWorkspace: showWorkspace);
    if (unreadCount > 0) {
      // 消息项是第二个 (index 1)
      navItems = [
        navItems[0],
        navItems[1].copyWithBadge(unreadCount),
        navItems[2],
        navItems[3],
      ];
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final sidebarWidth = constraints.maxWidth;
        final isNarrow = sidebarWidth < _minWidth;

        return Container(
          width: sidebarWidth,
          decoration: BoxDecoration(
            color: theme.surface,
            border: Border(right: BorderSide(color: theme.border, width: 1)),
            boxShadow: [
              BoxShadow(
                color: theme.shadow.withValues(alpha: 0.1),
                blurRadius: 8,
                offset: const Offset(2, 0),
              ),
            ],
          ),
          child: Column(
            children: [
              _buildSidebarHeader(context, theme, isNarrow),
              Expanded(child: _buildNavigationList(theme, navItems, isNarrow)),
              _buildSidebarFooter(context, theme, isNarrow, username, avatarUrl, version),
            ],
          ),
        );
      },
    );
  }

  /// 构建侧边栏头部
  Widget _buildSidebarHeader(
    BuildContext context,
    AppThemeExtension theme,
    bool isNarrow,
  ) {
    return Container(
      height: 60,
      padding: EdgeInsets.symmetric(horizontal: isNarrow ? 8 : 12, vertical: 8),
      child: isNarrow
          ? Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: theme.primary,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(Icons.school, color: Colors.white, size: 16),
                  ),
                ),
                IconButton(
                  onPressed: () => onExpandedChanged(!isExpanded),
                  icon: Icon(
                    Icons.chevron_right,
                    color: theme.textPrimary,
                    size: 16,
                  ),
                  style: IconButton.styleFrom(
                    minimumSize: const Size(24, 24),
                    padding: EdgeInsets.zero,
                    backgroundColor: theme.primary.withValues(alpha: 0.1),
                  ),
                ),
              ],
            )
          : Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: theme.primary,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(Icons.school, color: Colors.white, size: 18),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        AppBrand.name,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: theme.textPrimary,
                        ),
                      ),
                      Text(
                        AppBrand.tagline,
                        style: TextStyle(
                          fontSize: 12,
                          color: theme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => onExpandedChanged(!isExpanded),
                  icon: Icon(
                    Icons.chevron_left,
                    color: theme.textPrimary,
                    size: 18,
                  ),
                ),
              ],
            ),
    );
  }

  /// 构建导航列表
  Widget _buildNavigationList(
    AppThemeExtension theme,
    List<NavItemData> navItems,
    bool isNarrow,
  ) {
    return ListView.builder(
      padding: EdgeInsets.symmetric(vertical: 8),
      itemCount: navItems.length,
      itemBuilder: (context, index) {
        final item = navItems[index];
        final isSelected = index == currentIndex;

        return _buildNavigationItem(
          context,
          theme,
          item,
          isSelected,
          isNarrow,
          () => onItemChanged(index),
        );
      },
    );
  }

  /// 构建导航项
  Widget _buildNavigationItem(
    BuildContext context,
    AppThemeExtension theme,
    NavItemData item,
    bool isSelected,
    bool isNarrow,
    VoidCallback onTap,
  ) {
    return Container(
      margin: EdgeInsets.symmetric(horizontal: isNarrow ? 4 : 8, vertical: 2),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            height: isNarrow ? 40 : 48,
            padding: EdgeInsets.symmetric(
              horizontal: isNarrow ? 8 : 12,
              vertical: isNarrow ? 4 : 8,
            ),
            decoration: BoxDecoration(
              color: isSelected
                  ? theme.primary.withValues(alpha: 0.1)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: isNarrow
                ? Center(
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Icon(
                          isSelected ? item.selectedIcon : item.icon,
                          color: isSelected ? theme.primary : theme.textSecondary,
                          size: 16,
                        ),
                        if (item.badgeCount > 0)
                          Positioned(
                            right: -4,
                            top: -4,
                            child: Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: Color(0xFFFD5D60),
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                      ],
                    ),
                  )
                : Row(
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Icon(
                            isSelected ? item.selectedIcon : item.icon,
                            color: isSelected ? theme.primary : theme.textSecondary,
                            size: 18,
                          ),
                          if (item.badgeCount > 0)
                            Positioned(
                              right: -6,
                              top: -4,
                              child: Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: item.badgeCount > 9 ? 3 : 4,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: Color(0xFFFD5D60),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                constraints: BoxConstraints(minWidth: 14, minHeight: 10),
                                child: Text(
                                  item.badgeCount > 99 ? '99+' : '${item.badgeCount}',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 8,
                                    fontWeight: FontWeight.bold,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          item.label,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: isSelected
                                ? FontWeight.w600
                                : FontWeight.normal,
                            color: isSelected
                                ? theme.primary
                                : theme.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  /// 构建侧边栏底部
  ///
  /// [username] 用户昵称，从 AuthState 获取
  /// [avatarUrl] 用户头像 URL
  /// [version] 应用版本号，从 package_info_plus 获取
  Widget _buildSidebarFooter(
    BuildContext context,
    AppThemeExtension theme,
    bool isNarrow,
    String username,
    String? avatarUrl,
    String version,
  ) {
    // 点击跳转到个人中心（导航项 index 3）
    void goToProfile() => onItemChanged(3);

    return Container(
      padding: EdgeInsets.all(isNarrow ? 8 : 12),
      child: isNarrow
          ? InkWell(
              onTap: goToProfile,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: AvatarWidget(
                  imageUrl: avatarUrl,
                  name: username,
                  size: 28,
                ),
              ),
            )
          : InkWell(
              onTap: goToProfile,
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: theme.background,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    AvatarWidget(
                      imageUrl: avatarUrl,
                      name: username,
                      size: 32,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            username,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: theme.textPrimary,
                            ),
                          ),
                          Text(
                            version,
                            style: TextStyle(
                              fontSize: 10,
                              color: theme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.chevron_right,
                      color: theme.textTertiary,
                      size: 16,
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
