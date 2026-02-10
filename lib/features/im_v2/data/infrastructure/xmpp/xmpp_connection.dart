/// XMPP 连接管理器
///
/// 职责：
/// - 管理 whixp 连接生命周期
/// - 提供底层 XMPP 发送/接收接口
/// - 发布 XMPP 事件流供上层订阅
///
/// 设计决策：
/// - 不包含业务逻辑（由 Coordinator/Processor 处理）
/// - 不直接访问数据库（由 Coordinator 负责）
/// - 只负责 whixp ↔ 应用层的桥接
/// - 重连逻辑委托给 [XmppReconnectManager]
/// - 心跳检测委托给 [XmppHeartbeatManager]
///
/// 架构位置：
/// ```
/// XmppConnection
///   ├─ 向上暴露: onMessage/onPresence/onIQ 事件流
///   │            send(Stanza) 发送方法
///   ├─ 向下使用: whixp 库
///   └─ 委托给: ReconnectManager, HeartbeatManager
/// ```
library;

import 'dart:async';

import 'package:path_provider/path_provider.dart';
import 'package:whixp/src/transport.dart';
import 'package:whixp/whixp.dart' hide Log;

import 'package:arise_edx/core/config/dist_config.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
// ignore: implementation_imports
import 'package:whixp/src/log/log.dart' show Log;

import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/config/im_config.dart';
import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';

import 'package:arise_edx/features/im_v2/core/monitoring/im_lifecycle_monitor.dart';

import 'xmpp_heartbeat_manager.dart';
import 'xmpp_reconnect_manager.dart';
import 'xmpp_utils.dart';
import '../platform/im_foreground_service_channel.dart';

/// Phase R15: 连接不健康异常
///
/// 当发送消息时检测到连接可能不稳定时抛出
/// 上层可以捕获此异常并决定：
/// - 显示警告给用户
/// - 触发重连
/// - 稍后重试
class ConnectionUnhealthyException implements Exception {
  final String message;
  final bool pendingPing;
  final int failures;

  ConnectionUnhealthyException(
    this.message, {
    required this.pendingPing,
    required this.failures,
  });

  @override
  String toString() =>
      'ConnectionUnhealthyException: $message (pendingPing: $pendingPing, failures: $failures)';
}

/// 带缓冲的广播 StreamController
///
/// 解决普通 broadcast StreamController 在无监听者时丢弃事件的问题
/// - 无监听者时，事件存入缓冲区
/// - 首个监听者订阅时，立即发送缓冲区中的事件
/// - 缓冲区大小有限制，防止内存泄漏
/// - 关闭后静默忽略新事件，防止 "Bad state: Cannot add event after closing" 异常
class _BufferedBroadcastController<T> {
  // 🔧 P0 修复：缓冲区从 100 扩容到 1000，避免高并发时丢失事件
  static const int _maxBufferSize = 1000;

  final List<T> _buffer = [];
  bool _hasListeners = false;
  bool _isClosed = false;
  late final StreamController<T> _controller;

  _BufferedBroadcastController() {
    _controller = StreamController<T>.broadcast(
      onListen: _onFirstListener,
      onCancel: _onLastCancel,
    );
  }

  void _onFirstListener() {
    _hasListeners = true;
    // 发送缓冲区中的事件
    if (!_isClosed) {
      for (final event in _buffer) {
        _controller.add(event);
      }
    }
    _buffer.clear();
  }

  void _onLastCancel() {
    _hasListeners = false;
  }

  void add(T event) {
    // 关闭后静默忽略，防止抛出异常
    if (_isClosed) return;

    if (_hasListeners) {
      _controller.add(event);
    } else {
      // 限制缓冲区大小，移除最旧的事件
      if (_buffer.length >= _maxBufferSize) {
        _buffer.removeAt(0);
      }
      _buffer.add(event);
    }
  }

  Stream<T> get stream => _controller.stream;

  /// 是否已关闭
  bool get isClosed => _isClosed;

  Future<void> close() {
    _isClosed = true;
    _buffer.clear(); // 清空缓冲区
    return _controller.close();
  }
}

/// XMPP 连接管理器
class XmppConnection {
  final EventBus _eventBus;
  final ImConfig _config;

  Whixp? _whixp;
  String? _currentJid;
  ConnectionState _connectionState = ConnectionState.disconnected;

  // 管理器
  late final XmppReconnectManager _reconnectManager;
  late final XmppHeartbeatManager _heartbeatManager;

  // Phase R15: 事件订阅
  StreamSubscription<AppResumedEvent>? _appResumedSubscription;
  StreamSubscription<NetworkRestoredEvent>? _networkRestoredSubscription;

  // 连接完成器 - 用于等待真正的连接成功
  Completer<void>? _connectionCompleter;

  // 保存连接凭证用于重连
  String? _lastJid;
  String? _lastPassword;
  String? _lastWebsocketUrl;

  /// 凭证刷新回调（重连时调用）
  ///
  /// 返回新密码/token，如果返回 null 则使用缓存凭证
  /// 抛出异常则中止重连
  Future<String?> Function(String bareJid)? _credentialRefresher;

  // 事件流控制器 - 使用带缓冲的广播控制器，防止事件丢失
  final _BufferedBroadcastController<Message> _messageController =
      _BufferedBroadcastController<Message>();
  final _BufferedBroadcastController<Presence> _presenceController =
      _BufferedBroadcastController<Presence>();
  final _BufferedBroadcastController<IQ> _iqController =
      _BufferedBroadcastController<IQ>();

  XmppConnection({
    required EventBus eventBus,
    ImConfig? config,
  })  : _eventBus = eventBus,
        _config = config ?? const ImConfig() {
    // 注册到生命周期监控
    ImLifecycleMonitor.instance.registerComponent('XmppConnection');
    _initManagers();
  }

