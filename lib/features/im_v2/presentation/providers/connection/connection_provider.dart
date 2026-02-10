/// 连接状态 Provider
///
/// 职责：
/// - 管理 XMPP 连接状态
/// - 提供连接/断开操作（主要用于 Debug 工具）
/// - 监听连接状态变化（EventBus 驱动）
///
/// Phase R27 架构说明：
/// - **生产流程（响应式）**：Auth 登录 → im_module_provider 监听 → ImModuleManager 自动初始化和连接
/// - **Debug 流程（手动）**：im_connection_banner → connectionProvider.connect() → ImModuleManager
/// - connect() 方法会检查 ImModuleManager 状态，避免重复初始化
///
/// 架构位置（Phase R8 更新）：
/// ```
/// UI → ConnectionProvider.connect() → ConnectUseCase → ConnectionRepository
///                                                              ↓
///                                                    ConnectionRepositoryImpl
///                                                              ↓
///                                                       XmppConnection
///                                                              ↓
///                                                EventBus(ConnectionStateChanged)
///                                                              ↓
///                                                ConnectionProvider (状态更新)
/// ```
import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/monitoring/im_lifecycle_monitor.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/config/im_config.dart';
import 'package:arise_edx/features/im_v2/core/monitoring/im_metrics.dart';
import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/xmpp/xmpp_reconnect_manager.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import 'package:arise_edx/features/im_v2/domain/usecases/connection/connect_usecase.dart' show ConnectResult;
import 'package:arise_edx/features/im_v2/data/module/im_module_manager.dart';
import '../infrastructure/coordinator_providers.dart' show dataSyncOrchestratorProvider, mucRejoinHandlerProvider;
import '../message/messages_provider.dart' show currentConversationProvider;
import '../user/im_session_provider.dart' show imUserIdProvider;
import 'im_module_provider.dart' show imModuleManagerProvider, imEventBusProvider;

/// 连接状态数据
class ImConnectionState {
  final ConnectionState status;
  final String? errorMessage;
  final DateTime? lastConnectedAt;
  final int reconnectAttempts;

  /// 当前连接的 IM JID
  ///
  /// Phase 15.4: 用于 IM 账号切换时的数据隔离
  /// - 连接成功时设置
  /// - 断开连接时清空
  final String? connectedJid;

  /// 断开原因（仅在 disconnected/error 状态时有效）
  ///
  /// 用于 UI 显示不同的提示信息：
  /// - conflict: "您的账号在其他设备登录"
  /// - networkError: "网络连接异常，点击重试"
  final DisconnectReason? disconnectReason;

  // === 🔧 优化：扩展状态信息 ===

  /// 最大重连次数（用于显示重连进度）
  final int maxReconnectAttempts;

  /// 下次重连等待时间（秒）
  final int? nextRetryInSeconds;

  /// 是否为 Token 过期
  final bool isTokenExpired;

  /// 连接是否不稳定（心跳检测异常）
  final bool isUnstable;

  /// 错误码（仅在 error 状态时有效）
  ///
  /// 用于 Debug 模式显示具体的错误码，方便排查问题
  /// 例如：600004 (Token无效)、600010 (RefreshToken无效)
  final int? errorCode;

  const ImConnectionState({
    this.status = ConnectionState.disconnected,
    this.errorMessage,
    this.lastConnectedAt,
    this.reconnectAttempts = 0,
    this.connectedJid,
    this.disconnectReason,
    this.maxReconnectAttempts = 5,
    this.nextRetryInSeconds,
    this.isTokenExpired = false,
    this.isUnstable = false,
    this.errorCode,
  });

