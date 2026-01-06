import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/cache/user_cache_manager.dart';
import '../../../../core/logging/logger.dart';
import '../../../../core/storage/secure_storage_service.dart';
import '../../../../shared/domain/entities/auth_result.dart';
import '../../../../shared/di/shared_dependency_injection.dart';
import '../../../../shared/providers/shared_providers.dart' show globalAuthInterceptorProvider;
import '../../../im_v2/core/im_debug_settings.dart';
import '../../../im_v2/presentation/providers/connection_provider.dart';
import '../../../im_v2/presentation/services/push_initializer.dart';
import '../../data/repositories/auth_repository_impl.dart';
import '../../di/auth_dependency_injection.dart';
import '../../../im_v2/presentation/providers/im_session_provider.dart';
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
        if (bareJid != null && bareJid.isNotEmpty) {
          // 先初始化 ImSession（供 IM 模块使用）
          _ref.read(imSessionProvider.notifier).initialize(
            userId: session.user.id,
            userBareJid: bareJid,
          );
          _connectIm(bareJid);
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

  // ===========================================================================
  // IM 连接管理（主从模式：Auth 是主，IM 是从）
  // ===========================================================================

  /// 命令 IM 连接
  ///
  /// Auth 登录成功后调用，不阻塞 Auth 流程。
  /// IM 连接失败不影响 Auth 状态，仅记录日志。
  /// IM 内部负责重连逻辑。
  ///
  /// 设计原则：
  /// - Auth 主导何时连接/断开
  /// - IM 被动响应，不监听 Auth 状态
  /// - IM 连接状态独立展示，供 UI 显示
  Future<void> _connectIm(String bareJid) async {
    // 非 Release 模式可通过设置关闭自动登录
    if (!kReleaseMode && !ImDebugSettings.autoLoginEnabled) {
      Logger.info('AuthNotifier: IM auto-login disabled in debug settings');
      return;
    }

    Logger.info('AuthNotifier: Commanding IM to connect, bareJid=$bareJid');

    // 延迟到下一帧执行，避免在 Provider build 过程中触发其他 Provider 的 read
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        // 检查是否已连接或正在连接
        final connectionState = _ref.read(connectionProvider);
        if (connectionState.isConnected) {
          Logger.info('AuthNotifier: IM already connected, skip');
          return;
        }
        if (connectionState.isConnecting || connectionState.isReconnecting) {
          Logger.info('AuthNotifier: IM connecting, skip');
          return;
        }

        // =====================================================================
        // MVP 临时方案：使用用户登录密码替代 IM Token
        // TODO: 服务器 IM Token 支持修复后，恢复使用 getImToken()
        // =====================================================================
        final secureStorage = _ref.read(secureStorageServiceProvider);
        final storedPassword = await secureStorage.read(
          AuthRepositoryImpl.imAuthPasswordKey,
        );

        if (storedPassword == null || storedPassword.isEmpty) {
          Logger.warning('AuthNotifier: No stored password found for IM login');
          return;
        }

        // 缓存用于手动重试
        _ref.read(lastUsedImTokenProvider.notifier).state = storedPassword;
        Logger.info('AuthNotifier: IM credential fetched (MVP: using stored password)');

        // 原代码（IM Token 方案）- 服务器支持后恢复
        // final authDatasource = _ref.read(authRemoteDatasourceProvider);
        // final tokenResult = await authDatasource.getImToken();
        // _ref.read(lastUsedImTokenProvider.notifier).state = tokenResult.token;

        // 命令 IM 连接
        final connectionNotifier = _ref.read(connectionProvider.notifier);
        final result = await connectionNotifier.connect(
          userBareJid: bareJid,
          password: storedPassword,
        );

        if (result.success) {
          Logger.info('AuthNotifier: IM connected successfully');
        } else {
          Logger.warning('AuthNotifier: IM connection failed: ${result.errorMessage}');
        }
      } catch (e) {
        Logger.error('AuthNotifier: Failed to connect IM', error: e);
      }
    });
  }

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

    // Auth 登录成功，初始化 IM 会话并命令 IM 连接
    final bareJid = session.user.bareJid;
    if (bareJid != null && bareJid.isNotEmpty) {
      // 先初始化 ImSession（供 IM 模块使用）
      _ref.read(imSessionProvider.notifier).initialize(
        userId: session.user.id,
        userBareJid: bareJid,
      );
      _connectIm(bareJid);
    } else {
      Logger.error('AuthNotifier: Cannot connect IM - bareJid not provided by backend');
    }

    // 绑定推送服务（上报设备 Token）
    PushInitializer.onUserLogin(_ref, session.user.id.toString());
  }

  /// Logout
  ///
  /// 🔧 修复：先完成 IM 清理，再切换 Auth 状态
  ///
  /// 之前的问题：
  /// - 先设置 unauthenticated → UI 立刻跳转 → Provider 可能被 dispose
  /// - _performLogoutCleanup() 在后台运行，可能被页面销毁打断
  ///
  /// 正确顺序：
  /// 1. 先断开 IM 连接（必须完成，确保数据库正确关闭）
  /// 2. 清理 IM Session
  /// 3. 清理用户业务缓存（防止数据泄漏）
  /// 4. 设置 auth state 为 unauthenticated（触发 UI 导航）
  /// 5. API logout 可以 fire-and-forget
  Future<void> logout() async {
    Logger.info('AuthNotifier: Starting logout...');

    // 1. 🔌 先断开 IM 连接（必须等待完成）
    //    这确保：unavailable presence 已发送、数据已保存、数据库已关闭
    try {
      final connectionState = _ref.read(connectionProvider);
      if (connectionState.isConnected ||
          connectionState.isConnecting ||
          connectionState.isReconnecting) {
        Logger.info('AuthNotifier: Step 1 - Disconnecting IM...');
        await _ref.read(connectionProvider.notifier).disconnect();
        Logger.info('AuthNotifier: IM disconnected successfully');
      } else {
        Logger.info('AuthNotifier: Step 1 - IM not connected, skip');
      }
    } catch (e) {
      Logger.warning('AuthNotifier: Failed to disconnect IM', error: e);
      // 继续执行，不阻塞 logout
    }

    // 2. 🧹 清理 IM 会话状态
    Logger.info('AuthNotifier: Step 2 - Cleanup IM session');
    _ref.read(imSessionProvider.notifier).cleanup();

    // 2.5 🔔 解除推送服务绑定
    Logger.info('AuthNotifier: Step 2.5 - Unbind push service');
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

    // 4. 🚪 设置状态为 unauthenticated，触发 UI 导航
    Logger.info('AuthNotifier: Step 4 - Set auth state to unauthenticated');
    state = const AuthState(status: AuthStatus.unauthenticated);
    _syncTokenToInterceptor();

    // 5. 📡 API logout（fire-and-forget，不阻塞）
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

      // 1. 🔌 先断开 IM 连接（必须等待完成）
      try {
        final connectionState = _ref.read(connectionProvider);
        if (connectionState.isConnected ||
            connectionState.isConnecting ||
            connectionState.isReconnecting) {
          Logger.info('AuthNotifier: Step 1 - Disconnecting IM...');
          await _ref.read(connectionProvider.notifier).disconnect();
          Logger.info('AuthNotifier: IM disconnected successfully');
        }
      } catch (e) {
        Logger.warning('AuthNotifier: Failed to disconnect IM', error: e);
      }

      // 2. 🧹 清理 IM 会话状态
      Logger.info('AuthNotifier: Step 2 - Cleanup IM session');
      _ref.read(imSessionProvider.notifier).cleanup();

      // 3. 🧹 清理用户业务缓存
      Logger.info('AuthNotifier: Step 3 - Cleanup user business cache');
      try {
        await _ref.read(userCacheManagerProvider).clearAllUserCache();
        Logger.info('AuthNotifier: User cache cleared successfully');
      } catch (e) {
        Logger.warning('AuthNotifier: Failed to clear user cache', error: e);
      }

      // 4. 🗑️ 调用删除账号 API
      Logger.info('AuthNotifier: Step 4 - Calling delete account API');
      final authUseCases = _ref.read(authUseCasesProvider);
      await authUseCases.deleteAccountUseCase.execute();

      // 5. 🚪 设置状态为 unauthenticated
      Logger.info('AuthNotifier: Step 5 - Set auth state to unauthenticated');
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
