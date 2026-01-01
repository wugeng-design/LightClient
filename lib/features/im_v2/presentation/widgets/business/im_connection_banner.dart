import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/config/app_review_config.dart';
import '../../../../../core/storage/secure_storage_service.dart';
import '../../../../../features/auth/data/repositories/auth_repository_impl.dart';
// MVP 临时方案：注释掉 authRemoteDatasourceProvider 导入
// TODO: 服务器 IM Token 支持修复后恢复
// import '../../../../../features/auth/di/auth_dependency_injection.dart';
import '../../../../../shared/widgets/overlay/overlay.dart';
import '../../providers/im_session_provider.dart';
import '../../../core/im_config.dart';
import '../../../core/im_logger.dart';
import '../../../core/jid_helper.dart';
import '../../../domain/events/im_event.dart' show AppResumedEvent, NetworkRestoredEvent;
import '../../providers/connection_provider.dart';
import '../../providers/repository_providers.dart' show xmppConnectionProvider;
import '../../../data/datasources/xmpp_reconnect_manager.dart' show DisconnectReason;
import '../../providers/coordinator_providers.dart'
    show syncProgressProvider, dataSyncCoordinatorProvider, imLifecycleCoordinatorProvider;
import '../../theme/im_design_tokens.dart';

/// IM 连接状态横幅
///
/// 显示在会话列表顶部，用于：
/// - 显示当前连接状态（已连接/连接中/未连接/错误）
/// - 未连接时提供快速登录入口（仅 Debug 模式）
///
/// 设计说明:
/// - 输入用户 ID 后自动拼接 @domain
/// - 密码从 ImConfig.debugCredentials 自动查找
/// - 连接成功后自动隐藏
class ImConnectionBanner extends ConsumerStatefulWidget {
  const ImConnectionBanner({super.key});

  @override
  ConsumerState<ImConnectionBanner> createState() => _ImConnectionBannerState();
}

