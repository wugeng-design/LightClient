import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'mobile_layout.dart';
import 'desktop_layout.dart';
import '../responsive/responsive_helper.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';
import '../../features/im_v2/presentation/services/push_initializer.dart';

/// 当前 Tab 索引 Provider
///
/// 用于在主导航 Tab 切换时通知其他组件，例如：
/// - 关闭已打开的 Slidable
/// - 暂停/恢复某些操作
final currentTabIndexProvider = StateProvider<int>((ref) => 0);

/// 主布局组件 - AriseEdx响应式布局入口
///
/// 🎯 设计规格: docs/RESPONSIVE_DESIGN_SPECIFICATION.md
///
/// 实现极简二分法响应式设计：
/// - Tab模式: MobileLayout (底部导航) - 手机和小屏设备
/// - 侧边栏模式: DesktopLayout (侧边导航) - 平板PC和折叠屏展开
///
/// 自动处理折叠屏、屏幕宽度判断，无需额外中间层
/// 断点配置: 600px (移动端), 840px (平板端)
class MainLayout extends ConsumerStatefulWidget {
  const MainLayout({super.key});

  @override
  ConsumerState<MainLayout> createState() => _MainLayoutState();
}

class _MainLayoutState extends ConsumerState<MainLayout> with WidgetsBindingObserver {
  // 默认显示首页
  int _currentIndex = 0;

  // 上一次认证状态，用于检测登录事件
  AuthStatus? _previousAuthStatus;

  // 已处理的推送导航 tab extra（防止重复处理）
  Object? _lastHandledTabExtra;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 从路由 extra 中获取 tab 索引（用于推送跳转）
    _checkPushNavigationTab();
  }

  /// 检查推送导航的 Tab 跳转
  void _checkPushNavigationTab() {
    try {
      final extra = GoRouterState.of(context).extra;
      if (extra is Map<String, dynamic> && extra.containsKey('tab')) {
        // 检查是否已经处理过这个 extra（防止重复切换 tab）
        if (identical(extra, _lastHandledTabExtra)) {
          return;
        }

        final targetTab = extra['tab'] as int?;
        if (targetTab != null && targetTab >= 0 && targetTab <= 3) {
          // 标记为已处理
          _lastHandledTabExtra = extra;

          if (targetTab != _currentIndex) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                setState(() {
                  _currentIndex = targetTab;
                });
              }
            });
          }
        }
      }
    } catch (_) {
      // GoRouterState 可能不可用，忽略
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    // 只在布局模式真正改变时才重建 UI
    // 避免因系统 UI 变化（键盘、导航栏等）导致不必要的重建
    if (mounted) {
      final layoutChanged = ResponsiveHelper.checkLayoutModeChanged(context);
      if (layoutChanged) {
        setState(() {});
      }
    }
  }

  void _onTabChanged(int index) {
    setState(() {
      _currentIndex = index;
    });
    // 更新 Provider，通知其他组件 tab 已切换
    ref.read(currentTabIndexProvider.notifier).state = index;
  }

  @override
  Widget build(BuildContext context) {
    // IM 连接由 AuthNotifier 直接管理（主从模式）
    // 不需要在这里激活 imAutoLoginProvider

    // 监听认证状态，检测「重新登录」事件
    final authStatus = ref.watch(authStateProvider.select((s) => s.status));

    // 🔥 Loading 状态时显示加载界面，防止业务组件提前加载
    // 这避免了 ProfilePage.initState() 等在初始化完成前触发 API 请求
    if (authStatus == AuthStatus.loading) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    // 检测需要重置到首页的情况：
    // 1. 认证状态从 unauthenticated 变为 authenticated（正常重新登录）
    // 2. Widget 刚创建（_previousAuthStatus == null）但当前已认证且不在首页
    //    （GoRouter 导航回来时状态可能被保留）
    final isJustAuthenticated = authStatus == AuthStatus.authenticated &&
        (_previousAuthStatus == AuthStatus.unauthenticated ||
            _previousAuthStatus == null);

    if (isJustAuthenticated) {
      // 使用 addPostFrameCallback 避免在 build 中调用 setState
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          // 重置到首页
          if (_currentIndex != 0) {
            setState(() {
              _currentIndex = 0;
            });
          }
          // 检查通知权限（带 context 显示弹窗）
          // 仅在 App 启动时恢复登录态的场景触发
          // 登录页登录的场景在 login_page.dart 中处理
          PushInitializer.requestNotificationPermission(context);
        }
      });
    }
    _previousAuthStatus = authStatus;

    // 极简二分法：直接根据ResponsiveHelper判断使用哪种布局
    final layoutMode = ResponsiveHelper.getLayoutMode(context);

    return switch (layoutMode) {
      LayoutMode.tabMode => MobileLayout(
        currentIndex: _currentIndex,
        onTabChanged: _onTabChanged,
      ),
      LayoutMode.sidebarMode => DesktopLayout(
        currentIndex: _currentIndex,
        onTabChanged: _onTabChanged,
      ),
    };
  }
}
