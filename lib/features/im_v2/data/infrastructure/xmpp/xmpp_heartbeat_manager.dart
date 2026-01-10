/// XMPP 心跳管理器 (XEP-0199 Ping)
///
/// 职责：
/// - 定期发送 XMPP Ping 检测连接存活
/// - 处理 Ping 响应和超时
/// - 连续失败时触发断开回调
///
/// 使用方式：
/// ```dart
/// final heartbeatManager = XmppHeartbeatManager(
///   config: config,
///   onSendPing: (pingId) => connection.send(pingIQ),
///   onConnectionDead: () => connection.handleDisconnect(),
/// );
/// ```
library;

import 'dart:async';

import 'package:arise_edx/features/im_v2/core/config/im_config.dart';
import '../../../core/logging/im_logger.dart';

/// Ping 模式
enum PingMode {
  /// 活跃模式 - 使用 pingMinIntervalSec (30s)
  active,

  /// 空闲模式 - 使用 pingMaxIntervalSec (300s)
  idle,
}

/// 心跳管理器
///
/// 封装 XEP-0199 Ping 心跳检测逻辑
///
/// 特性（基于 Conversations 设计）：
/// - 动态 Ping 间隔：UI 活跃时 30s，后台时 300s
/// - 低超时模式：推送唤醒后 1s 快速验证
/// - 网络恢复延迟：网络恢复后延迟 30s 再 Ping
class XmppHeartbeatManager {
  final ImConfig _config;

  /// 发送 Ping 的回调
  final void Function(String pingId) _onSendPing;

  /// 连接判定死亡的回调
  final void Function() _onConnectionDead;

  Timer? _pingTimer;
  Timer? _pingTimeoutTimer;
  String? _pendingPingId;
  int _consecutivePingFailures = 0;
  static const int _maxPingFailures = 2; // 连续失败次数触发断开

  /// 最后一次网络活动时间（发送消息等）
  /// 如果近期有活动，说明连接正常，可以跳过心跳
  DateTime? _lastActivityTime;

  /// 当前 Ping 模式（活跃/空闲）
  PingMode _pingMode = PingMode.active;

  /// 是否处于低超时模式（推送唤醒后启用）
  bool _lowPingTimeoutMode = false;

  /// 低超时模式自动恢复定时器
  Timer? _lowTimeoutRecoveryTimer;

  /// 网络恢复延迟定时器
  Timer? _networkRecoveryDelayTimer;

  XmppHeartbeatManager({
    required ImConfig config,
    required void Function(String pingId) onSendPing,
    required void Function() onConnectionDead,
  })  : _config = config,
        _onSendPing = onSendPing,
        _onConnectionDead = onConnectionDead;

  /// 是否有待响应的 Ping
  bool get hasPendingPing => _pendingPingId != null;

  /// 当前待响应的 Ping ID
  String? get pendingPingId => _pendingPingId;

  /// 连续失败次数
  int get consecutiveFailures => _consecutivePingFailures;

  /// 当前 Ping 模式
  PingMode get pingMode => _pingMode;

  /// 是否处于低超时模式
  bool get isLowPingTimeoutMode => _lowPingTimeoutMode;

  /// 获取当前使用的 Ping 间隔（秒）
  int get currentIntervalSec {
    return _pingMode == PingMode.active
        ? _config.pingMinIntervalSec
        : _config.pingMaxIntervalSec;
  }

  /// 获取当前使用的 Ping 超时（秒）
  int get currentTimeoutSec {
    return _lowPingTimeoutMode
        ? _config.lowPingTimeoutSec
        : _config.pingTimeoutSec;
  }

