import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/cache/user_cache_manager.dart';
import '../../../../core/logging/logger.dart';
import '../../../../core/storage/secure_storage_service.dart';
import '../../../../shared/domain/entities/auth_result.dart';
import '../../../../shared/di/shared_dependency_injection.dart';
import '../../../../shared/providers/shared_providers.dart' show globalAuthInterceptorProvider;
import '../../../im_v2/presentation/services/push_initializer.dart';
import '../../data/repositories/auth_repository_impl.dart';
import '../../di/auth_dependency_injection.dart';
import '../../../im_v2/presentation/providers/user/im_session_provider.dart';
import 'auth_state.dart';

export 'auth_state.dart';

/// Auth state notifier
class AuthNotifier extends StateNotifier<AuthState> with WidgetsBindingObserver {
  AuthNotifier(this._ref) : super(const AuthState(status: AuthStatus.loading)) {
    _initializeAuth();
    _setupAppLifecycleListener();
  }

  final Ref _ref;
  bool _isAppInBackground = false;

  /// 🔥 同步当前 token 到拦截器（避免循环依赖）
  ///
  /// 拦截器需要知道当前 token 来判断旧请求，但不能直接读取 authProvider
  /// 所以由 AuthNotifier 在 token 变化时主动同步
  void _syncTokenToInterceptor() {
    _ref.read(globalAuthInterceptorProvider).updateCurrentToken(state.accessToken);
  }

  void _setupAppLifecycleListener() {
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    switch (state) {
      case AppLifecycleState.resumed:
        _handleAppResumed();
        break;
      case AppLifecycleState.paused:
        _handleAppPaused();
        break;
      case AppLifecycleState.detached:
        _handleAppDetached();
        break;
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
        break;
    }
  }

  void _handleAppResumed() {
    if (_isAppInBackground) {
      Logger.info('AuthNotifier: App resumed from background');
      _isAppInBackground = false;
      _checkTokenOnAppResume();
    }
  }

  void _handleAppPaused() {
    Logger.info('AuthNotifier: App paused');
    _isAppInBackground = true;
  }

  void _handleAppDetached() {
    Logger.info('AuthNotifier: App detached');
    _cleanup();
  }

  Future<void> _checkTokenOnAppResume() async {
    if (!state.isAuthenticated || state.accessToken == null) {
      return;
    }

    Logger.info('AuthNotifier: Checking token status on app resume');

    if (state.isTokenExpired) {
      Logger.info('AuthNotifier: Token expired, attempting refresh');
      await _refreshToken();
    } else {
      Logger.info('AuthNotifier: Token is valid');
    }
  }

  Future<void> _initializeAuth() async {
    try {
      Logger.info('AuthNotifier: Initializing auth...');
      final authUseCases = _ref.watch(authUseCasesProvider);
      final session = await authUseCases.initializeAuthUseCase.execute();

      if (session != null) {
        state = AuthState(
          status: AuthStatus.authenticated,
          accessToken: session.accessToken,
          refreshToken: session.refreshToken,
          expiresAt: session.expiresAt,
          user: session.user,
        );
        _syncTokenToInterceptor();
        Logger.info('AuthNotifier: Auth initialized successfully');

        // Auth 已登录，初始化 IM 会话并命令 IM 连接
        final bareJid = session.user.bareJid;
        // Phase R27: Auth 不再主动命令 IM 连接
        // ImModuleManager 会监听 Auth 状态并自动初始化/连接
        // 依赖方向：IM → Auth（正确），而非 Auth → IM（倒置）
        // 🔧 日志：显示用户角色信息（原始值 + 映射后的中文名称）
        final rawRoles = session.user.roles.map((r) => r.value).join(', ');
        final mappedRoles = session.user.roles.map((r) => '${r.value} → ${r.displayName}').join(', ');
        Logger.info('AuthNotifier: 服务器返回角色: [$rawRoles]');
        Logger.info('AuthNotifier: 角色映射: [$mappedRoles]');

        if (bareJid != null && bareJid.isNotEmpty) {
          Logger.info('AuthNotifier: 登录成功，bareJid=$bareJid (IM 将自动连接)');
        } else {
          Logger.error('AuthNotifier: Cannot connect IM - bareJid not provided by backend');
        }

        // 绑定推送服务（上报设备 Token）
        PushInitializer.onUserLogin(_ref, session.user.id.toString());
      } else {
        state = const AuthState(status: AuthStatus.unauthenticated);
        Logger.info('AuthNotifier: No valid session, login required');
      }
    } catch (e) {
      Logger.error('AuthNotifier: Auth initialization failed', error: e);
      state = AuthState(status: AuthStatus.unauthenticated, error: e.toString());
    }
  }