  /// 初始化管理器
  void _initManagers() {
    _reconnectManager = XmppReconnectManager(
      config: _config,
      onReconnect: _reconnect,
      onStateChange: (attempt, maxAttempts) {
        _connectionState = ConnectionState.reconnecting;
        _eventBus.emit(ConnectionStateChanged(
          _connectionState,
          reconnectAttempt: attempt,
          maxAttempts: maxAttempts,
        ));
      },
      onMaxAttemptsReached: () {
        _eventBus.emit(SystemError(
          source: 'XmppConnection',
          error: '网络连接失败，请手动重试',
          severity: ErrorSeverity.warning,
          recoverable: true,
        ));
      },
    );

    _heartbeatManager = XmppHeartbeatManager(
      config: _config,
      onSendPing: _sendPing,
      onConnectionDead: _onHeartbeatDead,
    );

    // Phase R15: 订阅应用生命周期和网络恢复事件
    _appResumedSubscription = _eventBus.on<AppResumedEvent>().listen(
      _onAppResumed,
    );
    _networkRestoredSubscription = _eventBus.on<NetworkRestoredEvent>().listen(
      _onNetworkRestored,
    );
  }

  /// Phase R15: 应用从后台恢复时验证连接
  void _onAppResumed(AppResumedEvent event) {
    if (!isConnected) return;

    imLog('收到 AppResumedEvent，验证连接...', tag: 'XMPP');
    _verifyConnectionAfterPresence();
  }

  /// Phase R15: 网络恢复时验证连接
  void _onNetworkRestored(NetworkRestoredEvent event) {
    if (!isConnected) return;

    imLog('收到 NetworkRestoredEvent，验证连接...', tag: 'XMPP');
    _verifyConnectionAfterPresence();
  }

  // ===========================================================================
  // 公开接口 - 状态查询
  // ===========================================================================

  /// 当前连接状态
  ConnectionState get connectionState => _connectionState;

  /// 当前用户 JID
  String? get currentJid => _currentJid;

  /// 是否已连接
  bool get isConnected => _connectionState == ConnectionState.connected;

  // ===========================================================================
  // 公开接口 - 事件流
  // ===========================================================================

  /// Message 事件流（供 MessageReceiver 订阅）
  Stream<Message> get onMessage => _messageController.stream;

  /// Presence 事件流（供 PresenceReceiver 订阅）
  Stream<Presence> get onPresence => _presenceController.stream;

  /// IQ 事件流（供 IQReceiver 订阅）
  Stream<IQ> get onIQ => _iqController.stream;

  // ===========================================================================
  // 公开接口 - 连接管理
  // ===========================================================================

