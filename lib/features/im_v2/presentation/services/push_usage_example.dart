/// 推送服务使用示例
///
/// 展示如何在应用中集成推送服务

// ignore_for_file: unused_element, dead_code

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'push_initializer.dart';

/// 示例：在应用启动时初始化推送服务
///
/// 在 main.dart 的 MyApp 组件中调用
class _AppInitializationExample extends ConsumerStatefulWidget {
  const _AppInitializationExample({required this.child});

  final Widget child;

  @override
  ConsumerState<_AppInitializationExample> createState() =>
      _AppInitializationExampleState();
}

class _AppInitializationExampleState
    extends ConsumerState<_AppInitializationExample> {
  @override
  void initState() {
    super.initState();

    // 方式1：在 initState 中初始化（推荐）
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // 从 AppRouter Provider 获取 GoRouter 实例
      // final router = ref.read(AppRouter.routerProvider);
      // PushInitializer.initialize(ref, router: router);

      // 或者不传 router，稍后在 App 组件中初始化导航处理器
      PushInitializer.initialize(ref);
    });
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}

/// 示例：用户登录后绑定推送
///
/// 在 AuthNotifier 或其他 Notifier 中调用
/// 注意：需要传入 Ref（而非 WidgetRef），通常在 Notifier 内部使用
///
/// ```dart
/// class AuthNotifier extends Notifier<AuthState> {
///   @override
///   AuthState build() => AuthState.initial();
///
///   Future<void> login(String username, String password) async {
///     // 1. 执行登录逻辑
///     final user = await authService.login(username, password);
///
///     // 2. 登录成功后，绑定推送服务
///     await PushInitializer.onUserLogin(ref, user.id);
///
///     // 3. 更新状态
///     state = AuthState.authenticated(user);
///   }
///
///   Future<void> logout() async {
///     // 1. 解绑推送服务
///     await PushInitializer.onUserLogout(ref);
///
///     // 2. 执行登出逻辑
///     await authService.logout();
///
///     // 3. 更新状态
///     state = AuthState.unauthenticated();
///   }
/// }
/// ```
void _notifierUsageExample() {
  // 此函数仅为文档说明，实际代码见上方注释
}

/// 完整的 main.dart 集成示例
///
/// ```dart
/// void main() {
///   runApp(
///     ProviderScope(
///       child: MyApp(),
///     ),
///   );
/// }
///
/// class MyApp extends ConsumerStatefulWidget {
///   @override
///   ConsumerState<MyApp> createState() => _MyAppState();
/// }
///
/// class _MyAppState extends ConsumerState<MyApp> {
///   @override
///   void initState() {
///     super.initState();
///
///     // 初始化推送服务（不阻塞应用启动）
///     WidgetsBinding.instance.addPostFrameCallback((_) {
///       // 方式1：直接初始化推送服务（推荐）
///       PushInitializer.initialize(ref);
///
///       // 方式2：如果需要立即处理推送通知跳转，传入 router
///       // final router = ref.read(AppRouter.routerProvider);
///       // PushInitializer.initialize(ref, router: router);
///     });
///   }
///
///   @override
///   Widget build(BuildContext context) {
///     final router = ref.watch(AppRouter.routerProvider);
///
///     // 初始化推送导航处理器（用于处理通知点击跳转）
///     PushNavigationHandler.initialize(router);
///
///     return MaterialApp.router(
///       title: 'Light',
///       routerConfig: router,
///     );
///   }
/// }
/// ```

/// 性能说明
///
/// 推送服务初始化已做性能优化：
///
/// 1. **非阻塞初始化**
///    - 使用 Future.microtask 异步初始化
///    - 不会阻塞应用启动或 UI 渲染
///
/// 2. **自动 Token 上报**
///    - 监听 Token 变化自动上报
///    - 避免重复上报（通过缓存对比）
///    - 失败自动重试（下次 Token 刷新时）
///
/// 3. **平台适配**
///    - iOS: APNs (原生实现，不依赖 Firebase)
///    - Android 国内: 极光推送
///    - Android 海外: FCM
///    - 自动检测平台和地区，使用对应服务
///
/// 4. **资源管理**
///    - 自动管理 Stream 订阅生命周期
///    - 避免内存泄漏
///    - dispose 时自动清理资源
