/// 智能认证拦截器
///
/// 功能职责：
/// - 使用Dio Lock机制处理请求排队
/// - 智能处理401错误（refreshToken失败不强制登出）
/// - 处理业务错误码 60004（token过期需刷新）和 60010（refreshToken失效需登出）
/// - 支持Token刷新时的请求阻塞

import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../features/auth/presentation/providers/auth_provider.dart';
import '../../logging/logger.dart';
import '../../error/codes/server_error_codes.dart';

/// 智能认证拦截器
class SmartAuthInterceptor extends Interceptor {
  final Ref _ref;
  final Dio _dio;
  bool _isRefreshing = false;
  final List<_PendingRequest> _pendingRequests = [];

  /// 当前有效的 token（由 AuthNotifier 更新，避免循环依赖）
  String? _currentToken;

  SmartAuthInterceptor(this._ref, this._dio);

  /// 🔥 更新当前 token（AuthNotifier 调用）
  ///
  /// 避免循环依赖：拦截器不直接读取 authProvider，
  /// 而是由 authProvider 在 token 变化时主动通知
  void updateCurrentToken(String? token) {
    _currentToken = token;
  }

  /// 🔥 清除所有待处理的请求（登录/登出时调用）
  ///
  /// 解决竞态条件：当用户重新登录时，旧 session 的待处理请求
  /// 不应该继续处理，否则可能触发错误的登出
  void clearPendingRequests() {
    if (_pendingRequests.isNotEmpty) {
      Logger.info('🧹 SmartAuthInterceptor: 清除 ${_pendingRequests.length} 个待处理请求',
          tag: 'AuthInterceptor');
      for (final request in _pendingRequests) {
        if (!request.completer.isCompleted) {
          request.completer.completeError('Session changed, request cancelled');
        }
      }
      _pendingRequests.clear();
    }
    _isRefreshing = false;
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    // 跳过不需要认证的请求（登录、刷新token等）
    if (_isAuthExemptRequest(options)) {
      Logger.debug('🔓 SmartAuthInterceptor: 免认证请求，跳过Token处理: ${options.path}', tag: 'AuthInterceptor');
      handler.next(options);
      return;
    }

    // 使用Dio Lock机制获取Token
    await _getTokenWithDioLock(options);
    handler.next(options);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) async {
    // 检查业务响应中的错误码
    final businessCode = _extractBusinessCode(response);
    if (businessCode == null) {
      handler.next(response);
      return;
    }

    // 登出请求不需要处理错误码，直接返回（无论服务器返回什么，客户端都要清除本地数据）
    if (_isLogoutRequest(response.requestOptions)) {
      Logger.debug('🔓 SmartAuthInterceptor: 登出请求，跳过错误码处理', tag: 'AuthInterceptor');
      handler.next(response);
      return;
    }

    // 🔥 关键修复：检查请求的 token 是否与当前 auth state 一致
    // 如果不一致，说明是旧请求（登录前发出的），直接忽略，不触发登出/刷新
    if (_isStaleTokenRequest(response.requestOptions)) {
      Logger.debug('🔓 SmartAuthInterceptor: 检测到旧 token 请求，忽略错误码 $businessCode',
          tag: 'AuthInterceptor');
      handler.next(response);
      return;
    }

    // 处理 600010: refreshToken 失效，需要登出
    if (ServerAuthErrorCodes.needsReLogin(businessCode)) {
      final requestPath = response.requestOptions.path;
      final responseData = response.data;
      Logger.error('🚨 [AuthInterceptor] 服务器返回 600010 (RefreshToken 失效)');
      Logger.error('🚨 [AuthInterceptor]   - 请求路径: $requestPath');
      Logger.error('🚨 [AuthInterceptor]   - 响应数据: $responseData');
      Logger.error('🚨 [AuthInterceptor]   - 执行强制登出...');
      _handleForceLogout();
      handler.next(response);
      return;
    }

    // 处理 600004: token 过期，需要刷新
    if (ServerAuthErrorCodes.needsTokenRefresh(businessCode)) {
      // 如果是 refreshToken 请求本身返回 600004，说明配置有问题，直接登出
      if (_isRefreshTokenRequest(response.requestOptions)) {
        final responseData = response.data;
        Logger.error('🚨 [AuthInterceptor] RefreshToken API 返回 600004 (异常情况)');
        Logger.error('🚨 [AuthInterceptor]   - 响应数据: $responseData');
        Logger.error('🚨 [AuthInterceptor]   - 执行强制登出...');
        _handleForceLogout();
        handler.next(response);
        return;
      }

      Logger.info('🔄 [AuthInterceptor] 检测到 600004，触发 Token 刷新');
      Logger.info('🔄 [AuthInterceptor]   - 请求路径: ${response.requestOptions.path}');
      await _handleTokenExpiredWithRefresh(response, handler);
      return;
    }

    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    // 只处理401错误
    if (err.response?.statusCode == 401) {
      // 🔥 关键修复：检查是否为旧 token 请求
      if (_isStaleTokenRequest(err.requestOptions)) {
        Logger.debug('🔓 SmartAuthInterceptor: 检测到旧 token 的 401 请求，忽略',
            tag: 'AuthInterceptor');
        handler.next(err);
        return;
      }

      if (_isRefreshTokenRequest(err.requestOptions)) {
        // refreshToken请求遇到401，直接登出
        _handleRefreshToken401Error(err, handler);
      } else {
        // 其他401请求，正常处理刷新逻辑
        _handle401ErrorWithLock(err, handler);
      }
    } else {
      handler.next(err);
    }
  }

