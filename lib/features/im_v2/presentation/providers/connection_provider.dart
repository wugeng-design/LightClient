/// 连接状态 Provider
///
/// 职责：
/// - 管理 XMPP 连接状态
/// - 提供连接/断开操作
/// - 监听连接状态变化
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

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:arise_edx/features/im_v2/core/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/im_environment.dart';
import 'package:arise_edx/features/im_v2/core/im_lifecycle_monitor.dart';
import 'package:arise_edx/features/im_v2/core/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/im_config.dart';
import 'package:arise_edx/features/im_v2/core/im_metrics.dart';
import 'package:arise_edx/features/im_v2/core/jid_helper.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import 'package:arise_edx/features/im_v2/domain/usecases/connect_usecase.dart';
import 'package:arise_edx/features/im_v2/domain/repositories/connection_repository.dart';
import 'usecase_providers.dart';
import 'conversation_provider.dart' show closeDatabase, appDatabaseProvider;
import 'coordinator_providers.dart' show persistenceQueueProvider, dataSyncOrchestratorProvider, imLifecycleCoordinatorProvider;
import 'im_session_provider.dart' show imUserBareJidProvider, imUserIdProvider;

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

  const ImConnectionState({
    this.status = ConnectionState.disconnected,
    this.errorMessage,
    this.lastConnectedAt,
    this.reconnectAttempts = 0,
    this.connectedJid,
  });

  ImConnectionState copyWith({
    ConnectionState? status,
    String? errorMessage,
    DateTime? lastConnectedAt,
    int? reconnectAttempts,
    String? connectedJid,
    bool clearConnectedJid = false,
  }) {
    return ImConnectionState(
      status: status ?? this.status,
      errorMessage: errorMessage,
      lastConnectedAt: lastConnectedAt ?? this.lastConnectedAt,
      reconnectAttempts: reconnectAttempts ?? this.reconnectAttempts,
      connectedJid: clearConnectedJid ? null : (connectedJid ?? this.connectedJid),
    );
  }

  bool get isConnected => status == ConnectionState.connected;
  bool get isConnecting => status == ConnectionState.connecting;
  bool get isReconnecting => status == ConnectionState.reconnecting;
  bool get hasError => status == ConnectionState.error;
}

/// EventBus Provider
///
/// 提供全局 EventBus 实例
///
/// Phase 15.1: 监听 imUserBareJidProvider 确保业务用户切换时重建
/// 避免旧用户的事件残留在 EventBus 中
final eventBusProvider = Provider<EventBus>((ref) {
  // 监听业务用户变化，用户切换时 EventBus 会被重建
  ref.watch(imUserBareJidProvider);

  final eventBus = EventBus();

  ref.onDispose(() {
    eventBus.dispose();
  });

  return eventBus;
});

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
      final eventBus = ref.watch(eventBusProvider);
      final connectUseCase = ref.watch(connectUseCaseProvider);
      final connectionRepository = ref.watch(connectionRepositoryProvider);

      return ConnectionNotifier(
        ref: ref,
        eventBus: eventBus,
        connectUseCase: connectUseCase,
        connectionRepository: connectionRepository,
      );
    });


/// 连接状态 Notifier
///
/// Phase R8: 使用 ConnectionRepository 管理连接
class ConnectionNotifier extends StateNotifier<ImConnectionState> {
  final Ref _ref;
  final EventBus _eventBus;
  final ConnectUseCase? _connectUseCase;
  final ConnectionRepository? _connectionRepository;

  /// 连接状态变化订阅
  StreamSubscription<ConnectionStateChanged>? _connectionSubscription;

  /// 断开操作的 Completer，用于等待断开完成
  Completer<void>? _disconnectCompleter;

  ConnectionNotifier({
    required Ref ref,
    required EventBus eventBus,
    ConnectUseCase? connectUseCase,
    ConnectionRepository? connectionRepository,
  })  : _ref = ref,
        _eventBus = eventBus,
        _connectUseCase = connectUseCase,
        _connectionRepository = connectionRepository,
        super(const ImConnectionState()) {
    // 订阅连接状态变化事件
    _connectionSubscription = _eventBus.on<ConnectionStateChanged>().listen(
      _handleConnectionStateChanged,
    );
  }

