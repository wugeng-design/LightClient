/// IM 自动登录状态 Provider
///
/// 职责（简化后）：
/// - 提供 IM 连接状态的统一查询入口
/// - 提供手动重连功能
///
/// 设计说明：
/// - Auth 是主，IM 是从
/// - AuthNotifier 直接命令 IM 连接/断开
/// - 本 Provider 不再监听 Auth 状态，仅提供状态查询和手动操作
///
/// 设计文档: docs/knowledge/modules/im/IM_AUTO_LOGIN.md
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:arise_edx/core/logging/logger.dart';
import 'package:arise_edx/core/storage/secure_storage_service.dart';
import 'package:arise_edx/features/auth/data/repositories/auth_repository_impl.dart';
// MVP 临时方案：注释掉 authRemoteDatasourceProvider 导入
// TODO: 服务器 IM Token 支持修复后恢复
// import 'package:arise_edx/features/auth/di/auth_dependency_injection.dart';
import 'package:arise_edx/features/im_v2/core/im_debug_settings.dart';
import 'package:arise_edx/features/im_v2/core/im_logger.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart'
    show ConnectionState;
import 'connection_provider.dart';
import 'im_session_provider.dart';

// =============================================================================
// 状态定义
// =============================================================================

/// IM 自动登录状态枚举
enum ImAutoLoginStatus {
  /// 空闲状态（未认证或自动登录已禁用）
  idle,

  /// 正在获取 IM Token
  fetchingToken,

  /// 正在连接 XMPP
  connecting,

  /// 已连接
  connected,

  /// 连接失败（等待重试或手动重连）
  failed,
}

/// IM 自动登录状态
class ImAutoLoginState {
  final ImAutoLoginStatus status;
  final String? errorMessage;
  final int retryCount;
  final DateTime? lastAttemptAt;

  const ImAutoLoginState({
    this.status = ImAutoLoginStatus.idle,
    this.errorMessage,
    this.retryCount = 0,
    this.lastAttemptAt,
  });

  /// 是否可以手动重试
  bool get canManualRetry => status == ImAutoLoginStatus.failed;

  /// 是否正在进行中
  bool get isInProgress =>
      status == ImAutoLoginStatus.fetchingToken ||
      status == ImAutoLoginStatus.connecting;

  ImAutoLoginState copyWith({
    ImAutoLoginStatus? status,
    String? errorMessage,
    int? retryCount,
    DateTime? lastAttemptAt,
    bool clearError = false,
  }) {
    return ImAutoLoginState(
      status: status ?? this.status,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      retryCount: retryCount ?? this.retryCount,
      lastAttemptAt: lastAttemptAt ?? this.lastAttemptAt,
    );
  }

  @override
  String toString() =>
      'ImAutoLoginState(status: $status, retryCount: $retryCount, error: $errorMessage)';
}

// =============================================================================
// Provider 定义
// =============================================================================

/// IM 自动登录 Provider
///
/// 简化版：
/// - 同步 connectionProvider 状态
/// - 提供手动重连功能
/// - 不再监听 Auth 状态（由 AuthNotifier 直接管理）
final imAutoLoginProvider =
    StateNotifierProvider<ImAutoLoginNotifier, ImAutoLoginState>((ref) {
  return ImAutoLoginNotifier(ref);
});

// =============================================================================
// Notifier 实现
// =============================================================================

/// IM 自动登录 Notifier（简化版）
class ImAutoLoginNotifier extends StateNotifier<ImAutoLoginState> {
  final Ref _ref;
  ProviderSubscription<ImConnectionState>? _connectionSubscription;
  Timer? _retryTimer;

  /// 最大自动重试次数
  static const maxRetries = 2;

  /// 重试基础延迟
  static const _baseRetryDelay = Duration(seconds: 2);

  ImAutoLoginNotifier(this._ref) : super(const ImAutoLoginState()) {
    _init();
  }

  void _init() {
    // 仅监听 IM 连接状态变化，同步到本 Provider 状态
    _connectionSubscription = _ref.listen<ImConnectionState>(
      connectionProvider,
      (previous, next) => _onConnectionStateChanged(previous, next),
      fireImmediately: true,
    );
  }

  /// 连接状态变化处理（同步状态）
  void _onConnectionStateChanged(
      ImConnectionState? previous, ImConnectionState next) {
    switch (next.status) {
      case ConnectionState.connected:
        state = state.copyWith(
          status: ImAutoLoginStatus.connected,
          retryCount: 0,
          clearError: true,
        );

      case ConnectionState.connecting:
        state = state.copyWith(
          status: ImAutoLoginStatus.connecting,
          clearError: true,
        );

      case ConnectionState.reconnecting:
        state = state.copyWith(
          status: ImAutoLoginStatus.connecting,
        );

      case ConnectionState.disconnected:
        // 断开时重置为 idle（非错误状态）
        state = const ImAutoLoginState(status: ImAutoLoginStatus.idle);

      case ConnectionState.error:
        state = state.copyWith(
          status: ImAutoLoginStatus.failed,
          errorMessage: next.errorMessage,
        );
    }
  }

  /// 是否启用自动登录
  bool get _isAutoLoginEnabled {
    if (!kReleaseMode) {
      return ImDebugSettings.autoLoginEnabled;
    }
    return true;
  }