  /// 从响应中提取业务错误码
  int? _extractBusinessCode(Response response) {
    try {
      final data = response.data;
      if (data is Map<String, dynamic> && data.containsKey('code')) {
        final code = data['code'];
        if (code is int && code != 0) {
          return code;
        }
      }
    } catch (e) {
      // 解析失败，忽略
    }
    return null;
  }

  /// 处理强制登出
  void _handleForceLogout() {
    Logger.error('🚪 [AuthInterceptor] 开始执行强制登出...');
    Logger.error('🚪 [AuthInterceptor] 调用栈:');
    // 打印简化的调用栈帮助定位
    try {
      throw Exception('Force logout triggered');
    } catch (e, stack) {
      final stackLines = stack.toString().split('\n').take(10).join('\n');
      Logger.error('🚪 [AuthInterceptor] $stackLines');
    }
    final authNotifier = _ref.read(authProvider.notifier);
    authNotifier.logout();
  }

  /// 处理 token 过期，尝试刷新后重试请求
  Future<void> _handleTokenExpiredWithRefresh(
    Response response,
    ResponseInterceptorHandler handler,
  ) async {
    final requestOptions = response.requestOptions;

    // 如果正在刷新，加入等待队列
    if (_isRefreshing) {
      Logger.debug('⏳ SmartAuthInterceptor: 正在刷新 Token，请求加入等待队列');
      final completer = Completer<Response>();
      _pendingRequests.add(_PendingRequest(requestOptions, completer));

      try {
        final retryResponse = await completer.future;
        handler.resolve(retryResponse);
      } catch (e) {
        // 刷新失败，返回原响应
        handler.next(response);
      }
      return;
    }

    // 第一个请求，开始刷新 Token
    _isRefreshing = true;
    try {
      await _attemptTokenRefresh();
      Logger.info('✅ SmartAuthInterceptor: Token 刷新成功，重试原请求');

      // 🔥 关键修复：在重试请求之前重置 _isRefreshing
      // 否则 _retryRequest() 会通过同一个 Dio 实例再次经过 onRequest，
      // 而 onRequest 中的 _waitForRefresh() 会因为 _isRefreshing=true 无限等待
      _isRefreshing = false;

      // 重试当前请求
      final retryResponse = await _retryRequest(requestOptions);
      handler.resolve(retryResponse);

      // 处理等待队列中的请求
      _processPendingRequests();
    } catch (e) {
      Logger.warning('⚠️ SmartAuthInterceptor: Token 刷新失败', tag: 'AuthInterceptor');

      // 刷新失败，通知所有等待的请求
      _failPendingRequests();

      // 返回原响应（包含错误码）
      handler.next(response);
    } finally {
      _isRefreshing = false;
    }
  }

  /// 重试请求
  Future<Response> _retryRequest(RequestOptions options) async {
    // 获取新 token
    final authNotifier = _ref.read(authProvider.notifier);
    final token = await authNotifier.getCurrentToken();

    if (token != null) {
      options.headers['Authorization'] = 'Bearer $token';
    }

    // 使用新的 Dio 实例重试，避免拦截器循环
    return _dio.fetch(options);
  }

  /// 处理等待队列中的请求（刷新成功）
  void _processPendingRequests() {
    Logger.info('📢 SmartAuthInterceptor: 处理 ${_pendingRequests.length} 个等待的请求');
    final pending = List<_PendingRequest>.from(_pendingRequests);
    _pendingRequests.clear();

    for (final request in pending) {
      _retryRequest(request.options).then((response) {
        request.completer.complete(response);
      }).catchError((e) {
        request.completer.completeError(e);
      });
    }
  }

