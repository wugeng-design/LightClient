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
import 'package:arise_edx/features/im_v2/core/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/im_config.dart';
import 'package:arise_edx/features/im_v2/core/im_metrics.dart';
import 'package:arise_edx/features/im_v2/core/jid_helper.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import 'package:arise_edx/features/im_v2/domain/usecases/connect_usecase.dart';
import 'package:arise_edx/features/im_v2/domain/repositories/connection_repository.dart';
import 'usecase_providers.dart';
import 'conversation_provider.dart' show closeDatabaseCache, closeSharedDatabaseCache, needsCleanupForUser;
import 'coordinator_providers.dart' show persistenceQueueProvider, dataSyncCoordinatorProvider;
import 'im_session_provider.dart';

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
  /// Phase: 数据库预创建优化
  /// - 连接开始前设置 pendingImJidProvider，触发数据库预创建
  /// - 数据库创建与 XMPP 连接并行执行
  /// - 连接完成后（无论成功失败）清空 pendingImJidProvider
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

    // 🧹 检查数据库缓存是否需要清理
    // 场景：登出后数据库缓存未清理完成就开始新登录
    // 此时 state.connectedJid 已为 null，但缓存中还有旧用户的实例
    if (needsCleanupForUser(normalizedNewJid)) {
      imLog(
        '🧹 检测到数据库缓存中有其他用户实例，先清理',
        tag: 'ConnectionProvider',
      );
      await closeDatabaseCache();
      await closeSharedDatabaseCache();
      imLog('✅ 数据库缓存已清理', tag: 'ConnectionProvider');
    }

    // 🔒 等待进行中的断开操作完成
    // 避免在数据库关闭过程中创建新实例，导致文件冲突
    if (_disconnectCompleter != null) {
      imLog('⏳ 等待断开操作完成...', tag: 'ConnectionProvider');
      try {
        await _disconnectCompleter!.future.timeout(
          const Duration(seconds: 10),
          onTimeout: () {
            imLogWarn('断开操作超时（10s）', tag: 'ConnectionProvider');
            // 超时后检查是否仍需要清理
            // 如果数据库仍在关闭中，抛出异常阻止连接
            if (needsCleanupForUser(normalizedNewJid)) {
              throw TimeoutException(
                '数据库关闭超时，请稍后重试',
                const Duration(seconds: 10),
              );
            }
          },
        );
      } catch (e) {
        if (e is TimeoutException) {
          imLogError('断开操作超时且数据库仍在关闭，拒绝连接', tag: 'ConnectionProvider');
          return ConnectResult.failure('数据库关闭超时，请稍后重试');
        }
        imLogWarn('等待断开时出错: $e', tag: 'ConnectionProvider');
      }
      imLog('✅ 断开操作已完成，继续连接', tag: 'ConnectionProvider');
    }

    // Phase 5: 开始初始化性能计时
    final perfCollector = _ref.read(initPerformanceProvider);
    perfCollector.startInit();

    // Phase: 数据库预创建 - 连接开始前设置待连接 JID
    // 这会触发 appDatabaseProvider 提前创建数据库
    // 数据库创建与 XMPP 连接并行执行，减少总耗时
    perfCollector.startPhase(InitPhase.dbPreCreate);
    _ref.read(pendingImJidProvider.notifier).state = userBareJid;
    perfCollector.endPhase(InitPhase.dbPreCreate);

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
    } finally {
      // 连接完成后清空 pendingJid（无论成功失败）
      // 成功：connectedImJidProvider 会接管
      // 失败：清理残留状态
      _ref.read(pendingImJidProvider.notifier).state = null;
    }
  }

  /// 断开 XMPP 连接
  ///
  /// Phase R8: 使用 ConnectionRepository
  ///
  /// 断开流程：
  /// 1. 先断开 XMPP 连接（停止接收新消息）
  /// 2. 再关闭数据库缓存（await 等待完成）
  /// 这样确保：
  /// - 断开后不会有新消息写入
  /// - 切换账号时旧数据库已关闭，无重叠
  ///
  /// 使用 Completer 跟踪断开状态，让 connect() 可以等待
  Future<void> disconnect() async {
    if (_connectionRepository == null) {
      throw StateError('ConnectionRepository not initialized');
    }

    // 创建断开操作的 Completer
    _disconnectCompleter = Completer<void>();
    imLog('🔌 开始断开操作...', tag: 'ConnectionProvider');

    try {
      // 🛑 Phase 1: 先停止后台同步任务
      // 在断开 XMPP 之前停止，避免 stopSync 在队列刷新时还在添加操作
      imLog('   1. 停止后台同步任务', tag: 'ConnectionProvider');
      try {
        // v2.7.1: DataSyncCoordinator 现在是同步 Provider
        final syncCoordinator = _ref.read(dataSyncCoordinatorProvider);
        // 🔧 P1 修复：await 等待后台任务完成
        await syncCoordinator.stopSync();
        imLog('      ✅ DataSyncCoordinator 已停止', tag: 'ConnectionProvider');
      } catch (e) {
        // Provider 可能因状态不一致而不可用，忽略错误
        imLogWarn('      跳过（不可用）: $e', tag: 'ConnectionProvider');
      }

      // 断开 XMPP 连接，停止接收新消息
      imLog('   2. 断开 XMPP 连接', tag: 'ConnectionProvider');
      await _connectionRepository.disconnect();

      // 🔧 优化：刷新 PersistenceQueue，确保关键操作完成
      // 加超时保护（2秒），MAM 等可重新同步的操作可以丢弃
      imLog('   3. 刷新 PersistenceQueue (超时2s)', tag: 'ConnectionProvider');
      try {
        final queue = _ref.read(persistenceQueueProvider);
        final pendingCount = queue.pendingCount;
        if (pendingCount > 0) {
          imLog('      队列中有 $pendingCount 个操作，等待完成...', tag: 'ConnectionProvider');
        }
        await queue.flush().timeout(
          const Duration(seconds: 2),
          onTimeout: () {
            imLogWarn('      ⏱️ 队列刷新超时，剩余操作将丢弃（可重连恢复）', tag: 'ConnectionProvider');
          },
        );
        imLog('      ✅ 队列已刷新', tag: 'ConnectionProvider');
      } catch (e) {
        // PersistenceQueue 可能因数据库已关闭而不可用，忽略错误
        imLogWarn('      跳过（队列不可用）: $e', tag: 'ConnectionProvider');
      }

      // 再关闭数据库
      imLog('   4. 关闭 IM 数据库缓存', tag: 'ConnectionProvider');
      await closeDatabaseCache();

      // Phase: 同时清理 SharedDatabase（用户信息缓存）
      imLog('   5. 关闭 SharedDatabase 缓存', tag: 'ConnectionProvider');
      await closeSharedDatabaseCache();

      imLog('✅ 断开操作完成', tag: 'ConnectionProvider');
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
// Phase 15.4: 已连接的 IM JID Provider
// ===========================================================================

// ===========================================================================
// Phase: 数据库预创建优化
// ===========================================================================

/// 待连接的 IM JID Provider
///
/// 用于数据库预创建优化：
/// - 在 XMPP 连接开始前设置，触发 appDatabaseProvider 预创建数据库
/// - 连接成功后清空（由 connectedImJidProvider 接管）
/// - 连接失败后清空（避免残留）
///
/// 生命周期：
/// ```
/// connect() 开始 → 设置 pendingImJidProvider
///                      ↓
///              appDatabaseProvider 预创建数据库（并行）
///                      ↓
///              XmppConnection.connect() 执行（并行）
///                      ↓
/// connect() 结束 → 清空 pendingImJidProvider
///                  （无论成功失败）
/// ```
///
/// 优先级（在 appDatabaseProvider 中）：
/// - 已连接 JID (connectedImJidProvider) > 待连接 JID (pendingImJidProvider)
/// - 确保连接成功后使用正确的 JID
final pendingImJidProvider = StateProvider<String?>((ref) => null);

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