  ImConnectionState copyWith({
    ConnectionState? status,
    String? errorMessage,
    DateTime? lastConnectedAt,
    int? reconnectAttempts,
    String? connectedJid,
    bool clearConnectedJid = false,
    DisconnectReason? disconnectReason,
    bool clearDisconnectReason = false,
    int? maxReconnectAttempts,
    int? nextRetryInSeconds,
    bool clearNextRetry = false,
    bool? isTokenExpired,
    bool? isUnstable,
    int? errorCode,
    bool clearErrorCode = false,
  }) {
    return ImConnectionState(
      status: status ?? this.status,
      errorMessage: errorMessage,
      lastConnectedAt: lastConnectedAt ?? this.lastConnectedAt,
      reconnectAttempts: reconnectAttempts ?? this.reconnectAttempts,
      connectedJid: clearConnectedJid ? null : (connectedJid ?? this.connectedJid),
      disconnectReason: clearDisconnectReason ? null : (disconnectReason ?? this.disconnectReason),
      maxReconnectAttempts: maxReconnectAttempts ?? this.maxReconnectAttempts,
      nextRetryInSeconds: clearNextRetry ? null : (nextRetryInSeconds ?? this.nextRetryInSeconds),
      isTokenExpired: isTokenExpired ?? this.isTokenExpired,
      isUnstable: isUnstable ?? this.isUnstable,
      errorCode: clearErrorCode ? null : (errorCode ?? this.errorCode),
    );
  }

  bool get isConnected => status == ConnectionState.connected;
  bool get isConnecting => status == ConnectionState.connecting;
  bool get isReconnecting => status == ConnectionState.reconnecting;
  bool get hasError => status == ConnectionState.error;

  /// 是否为账号冲突（在其他设备登录）
  bool get isConflict => disconnectReason == DisconnectReason.conflict;

  /// 是否为认证失败（包括 Token 过期）
  bool get isAuthenticationFailed =>
      disconnectReason == DisconnectReason.authenticationFailed || isTokenExpired;

  /// 是否已达到最大重连次数
  bool get hasReachedMaxAttempts => reconnectAttempts >= maxReconnectAttempts;

  /// 重连进度文本（用于 UI 显示）
  String? get reconnectProgressText {
    if (isReconnecting) {
      return '正在重新连接 ($reconnectAttempts/$maxReconnectAttempts)';
    }
    if (hasError && nextRetryInSeconds != null && nextRetryInSeconds! > 0) {
      return '${nextRetryInSeconds}秒后重试 ($reconnectAttempts/$maxReconnectAttempts)';
    }
    if (hasError && hasReachedMaxAttempts) {
      return '自动重连已停止，点击手动重试';
    }
    return null;
  }
}

/// 连接状态 Provider
///
/// Phase 11.3: 集成 ConnectUseCase
///
/// 使用 StateNotifier 模式，支持：
/// - 初始化时自动订阅 EventBus
/// - 状态变化时自动通知 UI
/// - dispose 时自动取消订阅
/// - 提供 connect/disconnect 方法
///
/// Phase R10 架构优化:
/// - 初始化逻辑由 ImLifecycleCoordinator 统一管理
/// - ImLifecycleCoordinator 在 ImConnectionBanner 中激活
/// - 通过 EventBus 事件驱动，解耦连接与初始化
final connectionProvider =
    StateNotifierProvider<ConnectionNotifier, ImConnectionState>((ref) {
      // 使用可选的 EventBus，在 IM 模块 shutdown 后不会抛出异常
      final eventBus = ref.watch(imEventBusProvider);

      // EventBus 为 null 时（IM 模块已 shutdown），返回断开状态的 Notifier
      if (eventBus == null) {
        return ConnectionNotifier.disconnected(ref: ref);
      }

      return ConnectionNotifier(
        ref: ref,
        eventBus: eventBus,
      );
    });


/// 连接状态 Notifier
///
/// v23 重构：薄适配层，委托给 ImModuleManager
///
/// 职责（仅保留）：
/// - Riverpod StateNotifier 暴露状态给 UI
/// - 调用 ImModuleManager API
/// - 性能追踪 (InitPerformanceCollector)
/// - 状态映射 (ImModuleState → ConnectionState)
///
/// 已删除（委托给 ImModuleManager）：
/// - 6 阶段初始化逻辑
/// - 用户切换检测
/// - 组件创建代码
/// - 断开顺序控制
class ConnectionNotifier extends StateNotifier<ImConnectionState> {
  final Ref _ref;
  final EventBus? _eventBus;

  /// 连接状态变化订阅
  StreamSubscription<ConnectionStateChanged>? _connectionSubscription;