  /// 是否应该在发送前先 ping 验证
  ///
  /// 条件：
  /// 1. 有未响应的 ping（说明可能断了）
  /// 2. 距离上次活动超过心跳间隔（长时间无通信）
  bool get shouldPingBeforeSend {
    // 有未响应的 ping，可能断了
    if (_pendingPingId != null) return true;

    // 检查上次活动时间
    final lastActivity = _lastActivityTime;
    if (lastActivity == null) return false;

    final elapsed = DateTime.now().difference(lastActivity);
    final threshold = Duration(seconds: currentIntervalSec);
    return elapsed > threshold;
  }

  /// 立即发送 ping 并等待响应
  ///
  /// 用于在关键操作前验证连接活跃性
  /// 返回 true 表示连接存活，false 表示超时
  Future<bool> pingNow() async {
    final timeoutSec = currentTimeoutSec;

    // 如果有未响应的 ping，等待它完成或超时
    if (_pendingPingId != null) {
      imLog('已有 pending ping，等待结果...', tag: 'Heartbeat');
      // 等待当前 ping 超时（最多等待 timeoutSec）
      final timeout = Duration(seconds: timeoutSec + 1);
      final startTime = DateTime.now();
      while (_pendingPingId != null) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        if (DateTime.now().difference(startTime) > timeout) {
          imLogWarn('等待 pending ping 超时', tag: 'Heartbeat');
          return false;
        }
      }
      // pending ping 完成后，检查失败计数
      return _consecutivePingFailures == 0;
    }

    // 发送新的 ping
    final completer = Completer<bool>();
    final pingId = 'ping-now-${DateTime.now().millisecondsSinceEpoch}';
    _pendingPingId = pingId;

    try {
      _onSendPing(pingId);
      imLog('立即 ping - $pingId (timeout=${timeoutSec}s)', tag: 'Heartbeat');

      // 设置超时（使用当前超时模式）
      final timeout = Duration(seconds: timeoutSec);
      _pingTimeoutTimer = Timer(timeout, () {
        if (_pendingPingId == pingId && !completer.isCompleted) {
          _consecutivePingFailures++;
          _pendingPingId = null;
          imLogWarn('立即 ping 超时 - $pingId', tag: 'Heartbeat');
          completer.complete(false);
        }
      });

      // 轮询等待响应
      while (!completer.isCompleted) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        // handlePingResponse 会清除 _pendingPingId 并重置 _consecutivePingFailures
        if (_pendingPingId == null && !completer.isCompleted) {
          completer.complete(true);
        }
      }

