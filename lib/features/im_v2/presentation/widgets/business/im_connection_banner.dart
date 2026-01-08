import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/config/dist_config.dart';
import '../../../../../core/storage/secure_storage_service.dart';
import '../../../../../features/auth/data/repositories/auth_repository_impl.dart';
// MVP 临时方案：注释掉 authRemoteDatasourceProvider 导入
// TODO: 服务器 IM Token 支持修复后恢复
// import '../../../../../features/auth/di/auth_dependency_injection.dart';
import '../../../../../shared/widgets/overlay/overlay.dart';
import '../../providers/im_session_provider.dart';
import '../../../core/im_logger.dart';
import '../../../core/jid_helper.dart';
import '../../providers/connection_provider.dart' show connectionProvider, ImConnectionState;
import '../../providers/coordinator_providers.dart' show syncProgressProvider, dataSyncOrchestratorProvider;
import '../../providers/im_module_provider.dart' show imModuleManagerProvider;
import '../../theme/im_design_tokens.dart';

/// IM 连接状态横幅
///
/// 显示在会话列表顶部，用于：
/// - 显示当前连接状态（已连接/连接中/未连接/错误）
/// - 未连接时提供快速登录入口（仅 Debug 模式）
///
/// 设计说明:
/// - 输入用户 ID 后自动拼接 @domain（从 ImSession 获取）
/// - 密码从业务系统登录凭证获取
/// - 连接成功后自动隐藏
class ImConnectionBanner extends ConsumerStatefulWidget {
  const ImConnectionBanner({super.key});

  @override
  ConsumerState<ImConnectionBanner> createState() => _ImConnectionBannerState();
}

class _ImConnectionBannerState extends ConsumerState<ImConnectionBanner> {
  final _userIdController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isConnecting = false;
  String? _errorMessage;

  /// 是否使用 TLS（仅 Web 端显示开关）
  bool _useTLS = false; // 默认关闭，测试服务器通常用 ws

  /// 是否显示密码输入框（点击展开）
  bool _showPasswordField = false;

  /// 是否已自动填充过 Token
  bool _hasAutoFilledToken = false;

  /// 错误状态防抖：避免短暂错误闪烁
  /// - 错误状态需要持续超过此时间才显示
  /// - 解决后台回前台时的瞬间错误提示问题
  Timer? _errorDebounceTimer;
  bool _shouldShowError = false;
  static const _errorDebounceDelay = Duration(seconds: 2);

