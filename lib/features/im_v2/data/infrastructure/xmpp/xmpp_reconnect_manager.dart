/// XMPP 重连管理器
///
/// 职责：
/// - 管理重连调度与状态
/// - 实现指数退避策略（RFC 6120 推荐）
/// - 控制重连次数限制
/// - 根据错误类型决定是否重连
///
/// 使用方式：
/// ```dart
/// final reconnectManager = XmppReconnectManager(
///   config: config,
///   onReconnect: () async => await connection.connect(...),
///   onStateChange: (state, attempt, maxAttempts) => eventBus.emit(...),
///   onMaxAttemptsReached: () => eventBus.emit(SystemError(...)),
/// );
/// ```
library;

import 'dart:async';
import 'dart:math';

import 'package:arise_edx/features/im_v2/core/config/im_config.dart';
import '../../../core/logging/im_logger.dart';

/// 断开连接的原因类型
///
/// 用于决定是否应该自动重连
enum DisconnectReason {
  /// 用户主动断开（不重连）
  manual,

  /// 认证失败：密码错误、账号不存在等（不重连）
  authenticationFailed,

  /// 网络问题：超时、连接断开等（自动重连）
  networkError,

  /// 服务器问题：过载、维护等（有限重连）
  serverError,

  /// 应用从后台恢复（立即重连）
  appResumed,

  /// 未知原因（根据 hasConnectedSuccessfully 决定）
  unknown,

  /// 账号冲突：在其他设备登录（不重连）
  ///
  /// 服务器发送 <stream:error><conflict/> 时触发
  /// 用户需要手动重新登录
  conflict,
}

/// 根据错误信息推断断开原因
DisconnectReason classifyDisconnectReason(dynamic error) {
  final errorStr = error?.toString().toLowerCase() ?? '';

  // 认证相关错误 - 不应重试
  if (errorStr.contains('auth') ||
      errorStr.contains('password') ||
      errorStr.contains('credential') ||
      errorStr.contains('not-authorized') ||
      errorStr.contains('forbidden') ||
      errorStr.contains('invalid') && errorStr.contains('user')) {
    return DisconnectReason.authenticationFailed;
  }

  // 网络相关错误 - 可以重试
  if (errorStr.contains('timeout') ||
      errorStr.contains('connection') ||
      errorStr.contains('network') ||
      errorStr.contains('socket') ||
      errorStr.contains('refused') ||
      errorStr.contains('reset') ||
      errorStr.contains('closed')) {
    return DisconnectReason.networkError;
  }

  // 服务器相关错误 - 有限重试
  if (errorStr.contains('503') ||
      errorStr.contains('overload') ||
      errorStr.contains('unavailable') ||
      errorStr.contains('maintenance')) {
    return DisconnectReason.serverError;
  }

  return DisconnectReason.unknown;
}

/// 重连管理器
///
/// 封装重连调度逻辑，使用回调与主连接类解耦
class XmppReconnectManager {
  final ImConfig _config;

  /// 执行重连的回调
  final Future<void> Function() _onReconnect;

  /// 重连状态变化回调
  final void Function(int attempt, int maxAttempts) _onStateChange;

  /// 达到最大重连次数的回调
  final void Function() _onMaxAttemptsReached;

  int _reconnectAttempts = 0;
  Timer? _reconnectTimer;
  bool _hasConnectedSuccessfully = false;

  /// Phase R18: 是否手动断开（阻止所有自动重连）
  bool _isManuallyDisconnected = false;

  XmppReconnectManager({
    required ImConfig config,
    required Future<void> Function() onReconnect,
    required void Function(int attempt, int maxAttempts) onStateChange,
    required void Function() onMaxAttemptsReached,
  })  : _config = config,
        _onReconnect = onReconnect,
        _onStateChange = onStateChange,
        _onMaxAttemptsReached = onMaxAttemptsReached;

  /// 当前重连尝试次数
  int get reconnectAttempts => _reconnectAttempts;

  /// 是否曾经成功连接过
  bool get hasConnectedSuccessfully => _hasConnectedSuccessfully;