class _ImConnectionBannerState extends ConsumerState<ImConnectionBanner>
    with WidgetsBindingObserver {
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

  /// Phase R15: 上次进入后台的时间
  DateTime? _lastPausedTime;

  /// Phase R15: 后台超时阈值（超过此时间回前台需要验证连接）
  static const _backgroundThreshold = Duration(seconds: 30);

  /// Phase R15: 网络连接监听订阅
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;

  /// Phase R15: 上次网络状态是否断开
  bool _wasDisconnected = false;

  /// 错误状态防抖：避免短暂错误闪烁
  /// - 错误状态需要持续超过此时间才显示
  /// - 解决后台回前台时的瞬间错误提示问题
  Timer? _errorDebounceTimer;
  bool _shouldShowError = false;
  static const _errorDebounceDelay = Duration(seconds: 2);

  @override
  void initState() {
    super.initState();

    // Phase R15: 注册生命周期监听
    WidgetsBinding.instance.addObserver(this);

    // Phase R10: 激活 ImLifecycleCoordinator
    // 协调器通过 EventBus 监听连接状态变化，自动处理初始化和清理
    // 使用 addPostFrameCallback 确保在 build 后执行
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(imLifecycleCoordinatorProvider);
        imLog('ImLifecycleCoordinator 已激活', tag: 'ConnectionBanner');

        // 初始化默认值：优先使用 Auth 下发的 bareJid
        _initDefaultCredentials();
      }
    });

    // Phase R15: 监听网络连接状态变化
    _connectivitySubscription = Connectivity().onConnectivityChanged.listen(
      _onConnectivityChanged,
    );
  }

  /// Phase R15: 应用生命周期变化回调
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.inactive:
        // 记录进入后台时间
        _lastPausedTime = DateTime.now();
        imLog('应用进入后台', tag: 'Lifecycle');

      case AppLifecycleState.resumed:
        // 从后台回前台
        _onAppResumed();

      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
        // 忽略
        break;
    }
  }

  /// Phase R15: 从后台回前台时验证连接
  void _onAppResumed() {
    // 详细日志: 生命周期事件
    imLog(
      '╔═══════════════════════════════════════════════════════════════',
      tag: 'Lifecycle',
    );
    imLog('║ [L6:Lifecycle] 📱 应用回到前台 (AppLifecycleState.resumed)', tag: 'Lifecycle');

    // 检查后台停留时间
    final lastPaused = _lastPausedTime;
    final elapsed = lastPaused != null
        ? DateTime.now().difference(lastPaused)
        : Duration.zero;

    final connectionState = ref.read(connectionProvider);
    imLog(
      '║ 状态快照: '
      'bgTime=${elapsed.inSeconds}s | '
      'connState=${connectionState.status.name} | '
      'isConnected=${connectionState.isConnected} | '
      'threshold=${_backgroundThreshold.inSeconds}s',
      tag: 'Lifecycle',
    );

    if (!connectionState.isConnected) {
      // 后台时连接已断开，触发重连
      imLog(
        '║ ⚠️ 检测: 后台期间连接已断开',
        tag: 'Lifecycle',
      );
      imLog(
        '║ 决策: 触发重连 (reason=appResumed) | '
        '恢复策略: 重建完整连接 L1→L5',
        tag: 'Lifecycle',
      );
      imLog('╚═══════════════════════════════════════════════════════════════', tag: 'Lifecycle');
      _triggerReconnect();
      return;
    }

    // 已连接状态，检查是否需要验证
    if (elapsed > _backgroundThreshold) {
      // 超过阈值，验证连接是否还有效
      imLog(
        '║ ⚠️ 检测: 后台停留超过阈值 (${elapsed.inSeconds}s > ${_backgroundThreshold.inSeconds}s)',
        tag: 'Lifecycle',
      );
      imLog(
        '║ 决策: 验证连接 (发送 AppResumedEvent) | '
        '恢复策略: 发送 Ping 验证，失败则重连',
        tag: 'Lifecycle',
      );
      imLog('╚═══════════════════════════════════════════════════════════════', tag: 'Lifecycle');
      _verifyConnectionAfterResume();
    } else {
      imLog(
        '║ ✅ 检测: 后台时间短 (${elapsed.inSeconds}s <= ${_backgroundThreshold.inSeconds}s)，连接可能仍有效',
        tag: 'Lifecycle',
      );
      imLog('║ 决策: 无需操作', tag: 'Lifecycle');
      imLog('╚═══════════════════════════════════════════════════════════════', tag: 'Lifecycle');
    }
  }

  /// 触发 XMPP 重连
  void _triggerReconnect() {
    try {
      imLog('[L6:Lifecycle] 调用 xmppConnection.scheduleReconnect(appResumed)...', tag: 'Lifecycle');
      final xmppConnection = ref.read(xmppConnectionProvider);
      xmppConnection.scheduleReconnect(reason: DisconnectReason.appResumed);
      imLog('[L6:Lifecycle] scheduleReconnect 调用完成', tag: 'Lifecycle');
    } catch (e) {
      imLogError('[L6:Lifecycle] 触发重连失败', tag: 'Lifecycle', error: e);
    }
  }

  /// Phase R15: 验证连接（后台回前台/网络恢复时调用）
  Future<void> _verifyConnectionAfterResume() async {
    try {
      final eventBus = ref.read(eventBusProvider);

      // 发送事件通知 XmppConnection 验证连接
      imLog('[L6:Lifecycle] 发送 AppResumedEvent → XmppConnection 将验证连接...', tag: 'Lifecycle');
      eventBus.emit(AppResumedEvent());
    } catch (e) {
      imLogError('[L6:Lifecycle] 发送 AppResumedEvent 失败', tag: 'Lifecycle', error: e);
    }
  }

  /// Phase R15: 网络连接状态变化回调
  void _onConnectivityChanged(List<ConnectivityResult> results) {
    final hasConnection = results.isNotEmpty &&
        results.any((r) => r != ConnectivityResult.none);

    imLog('网络状态变化: $results, hasConnection=$hasConnection', tag: 'Network');

    if (!hasConnection) {
      // 记录断开状态
      _wasDisconnected = true;
      imLog('网络断开', tag: 'Network');
      return;
    }

    // 网络恢复
    if (_wasDisconnected) {
      _wasDisconnected = false;
      imLog('网络恢复，检查 IM 连接状态...', tag: 'Network');

      // 检查当前是否已连接
      final connectionState = ref.read(connectionProvider);
      if (connectionState.isConnected) {
        // 已连接状态，发送事件验证连接是否真的可用
        _verifyConnectionAfterNetworkRestored();
      } else {
        // 未连接，触发重连
        imLog('网络恢复但 IM 未连接，触发重连...', tag: 'Network');
        _triggerReconnect();
      }
    }
  }

  /// Phase R15: 网络恢复后验证连接
  Future<void> _verifyConnectionAfterNetworkRestored() async {
    try {
      final eventBus = ref.read(eventBusProvider);

      // 发送事件通知 XmppConnection 验证连接
      eventBus.emit(NetworkRestoredEvent());
      imLog('已发送 NetworkRestoredEvent，等待连接验证...', tag: 'Network');
    } catch (e) {
      imLogError('网络恢复后验证连接失败', tag: 'Network', error: e);
    }
  }

  /// 初始化默认凭据
  ///
  /// 优先级：
  /// 1. ImSession 已初始化 → 使用 ImSession 的 bareJid（提取 localpart 作为用户 ID）
  /// 2. Debug 模式 → 回退到 test1
  void _initDefaultCredentials() {
    final session = ref.read(imSessionProvider);
    if (session != null && session.isValid) {
      // 从 bareJid 提取 localpart 作为用户 ID
      final bareJid = session.userBareJid;
      final localpart = JidHelper.getJidLocalpart(bareJid);
      if (localpart != null && localpart.isNotEmpty) {
        _userIdController.text = localpart;
        imLog('使用 ImSession 的 JID localpart: $localpart', tag: 'ConnectionBanner');
        return;
      }
    }

    // 回退：非审核非 Release 模式默认填充 XMPP 测试账号
    if (AppReviewConfig.shouldShowDebugFeatures) {
      _userIdController.text = 'test1';
      imLog('回退到测试账号: test1', tag: 'ConnectionBanner');
    }
  }

  @override
  void dispose() {
    // Phase R15: 移除生命周期监听
    WidgetsBinding.instance.removeObserver(this);
    // Phase R15: 取消网络连接监听
    _connectivitySubscription?.cancel();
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
    final config = ref.read(imConfigProvider);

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
            // 域名后缀显示
            Text(
              '@${config.xmppDomain}',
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
                          valueColor:
                              AlwaysStoppedAnimation<Color>(Colors.white),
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
                  onChanged: _isConnecting
                      ? null
                      : (value) => setState(() => _useTLS = value),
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
        // Debug 提示（仅非审核非 Release 模式）
        if (AppReviewConfig.shouldShowDebugFeatures) ...[
          const SizedBox(height: 4),
          Text(
            '预设账号: ${config.debugCredentials.keys.join(', ')}',
            style: TextStyle(fontSize: 11, color: colors.textTertiary),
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
        if (!isSyncing && !AppReviewConfig.shouldShowDebugFeatures) {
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
              if (AppReviewConfig.shouldShowDebugFeatures) ...[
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
        if (AppReviewConfig.shouldShowDebugFeatures)
          _buildDebugLoginForm(connectionState, colors),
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

  /// 手动触发数据同步
  Future<void> _triggerManualSync() async {
    imLog('🔄 [按钮点击] 同步按钮', tag: 'ConnectionBanner');
    try {
      // v2.7.1: DataSyncCoordinator 现在是同步 Provider
      final coordinator = ref.read(dataSyncCoordinatorProvider);
      await coordinator.startSync();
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

    final config = ref.read(imConfigProvider);
    final bareJid = config.buildJid(userId);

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
      // 检查是否是 ImSession 用户（通过比较 bareJid）
      final session = ref.read(imSessionProvider);
      final sessionBareJid = session?.userBareJid;

      if (session != null &&
          session.isValid &&
          sessionBareJid != null &&
          JidHelper.equalsBareJid(bareJid, sessionBareJid)) {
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
        // 非 ImSession 用户，尝试从预设配置获取密码
        password = config.getDebugPassword(userId);
        if (password == null) {
          setState(() => _errorMessage = '未找到预设密码，请点击🔑输入密码');
          return;
        }
        imLog('使用预设密码', tag: 'ConnectionBanner');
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