  /// 断开操作的 Completer，用于等待断开完成
  Completer<void>? _disconnectCompleter;

  /// ImModuleManager 状态订阅（v23 新增）
  StreamSubscription<ImModuleState>? _moduleStateSubscription;

  // === 🔧 优化：订阅更多事件 ===
  StreamSubscription<ImTokenExpiredEvent>? _tokenExpiredSubscription;
  StreamSubscription<ConnectionUnstable>? _unstableSubscription;

  ConnectionNotifier({
    required Ref ref,
    required EventBus eventBus,
  })  : _ref = ref,
        _eventBus = eventBus,
        super(const ImConnectionState()) {
    // 订阅连接状态变化事件
    _connectionSubscription = _eventBus!.on<ConnectionStateChanged>().listen(
      _handleConnectionStateChanged,
    );

    // 🔧 优化：订阅 Token 过期事件
    _tokenExpiredSubscription = _eventBus!.on<ImTokenExpiredEvent>().listen(
      _handleTokenExpired,
    );

    // 🔧 优化：订阅连接不稳定事件
    _unstableSubscription = _eventBus!.on<ConnectionUnstable>().listen(
      _handleConnectionUnstable,
    );
  }

  /// 创建一个断开状态的 Notifier（IM 模块已 shutdown 时使用）
  ///
  /// 不订阅任何事件，仅返回断开状态
  ConnectionNotifier.disconnected({
    required Ref ref,
  })  : _ref = ref,
        _eventBus = null,
        super(const ImConnectionState(status: ConnectionState.disconnected));

  /// 处理连接状态变化事件
  void _handleConnectionStateChanged(ConnectionStateChanged event) {
    imLog('收到 EventBus 事件 - ${event.state}', tag: 'ConnectionProvider');
    switch (event.state) {
      case ConnectionState.connected:
        imLog('状态更新为 connected', tag: 'ConnectionProvider');
        imLog('connectedJid = ${event.connectedJid}', tag: 'ConnectionProvider');
        // Phase 15.4: 记录已连接的 JID
        // 🔧 优化：清除错误标志
        state = state.copyWith(
          status: ConnectionState.connected,
          errorMessage: null,
          lastConnectedAt: DateTime.now(),
          reconnectAttempts: 0,
          connectedJid: event.connectedJid,
          clearDisconnectReason: true,
          clearNextRetry: true,
          isTokenExpired: false,
          isUnstable: false,
          clearErrorCode: true,
        );

        // v2.7.1 TODO: 保存当前用户信息到 ImUserCache
        // 由于 connectionProvider ↔ appDatabaseRequiredProvider 的循环依赖，
        // 此操作应移至 ImLifecycleCoordinator 或独立的 ref.listen 监听器中实现
        // 当前策略: 首次消息接收时会触发用户信息懒加载，自动填充缓存

      case ConnectionState.connecting:
        state = state.copyWith(
          status: ConnectionState.connecting,
          errorMessage: null,
          clearDisconnectReason: true,
        );

      case ConnectionState.reconnecting:
        state = state.copyWith(
          status: ConnectionState.reconnecting,
          reconnectAttempts: state.reconnectAttempts + 1,
        );

      case ConnectionState.disconnected:
        // Phase 15.4: 断开时清空 JID
        state = state.copyWith(
          status: ConnectionState.disconnected,
          errorMessage: event.errorMessage,
          clearConnectedJid: true,
          disconnectReason: event.disconnectReason,
          errorCode: event.errorCode,
        );

      case ConnectionState.error:
        state = state.copyWith(
          status: ConnectionState.error,
          errorMessage: event.errorMessage,
          disconnectReason: event.disconnectReason,
          errorCode: event.errorCode,
        );
    }
  }

  /// 🔧 优化：处理 Token 过期事件
  void _handleTokenExpired(ImTokenExpiredEvent event) {
    imLog('收到 Token 过期事件', tag: 'ConnectionProvider');
    state = state.copyWith(
      status: ConnectionState.error,
      errorMessage: '登录凭证已过期，请重新登录',
      isTokenExpired: true,
      disconnectReason: DisconnectReason.authenticationFailed,
      // 🔧 Token 过期使用 600004 错误码（与服务器错误码一致）
      errorCode: 600004,
    );
  }