  /// 处理连接状态变化事件
  void _handleConnectionStateChanged(ConnectionStateChanged event) {
    imLog('收到 EventBus 事件 - ${event.state}', tag: 'ConnectionProvider');
    switch (event.state) {
      case ConnectionState.connected:
        imLog('状态更新为 connected', tag: 'ConnectionProvider');
        imLog('connectedJid = ${event.connectedJid}', tag: 'ConnectionProvider');
        // Phase 15.4: 记录已连接的 JID
        state = state.copyWith(
          status: ConnectionState.connected,
          errorMessage: null,
          lastConnectedAt: DateTime.now(),
          reconnectAttempts: 0,
          connectedJid: event.connectedJid,
        );

        // v2.7.1 TODO: 保存当前用户信息到 ImUserCache
        // 由于 connectionProvider ↔ appDatabaseRequiredProvider 的循环依赖，
        // 此操作应移至 ImLifecycleCoordinator 或独立的 ref.listen 监听器中实现
        // 当前策略: 首次消息接收时会触发用户信息懒加载，自动填充缓存

      case ConnectionState.connecting:
        state = state.copyWith(
          status: ConnectionState.connecting,
          errorMessage: null,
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
        );

      case ConnectionState.error:
        state = state.copyWith(
          status: ConnectionState.error,
          errorMessage: event.errorMessage,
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
  /// Phase 11.3: 使用 ConnectUseCase
  ///
  /// v24 严格初始化顺序：
  /// - Phase 1: 检查 ImSession（确保 userId 有效）
  /// - Phase 2: 创建数据库（基于 userId 路径）
  /// - Phase 3: 初始化 PersistenceQueue
  /// - Phase 4: 激活 ImLifecycleCoordinator（EventBus 监听器就绪）
  /// - Phase 5: 准备 IM 环境
  /// - Phase 6: 开始 XMPP 连接
  ///
  /// Phase 5: 初始化性能测量
  /// - 开始总计时
  /// - 记录 DB 预创建和 XMPP 连接阶段耗时
  ///
  /// 连接保护：
  /// - 如果有进行中的断开操作，等待其完成
  /// - 如果当前连接的用户与新用户不同，先断开旧连接
  /// - 确保数据库缓存已清空，避免文件冲突
  ///
  /// [resource] XMPP 资源名，默认根据平台自动设置
  /// - iOS: 'iphone', Android: 'android', macOS: 'mac', Web: 'web' 等
  ///
  /// [useTLS] 是否使用 TLS（仅 Web 端有效）
  /// - Web: true → wss://5443/ws, false → ws://5280/ws
  /// - Native: 忽略，始终使用 TCP 5222
  Future<ConnectResult> connect({
    required String userBareJid,
    required String password,
    String? resource,
    bool useTLS = true,
  }) async {
    final effectiveResource = resource ?? ImConfig.platformResource;
    if (_connectUseCase == null) {
      return ConnectResult.failure('ConnectUseCase not initialized');
    }

    // 🔄 检查是否需要切换用户
    // 如果当前已连接不同用户，先断开旧连接并清理数据库缓存
    final currentConnectedJid = state.connectedJid;
    final normalizedNewJid = JidHelper.normalizeBareJid(userBareJid);
    final normalizedCurrentJid = currentConnectedJid != null
        ? JidHelper.normalizeBareJid(currentConnectedJid)
        : null;

    if (normalizedCurrentJid != null &&
        !JidHelper.equalsBareJid(normalizedCurrentJid, normalizedNewJid)) {
      imLog(
        '🔄 检测到用户切换: $normalizedCurrentJid → $normalizedNewJid，先断开旧连接',
        tag: 'ConnectionProvider',
      );
      await disconnect();
      imLog('✅ 旧连接已断开，继续连接新用户', tag: 'ConnectionProvider');
    }

    // v22 简化：一个用户一个数据库，断网重连时数据库保持打开
    // 只需等待正在进行的断开操作完成（用户切换场景）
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

    // Phase 5: 开始初始化性能计时
    final perfCollector = _ref.read(initPerformanceProvider);
    perfCollector.startInit();

    // ============================================================
    // v24: 严格初始化顺序 - 确保所有监听器在连接前就绪
    // ============================================================
    //
    // 打开顺序（自底向上）：
    //   ImSession → AppDatabase → PersistenceQueue → EventBus监听器 → XmppConnection
    //
    // 这确保：
    //   1. 数据库在任何消息到达前就绪
    //   2. EventBus 监听器在任何事件发出前就绪
    //   3. 不会因为 broadcast StreamController 丢失事件
    // ============================================================

    // Phase 1: 检查 ImSession 是否已初始化
    final userId = _ref.read(imUserIdProvider);
    if (userId <= 0) {
      perfCollector.endInit(success: false, errorMessage: 'ImSession 未初始化');
      return ConnectResult.failure('ImSession 未初始化，请先调用 ImSession.initialize()');
    }
    imEnvironment.markComponentReady('ImSession');
    imLog('✅ Phase 1: ImSession 已初始化 (userId=$userId)', tag: 'ConnectionProvider');

    // Phase 2: 确保数据库已创建（阻塞式）
    // 数据库路径基于 userId（来自 ImSession），不再需要 pendingImJidProvider
    perfCollector.startPhase(InitPhase.dbPreCreate);

    // 显式读取 appDatabaseProvider 以触发数据库创建
    final database = _ref.read(appDatabaseProvider);
    if (database == null) {
      perfCollector.endPhase(InitPhase.dbPreCreate);
      perfCollector.endInit(success: false, errorMessage: '数据库创建失败');
      return ConnectResult.failure('数据库创建失败，userId=$userId');
    }
    imEnvironment.markComponentReady('AppDatabase');
    perfCollector.endPhase(InitPhase.dbPreCreate);
    imLog('✅ Phase 2: 数据库已创建', tag: 'ConnectionProvider');

    // Phase 3: 确保 PersistenceQueue 就绪
    try {
      _ref.read(persistenceQueueProvider);
      imEnvironment.markComponentReady('PersistenceQueue');
      imLog('✅ Phase 3: PersistenceQueue 已就绪', tag: 'ConnectionProvider');
    } catch (e) {
      imLogWarn('PersistenceQueue 初始化失败（非致命）: $e', tag: 'ConnectionProvider');
    }

    // Phase 4: 激活生命周期协调器（确保 EventBus 监听器就绪）
    // 🔴 关键：必须在 XMPP 连接前完成，否则 broadcast StreamController 会丢失事件
    try {
      _ref.read(imLifecycleCoordinatorProvider);
      imEnvironment.markComponentReady('ImLifecycleCoordinator');
      imLog('✅ Phase 4: 生命周期协调器已激活（EventBus 监听器就绪）', tag: 'ConnectionProvider');
    } catch (e) {
      imLogWarn('生命周期协调器激活失败（非致命）: $e', tag: 'ConnectionProvider');
    }

    // Phase 5: 准备 IM 环境
    await imEnvironment.prepare(userId: userId, bareJid: userBareJid);

    // 检查环境就绪状态
    final readyCheck = imEnvironment.checkReady();
    if (!readyCheck.isReady) {
      imLogWarn('IM 环境未完全就绪: $readyCheck', tag: 'ConnectionProvider');
      // 不阻塞连接，但记录警告
    } else {
      imLog('✅ Phase 5: IM 环境就绪检查通过', tag: 'ConnectionProvider');
    }

    // Phase 6: 开始 XMPP 连接
    final request = ConnectRequest(
      bareJid: userBareJid,
      password: password,
      resource: effectiveResource,
      useTLS: useTLS,
    );

    try {
      // Phase 5: XMPP 连接计时
      perfCollector.startPhase(InitPhase.xmppConnect);
      final result = await _connectUseCase.execute(request);
      perfCollector.endPhase(InitPhase.xmppConnect);

      // 注意：后续的 DataSync 阶段由 DataSyncCoordinator 记录
      // endInit() 将在 DataSyncCoordinator.startSync() 完成后调用
      return result;
    } catch (e) {
      // 连接失败，结束性能记录
      perfCollector.endInit(success: false, errorMessage: e.toString());
      rethrow;
    }
  }

  /// 断开 XMPP 连接（快速模式）
  ///
  /// v24 优化：严格的关闭顺序，快速响应
  ///
  /// ┌─────────────────────────────────────────────────────────────────┐
  /// │                    断开流程（自顶向下）                           │
  /// └─────────────────────────────────────────────────────────────────┘
  ///
  /// Phase 1: 停止数据生产（非阻塞信号）
  ///   └─ DataSyncOrchestrator.requestStop() - 取消后台同步任务
  ///
  /// Phase 2: 停止事件源
  ///   └─ XmppConnection.disconnectFast() - abort 连接，不等待队列
  ///   └─ 此后不会再有新的 XMPP 事件产生
  ///
  /// Phase 3: 清理数据管道
  ///   └─ PersistenceQueue.clear() - 丢弃可恢复的数据
  ///   └─ MAM 可以在重连后恢复丢失的消息
  ///
  /// Phase 4: 关闭存储
  ///   └─ AppDatabase.close() - 关闭数据库连接
  ///
  /// Phase 5: 清理状态
  ///   └─ ImEnvironmentManager.cleanup()
  ///
  /// 设计原则：
  /// - 可恢复数据（消息）：直接丢弃，MAM 重连恢复
  /// - 不阻塞用户操作：所有耗时操作设超时或非阻塞
  /// - 严格顺序：先停事件源，再清管道，最后关存储
  ///
  /// 使用 Completer 跟踪断开状态，让 connect() 可以等待
  Future<void> disconnect() async {
    if (_connectionRepository == null) {
      throw StateError('ConnectionRepository not initialized');
    }

    // 创建断开操作的 Completer
    _disconnectCompleter = Completer<void>();

    // 开始断开操作追踪
    final monitor = ImLifecycleMonitor.instance;
    monitor.startDisconnect();

    imLog('⚡ 开始快速断开操作...', tag: 'ConnectionProvider');
    final totalStopwatch = Stopwatch()..start();

    try {
      // 🚀 Phase 1: 发送取消信号（非阻塞）
      var stepStopwatch = Stopwatch()..start();
      monitor.recordDisconnectStep('发送取消信号');
      try {
        final syncOrchestrator = _ref.read(dataSyncOrchestratorProvider);
        syncOrchestrator.requestStop(); // 非阻塞
      } catch (e) {
        // Provider 可能不可用，忽略
      }
      stepStopwatch.stop();
      monitor.recordDisconnectStepDuration('requestStop', stepStopwatch.elapsed);

      // 🚀 Phase 2: 快速断开 XMPP（不等待队列）
      stepStopwatch = Stopwatch()..start();
      monitor.recordDisconnectStep('快速断开 XMPP');
      await _connectionRepository.disconnectFast();
      stepStopwatch.stop();
      monitor.recordDisconnectStepDuration('disconnectFast', stepStopwatch.elapsed);

      // 🚀 Phase 3: 清空队列（不刷新，直接丢弃）
      stepStopwatch = Stopwatch()..start();
      monitor.recordDisconnectStep('清空持久化队列');
      try {
        final queue = _ref.read(persistenceQueueProvider);
        final pendingCount = queue.pendingCount;
        if (pendingCount > 0) {
          imLog('   丢弃队列中 $pendingCount 个操作（可重连恢复）', tag: 'ConnectionProvider');
        }
        queue.clear(); // 直接清空，不等待
      } catch (e) {
        // 忽略
      }
      stepStopwatch.stop();
      monitor.recordDisconnectStepDuration('clearQueue', stepStopwatch.elapsed);

      // 🚀 Phase 4: 关闭数据库
      stepStopwatch = Stopwatch()..start();
      monitor.recordDisconnectStep('关闭数据库');
      await closeDatabase();
      stepStopwatch.stop();
      monitor.recordDisconnectStepDuration('closeDatabase', stepStopwatch.elapsed);

      // 🚀 Phase 5: 清理状态
      stepStopwatch = Stopwatch()..start();
      monitor.recordDisconnectStep('清理状态');

      // 清理 IM 环境
      await imEnvironment.cleanup();

      stepStopwatch.stop();
      monitor.recordDisconnectStepDuration('cleanupState', stepStopwatch.elapsed);

      // 🔍 Phase 6: 检查泄漏
      totalStopwatch.stop();
      monitor.endDisconnect();

      // 检查是否有组件未正确关闭
      if (monitor.hasLeaks) {
        imLogWarn(
          '⚠️ 检测到可能的资源泄漏:\n'
          '   活跃组件: ${monitor.activeComponents.map((c) => c.name).join(", ")}\n'
          '   活跃任务: ${monitor.activeTasks.length}',
          tag: 'ConnectionProvider',
        );
      }

      imLogSuccess(
        '⚡ 快速断开完成 (${totalStopwatch.elapsedMilliseconds}ms)',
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

  @override
  void dispose() {
    // 取消订阅
    _connectionSubscription?.cancel();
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
