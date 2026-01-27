/// 连接管理 UseCase 集合
///
/// Phase 5: 连接 & 通知 UseCase
///
/// 包含：
/// - ConnectUseCase: 初始连接
/// - CheckConnectionStatusUseCase: 检查连接状态
/// - ReconnectUseCase: 手动触发重连
/// - HandleNetworkChangeUseCase: 处理网络变化
/// - HandleAppLifecycleUseCase: 处理应用生命周期
///
/// 架构位置：
/// ```
/// UI → UseCase → ConnectionRepository → XmppConnection
///                        ↓
///                  EventBus (发送事件)
/// ```
library;

// 初始连接
export 'connect_usecase.dart';

import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/domain/core/result.dart';
import 'package:arise_edx/features/im_v2/domain/core/use_case.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import 'package:arise_edx/features/im_v2/domain/repositories/connection_repository.dart';

// ===========================================================================
// 连接状态信息
// ===========================================================================

/// 连接状态详情
///
/// 封装连接状态的完整信息，供 UI 层使用。
class ConnectionStatusInfo {
  /// 当前连接状态
  final ConnectionState state;

  /// 是否已连接
  final bool isConnected;

  /// 当前用户 JID（已连接时有效）
  final String? userBareJid;

  /// 连接是否健康（最近一次 ping 成功）
  final bool? isHealthy;

  /// 最近一次 ping 延迟（毫秒）
  final int? latencyMs;

  const ConnectionStatusInfo({
    required this.state,
    required this.isConnected,
    this.userBareJid,
    this.isHealthy,
    this.latencyMs,
  });

  @override
  String toString() =>
      'ConnectionStatusInfo(state: $state, connected: $isConnected, '
      'jid: $userBareJid, healthy: $isHealthy, latency: ${latencyMs}ms)';
}

// ===========================================================================
// CheckConnectionStatusUseCase
// ===========================================================================

/// 检查连接状态 UseCase
///
/// 返回当前连接状态的详细信息。
///
/// 使用场景：
/// - UI 显示连接状态指示器
/// - 发送消息前检查连接
/// - 定期健康检查
///
/// 示例：
/// ```dart
/// final result = await checkStatusUseCase.execute(
///   CheckConnectionStatusParams(includeHealthCheck: true),
/// );
/// result.fold(
///   onSuccess: (status) {
///     if (status.isConnected && status.isHealthy == true) {
///       // 连接正常
///     }
///   },
///   onFailure: (error) => print('检查失败: $error'),
/// );
/// ```
class CheckConnectionStatusUseCase
    extends UseCase<CheckConnectionStatusParams, ConnectionStatusInfo> {
  final ConnectionRepository _repository;

  CheckConnectionStatusUseCase(this._repository);

  @override
  Future<Result<ConnectionStatusInfo>> execute(
    CheckConnectionStatusParams params,
  ) async {
    try {
      final state = _repository.currentState;
      final isConnected = _repository.isConnected;
      final userJid = _repository.currentUserBareJid;

      bool? isHealthy;
      int? latencyMs;

      // 如果需要健康检查且已连接
      if (params.includeHealthCheck && isConnected) {
        final stopwatch = Stopwatch()..start();
        isHealthy = await _repository.ping(timeout: params.pingTimeout);
        stopwatch.stop();
        latencyMs = isHealthy ? stopwatch.elapsedMilliseconds : null;
      }

      return Result.success(ConnectionStatusInfo(
        state: state,
        isConnected: isConnected,
        userBareJid: userJid,
        isHealthy: isHealthy,
        latencyMs: latencyMs,
      ));
    } catch (e, stackTrace) {
      return Result.failureException(e, stackTrace);
    }
  }
}

/// 检查连接状态参数
class CheckConnectionStatusParams {
  /// 是否包含健康检查（发送 ping）
  final bool includeHealthCheck;

  /// Ping 超时时间
  final Duration pingTimeout;

  const CheckConnectionStatusParams({
    this.includeHealthCheck = false,
    this.pingTimeout = const Duration(seconds: 5),
  });
}

// ===========================================================================
// ReconnectUseCase
// ===========================================================================

/// 手动重连 UseCase
///
/// 用于用户主动触发重连（如点击"重试"按钮）。
/// 会重置重连计数器，使用上次成功连接的凭证。
///
/// 使用场景：
/// - 用户点击"重新连接"按钮
/// - 连接失败后的手动重试
///
/// 示例：
/// ```dart
/// final result = await reconnectUseCase.execute(NoParams());
/// result.fold(
///   onSuccess: (_) => print('重连成功'),
///   onFailure: (error) => showSnackBar('重连失败: $error'),
/// );
/// ```
class ReconnectUseCase extends UseCase<NoParams, void> {
  final ConnectionRepository _repository;

  ReconnectUseCase(this._repository);

  @override
  Future<Result<void>> execute(NoParams params) async {
    try {
      // 检查当前状态
      if (_repository.isConnected) {
        return Result.failureMessage('已经处于连接状态，无需重连');
      }

      await _repository.reconnect();
      return Result.success(null);
    } on StateError catch (e) {
      // 没有上次连接的凭证
      return Result.failureMessage(e.message);
    } catch (e, stackTrace) {
      return Result.failureException(e, stackTrace);
    }
  }
}