  // Phase R27: Auth 不再主动命令 IM 连接
  // ImModuleManager 会监听 Auth 状态并自动初始化/连接
  // 详见：lib/features/im_v2/presentation/providers/im_module_provider.dart

  Future<void> _refreshToken() async {
    final refreshToken = state.refreshToken;
    if (refreshToken == null) return;

    try {
      final authUseCases = _ref.watch(authUseCasesProvider);
      final newSession = await authUseCases.refreshTokenUseCase.execute(refreshToken);

      state = state.copyWith(
        accessToken: newSession.accessToken,
        refreshToken: newSession.refreshToken,
        expiresAt: newSession.expiresAt,
        user: newSession.user,
      );
      _syncTokenToInterceptor();

      Logger.info('AuthNotifier: Token refresh successful');
    } catch (e) {
      Logger.error('AuthNotifier: Proactive token refresh failed', error: e);
    }
  }

  Future<void> _handle401RefreshToken() async {
    final refreshToken = state.refreshToken;
    if (refreshToken == null) {
      Logger.warning('AuthNotifier: No refresh token, setting unauthenticated');
      state = const AuthState(status: AuthStatus.unauthenticated);
      _syncTokenToInterceptor();
      return;
    }

    try {
      final authUseCases = _ref.watch(authUseCasesProvider);
      final newSession = await authUseCases.refreshTokenUseCase.execute(refreshToken);

      state = state.copyWith(
        accessToken: newSession.accessToken,
        refreshToken: newSession.refreshToken,
        expiresAt: newSession.expiresAt,
        user: newSession.user,
      );
      _syncTokenToInterceptor();

      Logger.info('AuthNotifier: 401 token refresh successful');
    } catch (e) {
      Logger.error('AuthNotifier: 401 token refresh failed, setting unauthenticated', error: e);
      state = const AuthState(status: AuthStatus.unauthenticated);
      _syncTokenToInterceptor();
    }
  }

  Future<void> refreshToken() async {
    await _refreshToken();
  }

  Future<void> handle401RefreshToken() async {
    await _handle401RefreshToken();
  }

  /// Login with email and password
  ///
  /// 异常驱动模式：成功时更新 state，失败时抛出异常
  /// 调用者需要 try-catch 处理错误并显示给用户
  ///
  /// 注意：不设置 AuthStatus.loading，因为会触发闪屏页
  /// 登录页应该自己管理加载状态（按钮 loading indicator）
  ///
  /// 如果 isFirstLogin 为 true，调用者应该跳转到修改密码页面
  Future<void> login(String email, String password) async {
    // 🔥 登录前清除旧 session 的待处理请求
    // 解决竞态条件：旧请求的 600004 错误不应该触发登出
    _ref.read(globalAuthInterceptorProvider).clearPendingRequests();
    Logger.info('AuthNotifier: Starting login, cleared pending requests');

    final authUseCases = _ref.watch(authUseCasesProvider);

    // 不 catch，让异常传播给调用者处理
    final session = await authUseCases.loginUseCase.execute(email, password);

    state = AuthState(
      status: AuthStatus.authenticated,
      accessToken: session.accessToken,
      refreshToken: session.refreshToken,
      expiresAt: session.expiresAt,
      user: session.user,
      isFirstLogin: session.isFirstLogin,
    );
    _syncTokenToInterceptor();

    Logger.info('AuthNotifier: Login successful, isFirstLogin: ${session.isFirstLogin}');

    // 🔧 日志：显示用户角色信息（原始值 + 映射后的中文名称）
    final rawRoles = session.user.roles.map((r) => r.value).join(', ');
    final mappedRoles = session.user.roles.map((r) => '${r.value} → ${r.displayName}').join(', ');
    Logger.info('AuthNotifier: 服务器返回角色: [$rawRoles]');
    Logger.info('AuthNotifier: 角色映射: [$mappedRoles]');

    // Phase R27: Auth 不再主动命令 IM 连接
    // ImModuleManager 会监听 Auth 状态并自动初始化/连接
    final bareJid = session.user.bareJid;
    if (bareJid != null && bareJid.isNotEmpty) {
      Logger.info('AuthNotifier: 登录成功，bareJid=$bareJid (IM 将自动连接)');
    } else {
      Logger.error('AuthNotifier: Cannot connect IM - bareJid not provided by backend');
    }

    // 绑定推送服务（上报设备 Token）
    PushInitializer.onUserLogin(_ref, session.user.id.toString());
  }