  /// 通知等待队列中的请求失败
  void _failPendingRequests() {
    Logger.warning('💥 SmartAuthInterceptor: Token 刷新失败，取消所有等待请求');
    for (final request in _pendingRequests) {
      if (!request.completer.isCompleted) {
        request.completer.completeError('Token refresh failed');
      }
    }
    _pendingRequests.clear();
  }

  /// 使用Dio Lock机制获取Token
  Future<void> _getTokenWithDioLock(RequestOptions options) async {
    try {
      // 如果正在刷新，等待刷新完成
      if (_isRefreshing) {
        Logger.debug('⏳ SmartAuthInterceptor: 正在刷新Token，请求等待中');
        await _waitForRefresh();
      }

      // 获取当前Token
      final authNotifier = _ref.read(authProvider.notifier);
      final token = await authNotifier.getCurrentToken();

      if (token != null && token.isNotEmpty) {
        options.headers['Authorization'] = 'Bearer $token';
        Logger.debug('🔐 SmartAuthInterceptor: 已添加认证头', tag: 'AuthInterceptor');
      } else {
        Logger.warning('⚠️ SmartAuthInterceptor: 未找到有效token', tag: 'AuthInterceptor');
      }
    } catch (e) {
      Logger.error('❌ SmartAuthInterceptor: 获取Token失败', error: e, tag: 'AuthInterceptor');
    }
  }

  /// 使用Dio Lock处理401错误
  void _handle401ErrorWithLock(DioException err, ErrorInterceptorHandler handler) async {
    Logger.warning('🔒 SmartAuthInterceptor: 检测到401错误，尝试刷新Token', tag: 'AuthInterceptor');

    final requestOptions = err.requestOptions;

    // 如果正在刷新，加入等待队列
    if (_isRefreshing) {
      Logger.debug('⏳ SmartAuthInterceptor: 正在刷新Token，请求加入等待队列');
      final completer = Completer<Response>();
      _pendingRequests.add(_PendingRequest(requestOptions, completer));

      try {
        final retryResponse = await completer.future;
        handler.resolve(retryResponse);
      } catch (e) {
        handler.next(err);
      }
      return;
    }

    // 第一个401请求，开始刷新Token
    _isRefreshing = true;
    try {
      await _attemptTokenRefresh();
      Logger.info('✅ SmartAuthInterceptor: Token刷新成功，重试原请求');

      // 🔥 关键修复：在重试请求之前重置 _isRefreshing
      // 否则 _retryRequest() 会通过同一个 Dio 实例再次经过 onRequest，
      // 而 onRequest 中的 _waitForRefresh() 会因为 _isRefreshing=true 无限等待
      _isRefreshing = false;

      // 重试当前请求
      final retryResponse = await _retryRequest(requestOptions);
      handler.resolve(retryResponse);

      // 处理等待队列中的请求
      _processPendingRequests();
    } catch (e) {
      Logger.warning('⚠️ SmartAuthInterceptor: Token刷新失败，用户已改为未登录态', tag: 'AuthInterceptor');

      // 通知所有等待的请求失败
      _failPendingRequests();

      // 401错误时refreshToken失败，用户已改为未登录态，不重试
      handler.next(err);
    } finally {
      _isRefreshing = false;
    }
  }

  /// 判断是否为refreshToken请求
  bool _isRefreshTokenRequest(RequestOptions options) {
    // 实际 API: /api/v1/auth/refresh-token
    return options.path.contains('/auth/refresh-token');
  }

  /// 判断是否为登出请求
  ///
  /// 登出请求不需要处理 token 失效等错误，无论服务器返回什么，客户端都要清除本地数据
  bool _isLogoutRequest(RequestOptions options) {
    // 实际 API: /api/v1/auth/logout
    return options.path.contains('/auth/logout');
  }

  /// 判断是否为免认证请求（不需要 Token 的接口）
  ///
  /// 这些接口在用户未登录时也可以访问，不需要添加 Authorization 头
  bool _isAuthExemptRequest(RequestOptions options) {
    final path = options.path;
    // 登录接口: /api/v1/auth/login
    // 刷新Token接口: /api/v1/auth/refresh-token
    // 重置密码接口: /api/v1/auth/reset-password, /api/v1/auth/send-reset-code
    return path.contains('/auth/login') ||
        path.contains('/auth/refresh-token') ||
        path.contains('/auth/reset-password') ||
        path.contains('/auth/send-reset-code');
  }

