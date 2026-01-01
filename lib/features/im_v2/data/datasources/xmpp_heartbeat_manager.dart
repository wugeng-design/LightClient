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

import 'package:arise_edx/features/im_v2/core/im_config.dart';
import '../../core/im_logger.dart';

/// 心跳管理器
///
/// 封装 XEP-0199 Ping 心跳检测逻辑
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
    final threshold = Duration(seconds: _config.pingIntervalSec);
    return elapsed > threshold;
  }

  /// 立即发送 ping 并等待响应
  ///
  /// 用于在关键操作前验证连接活跃性
  /// 返回 true 表示连接存活，false 表示超时
  Future<bool> pingNow() async {
    // 如果有未响应的 ping，等待它完成或超时
    if (_pendingPingId != null) {
      imLog('已有 pending ping，等待结果...', tag: 'Heartbeat');
      // 等待当前 ping 超时（最多等待 pingTimeoutSec）
      final timeout = Duration(seconds: _config.pingTimeoutSec + 1);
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
      imLog('立即 ping - $pingId', tag: 'Heartbeat');

      // 设置超时
      final timeout = Duration(seconds: _config.pingTimeoutSec);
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
  void start() {
    if (!_config.pingEnabled) {
      imLog('[L5:Heartbeat] 心跳检测已禁用 (config.pingEnabled=false)', tag: 'Heartbeat');
      return;
    }

    stop(); // 确保之前的定时器已清理

    final interval = Duration(seconds: _config.pingIntervalSec);
    imLog(
      '[L5:Heartbeat] 🫀 启动心跳检测 | '
      'interval=${interval.inSeconds}s | '
      'timeout=${_config.pingTimeoutSec}s | '
      'maxFailures=$_maxPingFailures',
      tag: 'Heartbeat',
    );

    _pingTimer = Timer.periodic(interval, (_) => _sendPing());
  }

  /// 停止心跳检测
  void stop() {
    _pingTimer?.cancel();
    _pingTimer = null;
    _pingTimeoutTimer?.cancel();
    _pingTimeoutTimer = null;
    _pendingPingId = null;
  }

  /// 重置失败计数（连接成功时调用）
  void reset() {
    _consecutivePingFailures = 0;
    _lastActivityTime = null;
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
      final interval = Duration(seconds: _config.pingIntervalSec);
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

    try {
      _onSendPing(pingId);
      imLog(
        '[L5:Heartbeat] 🏓 发送 Ping | id=$pingId | timeout=${_config.pingTimeoutSec}s',
        tag: 'Heartbeat',
      );

      // 设置超时定时器
      final timeout = Duration(seconds: _config.pingTimeoutSec);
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
