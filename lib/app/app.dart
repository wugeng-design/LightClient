import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/config/app_constants.dart';
import '../core/core.dart';
import '../core/services/app_lifecycle_service.dart';
import '../features/auth/presentation/pages/login_page.dart';
import '../features/auth/presentation/pages/reset_password_page.dart';
import '../features/auth/presentation/providers/auth_provider.dart';
import '../features/im_v2/presentation/providers/push/push_providers.dart';
import '../features/im_v2/presentation/services/push_initializer.dart';
import '../features/im_v2/presentation/services/push_navigation_handler.dart';
import '../shared/providers/agreement_provider.dart';
import '../shared/widgets/common/agreement_dialog.dart';
import '../shared/widgets/debug/debug_floating_button.dart';
import '../shared/widgets/debug/shake_debug_wrapper.dart';
import '../shared/debug/debug_tools_setup.dart';
import 'router/app_router.dart';
import 'splash_screen.dart';

/// 🚀 应用主组件(Riverpod + 主题系统)
///
/// 设计理念：
/// - 使用Riverpod进行状态管理
/// - 集成新的主题系统
/// - 支持自动刷新和精确重建
/// - 现代化的应用架构
/// - 集成 Debug 工具 (摇一摇 + 浮动按钮)
/// - 首次启动协议弹窗
///
/// 架构层次：
/// - ProviderScope (Riverpod状态管理容器)
///   └── AriseEdxApp (应用主组件)
///       └── MaterialApp.router (Flutter应用容器)
///           └── 各种页面和组件 (使用新主题系统)
class AriseEdxApp extends ConsumerStatefulWidget {
  const AriseEdxApp({super.key});

  @override
  ConsumerState<AriseEdxApp> createState() => _AriseEdxAppState();
}

class _AriseEdxAppState extends ConsumerState<AriseEdxApp> {
  bool _agreementChecked = false;
  bool _agreementAccepted = false;
  bool _pushInitialized = false;

  @override
  void initState() {
    super.initState();

    // 🔥 早期初始化全局生命周期服务
    // 确保在应用启动时立即开始监听生命周期和网络状态
    // 这样其他业务模块可以在任何时候订阅事件
    ref.read(appLifecycleServiceProvider);

    _checkAgreement();
    _initializePushService();
  }