  /// 连接到 XMPP 服务器
  ///
  /// 返回时保证连接已完成（收到 startSession）或失败
  ///
  /// [timeout] 连接超时时间，默认 30 秒
  Future<void> connect({
    required String fullJid,
    required String password,
    required String websocketUrl,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    // 详细日志: 连接请求入口
    imLog(
      '═══════════════════════════════════════════════════════════════',
      tag: 'XMPP-Layer',
    );
    imLog(
      '[L5] 🔌 connect() 调用 | '
      'jid=$fullJid | '
      'currentState=$_connectionState | '
      'oldWhixp=${_whixp?.hashCode ?? "null"}',
      tag: 'XMPP-Layer',
    );

    if (_connectionState == ConnectionState.connecting) {
      imLogWarn(
        '[L5] ⚠️ 正在连接中，忽略重复请求 | state=$_connectionState',
        tag: 'XMPP-Layer',
      );
      return;
    }

    // 防御性检查：如果已连接，警告并返回
    // 正常流程不应该到达这里，但可以防止重复连接导致的资源泄漏
    if (_connectionState == ConnectionState.connected && _whixp != null) {
      imLogWarn(
        '[L5] ⚠️ 已经连接，忽略重复请求 | state=$_connectionState, jid=$_currentJid',
        tag: 'XMPP-Layer',
      );
      return;
    }

    // 清理旧的 Whixp 实例（如果存在）
    // 这是为了避免资源泄漏和连接冲突
    // 🔑 关键：先清空引用，再 disconnect
    // 这样断开事件触发时，_whixp 已经是 null，事件会被忽略
    if (_whixp != null) {
      final oldWhixp = _whixp!;
      _whixp = null;  // 先清空！这样断开事件会被忽略
      imLog(
        '[L5] 🧹 清理旧 Whixp 实例 | hashCode=${oldWhixp.hashCode}',
        tag: 'XMPP-Layer',
      );
      try {
        await oldWhixp.disconnect();
      } catch (e) {
        imLogWarn('[L5] 清理旧连接时出错 (忽略): $e', tag: 'XMPP-Layer');
      }
    }

    // 创建连接完成器
    _connectionCompleter = Completer<void>();

    // 保存凭证用于重连
    _lastJid = fullJid;
    _lastPassword = password;
    _lastWebsocketUrl = websocketUrl;

    _connectionState = ConnectionState.connecting;
    _eventBus.emit(ConnectionStateChanged(_connectionState));

    try {
      // 获取应用文档目录
      final appDir = await getApplicationDocumentsDirectory();
      final dbPath = XmppUtils.generateWhixpDatabasePath(appDir.path, fullJid);

      imLog('🗄️ 数据库路径 - $dbPath', tag: 'XMPP');

      // 构建连接参数（从 ImConfig 的预定义 URL 解析）
      final params = XmppConnectionParams.fromConfig(_config);

      imLog('🔌 连接参数: $params', tag: 'XMPP');
      imLog('🌐 传输模式: ${params.isWebSocket ? "WebSocket" : "TCP"}', tag: 'XMPP');
      imLog('🔐 allowSelfSignedCert=${_config.allowSelfSignedCert}', tag: 'XMPP');

      // 创建 whixp 实例
      imLog(
        '[L4] 🆕 创建新 Whixp 实例 | $params',
        tag: 'XMPP-Layer',
      );

      // 创建日志配置（TCP 和 WebSocket 共用）
      final whixpLogger = Log(
        enableDebug: DistConfig.shouldShowDebugFeatures,
        enableInfo: DistConfig.shouldShowDebugFeatures,
        enableWarning: DistConfig.shouldShowDebugFeatures,
        enableError: DistConfig.shouldShowDebugFeatures,
        includeTimestamp: DistConfig.shouldShowDebugFeatures,
      );

      // 证书验证回调（TCP 和 WebSocket 共用）
      bool Function(dynamic cert)? badCertCallback = _config.allowSelfSignedCert
          ? (cert) {
              imLogWarn('接受自签名证书 - ${cert.subject}', tag: 'XMPP');
              return true;
            }
          : null;

      // 使用构建器参数创建 Whixp 实例
      _whixp = Whixp(
        jabberID: fullJid,
        password: password,
        host: params.host,
        port: params.port,
        useTLS: params.useTLS,
        internalDatabasePath: dbPath,
        logger: whixpLogger,
        onBadCertificateCallback: badCertCallback,
        // WebSocket 配置（仅 WebSocket 模式有效）
        websocketUrl: params.websocketUrl,
        disableStartTLS: params.disableStartTLS,
        // Keepalive 配置
        pingKeepAlive: true,
        pingKeepAliveInterval: 60,
      );
      imLog('[L4] Whixp 实例创建完成 | hashCode=${_whixp.hashCode}', tag: 'XMPP-Layer');

      // 注册事件处理器
      imLog('[L5] 注册事件处理器...', tag: 'XMPP-Layer');
      _registerEventHandlers();

      // 保存当前 JID
      _currentJid = fullJid;

      // 开始连接（异步）
      imLog(
        '[L4] 调用 whixp.connect() | '
        '将触发: L1 Socket创建 → L2 TransportState变化 → L3 XMPP Stream → L4 Session',
        tag: 'XMPP-Layer',
      );
      _whixp!.connect();

      imLog('🔄 正在连接 - $fullJid（等待 startSession）', tag: 'XMPP');

      // 等待连接完成或超时
      await _connectionCompleter!.future.timeout(
        timeout,
        onTimeout: () {
          _connectionCompleter = null;
          _connectionState = ConnectionState.error;
          _eventBus.emit(
            ConnectionStateChanged(_connectionState, errorMessage: '连接超时'),
          );
          throw TimeoutException('XMPP 连接超时', timeout);
        },
      );

      imLogSuccess('连接完成 - $fullJid', tag: 'XMPP');
    } catch (e) {
      _connectionCompleter = null;
      _connectionState = ConnectionState.error;

      // 根据错误类型决定是否重连
      final reason = classifyDisconnectReason(e);

      // 🔧 优化：根据错误类型设置错误码
      // 37003: XMPP 认证失败（与 IM 业务错误码保持一致）
      final errorCode = reason == DisconnectReason.authenticationFailed ? 37003 : null;

      _eventBus.emit(
        ConnectionStateChanged(
          _connectionState,
          errorMessage: e.toString(),
          disconnectReason: reason,
          errorCode: errorCode,
        ),
      );

      imLogError('连接失败', tag: 'XMPP', error: e);

      if (reason == DisconnectReason.authenticationFailed) {
        // 认证错误不重连，直接抛出让用户修正
        imLogError('认证失败，不自动重连', tag: 'XMPP');
        rethrow;
      }

      if (reason == DisconnectReason.networkError &&
          _reconnectManager.hasConnectedSuccessfully) {
        // 网络错误且曾成功连接过，尝试重连
        _reconnectManager.scheduleReconnect(reason: reason);
      } else {
        // 其他情况抛出错误
        rethrow;
      }
    }
  }

  /// 断开连接
  ///
  /// 优雅关闭流程：
  /// 1. 发送 unavailable presence（告诉服务器我要下线）
  /// 2. 服务器收到后停止推送消息，新消息存入离线存储
  /// 3. 关闭 XMPP 连接
  ///
  /// 注意：此方法会等待 whixp 队列消费完成，可能较慢
  /// 如需快速断开，使用 [disconnectFast]
  Future<void> disconnect() async {
    final monitor = ImLifecycleMonitor.instance;
    monitor.markComponentStopping('XmppConnection');

    _reconnectManager.markManualDisconnect();
    _heartbeatManager.stop();

    // Phase 2.6: 停止 Android 前台服务
    await ImForegroundServiceChannel.instance.stopService();

    final whixp = _whixp;
    if (whixp == null) return;

    // 🔔 Phase 1: 发送 unavailable presence
    // 告诉服务器我要下线了，服务器会：
    // - 停止向我推送消息（新消息存入离线存储/MAM）
    // - 通知我的联系人我已下线
    try {
      imLog('📤 发送 unavailable presence...', tag: 'XMPP');
      whixp.sendPresence(type: 'unavailable');
      // 等待服务器处理（不需要太长，presence 是即时处理的）
      await Future.delayed(const Duration(milliseconds: 100));
      imLogSuccess('已通知服务器下线', tag: 'XMPP');
    } catch (e) {
      // 发送失败不阻塞断开流程（可能网络已断）
      imLogWarn('发送 unavailable presence 失败: $e', tag: 'XMPP');
    }

    // 清理状态
    _whixp = null;
    _currentJid = null;
    _connectionState = ConnectionState.disconnected;
    _eventBus.emit(ConnectionStateChanged(_connectionState));

    // 关闭 XMPP 连接
    try {
      await whixp.disconnect();
      imLogSuccess('已断开连接', tag: 'XMPP');
    } catch (e) {
      // 登出时服务器响应超时是正常的，不需要报错
      imLogWarn('断开连接时出错 (已忽略): $e', tag: 'XMPP');
    }
  }

  /// 快速断开连接（不等待队列消费）
  ///
  /// 用于用户主动注销等需要快速响应的场景
  /// - 不等待发送队列消费完成
  /// - 使用 abort() 强制关闭连接
  /// - 丢失的消息可以通过重连后 MAM 恢复
  ///
  /// 流程：
  /// 1. 尝试发送 unavailable presence（不等待）
  /// 2. 立即清理状态
  /// 3. 强制关闭连接（abort）
  Future<void> disconnectFast() async {
    final monitor = ImLifecycleMonitor.instance;
    monitor.markComponentStopping('XmppConnection');

    imLog('⚡ 快速断开开始...', tag: 'XMPP');
    final stopwatch = Stopwatch()..start();

    _reconnectManager.markManualDisconnect();
    _heartbeatManager.stop();

    // Phase 2.6: 停止 Android 前台服务（不等待）
    ImForegroundServiceChannel.instance.stopService();

    final whixp = _whixp;
    if (whixp == null) {
      imLog('⚡ whixp 为 null，快速断开完成', tag: 'XMPP');
      return;
    }

    // 🔔 尝试发送 unavailable presence（不等待确认）
    try {
      whixp.sendPresence(type: 'unavailable');
    } catch (_) {
      // 忽略错误
    }

    // 立即清理状态
    _whixp = null;
    _currentJid = null;
    _connectionState = ConnectionState.disconnected;
    _eventBus.emit(ConnectionStateChanged(_connectionState));

    // 🚀 使用 abort 强制关闭（不等待队列消费）
    try {
      Transport.instance().connection.abort();
    } catch (e) {
      imLogWarn('abort 时出错（忽略）: $e', tag: 'XMPP');
    }

    stopwatch.stop();
    imLogSuccess(
      '⚡ 快速断开完成 (${stopwatch.elapsedMilliseconds}ms)',
      tag: 'XMPP',
    );
  }

  /// 用户手动触发重连
  Future<void> manualReconnect() async {
    _reconnectManager.cancel();
    _reconnectManager.reset();
    await _reconnect();
  }

  /// 取消重连计时器
  void cancelReconnect() => _reconnectManager.cancel();

  /// 调度重连（由 ConnectionGuardian 调用）
  ///
  /// 与 manualReconnect() 区别：
  /// - manualReconnect: 立即重连，用于用户手动触发
  /// - scheduleReconnect: 按指数退避调度重连，用于自动恢复
  ///
  /// Phase R20: 增加连接状态检查，避免重连循环
  /// 场景：旧 Whixp 实例断开事件触发时，新连接可能已在进行中或已建立
  void scheduleReconnect({DisconnectReason reason = DisconnectReason.unknown}) {
    // 如果已经在连接中或已连接，跳过重连调度
    if (_connectionState == ConnectionState.connecting ||
        _connectionState == ConnectionState.connected) {
      imLog(
        '[L5] 跳过重连调度 | 当前状态: $_connectionState | reason: ${reason.name}',
        tag: 'Reconnect',
      );
      return;
    }
    _reconnectManager.scheduleReconnect(reason: reason);
  }

  /// 设置凭证刷新回调
  ///
  /// 重连时会调用此回调获取最新凭证（如刷新 IM Token）
  /// - 返回新密码/token: 使用新凭证连接
  /// - 返回 null: 使用缓存的旧凭证（fallback）
  /// - 抛出异常: 中止重连，标记为认证失败
  ///
  /// 示例:
  /// ```dart
  /// xmppConnection.setCredentialRefresher((bareJid) async {
  ///   final password = await secureStorage.read(passwordKey);
  ///   return password;
  /// });
  /// ```
  void setCredentialRefresher(
    Future<String?> Function(String bareJid)? refresher,
  ) {
    _credentialRefresher = refresher;
  }

  // ===========================================================================
  // 公开接口 - 底层发送
  // ===========================================================================

  /// 连接是否健康（没有待响应的 ping 且无失败记录）
  ///
  /// Phase R15: 用于发送前快速检查
  bool get isConnectionHealthy {
    if (!isConnected) return false;
    // 有待响应的 ping 且有失败记录，说明连接可能不稳定
    if (_heartbeatManager.hasPendingPing &&
        _heartbeatManager.consecutiveFailures > 0) {
      return false;
    }
    return true;
  }

  /// 发送 Stanza 到 XMPP 服务器
  ///
  /// Phase R15: 增加连接健康检查
  /// - [skipHealthCheck]: 跳过健康检查（用于系统消息如 ping）
  ///
  /// 如果连接不健康（有待响应的 ping 且有失败记录），抛出 [ConnectionUnhealthyException]
  Future<void> send(Stanza stanza, {bool skipHealthCheck = false}) async {
    final whixp = _whixp;
    if (whixp == null || !isConnected) {
      throw StateError('未连接到 XMPP 服务器');
    }

    // Phase R15: 发送前健康检查
    if (!skipHealthCheck && !isConnectionHealthy) {
      imLogWarn('连接不健康，有待响应的 ping (failures=${_heartbeatManager.consecutiveFailures})', tag: 'XMPP');
      throw ConnectionUnhealthyException(
        '连接可能已断开，请稍后重试',
        pendingPing: _heartbeatManager.hasPendingPing,
        failures: _heartbeatManager.consecutiveFailures,
      );
    }

    try {
      whixp.send(stanza);
      imLog('📤 ${stanza.name} 已发送', tag: 'XMPP');

      // 通知心跳管理器有网络活动，可以跳过下次心跳
      _heartbeatManager.notifyActivity();
    } catch (e) {
      imLogError('发送失败', tag: 'XMPP', error: e);
      rethrow;
    }
  }

  /// 发送前验证连接
  ///
  /// 立即发送 XMPP Ping 并等待响应
  ///
  /// 用于手动验证连接是否存活
  /// - [timeout] 超时时间，默认 5 秒
  ///
  /// 返回 true 表示连接存活，false 表示超时或失败
  Future<bool> pingNow({Duration timeout = const Duration(seconds: 5)}) async {
    if (!isConnected) return false;

    try {
      // HeartbeatManager.pingNow() 本身已经有超时处理
      // 但我们再包一层 timeout 以确保不会无限等待
      return await _heartbeatManager.pingNow().timeout(
        timeout,
        onTimeout: () {
          imLogWarn('pingNow 外层超时', tag: 'XMPP');
          return false;
        },
      );
    } catch (e) {
      imLogError('pingNow 异常', tag: 'XMPP', error: e);
      return false;
    }
  }

  /// Phase R15: 对于重要消息（用户主动发送），可以先调用此方法验证
  /// 返回 true 表示连接可用，false 表示连接可能断开
  Future<bool> verifyConnection() async {
    if (!isConnected) return false;
    return pingNow();
  }

  // ===========================================================================
  // 心跳模式控制（Phase 2.5）
  // ===========================================================================

  /// 切换到活跃 Ping 模式
  ///
  /// 使用较短的 Ping 间隔（30s）确保消息及时性。
  /// 适用于：用户正在与应用交互时。
  void setHeartbeatActiveMode() {
    _heartbeatManager.setActiveMode();
  }

  /// 切换到空闲 Ping 模式
  ///
  /// 使用较长的 Ping 间隔（300s）节省电量。
  /// 适用于：应用在后台或用户无交互时。
  void setHeartbeatIdleMode() {
    _heartbeatManager.setIdleMode();
  }

  /// 进入低 Ping 超时模式
  ///
  /// 使用 1s 超时快速验证连接是否存活。
  /// 适用于：收到推送通知后快速验证连接。
  ///
  /// 会在一个正常 Ping 周期后自动恢复正常超时模式。
  void enterLowPingTimeoutMode() {
    _heartbeatManager.enterLowPingTimeoutMode();
  }

  /// 调度延迟 Ping
  ///
  /// 网络恢复后延迟验证连接，避免网络刚恢复时的误判。
  /// 适用于：网络状态变化后延迟验证。
  void scheduleDelayedPing() {
    _heartbeatManager.scheduleDelayedPing();
  }

  /// 取消延迟 Ping
  ///
  /// 如果有正在等待的延迟 Ping，取消它。
  void cancelDelayedPing() {
    _heartbeatManager.cancelDelayedPing();
  }

  /// 获取当前心跳模式
  PingMode get heartbeatMode => _heartbeatManager.pingMode;

  /// 是否处于低超时模式
  bool get isLowPingTimeoutMode => _heartbeatManager.isLowPingTimeoutMode;

  // ===========================================================================
  // 私有方法 - 事件处理
  // ===========================================================================

  /// 注册 whixp 事件处理器
  void _registerEventHandlers() {
    final whixp = _whixp;
    if (whixp == null) return;

    imLog('🔧 正在注册事件处理器...', tag: 'XMPP');
    whixp.addEventHandler<Message>('message', _handleMessage);
    imLog('   ✅ message 处理器已注册', tag: 'XMPP');
    whixp.addEventHandler<Presence>('presence', _handlePresence);
    imLog('   ✅ presence 处理器已注册', tag: 'XMPP');
    whixp.addEventHandler<IQ>('iq', _handleIQ);
    imLog('   ✅ iq 处理器已注册', tag: 'XMPP');

    // 认证失败事件处理
    // whixp 在 SASL 认证失败时发出此事件
    // Phase 2.3.4: 发送 ImTokenExpiredEvent，触发 Token 刷新流程
    whixp.addEventHandler<String>('failedAuthentication', (reason) {
      imLogError('认证失败: $reason', tag: 'XMPP');

      _connectionState = ConnectionState.error;
      _eventBus.emit(ConnectionStateChanged(
        _connectionState,
        errorMessage: '认证失败: $reason',
      ));

      // Phase 2.3.4: 发送 Token 过期事件，触发自动刷新重连
      // ImTokenRefreshHandler 会监听此事件并尝试获取新 Token
      final jid = _currentJid;
      if (jid != null && jid.isNotEmpty) {
        // 转换为 bareJid，确保与 ImTokenRefreshHandler 的 _boundUserBareJid 匹配
        final bareJid = JidHelper.toBareJid(jid);
        _eventBus.emit(ImTokenExpiredEvent(
          reason: reason ?? 'unknown',
          userBareJid: bareJid,
        ));
        imLog('已发送 ImTokenExpiredEvent，等待 Token 刷新', tag: 'XMPP');
      }

      // 完成连接 Future 并报错，让上层立即收到失败通知
      if (_connectionCompleter != null && !_connectionCompleter!.isCompleted) {
        _connectionCompleter!.completeError(
          StateError('认证失败: $reason'),
        );
        _connectionCompleter = null;
      }

      // 认证失败不自动重连（由 ImTokenRefreshHandler 处理重连）
      _reconnectManager.markManualDisconnect();
    });
    imLog('   ✅ failedAuthentication 处理器已注册', tag: 'XMPP');

    // XMPP 流错误事件处理
    // 服务器返回 <stream:error> 时触发，表示严重错误
    whixp.addEventHandler<StreamError>('streamError', (error) {
      final errorText = error?.text ?? '';
      final errorCondition = error?.error?.name ?? '';

      // 识别 conflict 错误：账号在其他设备登录
      final isConflict = errorCondition == 'conflict' ||
          errorText.toLowerCase().contains('replaced by new connection');

      if (isConflict) {
        imLogWarn(
          '⚠️ 账号冲突: 您的账号在其他设备登录 | text=$errorText',
          tag: 'XMPP',
        );
        _connectionState = ConnectionState.error;
        // 传递原始 errorText，以便 UI 显示服务器提供的设备信息（如果有）
        // 标准 XMPP 只返回 "Replaced by new connection"，不含设备信息
        // 如需显示新设备信息，需要服务器在 <text> 中扩展
        _eventBus.emit(ConnectionStateChanged(
          _connectionState,
          errorMessage: errorText.isNotEmpty ? errorText : '您的账号在其他设备登录',
          disconnectReason: DisconnectReason.conflict,
        ));
      } else {
        final displayError = errorText.isNotEmpty ? errorText : errorCondition.isNotEmpty ? errorCondition : '未知流错误';
        imLogError('XMPP 流错误: $displayError', tag: 'XMPP');
        _connectionState = ConnectionState.error;
        _eventBus.emit(ConnectionStateChanged(
          _connectionState,
          errorMessage: 'XMPP 流错误: $displayError',
        ));
      }

      // 完成连接 Future 并报错
      if (_connectionCompleter != null && !_connectionCompleter!.isCompleted) {
        _connectionCompleter!.completeError(
          StateError('XMPP 流错误: $errorText'),
        );
        _connectionCompleter = null;
      }

      // 流错误通常是严重问题，不自动重连
      _reconnectManager.markManualDisconnect();
    });
    imLog('   ✅ streamError 处理器已注册', tag: 'XMPP');

    // 旧版协议检测事件处理
    // 服务器不支持现代 XMPP 协议时触发（stream version 为空）
    whixp.addEventHandler('legacyProtocol', (_) {
      imLogWarn('检测到旧版 XMPP 协议，部分功能可能不可用', tag: 'XMPP');

      // 发出警告事件，但不阻止连接
      _eventBus.emit(SystemError(
        source: 'XmppConnection',
        error: '服务器使用旧版 XMPP 协议，部分功能可能不可用',
        severity: ErrorSeverity.warning,
        recoverable: true,
      ));
    });
    imLog('   ✅ legacyProtocol 处理器已注册', tag: 'XMPP');

    // 连接失败事件处理
    // Socket 连接异常或网络错误时触发
    whixp.addEventHandler<Object>('connectionFailure', (error) {
      // 🔑 关键检查：忽略旧 Whixp 实例的事件
      if (_whixp != whixp) {
        imLogWarn(
          '[L2] ⚠️ 忽略旧 Whixp connectionFailure 事件 | '
          'eventSource=${whixp.hashCode} | '
          'currentWhixp=${_whixp?.hashCode ?? "null"}',
          tag: 'XMPP-Layer',
        );
        return;
      }

      final errorMessage = error?.toString() ?? '连接失败';
      imLogError('连接失败: $errorMessage', tag: 'XMPP');

      // 🔧 优化：根据错误类型设置断开原因和错误码
      final reason = classifyDisconnectReason(error);
      final errorCode = reason == DisconnectReason.authenticationFailed ? 37003 : null;

      // 连接建立过程中失败
      if (_connectionCompleter != null && !_connectionCompleter!.isCompleted) {
        _connectionState = ConnectionState.error;
        _eventBus.emit(ConnectionStateChanged(
          _connectionState,
          errorMessage: '连接失败: $errorMessage',
          disconnectReason: reason,
          errorCode: errorCode,
        ));

        _connectionCompleter!.completeError(
          StateError('连接失败: $errorMessage'),
        );
        _connectionCompleter = null;
      } else if (_connectionState == ConnectionState.connected) {
        // 已连接后断开（网络异常等）
        // 注意：Whixp 的 disconnected 事件可能不会触发，这里主动处理
        imLogWarn('连接意外断开，触发重连', tag: 'XMPP');
        _heartbeatManager.stop();
        _connectionState = ConnectionState.disconnected;
        _eventBus.emit(ConnectionStateChanged(_connectionState, errorMessage: errorMessage));
        _reconnectManager.scheduleReconnect(reason: DisconnectReason.networkError);
      }
    });
    imLog('   ✅ connectionFailure 处理器已注册', tag: 'XMPP');

    whixp.addEventHandler('startSession', (_) {
      // 🔑 关键检查：忽略旧 Whixp 实例的事件
      if (_whixp != whixp) {
        imLogWarn(
          '[L4] ⚠️ 忽略旧 Whixp startSession 事件 | '
          'eventSource=${whixp.hashCode} | '
          'currentWhixp=${_whixp?.hashCode ?? "null"}',
          tag: 'XMPP-Layer',
        );
        return;
      }

      imLogSuccess('🎉 会话已启动 (startSession 事件触发)', tag: 'XMPP');
      imLog('   currentJid: $_currentJid', tag: 'XMPP');

      _reconnectManager.markConnectionSuccess();
      _heartbeatManager.reset();

      _connectionState = ConnectionState.connected;
      imLog('   状态更新为: connected', tag: 'XMPP');

      _eventBus.emit(ConnectionStateChanged(
        _connectionState,
        connectedJid: _currentJid,
      ));
      imLog('   已发送 ConnectionStateChanged 事件', tag: 'XMPP');

      // 完成连接 Future
      if (_connectionCompleter != null && !_connectionCompleter!.isCompleted) {
        _connectionCompleter!.complete();
        imLog('   连接 Completer 已完成', tag: 'XMPP');
      }
      _connectionCompleter = null;

      imLog('   → 启用 Carbons...', tag: 'XMPP');
      // 🔧 P1 说明：Carbons 在后台启用，不阻塞 Presence 发送
      // 原因：事件处理器回调不支持 async，无法 await
      // 风险：在 Carbons 启用完成前收到的消息可能不会同步到其他设备
      // 缓解：Carbons 启用通常很快（<100ms），窗口期内收消息概率低
      _enableCarbons();

      imLog('   → 发送初始 Presence...', tag: 'XMPP');
      _sendInitialPresence();

      imLog('   → 启动心跳检测...', tag: 'XMPP');
      _heartbeatManager.start();

      // Phase 2.6: 启动 Android 前台服务保活
      imLog('   → 启动前台服务（Android 后台保活）...', tag: 'XMPP');
      ImForegroundServiceChannel.instance.startService();

      // Phase R15: 发送 Presence 后验证连接可用性
      // 通过立即 ping 确保服务器已收到 Presence，连接真正可用
      imLog('   → 验证连接可用性 (ping)...', tag: 'XMPP');
      _verifyConnectionAfterPresence();

      imLog('✅ startSession 处理完成', tag: 'XMPP');
    });

    // 监听 whixp 的 state 事件
    // 注意：whixp 不会发出 'disconnected' 字符串事件，必须监听 'state' 事件
    //
    // 连接层次架构 (方便调试时理解):
    // L1: TCP Socket / TLS (dart:io + connecta) - 原始字节流
    // L2: Connection (whixp) - Socket 生命周期, TransportState
    // L3: Transport (whixp) - XMPP Stream, XML 解析
    // L4: Whixp - XMPP Session, SASL 认证
    // L5: XmppConnection (本类) - 心跳, 凭证刷新, 重连管理
    // L6: ConnectionProvider - UI 状态管理
    whixp.addEventHandler<TransportState>('state', (state) {
      // 详细日志: 包含层次标识和当前 Whixp 实例信息
      imLog(
        '📡 [L2:Connection] TransportState=$state | '
        'whixp=${_whixp.hashCode} | '
        'appState=$_connectionState | '
        'hasCompleter=${_connectionCompleter != null}',
        tag: 'XMPP-Layer',
      );

      switch (state) {
        case TransportState.pickingAddress:
          imLog('[L2] 正在解析服务器地址 (DNS lookup)...', tag: 'XMPP-Layer');

        case TransportState.connecting:
          imLog('[L2] Socket 正在连接... (创建 TCP 连接)', tag: 'XMPP-Layer');
          _connectionState = ConnectionState.connecting;
          _eventBus.emit(ConnectionStateChanged(_connectionState));

        case TransportState.tlsSuccess:
          imLog('[L2] TLS 握手成功 ✓', tag: 'XMPP-Layer');

        case TransportState.connected:
          imLog('[L2] Socket 已连接 ✓ (等待 XMPP Stream 和 Session)', tag: 'XMPP-Layer');

        case TransportState.reconnecting:
          // whixp 内部正在重连，暂停我们的重连管理器避免冲突
          imLog(
            '[L2] whixp 内部重连中 | '
            '恢复手段: whixp 自动重建 Socket | '
            '动作: 暂停 L5 重连管理器',
            tag: 'XMPP-Layer',
          );
          _reconnectManager.cancel();
          _connectionState = ConnectionState.connecting;
          _eventBus.emit(ConnectionStateChanged(_connectionState));

        case TransportState.disconnected:
        case TransportState.killed:
        case TransportState.terminated:
        case TransportState.connectionFailure:
          // 🔑 关键检查：忽略旧 Whixp 实例的断开事件
          // 场景：connect() 清理旧实例时会触发 disconnect，但此时 _whixp 已是新实例
          // 如果不检查，旧实例的断开事件会误触发重连，导致竞争条件
          if (_whixp != whixp) {
            imLogWarn(
              '[L2] ⚠️ 忽略旧 Whixp 断开事件 | '
              'state=$state | '
              'eventSource=${whixp.hashCode} | '
              'currentWhixp=${_whixp?.hashCode ?? "null"} | '
              '原因: 事件来自已被替换的旧实例',
              tag: 'XMPP-Layer',
            );
            return; // 忽略旧实例的事件，不触发重连
          }

          // 详细日志: 断开原因和恢复手段
          imLogWarn(
            '[L2] ❌ 连接断开! | '
            'state=$state | '
            'whixp=${_whixp.hashCode} | '
            '断开层: L1/L2 (Socket/Transport) | '
            '恢复手段: 需要重建 Socket + XMPP Stream + Session',
            tag: 'XMPP-Layer',
          );

          // 如果还在等待连接，标记失败
          if (_connectionCompleter != null &&
              !_connectionCompleter!.isCompleted) {
            imLog('[L5] 连接 Completer 尚未完成，标记为失败', tag: 'XMPP-Layer');
            _connectionCompleter!.completeError(
              StateError('连接在建立前断开: $state'),
            );
            _connectionCompleter = null;
          }

          _heartbeatManager.stop();
          _connectionState = ConnectionState.disconnected;
          _eventBus.emit(ConnectionStateChanged(_connectionState));

          // 使用网络错误原因，让重连管理器决定是否重连
          imLog(
            '[L5] 触发 ReconnectManager.scheduleReconnect(networkError) | '
            'attempts=${_reconnectManager.reconnectAttempts} | '
            'hasConnectedBefore=${_reconnectManager.hasConnectedSuccessfully}',
            tag: 'XMPP-Layer',
          );
          _reconnectManager.scheduleReconnect(
            reason: DisconnectReason.networkError,
          );

        case null:
          // 理论上不应该发生，但需要处理以满足 exhaustive switch
          imLogWarn('[L2] 收到 null TransportState (忽略)', tag: 'XMPP-Layer');
      }
    });
  }

  void _handleMessage(Message? message) {
    if (message == null) return;
    try {
      imLog('📨 收到 Message: from=${message.from}, type=${message.type}, id=${message.id}', tag: 'XMPP');
      _messageController.add(message);

      // 注意：收到消息只能证明入站通道正常，不能让服务器知道连接活跃
      // 心跳 ping 的目的是让服务器知道客户端还在，所以只在"发送"时跳过心跳
    } catch (e) {
      imLogError('处理消息失败', tag: 'XMPP', error: e);
    }
  }

  void _handlePresence(Presence? presence) {
    if (presence == null) return;
    try {
      _presenceController.add(presence);
    } catch (e) {
      imLogError('处理在线状态失败', tag: 'XMPP', error: e);
    }
  }

  void _handleIQ(IQ? iq) {
    if (iq == null) return;
    try {
      // 先检查是否是 ping 响应
      _heartbeatManager.handlePingResponse(iq.id, iq.type);
      _iqController.add(iq);
    } catch (e) {
      imLogError('处理 IQ 失败', tag: 'XMPP', error: e);
    }
  }

  // ===========================================================================
  // 私有方法 - 重连与心跳
  // ===========================================================================

  /// 内部重连方法
  ///
  /// 流程：
  /// 1. 检查缓存凭证是否存在
  /// 2. 尝试刷新凭证（如果设置了 credentialRefresher）
  /// 3. 使用新凭证或缓存凭证连接
  ///
  /// 注意：这是 L5 层的重连，会创建新的 L4 Whixp 实例
  /// 完整的连接层次会被重建: L1 Socket → L2 Connection → L3 Transport → L4 Whixp
  Future<void> _reconnect() async {
    imLog(
      '───────────────────────────────────────────────────────────────',
      tag: 'XMPP-Layer',
    );
    imLog(
      '[L5] 🔄 _reconnect() 调用 | '
      'currentState=$_connectionState | '
      'oldWhixp=${_whixp?.hashCode ?? "null"} | '
      'attempts=${_reconnectManager.reconnectAttempts}',
      tag: 'XMPP-Layer',
    );

    // Phase R20: 额外保护 - 如果已经连接或正在连接，跳过
    // 这是 scheduleReconnect() 检查的补充，防止定时器回调执行时状态已变化
    if (_connectionState == ConnectionState.connecting) {
      imLog(
        '[L5] _reconnect() 跳过：正在连接中',
        tag: 'XMPP-Layer',
      );
      return;
    }
    if (_connectionState == ConnectionState.connected) {
      imLog(
        '[L5] _reconnect() 跳过：已连接',
        tag: 'XMPP-Layer',
      );
      return;
    }

    if (_lastJid == null ||
        _lastPassword == null ||
        _lastWebsocketUrl == null) {
      imLogError(
        '[L5] ❌ 无法重连，缺少凭证 | '
        'hasJid=${_lastJid != null} | '
        'hasPassword=${_lastPassword != null} | '
        'hasUrl=${_lastWebsocketUrl != null}',
        tag: 'XMPP-Layer',
      );
      return;
    }

    imLog(
      '[L5] 重连目标: $_lastJid | '
      '恢复策略: 创建新 Whixp → 新 Socket → 新 XMPP Session',
      tag: 'XMPP-Layer',
    );

    // 尝试刷新凭证
    String password = _lastPassword!;
    final refresher = _credentialRefresher;
    if (refresher != null) {
      try {
        imLog('[L5] 刷新凭证中 (credentialRefresher)...', tag: 'XMPP-Layer');
        final newPassword = await refresher(_lastJid!);
        if (newPassword != null && newPassword.isNotEmpty) {
          password = newPassword;
          _lastPassword = newPassword; // 更新缓存
          imLog('[L5] 凭证刷新成功 ✓', tag: 'XMPP-Layer');
        } else {
          imLog('凭证刷新返回空，使用缓存凭证', tag: 'XMPP');
        }
      } catch (e) {
        imLogError('凭证刷新失败，中止重连', tag: 'XMPP', error: e);
        // 凭证刷新失败视为认证错误，不应继续重连
        _reconnectManager.markManualDisconnect();
        _eventBus.emit(ConnectionStateChanged(
          ConnectionState.error,
          errorMessage: '凭证已失效，请重新登录',
        ));
        return;
      }
    }

    await connect(
      fullJid: _lastJid!,
      password: password,
      websocketUrl: _lastWebsocketUrl!,
    );
  }

  /// 发送 Ping（由 HeartbeatManager 调用）
  void _sendPing(String pingId) {
    if (!isConnected || _whixp == null || _currentJid == null) return;

    // 从当前用户 JID 获取服务器域名
    final serverDomain = JidHelper.getJidDomain(_currentJid!);
    final iq = IQ()
      ..type = 'get'
      ..id = pingId
      ..to = JabberID(serverDomain);
    iq.payload = const PingStanza();

    _whixp?.send(iq);
  }

  /// 心跳判定死亡回调
  void _onHeartbeatDead() {
    _connectionState = ConnectionState.disconnected;
    _eventBus.emit(ConnectionStateChanged(
      _connectionState,
      errorMessage: '心跳检测失败，连接已断开',
    ));

    // 心跳死亡是网络问题，可以自动重连
    _reconnectManager.scheduleReconnect(reason: DisconnectReason.networkError);
  }

  /// 启用 Message Carbons (XEP-0280)
  Future<void> _enableCarbons() async {
    final result = await Carbons.enableSafe();

    if (result.success) {
      imLogSuccess('Carbons 已启用', tag: 'XMPP');
    } else {
      imLogWarn('启用 Carbons 失败: ${result.error}', tag: 'XMPP');
    }
  }

  /// 发送初始在线状态
  ///
  /// XMPP 协议要求客户端在认证成功后发送 <presence/> 告知服务器在线
  /// 否则服务器不会路由消息到此客户端
  void _sendInitialPresence() {
    imLog('_sendInitialPresence() 被调用', tag: 'XMPP');

    final whixp = _whixp;
    if (whixp == null) {
      imLogWarn('_sendInitialPresence: whixp 实例为 null，跳过', tag: 'XMPP');
      return;
    }

    try {
      // 🔧 P0 修复：设置 priority 确保多设备时的消息路由优先级
      // priority > 0 表示希望接收消息，值越大优先级越高
      // 移动端设置 50（标准移动设备优先级）
      final presence = Presence(priority: 50);
      imLog('   Presence 对象已创建 (type=${presence.type}, show=${presence.show}, priority=50)', tag: 'XMPP');

      whixp.send(presence);
      imLogSuccess('✅ 初始 Presence 已发送到服务器', tag: 'XMPP');
    } catch (e, stack) {
      imLogError('❌ 发送初始 Presence 失败: $e', tag: 'XMPP');
      imLogError('   堆栈: $stack', tag: 'XMPP');
      // 不抛出异常，允许继续
    }
  }

  /// Phase R15: 验证连接可用性
  ///
  /// 发送 Presence 后通过 ping 验证服务器是否真的收到了
  /// 解决"假连接"问题：状态显示已连接但消息发送失败
  ///
  /// 注意：这是异步操作，不阻塞 startSession 流程
  /// 如果验证失败，会发出警告事件，让 UI 层知道连接可能不稳定
  void _verifyConnectionAfterPresence() {
    // 异步执行，不阻塞
    Future<void>.microtask(() async {
      try {
        // 等待一小段时间让 Presence 到达服务器
        await Future<void>.delayed(const Duration(milliseconds: 500));

        if (!isConnected) {
          imLogWarn('验证时连接已断开，跳过', tag: 'XMPP');
          return;
        }

        final isAlive = await _heartbeatManager.pingNow();
        if (isAlive) {
          imLogSuccess('✅ 连接验证通过，服务器响应正常', tag: 'XMPP');
          // 通知连接已验证
          _eventBus.emit(ConnectionVerified(jid: _currentJid ?? ''));
        } else {
          imLogWarn('⚠️ 连接验证失败，ping 超时', tag: 'XMPP');
          // 发出警告事件，让 UI 知道连接可能不稳定
          _eventBus.emit(ConnectionUnstable(
            reason: '连接验证失败：服务器无响应',
            jid: _currentJid ?? '',
          ));
        }
      } catch (e) {
        imLogError('连接验证异常', tag: 'XMPP', error: e);
      }
    });
  }

  // ===========================================================================
  // 资源清理
  // ===========================================================================

  /// 释放资源
  Future<void> dispose() async {
    // Phase R15: 取消事件订阅
    _appResumedSubscription?.cancel();
    _networkRestoredSubscription?.cancel();

    _heartbeatManager.dispose();
    _reconnectManager.dispose();
    await disconnect();

    _messageController.close();
    _presenceController.close();
    _iqController.close();

    // 从生命周期监控注销
    ImLifecycleMonitor.instance.unregisterComponent('XmppConnection');
  }
}