  /// Logout
  ///
  /// Phase R27: Auth 只负责认证状态管理，IM 自己监听并响应
  ///
  /// 流程：
  /// 1. 清理 IM 会话状态（告知 IM 用户已登出）
  /// 2. 清理用户业务缓存
  /// 3. 设置 auth state 为 unauthenticated（ImModuleManager 会监听并自动 shutdown）
  /// 4. API logout（fire-and-forget）
  Future<void> logout() async {
    Logger.info('AuthNotifier: Starting logout...');

    // 1. 🧹 清理 IM 会话状态
    //    ImModuleManager 会监听 Auth 状态变化并自动 shutdown
    Logger.info('AuthNotifier: Step 1 - Cleanup IM session');
    _ref.read(imSessionProvider.notifier).cleanup();

    // 2. 🔔 解除推送服务绑定
    Logger.info('AuthNotifier: Step 2 - Unbind push service');
    await PushInitializer.onUserLogout(_ref);

    // 3. 🧹 清理用户业务缓存（班级、作业草稿等）
    Logger.info('AuthNotifier: Step 3 - Cleanup user business cache');
    try {
      await _ref.read(userCacheManagerProvider).clearAllUserCache();
      Logger.info('AuthNotifier: User cache cleared successfully');
    } catch (e) {
      Logger.warning('AuthNotifier: Failed to clear user cache', error: e);
      // 继续执行，不阻塞 logout
    }

    // 3. 🚪 设置状态为 unauthenticated，触发 UI 导航
    //    ImModuleManager 监听到此状态变化会自动 shutdown
    Logger.info('AuthNotifier: Step 3 - Set auth state to unauthenticated (IM 将自动断开)');
    state = const AuthState(status: AuthStatus.unauthenticated);
    _syncTokenToInterceptor();

    // 4. 📡 API logout（fire-and-forget，不阻塞）
    _callLogoutApi();
  }

  /// 调用服务端 logout API（fire-and-forget）
  Future<void> _callLogoutApi() async {
    try {
      final authUseCases = _ref.read(authUseCasesProvider);
      await authUseCases.logoutUseCase.execute().timeout(
        const Duration(seconds: 3),
        onTimeout: () {
          Logger.warning('AuthNotifier: Logout API timeout, skipping');
        },
      );
      Logger.info('AuthNotifier: Logout API completed');
    } catch (e) {
      Logger.warning('AuthNotifier: Logout API failed', error: e);
    }
  }

  /// 跳过修改密码（调试用）
  ///
  /// 将 isFirstLogin 设为 false，允许用户跳过强制修改密码流程
  /// 仅用于调试目的，生产环境应移除此功能
  void skipPasswordChange() {
    if (!state.isAuthenticated) {
      Logger.warning('AuthNotifier: Cannot skip password change, not authenticated');
      return;
    }
    state = state.copyWith(isFirstLogin: false);
    Logger.info('AuthNotifier: Password change skipped (debug)');
  }

  /// Change password
  ///
  /// 使用 isOperationLoading 而非 AuthStatus.loading
  /// 避免触发全局路由切换到闪屏页
  Future<void> changePassword(String oldPassword, String newPassword) async {
    if (!state.isAuthenticated) {
      state = state.copyWith(error: 'Not logged in');
      return;
    }

    try {
      state = state.copyWith(isOperationLoading: true, error: null);

      final authUseCases = _ref.watch(authUseCasesProvider);
      await authUseCases.changePasswordUseCase.execute(oldPassword, newPassword);

      state = state.copyWith(isOperationLoading: false);
      Logger.info('AuthNotifier: Password change successful');
    } catch (e) {
      Logger.error('AuthNotifier: Password change failed', error: e);
      state = state.copyWith(isOperationLoading: false, error: e.toString());
      rethrow;
    }
  }