  @override
  void initState() {
    super.initState();

    // v20: 生命周期和网络监听已迁移到 ImLifecycleObserver
    // ImConnectionBanner 只负责显示状态和 Debug 登录表单

    // 使用 addPostFrameCallback 确保在 build 后执行
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        // 初始化默认值：优先使用 Auth 下发的 bareJid
        _initDefaultCredentials();
      }
    });
  }

  // v20: 生命周期和网络监听已迁移到 ImLifecycleObserver
  // ImConnectionBanner 只负责显示状态和 Debug 登录表单

  /// 初始化默认凭据
  ///
  /// 优先级：
  /// 1. ImSession 已初始化 → 使用 ImSession 的 nickname
  /// 2. Debug 模式 → 回退到 test1
  void _initDefaultCredentials() {
    final session = ref.read(imSessionProvider);
    if (session != null && session.isValid) {
      // 使用 ImSession 的 nickname（从业务系统获取）
      _userIdController.text = session.nickname;
      imLog('使用 ImSession 的 nickname: ${session.nickname}', tag: 'ConnectionBanner');
      return;
    }

    // 回退：非审核非 Release 模式默认填充 XMPP 测试账号
    if (DistConfig.shouldShowDebugFeatures) {
      _userIdController.text = 'test1';
      imLog('回退到测试账号: test1', tag: 'ConnectionBanner');
    }
  }

  /// Phase R27.1.1: 从 session 更新凭据（响应式）
  ///
  /// 监听 ImSession 变化，当 session 可用时自动更新表单
  /// 解决 hot reload 时 session 恢复导致的表单不同步问题
  void _updateCredentialsFromSession(ImSession? session) {
    if (session != null && session.isValid) {
      // 只在值不同时更新，避免不必要的 rebuild
      if (_userIdController.text != session.nickname) {
        // 使用 addPostFrameCallback 避免在 build 中修改状态
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _userIdController.text != session.nickname) {
            _userIdController.text = session.nickname;
            imLog('Session 变化，更新表单: ${session.nickname}', tag: 'ConnectionBanner');
          }
        });
      }
    } else if (_userIdController.text.isEmpty) {
      // Session 无效且表单为空时，回退到测试账号（仅 Debug 模式）
      if (DistConfig.shouldShowDebugFeatures) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _userIdController.text.isEmpty) {
            _userIdController.text = 'test1';
            imLog('Session 无效，回退到测试账号: test1', tag: 'ConnectionBanner');
          }
        });
      }
    }
  }

  @override
  void dispose() {
    // v20: 生命周期和网络监听已迁移到 ImLifecycleObserver
    // 取消错误防抖定时器
    _errorDebounceTimer?.cancel();
    _userIdController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final connectionState = ref.watch(connectionProvider);
    final colors = ImDesignTokens.colorSchemeOf(context);

    // Phase R27.1.1: 监听 session 变化，hot reload 后自动更新表单
    final session = ref.watch(imSessionProvider);
    _updateCredentialsFromSession(session);

    // Phase R10: 初始化逻辑已迁移到 ImLifecycleCoordinator
    // 协调器通过 EventBus 监听 ConnectionStateChanged 事件自动处理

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
  Widget _buildLoginForm(ImColorScheme colors) {
    final session = ref.watch(imSessionProvider);
    // 从 ImSession 获取 xmppDomain，未登录时显示占位符
    final xmppDomain = session?.xmppDomain ?? '(未登录)';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 用户 ID 输入行
        Row(
          children: [
            // 用户 ID 输入
            Expanded(
              child: SizedBox(
                height: 36,
                child: TextField(
                  controller: _userIdController,
                  enabled: !_isConnecting,
                  decoration: InputDecoration(
                    hintText: '用户 ID',
                    hintStyle: TextStyle(
                      color: colors.textTertiary,
                      fontSize: 14,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: colors.divider),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: colors.divider),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: colors.primary),
                    ),
                  ),
                  style: TextStyle(
                    fontSize: 14,
                    color: colors.textPrimary,
                  ),
                  onChanged: (_) {
                    if (_errorMessage != null) {
                      setState(() => _errorMessage = null);
                    }
                  },
                  onSubmitted: (_) => _connect(),
                ),
              ),
            ),
            const SizedBox(width: 8),
            // 域名后缀显示（从 ImSession 获取）
            Text(
              '@$xmppDomain',
              style: TextStyle(
                fontSize: 12,
                color: colors.textTertiary,
              ),
            ),
            const SizedBox(width: 8),
            // 展开/收起密码输入按钮
            IconButton(
              icon: Icon(
                _showPasswordField ? Icons.expand_less : Icons.key,
                size: 20,
                color: _showPasswordField ? colors.primary : colors.textSecondary,
              ),
              tooltip: _showPasswordField ? '收起' : '自定义密码',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              onPressed: _isConnecting
                  ? null
                  : () {
                      setState(() {
                        _showPasswordField = !_showPasswordField;
                        // 展开时自动填充缓存的 Token（仅首次）
                        if (_showPasswordField && !_hasAutoFilledToken) {
                          final cachedToken = ref.read(lastUsedImTokenProvider);
                          if (cachedToken != null && cachedToken.isNotEmpty) {
                            _passwordController.text = cachedToken;
                            _hasAutoFilledToken = true;
                            imLog('已自动填充缓存的 IM Token', tag: 'ConnectionBanner');
                          }
                        }
                      });
                    },
            ),
            // 连接按钮
            SizedBox(
              height: 36,
              child: ElevatedButton(
                onPressed: _isConnecting ? null : _connect,
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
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
        // 密码输入框（展开时显示）
        if (_showPasswordField) ...[
          const SizedBox(height: 8),
          SizedBox(
            height: 36,
            child: TextField(
              controller: _passwordController,
              enabled: !_isConnecting,
              obscureText: true,
              decoration: InputDecoration(
                hintText: '输入密码（留空则使用预设）',
                hintStyle: TextStyle(
                  color: colors.textTertiary,
                  fontSize: 14,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                prefixIcon: Icon(Icons.lock_outline, size: 18, color: colors.textSecondary),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: colors.divider),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: colors.divider),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: colors.primary),
                ),
              ),
              style: TextStyle(
                fontSize: 14,
                color: colors.textPrimary,
              ),
              onSubmitted: (_) => _connect(),
            ),
          ),
        ],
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
  /// - 连接中：显示 "正在连接..." + 小转轮
  /// - 断开/错误：显示 "网络连接异常，点击重试"（不显示技术错误）
  /// - 点击后触发重连
  Widget _buildConnectionStatusBanner(
    ImConnectionState connectionState,
    ImColorScheme colors,
  ) {
    // 连接中/重连中：显示进度
    if (connectionState.isConnecting || connectionState.isReconnecting) {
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
              connectionState.isReconnecting ? '正在重新连接...' : '正在连接...',
              style: TextStyle(fontSize: 13, color: colors.warning),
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

    // 断开/错误（防抖后）：显示可点击的错误横幅
    return GestureDetector(
      onTap: _triggerReconnect,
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
            Icon(Icons.wifi_off, size: 16, color: colors.error),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '网络连接异常，点击重试',
                style: TextStyle(fontSize: 13, color: colors.error),
              ),
            ),
            Icon(Icons.refresh, size: 16, color: colors.error),
          ],
        ),
      ),
    );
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
  void _triggerReconnect() {
    imLog('🔄 [按钮点击] 重试按钮', tag: 'ConnectionBanner');
    // 通过 ImModuleManager 触发重连
    final moduleManager = ref.read(imModuleManagerProvider);
    moduleManager.onAppResumed(); // 模拟应用回前台，触发重连逻辑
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

  /// 执行连接
  Future<void> _connect() async {
    imLog('🔗 [按钮点击] 连接按钮', tag: 'ConnectionBanner');
    final userId = _userIdController.text.trim();
    if (userId.isEmpty) {
      setState(() => _errorMessage = '请输入用户 ID');
      return;
    }

    // 从 ImSession 获取 xmppDomain（需要先登录业务系统）
    final session = ref.read(imSessionProvider);
    if (session == null || !session.isValid) {
      setState(() => _errorMessage = '请先登录业务系统');
      return;
    }
    final bareJid = session.buildJid(userId);

    // 获取密码的优先级：
    // 1. 手动输入的密码
    // 2. Auth 用户 → 从服务器获取 IM Token
    // 3. 预设配置的测试密码
    final manualPassword = _passwordController.text.trim();
    String? password;

    if (manualPassword.isNotEmpty) {
      // 使用手动输入的密码
      password = manualPassword;
      imLog('使用手动输入的密码', tag: 'ConnectionBanner');
    } else {
      // 检查是否使用当前登录用户的凭证（通过比较 bareJid）
      final sessionBareJid = session.userBareJid;

      if (JidHelper.equalsBareJid(bareJid, sessionBareJid)) {
        // =====================================================================
        // MVP 临时方案：使用用户登录密码替代 IM Token
        // TODO: 服务器 IM Token 支持修复后，恢复使用 getImToken()
        // =====================================================================
        imLog('检测到 ImSession 用户，正在获取登录凭证...', tag: 'ConnectionBanner');
        setState(() {
          _isConnecting = true;
          _errorMessage = null;
        });

        try {
          // MVP: 从 SecureStorage 读取存储的用户密码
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
          // 缓存用于手动重试
          ref.read(lastUsedImTokenProvider.notifier).state = password;
          imLog('登录凭证获取成功（MVP临时方案：使用用户密码）', tag: 'ConnectionBanner');

          // 原代码（IM Token 方案）- 服务器支持后恢复
          // final authDatasource = ref.read(authRemoteDatasourceProvider);
          // final tokenResult = await authDatasource.getImToken();
          // password = tokenResult.token;
        } catch (e) {
          setState(() {
            _errorMessage = '获取登录凭证失败: $e';
            _isConnecting = false;
          });
          return;
        }
      } else {
        // 非当前登录用户，需要手动输入密码
        setState(() => _errorMessage = '请点击🔑输入密码');
        return;
      }
    }

    setState(() {
      _isConnecting = true;
      _errorMessage = null;
      // Phase R10: 同步状态由 ImLifecycleCoordinator 管理
    });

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
      // 连接成功后的初始化操作会在 ref.listen() 回调中处理（_onConnectedSuccess）
      // 当 connectionProvider 状态变为 connected 时（session_start 事件后）触发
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