  /// 🔧 优化：处理连接不稳定事件
  void _handleConnectionUnstable(ConnectionUnstable event) {
    imLog('收到连接不稳定事件: ${event.reason}', tag: 'ConnectionProvider');
    // 仅在已连接状态时标记不稳定
    if (state.isConnected) {
      state = state.copyWith(
        isUnstable: true,
      );
    }
  }

  /// 手动设置连接状态（用于测试或外部控制）
  void setStatus(ConnectionState status, {String? errorMessage}) {
    state = state.copyWith(status: status, errorMessage: errorMessage);
  }

  // ===========================================================================
  // Phase 11.3: connect/disconnect 方法
  // ===========================================================================

  /// 连接到 XMPP 服务器
  ///
  /// v23 重构：委托给 ImModuleManager
  /// Phase R27: 兼容响应式架构和 Debug 工具手动连接
  ///
  /// 使用场景：
  /// 1. **Debug 工具手动连接**（im_connection_banner.dart）
  ///    - 开发测试时手动触发连接
  ///    - 会检查 ImModuleManager 状态，避免重复初始化
  /// 2. **历史兼容**（旧代码可能仍调用此方法）
  ///
  /// 流程：
  /// 1. 获取 ImModuleManager
  /// 2. 检查是否已初始化（Phase R27 防止重复）
  /// 3. 如需要，调用 initialize()（创建 Layer 0-6 组件）
  /// 4. 调用 connect()（建立 XMPP 连接）
  ///
  /// ⚠️ 注意：
  /// - Phase R27 响应式架构下，正常登录流程由 im_module_provider 自动处理
  /// - 本方法主要用于 Debug 工具，生产环境不应手动调用
  ///
  /// [resource] XMPP 资源名，默认根据平台自动设置
  /// [useTLS] 是否使用 TLS（仅 Web 端有效）
  Future<ConnectResult> connect({
    required String userBareJid,
    required String password,
    String? resource,
    bool useTLS = true,
  }) async {
    final effectiveResource = resource ?? ImConfig.platformResource;

    // 等待正在进行的断开操作完成
    if (_disconnectCompleter != null) {
      imLog('⏳ 等待断开操作完成...', tag: 'ConnectionProvider');
      try {
        await _disconnectCompleter!.future.timeout(
          const Duration(seconds: 10),
          onTimeout: () {
            imLogWarn('断开操作超时（10s），继续尝试连接', tag: 'ConnectionProvider');
          },
        );
      } catch (e) {
        imLogWarn('等待断开时出错: $e', tag: 'ConnectionProvider');
      }
      imLog('✅ 断开操作已完成，继续连接', tag: 'ConnectionProvider');
    }

    // 性能追踪
    final perfCollector = _ref.read(initPerformanceProvider);
    perfCollector.startInit();

    // 获取 ImModuleManager
    final moduleManager = _ref.read(imModuleManagerProvider);

    // 检查 ImSession
    final userId = _ref.read(imUserIdProvider);
    if (userId <= 0) {
      perfCollector.endInit(success: false, errorMessage: 'ImSession 未初始化');
      return ConnectResult.failure('ImSession 未初始化，请先调用 ImSession.initialize()');
    }

    try {
      // Phase R27: 检查 ImModuleManager 状态，避免重复初始化
      // 场景：用户已通过 Auth 登录（触发 Phase R27 自动初始化），然后使用 Debug 工具手动连接
      final currentState = moduleManager.state;
      final alreadyInitialized = currentState == ImModuleState.initialized ||
          currentState == ImModuleState.connecting ||
          currentState == ImModuleState.connected;

      if (alreadyInitialized) {
        imLog('⏭️ ImModuleManager 已初始化 (state=$currentState)，跳过 Phase 1',
            tag: 'ConnectionProvider');
      } else {
        // Phase 1: 初始化 ImModuleManager（创建 Layer 0-6 组件）
        perfCollector.startPhase(InitPhase.dbPreCreate);
        imLog('🚀 Phase 1: 初始化 ImModuleManager...', tag: 'ConnectionProvider');

        // 🔧 Phase R26: 在 ImModuleManager.initialize() 之后再读取 dataSyncOrchestratorProvider
        // 原因：
        // 1. ImModuleManager.initialize() 会通过 databaseFactory 读取 appDatabaseRequiredProvider
        // 2. 这确保了数据库已经初始化（imUserIdProvider 已设置，appDatabaseProvider 已创建数据库）
        // 3. dataSyncOrchestratorProvider 依赖数据库（conversationsDaoProvider 等），必须在数据库就绪后读取
        //
        // 旧方案（错误）：在 initialize() 之前读取 dataSyncOrchestrator，导致 StateError
        // 新方案（正确）：在回调中延迟读取，此时数据库已就绪
        final initSuccess = await moduleManager.initialize(ImModuleInitParams(
          userId: userId,
          userBareJid: userBareJid,
          isActiveConversation: (conversationBareJid) {
            // 检查用户是否正在查看该会话
            final currentConversation = _ref.read(currentConversationProvider);
            return currentConversation != null &&
                currentConversation.toLowerCase() == conversationBareJid.toLowerCase();
          },
          onConnectedCallback: () async {
            imLog('✅ 连接成功回调，启动数据同步', tag: 'ConnectionProvider');

            // 🔧 确保 MucRejoinHandler 启动（监听群加入事件，触发 MAM 同步）
            // MucRejoinHandler 监听 self-presence 事件（status code 110），
            // 当检测到自己成功加入群聊时，调用 MamManager.onRoomJoined() 执行待处理的 MAM 请求
            _ref.read(mucRejoinHandlerProvider);

            // 在回调中读取 dataSyncOrchestrator（此时数据库已就绪）
            final dataSyncOrchestrator = _ref.read(dataSyncOrchestratorProvider);
            await dataSyncOrchestrator.startSync();
          },
          onDisconnectedCallback: () async {
            imLog('🔌 断开连接回调，停止数据同步', tag: 'ConnectionProvider');
            // 在回调中读取 dataSyncOrchestrator（此时数据库已就绪）
            final dataSyncOrchestrator = _ref.read(dataSyncOrchestratorProvider);
            await dataSyncOrchestrator.stopSync();
          },
        ));

        perfCollector.endPhase(InitPhase.dbPreCreate);

        if (!initSuccess) {
          perfCollector.endInit(success: false, errorMessage: '模块初始化失败');
          return ConnectResult.failure('ImModuleManager 初始化失败');
        }

        imLog('✅ Phase 1: ImModuleManager 初始化完成', tag: 'ConnectionProvider');
      }

      // Phase 2: 建立 XMPP 连接
      perfCollector.startPhase(InitPhase.xmppConnect);
      imLog('🚀 Phase 2: 建立 XMPP 连接...', tag: 'ConnectionProvider');

      final fullJid = '$userBareJid/$effectiveResource';
      // 构建 WebSocket URL（与 ConnectionRepositoryImpl 逻辑一致）
      final websocketUrl = _buildDefaultWebsocketUrl(userBareJid, useTLS: useTLS);

      final connectSuccess = await moduleManager.connect(ImConnectParams(
        fullJid: fullJid,
        password: password,
        websocketUrl: websocketUrl,
      ));

      perfCollector.endPhase(InitPhase.xmppConnect);

      if (connectSuccess) {
        imLog('✅ Phase 2: XMPP 连接成功', tag: 'ConnectionProvider');
        // endInit() 将在 DataSyncOrchestrator.startSync() 完成后调用
        return ConnectResult.success();
      } else {
        perfCollector.endInit(success: false, errorMessage: '连接失败');
        return ConnectResult.failure('XMPP 连接失败');
      }
    } catch (e, stack) {
      perfCollector.endInit(success: false, errorMessage: e.toString());
      imLogError('连接异常', tag: 'ConnectionProvider', error: e, stackTrace: stack);
      return ConnectResult.failure(e.toString());
    }
  }