  /// 初始化推送服务（不阻塞应用启动）
  void _initializePushService() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_pushInitialized) {
        PushInitializer.initialize(ref);
        _pushInitialized = true;
      }
    });
  }

  Future<void> _checkAgreement() async {
    final accepted = await ref.read(agreementAcceptedProvider.future);
    if (mounted) {
      setState(() {
        _agreementChecked = true;
        _agreementAccepted = accepted;
      });
    }
  }

  void _onAgreementAccepted() {
    setState(() {
      _agreementAccepted = true;
    });
    refreshAgreementStatus(ref);
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final currentLocale = ref.watch(localeProvider); // 监听语言状态变化

    // 🔐 监听认证状态，决定显示哪个页面
    final authState = ref.watch(authStateProvider);

    // 🔍 启动错误监控和恢复服务
    // ref.watch(globalErrorMonitoringProvider); // 暂时注释，等待实现

    Logger.debug('应用状态: ${authState.status}');

    // 🔒 Loading 状态时，使用简单的 MaterialApp 直接显示 SplashScreen
    // 避免在 auth 状态确定前创建 GoRouter，防止路由闪烁
    if (authState.status == AuthStatus.loading) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppThemeData.light,
        darkTheme: AppThemeData.dark,
        themeMode: themeMode,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: currentLocale,
        home: const SplashScreen(),
      );
    }

    // 获取当前路由配置（仅在 authenticated/unauthenticated 状态时）
    final routerConfig = _getRouterConfig(ref, authState);

    // 初始化推送导航处理器（当路由配置可用时）
    if (authState.status == AuthStatus.authenticated) {
      PushNavigationHandler.initialize(
        routerConfig,
        navigatorKey: AppRouter.navigatorKey,
        // 传递标记已读的回调
        markAsReadCallback: (notificationId) async {
          final api = ref.read(notificationApiProvider);
          return api.markAsRead(notificationId);
        },
      );
    }

    // 🏠 MaterialApp.router - Flutter应用的主容器
    //
    // 快速启动优化：
    // - 根据认证状态显示不同页面
    // - 启动画面立即显示
    // - 认证状态快速检查
    //
    // 🔥 Debug 工具集成：
    // - 摇一摇打开日志 (IPA/Release) - ShakeDebugWrapper
    // - 浮动按钮 (Debug) - DebugFloatingButton
    return ShakeDebugWrapper(
      child: MaterialApp.router(
        // 全局 ScaffoldMessenger Key
        // 用于在任何地方显示 SnackBar/Toast，不依赖局部 context
        // 特别适用于第三方库（image_picker、file_picker）回调后显示提示
        scaffoldMessengerKey: AppRouter.scaffoldMessengerKey,
        title: AppBrand.name, // 应用名称，用于任务管理器显示
        debugShowCheckedModeBanner: false, // 隐藏调试横幅，生产环境更美观
        theme: AppThemeData.light, // 亮色主题配置
        darkTheme: AppThemeData.dark, // 暗色主题配置
        themeMode: themeMode, // 当前主题模式（由我们的主题系统控制）
        // 国际化配置 - 支持热切换
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: currentLocale, // 使用Provider管理的语言状态
        // 根据认证状态决定路由配置
        routerConfig: routerConfig,
        // Debug 工具叠加层 + 浮动按钮 + 协议弹窗
        builder: (context, child) {
          // 🔧 先用 Debug 工具包装 (StateInspector + DebugOverlay)
          final wrappedChild = DebugToolsSetup.wrapWithOverlay(context, child);

          // 使用 Stack 叠加 Debug 按钮，不阻挡其他区域点击
          return Stack(
            children: [
              // 使用 Positioned.fill 确保 child 占满整个区域
              Positioned.fill(child: wrappedChild),
              // Debug 按钮只占右下角小区域（40x40），不阻挡其他区域
              const DebugFloatingButton(),
              // 📋 首次启动协议弹窗
              if (_agreementChecked && !_agreementAccepted)
                Positioned.fill(
                  child: Material(
                    color: Colors.black54,
                    child: Center(
                      child: AgreementDialog(
                        onAgreed: _onAgreementAccepted,
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  /// 根据认证状态获取路由配置
  ///
  /// 注意：此方法仅在 authenticated/unauthenticated 状态时调用
  /// loading 状态在 build() 中已提前处理，直接显示 SplashScreen
  GoRouter _getRouterConfig(WidgetRef ref, AuthState authState) {
    // 当切换到未认证状态时，失效主路由 Provider
    // 确保下次登录时从首页开始（而不是保留登出前的页面）
    if (authState.status == AuthStatus.unauthenticated) {
      ref.invalidate(AppRouter.routerProvider);
    }

    return switch (authState.status) {
      AuthStatus.loading => throw StateError('Loading state should be handled before calling _getRouterConfig'),
      AuthStatus.authenticated => ref.watch(AppRouter.routerProvider),
      AuthStatus.unauthenticated => _createLoginRouter(),
    };
  }

  /// 创建登录路由（未认证状态）
  ///
  /// 直接显示登录页，不依赖 redirect 机制
  GoRouter _createLoginRouter() {
    return GoRouter(
      navigatorKey: AppRouter.navigatorKey,
      initialLocation: '/login',
      routes: [
        GoRoute(
          path: '/login',
          builder: (context, state) => const LoginPage(),
        ),
        // 允许访问重置密码页
        GoRoute(
          path: '/reset-password',
          builder: (context, state) => const ResetPasswordPage(),
        ),
        // 🔥 防止竞态条件：登录成功后可能短暂访问 '/'，重定向到 /login
        GoRoute(
          path: '/',
          redirect: (context, state) => '/login',
        ),
      ],
    );
  }
}