  /// 标记连接成功
  ///
  /// 调用时机：session_start 事件触发时
  ///
  /// Phase R19: 必须取消 pending 的重连定时器
  /// 否则定时器可能在连接成功后仍然触发，导致重复连接
  void markConnectionSuccess() {
    _isManuallyDisconnected = false; // Phase R18: 重置手动断开标志
    _hasConnectedSuccessfully = true;
    _reconnectAttempts = 0;
    cancel(); // Phase R19: 取消 pending 的重连定时器
  }

  /// 标记主动断开（不应自动重连）
  void markManualDisconnect() {
    _isManuallyDisconnected = true; // Phase R18: 阻止所有后续自动重连
    _hasConnectedSuccessfully = false;
    _reconnectAttempts = 0;
    cancel();
  }

  /// 重置重连状态
  void reset() {
    _reconnectAttempts = 0;
  }

  /// 调度重连
  ///
  /// 根据断开原因决定是否重连：
  /// - [DisconnectReason.manual]: 不重连
  /// - [DisconnectReason.authenticationFailed]: 不重连（需用户修正）
  /// - [DisconnectReason.networkError]: 自动重连（指数退避）
  /// - [DisconnectReason.serverError]: 有限重连（更长间隔）
  /// - [DisconnectReason.appResumed]: 立即重连（重置计数，首次无延迟）
  /// - [DisconnectReason.unknown]: 根据 hasConnectedSuccessfully 决定
  void scheduleReconnect({DisconnectReason reason = DisconnectReason.unknown}) {
    // 详细日志: 重连决策入口
    imLog(
      '┌─────────────────────────────────────────────────────────────',
      tag: 'Reconnect',
    );
    imLog(
      '│ [L5:ReconnectManager] scheduleReconnect() | '
      'reason=${reason.name} | '
      'attempts=$_reconnectAttempts/${_config.maxReconnectAttempts} | '
      'hasConnectedBefore=$_hasConnectedSuccessfully | '
      'isManuallyDisconnected=$_isManuallyDisconnected',
      tag: 'Reconnect',
    );

    // Phase R18: 手动断开后阻止所有自动重连
    if (_isManuallyDisconnected) {
      imLog(
        '│ ⛔ 决策: 不重连 | 原因: 手动断开状态',
        tag: 'Reconnect',
      );
      imLog('└─────────────────────────────────────────────────────────────', tag: 'Reconnect');
      return;
    }

    // 主动断开或认证失败 - 不重连
    if (reason == DisconnectReason.manual) {
      imLog(
        '│ ⛔ 决策: 不重连 | 原因: 用户主动断开',
        tag: 'Reconnect',
      );
      imLog('└─────────────────────────────────────────────────────────────', tag: 'Reconnect');
      return;
    }

    if (reason == DisconnectReason.authenticationFailed) {
      imLogError(
        '│ ⛔ 决策: 不重连 | 原因: 认证失败 (需用户修正凭证)',
        tag: 'Reconnect',
      );
      _hasConnectedSuccessfully = false; // 重置，防止后续误重连
      imLog('└─────────────────────────────────────────────────────────────', tag: 'Reconnect');
      return;
    }

    // 账号冲突：在其他设备登录，不重连（避免互踢循环）
    if (reason == DisconnectReason.conflict) {
      imLogWarn(
        '│ ⛔ 决策: 不重连 | 原因: 账号冲突 (在其他设备登录)',
        tag: 'Reconnect',
      );
      _isManuallyDisconnected = true; // 阻止后续自动重连
      _hasConnectedSuccessfully = false;
      imLog('└─────────────────────────────────────────────────────────────', tag: 'Reconnect');
      return;
    }

    // 未知原因时，检查是否曾成功连接
    if (reason == DisconnectReason.unknown && !_hasConnectedSuccessfully) {
      imLog(
        '│ ⛔ 决策: 不重连 | 原因: 从未成功连接且原因未知',
        tag: 'Reconnect',
      );
      imLog('└─────────────────────────────────────────────────────────────', tag: 'Reconnect');
      return;
    }

    // appResumed 重置计数并立即重连
    // 这是用户视角的"新尝试"，不应累计之前的失败次数
    if (reason == DisconnectReason.appResumed) {
      _reconnectAttempts = 0; // 重置计数
      cancel(); // 取消之前的重连计时器
      imLog(
        '│ ✅ 决策: 立即重连 | '
        '原因: 应用恢复 (appResumed) | '
        '动作: 重置计数，无延迟立即重连',
        tag: 'Reconnect',
      );
      _reconnectAttempts = 1;
      _onStateChange(_reconnectAttempts, _config.maxReconnectAttempts);
      imLog('└─────────────────────────────────────────────────────────────', tag: 'Reconnect');
      // 使用 microtask 确保状态更新后再重连
      Future<void>.microtask(() async {
        // Phase R19: 执行前检查手动断开状态
        if (_isManuallyDisconnected) {
          imLog('[L5:ReconnectManager] 执行前检查: 手动断开状态，取消重连', tag: 'Reconnect');
          return;
        }
        imLog('[L5:ReconnectManager] 执行 _onReconnect()...', tag: 'Reconnect');
        try {
          await _onReconnect();
          imLog('[L5:ReconnectManager] _onReconnect() 完成 ✓', tag: 'Reconnect');
        } catch (e) {
          imLogError('[L5:ReconnectManager] _onReconnect() 失败', tag: 'Reconnect', error: e);
          final newReason = classifyDisconnectReason(e);
          imLog('[L5:ReconnectManager] 错误分类为: ${newReason.name}，调度下次重连', tag: 'Reconnect');
          scheduleReconnect(reason: newReason);
        }
      });
      return;
    }

    // 网络/服务器错误 - 可以重连
    if (_reconnectAttempts >= _config.maxReconnectAttempts) {
      imLogError(
        '│ ⛔ 决策: 停止重连 | '
        '原因: 达到最大重连次数 ($_reconnectAttempts/${_config.maxReconnectAttempts}) | '
        '用户需手动重连',
        tag: 'Reconnect',
      );
      _onMaxAttemptsReached();
      imLog('└─────────────────────────────────────────────────────────────', tag: 'Reconnect');
      return;
    }

    _reconnectAttempts++;

    // 指数退避：2^n，带上限和抖动
    // RFC 6120 (XMPP Core) 推荐策略
    final baseDelay =
        _config.reconnectBaseDelaySec * pow(2, _reconnectAttempts - 1);

    // 服务器错误使用更长的基础间隔
    final adjustedBase = reason == DisconnectReason.serverError
        ? baseDelay * 2  // 服务器错误，加倍间隔
        : baseDelay;

    final cappedDelay = min(adjustedBase.toDouble(), 300.0); // 最大 5 分钟
    final jitter = (Random().nextDouble() - 0.5) * 0.2; // ±10% 抖动
    final finalDelay = (cappedDelay * (1 + jitter)).toInt();
    final delay = Duration(seconds: finalDelay);

    imLog(
      '│ ✅ 决策: 延迟重连 | '
      'delay=${delay.inSeconds}s | '
      '尝试 $_reconnectAttempts/${_config.maxReconnectAttempts} | '
      'baseDelay=${baseDelay}s | '
      'reason=${reason.name}',
      tag: 'Reconnect',
    );
    imLog('└─────────────────────────────────────────────────────────────', tag: 'Reconnect');

    _onStateChange(_reconnectAttempts, _config.maxReconnectAttempts);

    _reconnectTimer = Timer(delay, () async {
      // Phase R20: 执行前检查手动断开状态（修复重连循环问题）
      // 场景：定时器触发时，新连接可能已建立并调用了 markManualDisconnect()
      if (_isManuallyDisconnected) {
        imLog('[L5:ReconnectManager] 定时器触发但手动断开状态，取消重连', tag: 'Reconnect');
        return;
      }
      imLog('[L5:ReconnectManager] 定时器触发，执行 _onReconnect()...', tag: 'Reconnect');
      try {
        await _onReconnect();
        imLog('[L5:ReconnectManager] _onReconnect() 完成 ✓', tag: 'Reconnect');
      } catch (e) {
        imLogError('[L5:ReconnectManager] _onReconnect() 失败', tag: 'Reconnect', error: e);
        // 根据新错误分类决定是否继续重连
        final newReason = classifyDisconnectReason(e);
        imLog('[L5:ReconnectManager] 错误分类为: ${newReason.name}，调度下次重连', tag: 'Reconnect');
        scheduleReconnect(reason: newReason);
      }
    });
  }

  /// 取消重连计时器
  void cancel() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
  }

  /// 释放资源
  void dispose() {
    cancel();
  }
}
