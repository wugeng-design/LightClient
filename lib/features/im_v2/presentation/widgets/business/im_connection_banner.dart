import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/core.dart' show AppLocalizations;
import '../../../../../core/config/app_settings.dart';
import '../../../../../core/config/dist_config.dart';
import '../../../../../core/storage/secure_storage_service.dart';
import '../../../../../features/auth/data/repositories/auth_repository_impl.dart';
import '../../../../../features/auth/di/auth_dependency_injection.dart';
import '../../../../../shared/widgets/overlay/overlay.dart';
import '../../providers/user/im_session_provider.dart';
import '../../../core/logging/im_logger.dart';
import '../../providers/connection/connection_provider.dart' show connectionProvider, ImConnectionState;
import '../../utils/connection_error_classifier.dart';
import '../../providers/infrastructure/coordinator_providers.dart' show syncProgressProvider, dataSyncOrchestratorProvider;
import '../../providers/connection/im_module_provider.dart' show imModuleManagerProvider;
import '../../theme/im_design_tokens.dart';

/// IM 连接状态横幅
///
/// 显示在会话列表顶部，用于：
/// - 显示当前连接状态（已连接/连接中/未连接/错误）
/// - 未连接时提供快速登录入口（仅 Debug 模式）
///
/// 设计说明:
/// - 直接使用当前登录用户的凭证（从 ImSession 获取）
/// - 认证方式由 AppSettings.imAuthMethod 配置（密码/Token）
/// - 连接成功后自动隐藏
class ImConnectionBanner extends ConsumerStatefulWidget {
  const ImConnectionBanner({super.key});

  @override
  ConsumerState<ImConnectionBanner> createState() => _ImConnectionBannerState();
}

class _ImConnectionBannerState extends ConsumerState<ImConnectionBanner> {
  bool _isConnecting = false;
  String? _errorMessage;

  /// 是否使用 TLS（仅 Web 端显示开关）
  bool _useTLS = false; // 默认关闭，测试服务器通常用 ws

  /// 错误状态防抖：避免短暂错误闪烁
  /// - 错误状态需要持续超过此时间才显示
  /// - 解决后台回前台时的瞬间错误提示问题
  Timer? _errorDebounceTimer;
  bool _shouldShowError = false;
  static const _errorDebounceDelay = Duration(seconds: 2);

  @override
  void dispose() {
    _errorDebounceTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final connectionState = ref.watch(connectionProvider);
    final colors = ImDesignTokens.colorSchemeOf(context);

    // 错误状态防抖处理：避免短暂错误闪烁
    // 当状态变为 error 时，延迟显示；变为其他状态时，立即取消
    _handleErrorDebounce(connectionState);

    // 已连接时：基础组件 + Debug 额外信息
    if (connectionState.isConnected) {
      return _buildConnectedBanner(colors);
    }

    // 未连接时：基础组件 + Debug 额外信息
    return _buildDisconnectedBanner(connectionState, colors);
  }