// ===========================================================================
// HandleNetworkChangeUseCase
// ===========================================================================

/// 处理网络变化 UseCase
///
/// 当网络状态发生变化时调用，发送相应事件触发连接验证。
///
/// 使用场景：
/// - 网络从断开恢复连接
/// - 网络类型切换（WiFi ↔ 移动数据）
///
/// 流程：
/// 1. 判断网络变化类型
/// 2. 发送 NetworkRestoredEvent（网络恢复）或其他处理
/// 3. XmppConnection 监听事件并验证连接
///
/// 示例：
/// ```dart
/// // 在网络监听回调中
/// networkInfo.onConnectivityChanged.listen((status) async {
///   if (status.isConnected) {
///     await handleNetworkChangeUseCase.execute(
///       NetworkChangeParams(isConnected: true, previouslyDisconnected: true),
///     );
///   }
/// });
/// ```
class HandleNetworkChangeUseCase
    extends UseCase<NetworkChangeParams, NetworkChangeResult> {
  final EventBus _eventBus;
  final ConnectionRepository _repository;

  HandleNetworkChangeUseCase(this._eventBus, this._repository);

  @override
  Future<Result<NetworkChangeResult>> execute(NetworkChangeParams params) async {
    try {
      // 网络恢复场景
      if (params.isConnected && params.previouslyDisconnected) {
        // 发送网络恢复事件
        _eventBus.emit(NetworkRestoredEvent());

        // 如果当前是断开状态，可能需要重连
        final currentState = _repository.currentState;
        final needsReconnect = currentState == ConnectionState.disconnected ||
            currentState == ConnectionState.error;

        // Phase 2.5: 网络恢复后延迟验证连接（30s）
        // 让网络稳定后再验证，避免误判
        if (!needsReconnect) {
          _repository.scheduleDelayedPing();
        }

        return Result.success(NetworkChangeResult(
          eventEmitted: true,
          needsReconnect: needsReconnect,
        ));
      }

      // 网络断开场景
      if (!params.isConnected) {
        // Phase 2.5: 网络断开时取消延迟 Ping
        _repository.cancelDelayedPing();
        return Result.success(const NetworkChangeResult(
          eventEmitted: false,
          needsReconnect: false,
        ));
      }

      // 其他情况（网络类型切换但未断开）
      return Result.success(const NetworkChangeResult(
        eventEmitted: false,
        needsReconnect: false,
      ));
    } catch (e, stackTrace) {
      return Result.failureException(e, stackTrace);
    }
  }
}

/// 网络变化参数
class NetworkChangeParams {
  /// 当前网络是否连接
  final bool isConnected;

  /// 之前是否处于断开状态
  final bool previouslyDisconnected;

  /// 网络类型（可选）
  final String? networkType;

  const NetworkChangeParams({
    required this.isConnected,
    required this.previouslyDisconnected,
    this.networkType,
  });
}

/// 网络变化处理结果
class NetworkChangeResult {
  /// 是否发送了事件
  final bool eventEmitted;

  /// 是否需要重连
  final bool needsReconnect;

  const NetworkChangeResult({
    required this.eventEmitted,
    required this.needsReconnect,
  });
}

// ===========================================================================
// HandleAppLifecycleUseCase
// ===========================================================================

