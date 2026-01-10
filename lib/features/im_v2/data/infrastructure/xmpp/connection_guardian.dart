/// 连接守护者
///
/// 职责：
/// - 统一管理连接状态监控
/// - 发送失败时触发重连（带节流）
/// - 提供连接可用性查询
///
/// 设计原则：
/// - 定时心跳检测：委托给 HeartbeatManager（30秒周期）
/// - 重连调度：委托给 ReconnectManager（指数退避）
/// - 本类只做协调和节流
///
/// 使用方式：
/// ```dart
/// final guardian = ConnectionGuardian(
///   isConnected: () => connection.isConnected,
///   isConnectionHealthy: () => connection.isConnectionHealthy,
///   triggerReconnect: () => reconnectManager.scheduleReconnect(...),
/// );
///
/// // 发送前检查
/// if (!guardian.isAvailable) {
///   throw StateError('连接不可用');
/// }
///
/// // 发送失败时通知
/// guardian.notifySendFailure(error);
/// ```
library;

import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/xmpp/xmpp_reconnect_manager.dart';

/// 连接守护者
///
/// 协调心跳检测和重连，提供统一的连接状态管理
class ConnectionGuardian {
  /// 检查是否已连接（底层 socket 连接）
  final bool Function() _isConnected;

  /// 检查连接是否健康（无待响应 ping，无连续失败）
  final bool Function() _isConnectionHealthy;

  /// 触发重连
  final void Function(DisconnectReason reason) _triggerReconnect;

  /// 最近一次重连触发时间（用于节流）
  DateTime? _lastReconnectTrigger;

  /// 重连冷却时间
  /// 避免短时间内多次发送失败导致频繁重连
  static const Duration _reconnectCooldown = Duration(seconds: 5);

  ConnectionGuardian({
    required bool Function() isConnected,
    required bool Function() isConnectionHealthy,
    required void Function(DisconnectReason reason) triggerReconnect,
  })  : _isConnected = isConnected,
        _isConnectionHealthy = isConnectionHealthy,
        _triggerReconnect = triggerReconnect;

  /// 连接是否可用
  ///
  /// 条件：
  /// 1. 底层已连接
  /// 2. 连接健康（无待响应 ping 或无连续失败）
  ///
  /// 这是快速检查，不发送网络请求
  bool get isAvailable {
    if (!_isConnected()) {
      return false;
    }
    return _isConnectionHealthy();
  }

  /// 通知发送失败
  ///
  /// 当消息发送失败时调用，Guardian 会：
  /// 1. 判断是否是连接相关错误
  /// 2. 如果是，且不在冷却期，触发重连
  ///
  /// [error] 发送失败的错误对象
  void notifySendFailure(Object error) {
    final reason = classifyDisconnectReason(error);

    // 只处理网络相关错误
    if (reason != DisconnectReason.networkError &&
        reason != DisconnectReason.serverError &&
        reason != DisconnectReason.unknown) {
      imLog('发送失败但非网络错误，不触发重连: ${reason.name}', tag: 'Guardian');
      return;
    }

    // 检查是否在冷却期
    final now = DateTime.now();
    final lastTrigger = _lastReconnectTrigger;
    if (lastTrigger != null && now.difference(lastTrigger) < _reconnectCooldown) {
      imLog('重连冷却中，跳过 (${_reconnectCooldown.inSeconds}s 内已触发)', tag: 'Guardian');
      return;
    }

    // 触发重连
    _lastReconnectTrigger = now;
    imLogWarn('发送失败，触发重连 (reason: ${reason.name})', tag: 'Guardian');
    _triggerReconnect(reason);
  }

  /// 重置冷却状态
  ///
  /// 当连接成功恢复时调用，允许下次立即触发重连
  void resetCooldown() {
    _lastReconnectTrigger = null;
  }

  /// 是否在重连冷却期
  bool get isInCooldown {
    final lastTrigger = _lastReconnectTrigger;
    if (lastTrigger == null) return false;
    return DateTime.now().difference(lastTrigger) < _reconnectCooldown;
  }
}