  /// 判断请求是否使用了过期的旧 token
  ///
  /// 🔥 关键修复：解决登录竞态条件
  ///
  /// 场景：
  /// 1. App 启动，加载旧会话 (ID:70 token)
  /// 2. 某处触发 API 请求（如 refreshUserInfo）
  /// 3. 用户同时点击登录
  /// 4. 旧请求返回 600004
  /// 5. 登录成功，更新为新 token (ID:7)
  /// 6. 旧请求的 600004 不应触发登出！
  ///
  /// 解决方案：比较请求的 token 和当前 auth state 的 token
  /// 如果不一致，说明是旧请求，应忽略其错误
  bool _isStaleTokenRequest(RequestOptions options) {
    final requestToken = _extractTokenFromRequest(options);
    if (requestToken == null) {
      // 请求没有 token，不是旧 token 问题
      return false;
    }

    // 🔥 使用本地缓存的 token，避免循环依赖
    final currentToken = _currentToken;

    // 如果当前状态没有 token（未登录），也不是旧 token 问题
    if (currentToken == null) {
      return false;
    }

    // 如果请求的 token 和当前 token 不同，说明是旧请求
    if (requestToken != currentToken) {
      Logger.debug(
        '🔓 SmartAuthInterceptor: 检测到旧 token 请求 '
        '(request: ${_maskToken(requestToken)}, current: ${_maskToken(currentToken)})',
        tag: 'AuthInterceptor',
      );
      return true;
    }

    return false;
  }

  /// 从请求中提取 Bearer token
  String? _extractTokenFromRequest(RequestOptions options) {
    final authHeader = options.headers['Authorization'];
    if (authHeader is String && authHeader.startsWith('Bearer ')) {
      return authHeader.substring(7); // 移除 "Bearer " 前缀
    }
    return null;
  }

  /// 处理refreshToken请求的401错误（直接登出）
  void _handleRefreshToken401Error(DioException err, ErrorInterceptorHandler handler) {
    Logger.warning('🔒 SmartAuthInterceptor: refreshToken请求遇到401错误，直接登出', tag: 'AuthInterceptor');

    // refreshToken请求遇到401，直接登出用户
    final authNotifier = _ref.read(authProvider.notifier);
    authNotifier.logout();

    // 直接失败，不重试
    handler.next(err);
  }

  /// 等待刷新完成
  ///
  /// 添加超时保护，防止因代码缺陷导致无限等待
  Future<void> _waitForRefresh() async {
    const maxWaitTime = Duration(seconds: 30);
    const pollInterval = Duration(milliseconds: 100);
    final startTime = DateTime.now();

    while (_isRefreshing) {
      if (DateTime.now().difference(startTime) > maxWaitTime) {
        Logger.warning(
          '⚠️ SmartAuthInterceptor: 等待刷新超时 (${maxWaitTime.inSeconds}s)，强制重置状态',
          tag: 'AuthInterceptor',
        );
        // 强制重置状态，避免后续请求也被阻塞
        _isRefreshing = false;
        _failPendingRequests();
        break;
      }
      await Future.delayed(pollInterval);
    }
  }

  /// 尝试刷新Token
  Future<void> _attemptTokenRefresh() async {
    Logger.info('🔄 [AuthInterceptor] 开始尝试 Token 刷新 (通过 AuthNotifier)...');
    final startTime = DateTime.now();
    final authNotifier = _ref.read(authProvider.notifier);
    await authNotifier.handle401RefreshToken();
    final duration = DateTime.now().difference(startTime).inMilliseconds;
    Logger.info('🔄 [AuthInterceptor] Token 刷新调用完成 (耗时: ${duration}ms)');
  }

  /// 脱敏 Token，只显示前后各5位
  String _maskToken(String token) {
    if (token.length <= 10) {
      return '***';
    }
    return '${token.substring(0, 5)}...${token.substring(token.length - 5)}';
  }
}

/// 等待中的请求
class _PendingRequest {
  final RequestOptions options;
  final Completer<Response> completer;

  _PendingRequest(this.options, this.completer);
}

/// 智能认证拦截器提供者
///
/// 需要传入 Dio 实例用于重试请求
final smartAuthInterceptorProvider = Provider.family<SmartAuthInterceptor, Dio>((ref, dio) {
  return SmartAuthInterceptor(ref, dio);
});