/// 处理应用生命周期 UseCase
///
/// 当应用生命周期状态变化时调用。
/// 主要处理从后台恢复到前台的场景。
///
/// 使用场景：
/// - 应用从后台回到前台
/// - 检验长时间后台后连接是否仍然有效
///
/// 🔧 优化策略：
/// 1. 后台 < 30s: 不验证（短时间后台，连接通常正常）
/// 2. 后台 30s - 5min: 快速验证（2s 超时 Ping，单次失败即重连）
/// 3. 后台 > 5min: 预判性重连（直接断开重建，不等 Ping）
///
/// 流程：
/// 1. 判断后台时间决定恢复策略
/// 2. 发送 AppResumedEvent
/// 3. 根据策略执行验证或重连
///
/// 示例：
/// ```dart
/// // 在 WidgetsBindingObserver.didChangeAppLifecycleState 中
/// @override
/// void didChangeAppLifecycleState(AppLifecycleState state) {
///   if (state == AppLifecycleState.resumed) {
///     handleAppLifecycleUseCase.execute(
///       AppLifecycleParams.resumed(backgroundDuration: elapsedTime),
///     );
///   }
/// }
/// ```
class HandleAppLifecycleUseCase
    extends UseCase<AppLifecycleParams, AppLifecycleResult> {
  final EventBus _eventBus;
  final ConnectionRepository _repository;

  /// 后台时间阈值（超过此时间需要验证连接）
  static const Duration backgroundThreshold = Duration(seconds: 30);

  /// 🔧 优化：预判性重连阈值（后台超过此时间直接重连）
  /// 默认 5 分钟，可通过 ImConfig.predictiveReconnectThresholdSec 配置
  static const Duration predictiveReconnectThreshold = Duration(minutes: 5);

  HandleAppLifecycleUseCase(this._eventBus, this._repository);

  @override
  Future<Result<AppLifecycleResult>> execute(AppLifecycleParams params) async {
    try {
      switch (params.state) {
        case AppLifecycleState.resumed:
          return _handleResumed(params);

        case AppLifecycleState.paused:
        case AppLifecycleState.hidden:
          // 进入后台：切换到空闲 Ping 模式（300s 间隔）
          _repository.setHeartbeatIdleMode();
          return Result.success(const AppLifecycleResult(
            eventEmitted: false,
            connectionVerified: null,
          ));

        case AppLifecycleState.inactive:
        case AppLifecycleState.detached:
          // 这些状态不需要主动处理
          return Result.success(const AppLifecycleResult(
            eventEmitted: false,
            connectionVerified: null,
          ));
      }
    } catch (e, stackTrace) {
      return Result.failureException(e, stackTrace);
    }
  }

  Future<Result<AppLifecycleResult>> _handleResumed(
    AppLifecycleParams params,
  ) async {
    // Phase 2.5: 恢复到前台时切换到活跃 Ping 模式（30s 间隔）
    _repository.setHeartbeatActiveMode();

    // 检查后台时间是否超过阈值
    final backgroundDuration = params.backgroundDuration;
    if (backgroundDuration == null ||
        backgroundDuration < backgroundThreshold) {
      // 短时间后台（< 30s），无需验证
      return Result.success(const AppLifecycleResult(
        eventEmitted: false,
        connectionVerified: null,
      ));
    }

    // 发送 AppResumedEvent
    _eventBus.emit(AppResumedEvent());

    // 🔧 优化：根据后台时长选择恢复策略
    if (!_repository.isConnected) {
      // 当前已断开，无需额外处理（重连机制会自动工作）
      return Result.success(const AppLifecycleResult(
        eventEmitted: true,
        connectionVerified: false,
      ));
    }

    // 🔧 策略 C: 预判性重连（后台超过 5 分钟）
    if (backgroundDuration >= predictiveReconnectThreshold) {
      // 长时间后台，TCP 连接很可能已被 NAT/防火墙静默关闭
      // 直接触发重连，不等待 Ping 超时
      _eventBus.emit(PredictiveReconnectEvent(
        backgroundDuration: backgroundDuration,
        reason: '后台时间 ${backgroundDuration.inMinutes} 分钟，触发预判性重连',
      ));

      // 调用 repository 的预判性重连方法
      await _repository.predictiveReconnect();

      return Result.success(AppLifecycleResult(
        eventEmitted: true,
        connectionVerified: false, // 正在重连中
        reconnectTriggered: true,
      ));
    }

    // 🔧 策略 B: 快速验证（后台 30s - 5min）
    // 使用快速 Ping（2s 超时），单次失败即触发重连
    final connectionVerified = await _repository.fastRecoveryPing();

    if (!connectionVerified) {
      // 快速验证失败，触发重连
      _eventBus.emit(FastRecoveryFailedEvent(
        backgroundDuration: backgroundDuration,
        reason: '快速验证 Ping 失败，触发重连',
      ));
    }

    return Result.success(AppLifecycleResult(
      eventEmitted: true,
      connectionVerified: connectionVerified,
      reconnectTriggered: !connectionVerified,
    ));
  }
}

/// 应用生命周期参数
class AppLifecycleParams {
  /// 当前生命周期状态
  final AppLifecycleState state;

  /// 后台持续时间（仅 resumed 时有效）
  final Duration? backgroundDuration;

  const AppLifecycleParams({
    required this.state,
    this.backgroundDuration,
  });

  /// 工厂构造：应用恢复到前台
  factory AppLifecycleParams.resumed({Duration? backgroundDuration}) {
    return AppLifecycleParams(
      state: AppLifecycleState.resumed,
      backgroundDuration: backgroundDuration,
    );
  }

  /// 工厂构造：应用进入后台
  factory AppLifecycleParams.paused() {
    return const AppLifecycleParams(state: AppLifecycleState.paused);
  }
}

/// 应用生命周期状态
///
/// 与 Flutter 的 AppLifecycleState 对应，但在 Domain 层定义
/// 以保持层隔离。
enum AppLifecycleState {
  /// 应用在前台可见且可交互
  resumed,

  /// 应用不活跃（如电话来电、系统对话框）
  inactive,

  /// 应用在后台不可见
  paused,

  /// 应用已分离（仅 iOS）
  detached,

  /// 应用已隐藏（仅 Android 多窗口）
  hidden,
}

/// 生命周期处理结果
class AppLifecycleResult {
  /// 是否发送了事件
  final bool eventEmitted;

  /// 连接验证结果（null 表示未验证）
  final bool? connectionVerified;

  /// 🔧 优化：是否触发了重连
  final bool reconnectTriggered;

  const AppLifecycleResult({
    required this.eventEmitted,
    required this.connectionVerified,
    this.reconnectTriggered = false,
  });
}