  /// 断开 XMPP 连接
  ///
  /// v23 重构：委托给 ImModuleManager.shutdown()
  ///
  /// ImModuleManager 内部按 Layer 6-0 逆序销毁：
  /// 1. 停止 Handler 层
  /// 2. 断开 XMPP 连接
  /// 3. 销毁 Receiver 和 Processor
  /// 4. 刷新并关闭 PersistenceQueue
  /// 5. 关闭数据库
  /// 6. 销毁 EventBus
  ///
  /// 使用 Completer 跟踪断开状态，让 connect() 可以等待
  Future<void> disconnect() async {
    // 创建断开操作的 Completer
    _disconnectCompleter = Completer<void>();

    // 开始断开操作追踪
    final monitor = ImLifecycleMonitor.instance;
    monitor.startDisconnect();

    imLog('⚡ 开始断开操作（委托给 ImModuleManager）...', tag: 'ConnectionProvider');
    final totalStopwatch = Stopwatch()..start();

    try {
      // 获取 ImModuleManager
      final moduleManager = _ref.read(imModuleManagerProvider);

      // 委托给 ImModuleManager.shutdown()
      // 内部会按正确顺序关闭所有组件
      await moduleManager.shutdown();

      totalStopwatch.stop();
      monitor.endDisconnect();

      imLogSuccess(
        '⚡ 断开完成 (${totalStopwatch.elapsedMilliseconds}ms)',
        tag: 'ConnectionProvider',
      );
    } catch (e) {
      totalStopwatch.stop();
      monitor.endDisconnect(error: e.toString());
      imLogError('断开操作失败', tag: 'ConnectionProvider', error: e);
      rethrow;
    } finally {
      // 标记断开完成
      _disconnectCompleter?.complete();
      _disconnectCompleter = null;
    }
  }