  /// 处理错误状态的防抖逻辑
  ///
  /// - error 状态需要持续 2 秒才显示，避免瞬间错误闪烁
  /// - 状态变为 connected/connecting/reconnecting 时立即取消错误显示
  void _handleErrorDebounce(ImConnectionState connectionState) {
    if (connectionState.hasError) {
      // 状态是 error，启动防抖定时器
      if (_errorDebounceTimer == null && !_shouldShowError) {
        _errorDebounceTimer = Timer(_errorDebounceDelay, () {
          if (mounted) {
            setState(() => _shouldShowError = true);
          }
        });
      }
    } else {
      // 状态不是 error，取消防抖并隐藏错误
      _errorDebounceTimer?.cancel();
      _errorDebounceTimer = null;
      if (_shouldShowError) {
        // 使用 addPostFrameCallback 避免在 build 中调用 setState
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            setState(() => _shouldShowError = false);
          }
        });
      }
    }
  }

  /// 登录表单（Debug 模式使用）
  ///
  /// 简化版：直接显示当前用户信息和连接按钮
  /// 认证方式由 AppSettings.imAuthMethod 配置
  Widget _buildLoginForm(ImColorScheme colors) {
    final session = ref.watch(imSessionProvider);
    final authMethod = AppSettings.currentImAuthMethod;

    // 未登录时显示提示
    if (session == null || !session.isValid) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          '请先登录业务系统',
          style: TextStyle(fontSize: 13, color: colors.textSecondary),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 用户信息行
        Row(
          children: [
            // 用户信息
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    session.userBareJid,
                    style: TextStyle(
                      fontSize: 14,
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  // 认证方式切换（点击可切换）
                  GestureDetector(
                    onTap: _isConnecting ? null : _toggleAuthMethod,
                    child: Row(
                      children: [
                        Icon(
                          authMethod == ImAuthMethod.password ? Icons.password : Icons.key,
                          size: 12,
                          color: colors.primary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          authMethod.displayName,
                          style: TextStyle(
                            fontSize: 11,
                            color: colors.primary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.swap_horiz,
                          size: 12,
                          color: colors.primary,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            // 连接按钮
            SizedBox(
              height: 36,
              child: ElevatedButton(
                onPressed: _isConnecting ? null : _connect,
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: _isConnecting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                        ),
                      )
                    : const Text('连接'),
              ),
            ),
          ],
        ),
        // 错误提示
        if (_errorMessage != null) ...[
          const SizedBox(height: 4),
          Text(
            _errorMessage!,
            style: TextStyle(fontSize: 12, color: colors.error),
          ),
        ],
        // Web 端：TLS 开关
        if (kIsWeb) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                '使用 TLS (wss)',
                style: TextStyle(fontSize: 12, color: colors.textSecondary),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 24,
                child: Switch(
                  value: _useTLS,
                  onChanged: _isConnecting ? null : (value) => setState(() => _useTLS = value),
                  activeThumbColor: colors.primary,
                ),
              ),
              const Spacer(),
              Text(
                _useTLS ? 'wss://5443/ws' : 'ws://5280/ws',
                style: TextStyle(fontSize: 11, color: colors.textTertiary),
              ),
            ],
          ),
        ],
      ],
    );
  }

  /// 已连接时的横幅
  ///
  /// 基础组件：同步进度提示（同步中显示，否则隐藏）
  /// Debug 额外：同步/断开按钮
  Widget _buildConnectedBanner(ImColorScheme colors) {
    final syncProgressAsync = ref.watch(syncProgressProvider);

    return syncProgressAsync.when(
      data: (progress) {
        final bool isSyncing = progress.isSyncing;

        // 基础组件：非同步中且非 Debug 模式 → 隐藏
        if (!isSyncing && !DistConfig.shouldShowDebugFeatures) {
          return const SizedBox.shrink();
        }

        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: colors.primary.withValues(alpha: 0.1),
            border: Border(
              bottom: BorderSide(color: colors.divider, width: 0.5),
            ),
          ),
          child: Row(
            children: [
              // 基础组件：已连接图标或同步中转轮
              if (isSyncing) ...[
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation(colors.primary),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '正在同步消息...',
                  style: TextStyle(fontSize: 13, color: colors.textSecondary),
                ),
              ] else ...[
                Icon(Icons.check_circle, size: 16, color: colors.primary),
                const SizedBox(width: 8),
                Text(
                  '已连接',
                  style: TextStyle(fontSize: 13, color: colors.primary),
                ),
              ],

              const Spacer(),

              // Debug 额外：同步/断开按钮
              if (DistConfig.shouldShowDebugFeatures) ...[
                TextButton.icon(
                  onPressed: _triggerManualSync,
                  icon: Icon(Icons.sync, size: 16, color: colors.primary),
                  label: Text('同步', style: TextStyle(fontSize: 13, color: colors.primary)),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
                TextButton.icon(
                  onPressed: _disconnect,
                  icon: Icon(Icons.power_settings_new, size: 16, color: colors.error),
                  label: Text('断开', style: TextStyle(fontSize: 13, color: colors.error)),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ],
            ],
          ),
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
    );
  }

  /// 未连接时的横幅
  ///
  /// 基础组件：连接状态提示（微信风格）
  /// Debug 额外：登录表单
  Widget _buildDisconnectedBanner(
    ImConnectionState connectionState,
    ImColorScheme colors,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 基础组件：连接状态横幅（所有模式都显示）
        _buildConnectionStatusBanner(connectionState, colors),

        // Debug 额外：登录表单
        if (DistConfig.shouldShowDebugFeatures) _buildDebugLoginForm(connectionState, colors),
      ],
    );
  }

  /// 基础连接状态横幅（微信风格）
  ///
  /// 🔧 优化：显示更具体的错误信息和重连进度
  ///
  /// - 连接中：显示 "正在连接..." + 小转轮
  /// - 重连中：显示 "正在重新连接 (2/5)" + 小转轮
  /// - 断开/错误：根据错误类型显示具体提示
  /// - 点击后触发重连
  Widget _buildConnectionStatusBanner(
    ImConnectionState connectionState,
    ImColorScheme colors,
  ) {
    // 连接中/重连中：显示进度
    if (connectionState.isConnecting || connectionState.isReconnecting) {
      // 🔧 优化：显示重连进度
      final progressText = connectionState.reconnectProgressText ??
          (connectionState.isReconnecting ? '正在重新连接...' : '正在连接...');

      // 🔧 优化：在 Debug 模式下，重连时也显示错误码（上次失败的原因）
      final errorCodeSuffix = (DistConfig.shouldShowDebugFeatures && connectionState.errorCode != null)
          ? ' (${connectionState.errorCode})'
          : '';

      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: colors.warning.withValues(alpha: 0.1),
          border: Border(
            bottom: BorderSide(color: colors.divider, width: 0.5),
          ),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation(colors.warning),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '$progressText$errorCodeSuffix',
                style: TextStyle(fontSize: 13, color: colors.warning),
              ),
            ),
            // 🔧 优化：显示连接不稳定提示
            if (connectionState.isUnstable)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Icon(Icons.signal_cellular_connected_no_internet_4_bar,
                    size: 14, color: colors.warning),
              ),
          ],
        ),
      );
    }

    // 断开/错误状态：防抖后显示错误横幅
    // 防抖期间显示"连接恢复中"，避免短暂错误闪烁
    if (connectionState.hasError && !_shouldShowError) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: colors.warning.withValues(alpha: 0.1),
          border: Border(
            bottom: BorderSide(color: colors.divider, width: 0.5),
          ),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation(colors.warning),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              '连接恢复中...',
              style: TextStyle(fontSize: 13, color: colors.warning),
            ),
          ],
        ),
      );
    }

    // 🔧 优化：使用错误分类器获取用户友好的错误信息
    final errorInfo = ConnectionErrorClassifier.classify(
      reason: connectionState.disconnectReason,
      errorMessage: connectionState.errorMessage,
      errorCode: connectionState.errorCode,
    );

    // 获取图标
    final errorIcon = _getErrorIcon(errorInfo.type);

    // 获取本地化的错误消息
    final l10n = AppLocalizations.of(context);
    final (localizedMessage, localizedHint) = _getLocalizedErrorInfo(l10n, errorInfo.type);

    // 构建主消息和副消息
    // 🔧 优化：在 Debug 模式下显示错误码
    final errorCodeSuffix = (DistConfig.shouldShowDebugFeatures && connectionState.errorCode != null)
        ? ' (${connectionState.errorCode})'
        : '';
    final mainMessage = '$localizedMessage$errorCodeSuffix';
    final subMessage = connectionState.reconnectProgressText ?? localizedHint;

    return GestureDetector(
      // 不可重试时禁用点击
      onTap: errorInfo.canRetry ? _triggerReconnect : null,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: colors.error.withValues(alpha: 0.1),
          border: Border(
            bottom: BorderSide(color: colors.divider, width: 0.5),
          ),
        ),
        child: Row(
          children: [
            Icon(errorIcon, size: 16, color: colors.error),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    mainMessage,
                    style: TextStyle(fontSize: 13, color: colors.error),
                  ),
                  // 🔧 优化：显示副消息（重连进度或操作提示）
                  if (subMessage != null && subMessage.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subMessage,
                      style: TextStyle(
                        fontSize: 11,
                        color: colors.error.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            // 可重试时显示重试图标
            if (errorInfo.canRetry)
              Icon(Icons.refresh, size: 16, color: colors.error),
          ],
        ),
      ),
    );
  }

  /// 根据错误类型获取图标
  IconData _getErrorIcon(ConnectionErrorType type) {
    switch (type) {
      case ConnectionErrorType.network:
        return Icons.wifi_off;
      case ConnectionErrorType.authentication:
        return Icons.lock_outline;
      case ConnectionErrorType.server:
        return Icons.cloud_off;
      case ConnectionErrorType.conflict:
        return Icons.devices_other;
      case ConnectionErrorType.unstable:
        return Icons.signal_cellular_connected_no_internet_4_bar;
      case ConnectionErrorType.unknown:
        return Icons.error_outline;
    }
  }

  /// 根据错误类型获取本地化的错误消息和提示
  (String message, String? hint) _getLocalizedErrorInfo(AppLocalizations l10n, ConnectionErrorType type) {
    switch (type) {
      case ConnectionErrorType.network:
        return (l10n.networkError, l10n.tapToRetry);
      case ConnectionErrorType.authentication:
        return (l10n.sessionExpired, l10n.pleaseLoginAgain);
      case ConnectionErrorType.server:
        return (l10n.serverError, l10n.tapToRetry);
      case ConnectionErrorType.conflict:
        return (l10n.accountConflict, l10n.pleaseLoginAgain);
      case ConnectionErrorType.unstable:
        return (l10n.connectionUnstable, l10n.tapToRetry);
      case ConnectionErrorType.unknown:
        return (l10n.unknownError, l10n.tapToRetry);
    }
  }

  /// Debug 模式登录表单
  Widget _buildDebugLoginForm(
    ImConnectionState connectionState,
    ImColorScheme colors,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(
          bottom: BorderSide(color: colors.divider, width: 0.5),
        ),
      ),
      child: _buildLoginForm(colors),
    );
  }

  // Phase R10: _onConnectedSuccess() 逻辑已迁移到 ImLifecycleCoordinator
  // 见 data/coordinators/im_lifecycle_coordinator.dart

  /// 触发重连
  ///
  /// 用户点击"网络连接异常，点击重试"时调用
  /// 🔧 优化：直接重新初始化，获取新的 IM Token 进行连接
  /// 避免使用可能已过期的缓存 Token 尝试连接
  void _triggerReconnect() {
    imLog('🔄 [按钮点击] 重试按钮，重新初始化 IM 模块', tag: 'ConnectionBanner');
    // 直接重新初始化，走完整的 IM 登录授权流程
    // 这会调用 /api/v1/auth/im-token 获取新 Token
    _reinitializeImModule();
  }

  /// 重新初始化 IM 模块
  ///
  /// 当 retryConnection() 返回 false 时调用（组件已销毁）
  /// 通过 invalidate imModuleManagerProvider 触发重建
  void _reinitializeImModule() {
    imLog('🔄 重新初始化 IM 模块', tag: 'ConnectionBanner');
    try {
      // 强制重建 ImModuleManager，会触发重新初始化
      ref.invalidate(imModuleManagerProvider);
      imLogSuccess('IM 模块已重新初始化', tag: 'ConnectionBanner');
    } catch (e) {
      imLogError('重新初始化失败', tag: 'ConnectionBanner', error: e);
      if (mounted) {
        AppToast.error(context, '连接恢复失败，请重新登录');
      }
    }
  }

  /// 手动触发数据同步
  Future<void> _triggerManualSync() async {
    imLog('🔄 [按钮点击] 同步按钮', tag: 'ConnectionBanner');
    try {
      final syncOrchestrator = ref.read(dataSyncOrchestratorProvider);
      await syncOrchestrator.startSync();
      imLogSuccess('手动同步已触发', tag: 'ConnectionBanner');
    } catch (e) {
      imLogError('手动同步失败', tag: 'ConnectionBanner', error: e);
      if (mounted) {
        AppToast.error(context, '同步失败: $e');
      }
    }
  }

  /// 断开连接
  Future<void> _disconnect() async {
    imLog('⏹️ [按钮点击] 断开按钮', tag: 'ConnectionBanner');
    // Phase R10: 同步状态由 ImLifecycleCoordinator 管理
    await ref.read(connectionProvider.notifier).disconnect();
  }

  /// 切换认证方式
  Future<void> _toggleAuthMethod() async {
    final current = AppSettings.currentImAuthMethod;
    final next = current == ImAuthMethod.password
        ? ImAuthMethod.token
        : ImAuthMethod.password;

    await AppSettings.imAuthMethod.save(next);
    imLog('🔄 认证方式已切换: ${current.displayName} → ${next.displayName}', tag: 'ConnectionBanner');

    // 刷新 UI
    if (mounted) {
      setState(() {});
    }
  }

  /// 执行连接
  ///
  /// 直接使用当前登录用户的凭证，认证方式由 AppSettings.imAuthMethod 配置
  Future<void> _connect() async {
    imLog('🔗 [按钮点击] 连接按钮', tag: 'ConnectionBanner');

    // 从 ImSession 获取用户信息
    final session = ref.read(imSessionProvider);
    if (session == null || !session.isValid) {
      setState(() => _errorMessage = '请先登录业务系统');
      return;
    }

    final bareJid = session.userBareJid;
    final authMethod = AppSettings.currentImAuthMethod;
    imLog('使用 ${authMethod.displayName} 方式认证: $bareJid', tag: 'ConnectionBanner');

    setState(() {
      _isConnecting = true;
      _errorMessage = null;
    });

    String password;

    try {
      if (AppSettings.usePasswordAuth) {
        // MVP 方案：从 SecureStorage 读取存储的用户密码
        final secureStorage = ref.read(secureStorageServiceProvider);
        final storedPassword = await secureStorage.read(
          AuthRepositoryImpl.imAuthPasswordKey,
        );

        if (storedPassword == null || storedPassword.isEmpty) {
          setState(() {
            _errorMessage = '未找到登录凭证，请重新登录';
            _isConnecting = false;
          });
          return;
        }

        password = storedPassword;
        imLog('登录凭证获取成功（使用用户密码）', tag: 'ConnectionBanner');
      } else {
        // 正式方案：从服务器获取 IM Token
        final authDatasource = ref.read(authRemoteDatasourceProvider);
        final tokenResult = await authDatasource.getImToken();
        password = tokenResult.token;
        imLog('登录凭证获取成功（使用 IM Token）', tag: 'ConnectionBanner');
      }

      // 缓存用于手动重试
      ref.read(lastUsedImTokenProvider.notifier).state = password;
    } catch (e) {
      setState(() {
        _errorMessage = '获取登录凭证失败: $e';
        _isConnecting = false;
      });
      return;
    }

    try {
      final notifier = ref.read(connectionProvider.notifier);
      final result = await notifier.connect(
        userBareJid: bareJid,
        password: password,
        useTLS: _useTLS,
      );

      if (!result.success) {
        setState(() {
          _errorMessage = result.errorMessage ?? '连接失败';
          _isConnecting = false;
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = '连接异常: $e';
        _isConnecting = false;
      });
    } finally {
      if (mounted && _isConnecting) {
        setState(() => _isConnecting = false);
      }
    }
  }
}