      return completer.future;
    } catch (e) {
      imLogError('立即 ping 失败', tag: 'Heartbeat', error: e);
      _pendingPingId = null;
      return false;
    }
  }

  /// 启动心跳检测
  ///
  /// 使用当前 Ping 模式的间隔启动定时器
  void start() {
    if (!_config.pingEnabled) {
      imLog('[L5:Heartbeat] 心跳检测已禁用 (config.pingEnabled=false)', tag: 'Heartbeat');
      return;
    }

    stop(); // 确保之前的定时器已清理

    final interval = Duration(seconds: currentIntervalSec);
    imLog(
      '[L5:Heartbeat] 🫀 启动心跳检测 | '
      'mode=${_pingMode.name} | '
      'interval=${interval.inSeconds}s | '
      'timeout=${currentTimeoutSec}s | '
      'maxFailures=$_maxPingFailures',
      tag: 'Heartbeat',
    );

    _pingTimer = Timer.periodic(interval, (_) => _sendPing());
  }

  /// 切换到活跃模式（UI 交互时调用）
  ///
  /// 使用较短的 Ping 间隔（30s）确保消息及时性
  void setActiveMode() {
    if (_pingMode == PingMode.active) return;

    _pingMode = PingMode.active;
    imLog(
      '[L5:Heartbeat] 🔄 切换到活跃模式 | interval=${_config.pingMinIntervalSec}s',
      tag: 'Heartbeat',
    );

    // 重启定时器以应用新间隔
    if (_pingTimer != null) {
      start();
    }
  }

  /// 切换到空闲模式（后台或无交互时调用）
  ///
  /// 使用较长的 Ping 间隔（300s）节省电量
  void setIdleMode() {
    if (_pingMode == PingMode.idle) return;

    _pingMode = PingMode.idle;
    imLog(
      '[L5:Heartbeat] 🔄 切换到空闲模式 | interval=${_config.pingMaxIntervalSec}s',
      tag: 'Heartbeat',
    );

    // 重启定时器以应用新间隔
    if (_pingTimer != null) {
      start();
    }
  }

  /// 进入低超时模式（收到推送通知后调用）
  ///
  /// 使用 1s 超时快速验证连接是否存活
  /// 自动在正常 Ping 超时后恢复
  void enterLowPingTimeoutMode() {
    if (_lowPingTimeoutMode) return;

    _lowPingTimeoutMode = true;
    imLog(
      '[L5:Heartbeat] ⚡ 进入低超时模式 | timeout=${_config.lowPingTimeoutSec}s',
      tag: 'Heartbeat',
    );

    // 设置自动恢复定时器（一个正常 Ping 周期后恢复）
    _lowTimeoutRecoveryTimer?.cancel();
    _lowTimeoutRecoveryTimer = Timer(
      Duration(seconds: _config.pingTimeoutSec),
      () => _exitLowPingTimeoutMode(),
    );
  }

  /// 退出低超时模式（内部使用）
  void _exitLowPingTimeoutMode() {
    if (!_lowPingTimeoutMode) return;

    _lowPingTimeoutMode = false;
    _lowTimeoutRecoveryTimer?.cancel();
    _lowTimeoutRecoveryTimer = null;
    imLog(
      '[L5:Heartbeat] 🔄 恢复正常超时模式 | timeout=${_config.pingTimeoutSec}s',
      tag: 'Heartbeat',
    );
  }

  /// 网络恢复后延迟验证连接
  ///
  /// 不立即发送 Ping，而是等待网络稳定后再验证
  /// 避免网络刚恢复时的误判
  ///
  /// 使用场景：HandleNetworkChangeUseCase 检测到网络恢复时调用
  void scheduleDelayedPing() {
    // 取消之前的延迟定时器
    _networkRecoveryDelayTimer?.cancel();

    final delaySec = _config.postConnectivityChangePingDelaySec;
    imLog(
      '[L5:Heartbeat] 📶 调度延迟 Ping | delay=${delaySec}s',
      tag: 'Heartbeat',
    );

    _networkRecoveryDelayTimer = Timer(
      Duration(seconds: delaySec),
      () {
        _networkRecoveryDelayTimer = null;
        imLog('[L5:Heartbeat] 📶 网络恢复延迟结束，发送验证 Ping', tag: 'Heartbeat');
        _sendPing();
      },
    );
  }

  /// 取消延迟 Ping（如果正在等待）
  void cancelDelayedPing() {
    if (_networkRecoveryDelayTimer != null) {
      _networkRecoveryDelayTimer?.cancel();
      _networkRecoveryDelayTimer = null;
      imLog('[L5:Heartbeat] 取消延迟 Ping', tag: 'Heartbeat');
    }
  }

  /// 停止心跳检测
  void stop() {
    _pingTimer?.cancel();
    _pingTimer = null;
    _pingTimeoutTimer?.cancel();
    _pingTimeoutTimer = null;
    _lowTimeoutRecoveryTimer?.cancel();
    _lowTimeoutRecoveryTimer = null;
    _networkRecoveryDelayTimer?.cancel();
    _networkRecoveryDelayTimer = null;
    _pendingPingId = null;
  }

  /// 重置失败计数和模式（连接成功时调用）
  void reset() {
    _consecutivePingFailures = 0;
    _lastActivityTime = null;
    _lowPingTimeoutMode = false;
    _pingMode = PingMode.active; // 新连接默认活跃模式
    _lowTimeoutRecoveryTimer?.cancel();
    _lowTimeoutRecoveryTimer = null;
  }

  /// 通知有网络活动（发送消息时调用）
  ///
  /// 如果近期有活动，说明连接正常，可以跳过心跳
  void notifyActivity() {
    _lastActivityTime = DateTime.now();
    // 有活动也重置失败计数
    _consecutivePingFailures = 0;
  }

  /// 处理 IQ 响应，检查是否是 Ping 响应
  ///
  /// 返回 true 如果是 Ping 响应（已处理）
  bool handlePingResponse(String? id, String? type) {
    // 检查是否是当前等待的 ping 响应
    if (id == _pendingPingId && (type == 'result' || type == 'error')) {
      _pingTimeoutTimer?.cancel();
      _pingTimeoutTimer = null;
      _pendingPingId = null;
      _consecutivePingFailures = 0; // 重置失败计数

      imLog('[L5:Heartbeat] ✓ Ping 响应 | id=$id | type=$type | failures重置为0', tag: 'Heartbeat');
      return true;
    }
    return false;
  }

  /// 发送 Ping
  void _sendPing() {
    // 如果有未响应的 ping，跳过本次
    if (_pendingPingId != null) {
      imLogWarn(
        '[L5:Heartbeat] ⚠️ 跳过本次 Ping | 原因: 上次 Ping 未响应 | pendingId=$_pendingPingId',
        tag: 'Heartbeat',
      );
      return;
    }

    // 如果近期有活动，跳过心跳（连接明显正常）
    final lastActivity = _lastActivityTime;
    if (lastActivity != null) {
      final elapsed = DateTime.now().difference(lastActivity);
      final interval = Duration(seconds: currentIntervalSec);
      if (elapsed < interval) {
        imLog(
          '[L5:Heartbeat] 跳过 Ping | 原因: 近期有活动 (${elapsed.inSeconds}s前)',
          tag: 'Heartbeat',
        );
        return;
      }
    }

    // 生成 ping ID
    final pingId = 'ping-${DateTime.now().millisecondsSinceEpoch}';
    _pendingPingId = pingId;

    final timeoutSec = currentTimeoutSec;
    final isLowTimeout = _lowPingTimeoutMode;

    try {
      _onSendPing(pingId);
      imLog(
        '[L5:Heartbeat] 🏓 发送 Ping | '
        'id=$pingId | '
        'timeout=${timeoutSec}s${isLowTimeout ? " (低超时)" : ""} | '
        'mode=${_pingMode.name}',
        tag: 'Heartbeat',
      );

      // 设置超时定时器（使用当前超时模式）
      final timeout = Duration(seconds: timeoutSec);
      _pingTimeoutTimer = Timer(timeout, () => _onPingTimeout(pingId));
    } catch (e) {
      imLogError('[L5:Heartbeat] 发送 Ping 失败', tag: 'Heartbeat', error: e);
      _pendingPingId = null;
    }
  }

  /// Ping 超时处理
  void _onPingTimeout(String pingId) {
    // 确保是当前等待的 ping
    if (_pendingPingId != pingId) return;

    _consecutivePingFailures++;
    imLogWarn(
      '[L5:Heartbeat] ⏰ Ping 超时 | '
      'pingId=$pingId | '
      '连续失败 $_consecutivePingFailures/$_maxPingFailures',
      tag: 'Heartbeat',
    );
    _pendingPingId = null;

    // 连续失败达到阈值，触发断开回调
    if (_consecutivePingFailures >= _maxPingFailures) {
      imLogError(
        '[L5:Heartbeat] ❌ 心跳检测失败! | '
        '连续失败 $_consecutivePingFailures 次 | '
        '判定: L1/L2 连接可能已断开 | '
        '动作: 调用 onConnectionDead → 触发重连',
        tag: 'Heartbeat',
      );
      stop();
      _onConnectionDead();
    }
  }

  /// 释放资源
  void dispose() {
    stop();
  }
}