  /// 构建默认 WebSocket URL
  ///
  /// 与 ConnectionRepositoryImpl._buildDefaultWebsocketUrl 逻辑一致
  String _buildDefaultWebsocketUrl(String bareJid, {bool useTLS = true}) {
    final domain = JidHelper.getJidDomain(bareJid);

    if (kIsWeb) {
      // Web 端：需要完整 WebSocket URL
      // ejabberd: ws://5280/ws (非加密) 或 wss://5443/ws (加密)
      final protocol = useTLS ? 'wss' : 'ws';
      final port = useTLS ? 5443 : 5280;
      return '$protocol://$domain:$port/ws';
    } else {
      // Native 端：whixp 只需要域名
      // 自动使用 TCP 5222 端口 + STARTTLS
      return domain;
    }
  }

  @override
  void dispose() {
    // 取消订阅
    _connectionSubscription?.cancel();
    _moduleStateSubscription?.cancel();
    _tokenExpiredSubscription?.cancel();
    _unstableSubscription?.cancel();
    super.dispose();
  }
}

// ===========================================================================
// 已连接的 IM JID Provider
// ===========================================================================

/// 已连接的 IM JID Provider
///
/// 提供当前 XMPP 连接的 JID，用于：
/// - 数据库隔离（不同 IM 账号使用不同数据）
/// - UI 显示当前登录的 IM 账号
/// - 判断消息是否为自己发送
///
/// 返回值：
/// - 已连接: 返回 JID 字符串（如 "user1@localhost"）
/// - 未连接: 返回 null
///
/// 使用方式：
/// ```dart
/// final imJid = ref.watch(connectedImJidProvider);
/// if (imJid != null) {
///   // 已连接，显示 IM 内容
/// } else {
///   // 未连接，显示登录界面
/// }
/// ```
///
/// Phase R9 简化: 直接从 connectionProvider 派生
/// 单一数据源，避免双监听器竞态问题
///
/// ⭐ 返回规范化的 bare JID（不含 resource）
/// XMPP 连接使用 fullJid (user@domain/resource)，但业务层使用 bareJid (user@domain)
final connectedImJidProvider = Provider<String?>((ref) {
  final connectionState = ref.watch(connectionProvider);
  final connectedJid = connectionState.connectedJid;
  if (connectedJid == null) return null;

  // ⭐ 规范化为 bare JID：移除 resource 部分并小写化
  return JidHelper.normalizeBareJid(connectedJid);
});
