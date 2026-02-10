import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/cache/user_cache_manager.dart';
import '../../../../core/error/codes/server_error_codes.dart';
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
      Logger.info('🔄 [AuthLifecycle] App 从后台返回');
      _isAppInBackground = false;
      _checkTokenOnAppResume();
    }
  }

  void _handleAppPaused() {
    Logger.info('⏸️ [AuthLifecycle] App 进入后台');
    Logger.info('⏸️ [AuthLifecycle]   - Token 过期时间: ${state.expiresAt}');
    Logger.info('⏸️ [AuthLifecycle]   - 当前时间: ${DateTime.now()}');
    _isAppInBackground = true;
  }

  void _handleAppDetached() {
    Logger.info('AuthNotifier: App detached');
    _cleanup();
  }

  Future<void> _checkTokenOnAppResume() async {
    // 🔍 详细日志：记录当前认证状态
    Logger.info('🔍 [AuthLifecycle] 检查 Token 状态:');
    Logger.info('🔍 [AuthLifecycle]   - isAuthenticated: ${state.isAuthenticated}');
    Logger.info('🔍 [AuthLifecycle]   - hasAccessToken: ${state.accessToken != null}');
    Logger.info('🔍 [AuthLifecycle]   - hasRefreshToken: ${state.refreshToken != null}');
    Logger.info('🔍 [AuthLifecycle]   - expiresAt: ${state.expiresAt}');
    Logger.info('🔍 [AuthLifecycle]   - isTokenExpired: ${state.isTokenExpired}');
    Logger.info('🔍 [AuthLifecycle]   - now: ${DateTime.now()}');

    if (!state.isAuthenticated || state.accessToken == null) {
      Logger.warning('⚠️ [AuthLifecycle] 未认证或无 AccessToken，跳过刷新');
      return;
    }

    if (state.isTokenExpired) {
      Logger.info('🔄 [AuthLifecycle] AccessToken 已过期，开始刷新...');
      Logger.info('🔄 [AuthLifecycle] RefreshToken 前8位: ${_maskToken(state.refreshToken)}');
      await _refreshToken();
    } else {
      final remaining = state.expiresAt?.difference(DateTime.now());
      Logger.info('✅ [AuthLifecycle] Token 有效，剩余时间: ${remaining?.inMinutes} 分钟');
    }
  }

  /// 脱敏显示 Token（只显示前8位）
  String _maskToken(String? token) {
    if (token == null || token.length < 8) return 'null';
    return '${token.substring(0, 8)}...';
  }

  Future<void> _initializeAuth() async {
    try {
      Logger.info('AuthNotifier: Initializing auth...');

      // 🔄 检查覆盖安装待登出标记
      if (await _checkAndHandleUpgradeLogout()) {
        Logger.info('AuthNotifier: 覆盖安装登出完成，跳过正常初始化');
        return;
      }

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
    if (refreshToken == null) {
      Logger.warning('⚠️ [AuthRefresh] RefreshToken 为空，无法刷新');
      return;
    }

    Logger.info('🔄 [AuthRefresh] 开始主动刷新 Token...');
    final startTime = DateTime.now();

    try {
      final authUseCases = _ref.watch(authUseCasesProvider);
      final newSession = await authUseCases.refreshTokenUseCase.execute(refreshToken);

      final duration = DateTime.now().difference(startTime).inMilliseconds;
      Logger.info('✅ [AuthRefresh] Token 刷新成功 (耗时: ${duration}ms)');
      Logger.info('✅ [AuthRefresh] 新 Token 过期时间: ${newSession.expiresAt}');

      state = state.copyWith(
        accessToken: newSession.accessToken,
        refreshToken: newSession.refreshToken,
        expiresAt: newSession.expiresAt,
        user: newSession.user,
      );
      _syncTokenToInterceptor();
    } catch (e, stackTrace) {
      final duration = DateTime.now().difference(startTime).inMilliseconds;
      Logger.error('❌ [AuthRefresh] Token 刷新失败 (耗时: ${duration}ms)', error: e);
      Logger.error('❌ [AuthRefresh] 错误详情: $e');
      Logger.error('❌ [AuthRefresh] 堆栈: $stackTrace');
      // 注意：这里不主动登出，让后续 API 调用触发 401 处理
      // 如果服务器返回 600010，会由 AuthInterceptor 处理登出
    }
  }

  /// 处理 401 错误，尝试刷新 Token（带重试机制）
  ///
  /// 重试策略：
  /// - 网络/超时错误：重试 3 次，指数退避 (1s, 2s, 4s)
  /// - 600010 (RefreshToken 失效)：不重试，直接登出
  /// - 其他服务器错误：不重试，直接登出
  Future<void> _handle401RefreshToken() async {
    Logger.info('🔄 [Auth401] 处理 401 错误，尝试刷新 Token...');

    final refreshToken = state.refreshToken;
    if (refreshToken == null) {
      Logger.error('❌ [Auth401] RefreshToken 为空，设置为未认证状态');
      Logger.error('🚪 [AuthLogout] ========== 被动登出 (无 RefreshToken) ==========');
      Logger.error('🚪 [AuthLogout] 原因: RefreshToken 为空，无法刷新');
      Logger.error('🚪 [AuthLogout] 用户: ${state.user?.email}');
      state = const AuthState(status: AuthStatus.unauthenticated);
      _syncTokenToInterceptor();
      return;
    }

    Logger.info('🔄 [Auth401] RefreshToken 前8位: ${_maskToken(refreshToken)}');

    const maxRetries = 3;
    const retryDelays = [
      Duration(seconds: 1),
      Duration(seconds: 2),
      Duration(seconds: 4),
    ];

    for (int attempt = 0; attempt < maxRetries; attempt++) {
      final startTime = DateTime.now();

      try {
        final authUseCases = _ref.watch(authUseCasesProvider);
        final newSession = await authUseCases.refreshTokenUseCase.execute(refreshToken);

        final duration = DateTime.now().difference(startTime).inMilliseconds;
        Logger.info('✅ [Auth401] Token 刷新成功 (耗时: ${duration}ms, 尝试: ${attempt + 1}/$maxRetries)');
        Logger.info('✅ [Auth401] 新 Token 过期时间: ${newSession.expiresAt}');

        state = state.copyWith(
          accessToken: newSession.accessToken,
          refreshToken: newSession.refreshToken,
          expiresAt: newSession.expiresAt,
          user: newSession.user,
        );
        _syncTokenToInterceptor();
        return; // 成功，退出
      } catch (e, stackTrace) {
        final duration = DateTime.now().difference(startTime).inMilliseconds;
        Logger.warning('⚠️ [Auth401] Token 刷新失败 (耗时: ${duration}ms, 尝试: ${attempt + 1}/$maxRetries)');
        Logger.warning('⚠️ [Auth401] 错误: $e');

        // 检查是否为 RefreshToken 失效 (600010)
        if (_isRefreshTokenInvalid(e)) {
          Logger.error('❌ [Auth401] RefreshToken 已失效 (600010)，不重试');
          Logger.error('🚪 [AuthLogout] ========== 被动登出 (RefreshToken 失效) ==========');
          Logger.error('🚪 [AuthLogout] 原因: 服务器返回 600010，RefreshToken 已过期');
          Logger.error('🚪 [AuthLogout] 用户: ${state.user?.email}');
          state = const AuthState(status: AuthStatus.unauthenticated);
          _syncTokenToInterceptor();
          return;
        }

        // 检查是否为可重试的网络错误
        if (_isRetryableError(e)) {
          if (attempt < maxRetries - 1) {
            final delay = retryDelays[attempt];
            Logger.info('🔄 [Auth401] 网络错误，${delay.inSeconds}s 后重试 (${attempt + 2}/$maxRetries)...');
            await Future.delayed(delay);
            continue; // 重试
          } else {
            // 重试次数用完，但是网络错误，不立即登出
            // 保持当前状态，让用户下次操作时再触发刷新
            Logger.warning('⚠️ [Auth401] 网络错误，重试次数用完，保持当前状态');
            Logger.warning('⚠️ [Auth401] 下次 API 调用会再次尝试刷新');
            // 不修改 state，不登出
            return;
          }
        }

        // 其他错误（非网络错误、非 600010），直接登出
        Logger.error('❌ [Auth401] 堆栈: $stackTrace');
        Logger.error('🚪 [AuthLogout] ========== 被动登出 (Token 刷新失败) ==========');
        Logger.error('🚪 [AuthLogout] 原因: Token 刷新 API 调用失败 (非网络错误)');
        Logger.error('🚪 [AuthLogout] 用户: ${state.user?.email}');
        state = const AuthState(status: AuthStatus.unauthenticated);
        _syncTokenToInterceptor();
        return;
      }
    }
  }

  /// 判断错误是否为 RefreshToken 失效 (600010)
  bool _isRefreshTokenInvalid(dynamic error) {
    // 检查 DioException 响应中的业务错误码
    if (error is DioException) {
      final response = error.response;
      if (response != null && response.data is Map) {
        final code = response.data['code'];
        if (code == ServerAuthErrorCodes.refreshTokenInvalid) {
          return true;
        }
      }
    }
    // 检查是否为包装的 AppError（如果 UseCase 层抛出）
    final errorString = error.toString();
    if (errorString.contains('600010')) {
      return true;
    }
    return false;
  }

  /// 判断错误是否为可重试的网络错误
  bool _isRetryableError(dynamic error) {
    // Dio 网络相关错误
    if (error is DioException) {
      switch (error.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
        case DioExceptionType.connectionError:
          return true;
        default:
          // 检查原始错误是否为网络错误
          final originalError = error.error;
          if (originalError is SocketException) {
            return true;
          }
          return false;
      }
    }
    // dart:io 网络错误
    if (error is SocketException || error is TimeoutException) {
      return true;
    }
    return false;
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
    Logger.info('🔐 [AuthLogin] ========== 开始登录流程 ==========');
    Logger.info('🔐 [AuthLogin] 用户: $email');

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

    Logger.info('✅ [AuthLogin] 登录成功');
    Logger.info('✅ [AuthLogin]   - userId: ${session.user.id}');
    Logger.info('✅ [AuthLogin]   - isFirstLogin: ${session.isFirstLogin}');
    Logger.info('✅ [AuthLogin]   - Token 过期时间: ${session.expiresAt}');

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
    Logger.info('🚪 [AuthLogout] ========== 开始登出流程 ==========');
    Logger.info('🚪 [AuthLogout] 当前用户: ${state.user?.email}');
    // 打印简化的调用栈帮助定位登出触发来源
    try {
      throw Exception('Logout triggered');
    } catch (e, stack) {
      final stackLines = stack.toString().split('\n').take(8).join('\n');
      Logger.info('🚪 [AuthLogout] 调用来源:\n$stackLines');
    }

    // 1. 🧹 清理 IM 会话状态
    //    ImModuleManager 会监听 Auth 状态变化并自动 shutdown
    Logger.info('AuthNotifier: Step 1 - Cleanup IM session');
    _ref.read(imSessionProvider.notifier).cleanup();

    // 2. 📡 调用登出 API（在清除 Token 之前调用，确保请求带有有效 Token）
    Logger.info('AuthNotifier: Step 2 - Call logout APIs');
    await _callLogoutApis();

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
    //    ImModuleManager 监听到此状态变化会自动 shutdown
    Logger.info('AuthNotifier: Step 4 - Set auth state to unauthenticated (IM 将自动断开)');
    state = const AuthState(status: AuthStatus.unauthenticated);
    _syncTokenToInterceptor();
  }

  /// 调用登出相关 API（在清除 Token 之前调用）
  ///
  /// 包含：
  /// 1. 推送设备注销 API (/api/v2/notification-devices/logout)
  /// 2. 主登出 API (/api/v1/auth/logout)
  ///
  /// 使用 3 秒超时，避免阻塞登出流程
  Future<void> _callLogoutApis() async {
    // 1. 注销推送设备
    Logger.info('AuthNotifier: Step 2.1 - Unbind push service');
    await PushInitializer.onUserLogout(_ref);

    // 2. 调用主登出 API
    Logger.info('AuthNotifier: Step 2.2 - Call main logout API');
    await _callMainLogoutApi();
  }

  /// 调用主登出 API (/api/v1/auth/logout)
  ///
  /// 使用 3 秒超时，避免阻塞登出流程
  Future<void> _callMainLogoutApi() async {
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

  /// 🔄 检查并处理覆盖安装待登出标记
  ///
  /// 当检测到版本变化（覆盖安装）时，main.dart 会设置 pending_upgrade_logout 标记
  /// 此方法在 AuthNotifier 初始化时检查该标记，执行完整登出流程：
  /// 1. 清理 IM 会话状态
  /// 2. 调用推送设备注销 API
  /// 3. 清理用户业务缓存
  /// 4. 调用主登出 API
  /// 5. 清除本地存储的 Token 和用户信息
  /// 6. 设置状态为未认证
  ///
  /// 返回值：true 表示执行了登出，false 表示无需登出
  Future<bool> _checkAndHandleUpgradeLogout() async {
    const pendingLogoutKey = 'pending_upgrade_logout';

    try {
      final prefs = await SharedPreferences.getInstance();
      final pendingLogout = prefs.getBool(pendingLogoutKey) ?? false;

      if (!pendingLogout) {
        return false;
      }

      Logger.info('AuthNotifier: 🔄 检测到覆盖安装待登出标记，执行完整登出流程...');

      // 1. 清理 IM 会话状态
      Logger.info('AuthNotifier: Step 1 - Cleanup IM session (upgrade logout)');
      _ref.read(imSessionProvider.notifier).cleanup();

      // 2. 解除推送服务绑定
      Logger.info('AuthNotifier: Step 2 - Unbind push service (upgrade logout)');
      await PushInitializer.onUserLogout(_ref);

      // 3. 清理用户业务缓存
      Logger.info('AuthNotifier: Step 3 - Cleanup user business cache (upgrade logout)');
      try {
        await _ref.read(userCacheManagerProvider).clearAllUserCache();
        Logger.info('AuthNotifier: User cache cleared successfully');
      } catch (e) {
        Logger.warning('AuthNotifier: Failed to clear user cache', error: e);
      }

      // 4. 调用主登出 API
      Logger.info('AuthNotifier: Step 4 - Call logout API (upgrade logout)');
      await _callMainLogoutApi();

      // 5. 清除本地存储的 Token 和用户信息
      Logger.info('AuthNotifier: Step 5 - Clear auth session (upgrade logout)');
      final secureStorage = _ref.read(secureStorageServiceProvider);
      await secureStorage.delete('auth_access_token');
      await secureStorage.delete('auth_refresh_token');
      await secureStorage.delete('auth_expires_at');
      await secureStorage.delete('auth_created_at');
      await secureStorage.delete('user_info');
      await secureStorage.delete(AuthRepositoryImpl.imAuthPasswordKey);

      // 6. 设置状态为未认证
      Logger.info('AuthNotifier: Step 6 - Set auth state to unauthenticated (upgrade logout)');
      state = const AuthState(status: AuthStatus.unauthenticated);
      _syncTokenToInterceptor();

      // 清除待登出标记
      await prefs.setBool(pendingLogoutKey, false);
      Logger.info('AuthNotifier: ✅ 覆盖安装登出完成');

      return true;
    } catch (e) {
      Logger.error('AuthNotifier: 覆盖安装登出失败', error: e);
      // 出错时也清除标记，避免反复尝试
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(pendingLogoutKey, false);
      } catch (_) {}
      return false;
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