  /// Delete account
  ///
  /// 永久删除用户账号及所有关联数据
  /// 此操作不可撤销，完成后将清除所有本地数据并退出登录
  Future<void> deleteAccount() async {
    if (!state.isAuthenticated) {
      state = state.copyWith(error: 'Not logged in');
      return;
    }

    Logger.info('AuthNotifier: Starting account deletion...');

    try {
      state = state.copyWith(isOperationLoading: true, error: null);

      // 1. 🧹 清理 IM 会话状态
      //    ImModuleManager 会监听 Auth 状态变化并自动 shutdown
      Logger.info('AuthNotifier: Step 1 - Cleanup IM session');
      _ref.read(imSessionProvider.notifier).cleanup();

      // 2. 🧹 清理用户业务缓存
      Logger.info('AuthNotifier: Step 2 - Cleanup user business cache');
      try {
        await _ref.read(userCacheManagerProvider).clearAllUserCache();
        Logger.info('AuthNotifier: User cache cleared successfully');
      } catch (e) {
        Logger.warning('AuthNotifier: Failed to clear user cache', error: e);
      }

      // 3. 🗑️ 调用删除账号 API
      Logger.info('AuthNotifier: Step 3 - Calling delete account API');
      final authUseCases = _ref.read(authUseCasesProvider);
      await authUseCases.deleteAccountUseCase.execute();

      // 4. 🚪 设置状态为 unauthenticated（ImModuleManager 会监听并自动 shutdown）
      Logger.info('AuthNotifier: Step 4 - Set auth state to unauthenticated (IM 将自动断开)');
      state = const AuthState(status: AuthStatus.unauthenticated);

      Logger.info('AuthNotifier: Account deletion completed successfully');
    } catch (e) {
      Logger.error('AuthNotifier: Account deletion failed', error: e);
      state = state.copyWith(isOperationLoading: false, error: e.toString());
      rethrow;
    }
  }

  Future<String?> getCurrentToken() async {
    if (state.isAuthenticated && state.accessToken != null) {
      return state.accessToken;
    }
    return null;
  }

  /// Send verification code to email
  Future<VerificationCodeResult> sendVerificationCode(String email) async {
    try {
      Logger.info('AuthNotifier: Sending verification code');
      final authUseCases = _ref.watch(authUseCasesProvider);
      final result = await authUseCases.sendVerificationCodeUseCase.execute(email);
      Logger.info('AuthNotifier: Verification code sent successfully');
      return result;
    } catch (e) {
      Logger.error('AuthNotifier: Send verification code failed', error: e);
      rethrow;
    }
  }

  /// Reset password
  Future<void> resetPassword(String email, String verificationCode, String newPassword) async {
    try {
      Logger.info('AuthNotifier: Resetting password');
      final authUseCases = _ref.watch(authUseCasesProvider);
      await authUseCases.resetPasswordUseCase.execute(email, verificationCode, newPassword);
      Logger.info('AuthNotifier: Password reset successful');
    } catch (e) {
      Logger.error('AuthNotifier: Password reset failed', error: e);
      rethrow;
    }
  }

  /// Refresh current user info from server
  ///
  /// 从 /api/users/me 拉取最新用户显示信息（nickname, avatar, gender 等）
  /// 不涉及 token 更新
  ///
  /// 注意：使用 mergeWith 合并数据，避免 /me 接口缺少的字段（如 avatar）
  /// 覆盖 login 接口已有的数据
  Future<void> refreshUserInfo() async {
    if (!state.isAuthenticated) {
      Logger.warning('AuthNotifier: Cannot refresh user info, not authenticated');
      return;
    }

    try {
      Logger.info('AuthNotifier: Refreshing user info...');
      final userRepository = _ref.read(userRepositoryProvider);
      final newUser = await userRepository.fetchCurrentUser();

      // 合并数据：新数据非空才覆盖，保留 login 时的完整信息
      final currentUser = state.user;
      final mergedUser = currentUser != null
          ? currentUser.mergeWith(newUser)
          : newUser;

      state = state.copyWith(user: mergedUser);
      Logger.info('AuthNotifier: User info refreshed successfully (merged)');
    } catch (e) {
      Logger.error('AuthNotifier: Failed to refresh user info', error: e);
      // 不 rethrow，刷新失败不影响用户使用
    }
  }

  @override
  void dispose() {
    _cleanup();
    super.dispose();
  }

  void _cleanup() {
    WidgetsBinding.instance.removeObserver(this);
    Logger.info('AuthNotifier: Cleanup completed');
  }
}

/// Auth provider
final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier(ref);
});

/// Auth state provider (read-only)
final authStateProvider = Provider<AuthState>((ref) {
  return ref.watch(authProvider);
});

/// Auth notifier provider (writable)
final authNotifierProvider = Provider<AuthNotifier>((ref) {
  return ref.watch(authProvider.notifier);
});