  /// 手动重连（用户触发）
  ///
  /// 当 ImSession 已初始化但 IM 未连接时，用户可以手动触发重连。
  /// 这会重新获取 IM Token 并连接 XMPP。
  Future<void> manualReconnect() async {
    final session = _ref.read(imSessionProvider);
    final bareJid = session?.userBareJid;

    if (session == null || !session.isValid) {
      state = state.copyWith(
        status: ImAutoLoginStatus.failed,
        errorMessage: '会话未初始化，无法连接 IM',
      );
      return;
    }

    if (bareJid == null || bareJid.isEmpty) {
      state = state.copyWith(
        status: ImAutoLoginStatus.failed,
        errorMessage: '缺少 IM 账号信息 (bareJid)',
      );
      return;
    }

    // 检查是否启用自动登录
    if (!_isAutoLoginEnabled) {
      imLog('自动登录已禁用，但允许手动重连', tag: 'ImAutoLogin');
    }

    imLog('用户触发手动重连', tag: 'ImAutoLogin');

    // 重置重试计数
    state = state.copyWith(retryCount: 0);
    await _doConnect(bareJid);
  }

  /// 执行连接
  Future<void> _doConnect(String bareJid) async {
    // 检查是否已连接
    final connectionState = _ref.read(connectionProvider);
    if (connectionState.isConnected) {
      imLog('已连接，跳过', tag: 'ImAutoLogin');
      state = state.copyWith(status: ImAutoLoginStatus.connected);
      return;
    }

    // 检查是否正在连接中
    if (connectionState.isConnecting || connectionState.isReconnecting) {
      imLog('正在连接中，跳过', tag: 'ImAutoLogin');
      return;
    }

    // 检查自身状态是否正在进行中
    if (state.isInProgress) {
      imLog('操作进行中，跳过重复调用', tag: 'ImAutoLogin');
      return;
    }

    // 取消之前的重试定时器
    _retryTimer?.cancel();

    // 1. 获取 IM Token
    state = state.copyWith(
      status: ImAutoLoginStatus.fetchingToken,
      lastAttemptAt: DateTime.now(),
      clearError: true,
    );

    try {
      // =======================================================================
      // MVP 临时方案：使用用户登录密码替代 IM Token
      // TODO: 服务器 IM Token 支持修复后，恢复使用 getImToken()
      // =======================================================================
      imLog('正在获取 IM 登录凭证...', tag: 'ImAutoLogin');

      // MVP: 从 SecureStorage 读取存储的用户密码
      final secureStorage = _ref.read(secureStorageServiceProvider);
      final storedPassword = await secureStorage.read(
        AuthRepositoryImpl.imAuthPasswordKey,
      );

      if (storedPassword == null || storedPassword.isEmpty) {
        imLogError('未找到存储的登录密码，无法连接 IM', tag: 'ImAutoLogin');
        state = state.copyWith(
          status: ImAutoLoginStatus.failed,
          errorMessage: '未找到登录凭证，请重新登录',
        );
        return;
      }

      // 使用密码作为 XMPP 凭证
      final password = storedPassword;
      // 缓存用于手动重试（兼容现有逻辑）
      _ref.read(lastUsedImTokenProvider.notifier).state = password;
      imLog('IM 登录凭证获取成功（使用用户密码，MVP临时方案）', tag: 'ImAutoLogin');
      imLog('  账号: $bareJid', tag: 'ImAutoLogin');
      imLog('  密码长度: ${password.length}', tag: 'ImAutoLogin');

      // 原代码（IM Token 方案）- 服务器支持后恢复
      // final authDatasource = _ref.read(authRemoteDatasourceProvider);
      // final tokenResult = await authDatasource.getImToken();
      // final token = tokenResult.token;
      // _ref.read(lastUsedImTokenProvider.notifier).state = token;

      // 2. 连接 XMPP
      state = state.copyWith(status: ImAutoLoginStatus.connecting);

      imLog('正在连接 XMPP...', tag: 'ImAutoLogin');
      final connectionNotifier = _ref.read(connectionProvider.notifier);
      final result = await connectionNotifier.connect(
        userBareJid: bareJid,
        password: password,
      );

      if (result.success) {
        imLog('XMPP 连接成功', tag: 'ImAutoLogin');
        state = state.copyWith(
          status: ImAutoLoginStatus.connected,
          retryCount: 0,
          clearError: true,
        );
      } else {
        _handleFailure(bareJid, result.errorMessage ?? '连接失败');
      }
    } catch (e) {
      Logger.error('IM 手动重连失败', error: e);
      _handleFailure(bareJid, e.toString());
    }
  }

  /// 处理失败
  void _handleFailure(String bareJid, String error) {
    final newRetryCount = state.retryCount + 1;

    imLogError('连接失败 (尝试 $newRetryCount/$maxRetries): $error',
        tag: 'ImAutoLogin');

    if (newRetryCount <= maxRetries) {
      // 可重试：设置状态并启动重试定时器
      state = state.copyWith(
        status: ImAutoLoginStatus.failed,
        errorMessage: '连接失败，正在重试 ($newRetryCount/$maxRetries)...',
        retryCount: newRetryCount,
      );

      // 指数退避
      final delay = _baseRetryDelay * (1 << (newRetryCount - 1));
      imLog('将在 ${delay.inSeconds}s 后重试', tag: 'ImAutoLogin');

      _retryTimer = Timer(delay, () {
        if (state.status == ImAutoLoginStatus.failed && mounted) {
          final session = _ref.read(imSessionProvider);
          final currentBareJid = session?.userBareJid;
          if (session != null && session.isValid && currentBareJid != null) {
            _doConnect(currentBareJid);
          }
        }
      });
    } else {
      // 超过重试次数：等待用户手动重连
      state = state.copyWith(
        status: ImAutoLoginStatus.failed,
        errorMessage: '$error\n已重试 $maxRetries 次，请手动重连',
        retryCount: newRetryCount,
      );
    }
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    _connectionSubscription?.close();
    super.dispose();
  }
}
