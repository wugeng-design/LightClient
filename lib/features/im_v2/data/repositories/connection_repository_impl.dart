/// Connection Repository Implementation
///
/// ConnectionRepository 接口的具体实现
///
/// 职责：
/// - 实现 Domain 层定义的连接管理契约
/// - 封装 XmppConnection 的连接操作
/// - 转换 EventBus 事件为 Repository Stream
///
/// 架构位置：
/// ```
/// Domain 层                          Data 层
/// ┌────────────────────┐            ┌─────────────────────────────────┐
/// │ConnectionRepository│◄─implements─│ ConnectionRepositoryImpl        │
/// │   (interface)      │            │   └─ XmppConnection             │
/// └────────────────────┘            └─────────────────────────────────┘
/// ```
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;

import '../../core/logging/im_logger.dart';
import '../../core/utils/jid_helper.dart';
import '../../core/events/event_bus.dart';
import '../../core/config/im_config.dart';
import '../../domain/events/im_event.dart';
import '../../domain/repositories/connection_repository.dart';
import '../infrastructure/xmpp/xmpp_connection.dart';
import '../infrastructure/xmpp/xmpp_reconnect_manager.dart';

/// 连接仓库实现
///
/// 封装 XmppConnection，提供 Clean Architecture 兼容的接口。
class ConnectionRepositoryImpl implements ConnectionRepository {
  final XmppConnection _xmppConnection;
  final EventBus _eventBus;
  final ImConfig _config;

  /// 缓存的连接凭证（用于重连）
  ConnectionCredentials? _lastCredentials;

  ConnectionRepositoryImpl({
    required XmppConnection xmppConnection,
    required EventBus eventBus,
    required ImConfig config,
  })  : _xmppConnection = xmppConnection,
        _eventBus = eventBus,
        _config = config;

  // ===========================================================================
  // 连接管理
  // ===========================================================================

  @override
  Future<void> connect(ConnectionCredentials credentials) async {
    // 保存凭证用于重连
    _lastCredentials = credentials;

    // 构建连接 URL
    final websocketUrl = credentials.websocketUrl ??
        _buildDefaultWebsocketUrl(credentials.bareJid, useTLS: credentials.useTLS);

    // 构建完整 JID（带 resource）
    final fullJid = _buildFullJid(credentials.bareJid, credentials.resource);

    // 🔐 调试：打印连接凭证（token 只显示前后10位）
    final token = credentials.password;
    final tokenPreview = token.length > 20
        ? '${token.substring(0, 10)}...${token.substring(token.length - 10)}'
        : '***短token***';
    imLogInfo('🔐 IM 连接登录: bareJid=${credentials.bareJid}, fullJid=$fullJid, token=$tokenPreview (len=${token.length}), url=$websocketUrl', tag: 'Connection');

    await _xmppConnection.connect(
      fullJid: fullJid,
      password: credentials.password,
      websocketUrl: websocketUrl,
    );
  }

  @override
  Future<void> disconnect() async {
    imLog('断开连接', tag: 'Connection');
    await _xmppConnection.disconnect();
    _lastCredentials = null;
  }

  @override
  Future<void> disconnectFast() async {
    imLog('⚡ 快速断开连接', tag: 'Connection');
    await _xmppConnection.disconnectFast();
    _lastCredentials = null;
  }

  @override
  Future<void> reconnect() async {
    if (_lastCredentials == null) {
      throw StateError('无法重连：没有上次连接的凭证');
    }

    imLog('手动重连', tag: 'Connection');
    await _xmppConnection.manualReconnect();
  }

  // ===========================================================================
  // 状态查询
  // ===========================================================================

  @override
  bool get isConnected => _xmppConnection.isConnected;

  @override
  ConnectionState get currentState => _xmppConnection.connectionState;

  @override
  String? get currentUserBareJid => _xmppConnection.currentJid;

  // ===========================================================================
  // 状态监听
  // ===========================================================================

  @override
  Stream<ConnectionStateChanged> get onConnectionStateChanged {
    return _eventBus.on<ConnectionStateChanged>();
  }

  // ===========================================================================
  // 网络检测
  // ===========================================================================

  @override
  Future<bool> ping({Duration timeout = const Duration(seconds: 5)}) async {
    try {
      // 使用 HeartbeatManager 的 pingNow() 方法
      // 这会立即发送 XMPP Ping 并等待响应
      final result = await _xmppConnection.pingNow(timeout: timeout);

      if (result) {
        imLog('Ping 成功', tag: 'Connection');
      } else {
        imLogWarn('Ping 失败或超时', tag: 'Connection');
      }

      return result;
    } catch (e) {
      imLogError('Ping 异常', tag: 'Connection', error: e);
      return false;
    }
  }

  // ===========================================================================
  // 心跳模式控制（Phase 2.5）
  // ===========================================================================

  @override
  void setHeartbeatActiveMode() {
    _xmppConnection.setHeartbeatActiveMode();
  }

  @override
  void setHeartbeatIdleMode() {
    _xmppConnection.setHeartbeatIdleMode();
  }

  @override
  void enterLowPingTimeoutMode() {
    _xmppConnection.enterLowPingTimeoutMode();
  }

  @override
  void scheduleDelayedPing() {
    _xmppConnection.scheduleDelayedPing();
  }

  @override
  void cancelDelayedPing() {
    _xmppConnection.cancelDelayedPing();
  }

  // ===========================================================================
  // 🔧 前台恢复优化（Phase 2.5）
  // ===========================================================================

  @override
  Future<bool> fastRecoveryPing() async {
    if (!isConnected) {
      imLogWarn('🔧 快速恢复 Ping: 未连接，直接返回 false', tag: 'Connection');
      return false;
    }

    try {
      // 使用配置的短超时进行快速验证
      final timeout = Duration(seconds: _config.fastRecoveryPingTimeoutSec);
      imLog('🔧 快速恢复 Ping: 开始验证 (timeout=${timeout.inSeconds}s)', tag: 'Connection');

      final result = await _xmppConnection.pingNow(timeout: timeout);

      if (result) {
        imLogSuccess('🔧 快速恢复 Ping: 连接正常', tag: 'Connection');
        return true;
      } else {
        // 🔧 单次失败即触发重连（不等待第二次失败）
        imLogWarn('🔧 快速恢复 Ping: 验证失败，触发重连', tag: 'Connection');
        _xmppConnection.scheduleReconnect(reason: DisconnectReason.networkError);
        return false;
      }
    } catch (e) {
      imLogError('🔧 快速恢复 Ping: 异常', tag: 'Connection', error: e);
      _xmppConnection.scheduleReconnect(reason: DisconnectReason.networkError);
      return false;
    }
  }

  @override
  Future<void> predictiveReconnect() async {
    imLog('🔧 预判性重连: 长时间后台，直接重建连接', tag: 'Connection');

    // 使用 manualReconnect，它会：
    // 1. 取消现有重连计划
    // 2. 重置重连计数器
    // 3. 清理旧连接并建立新连接（connect() 内部处理）
    try {
      await _xmppConnection.manualReconnect();
      imLogSuccess('🔧 预判性重连: 完成', tag: 'Connection');
    } catch (e) {
      imLogError('🔧 预判性重连: 失败', tag: 'Connection', error: e);
      // 失败后让重连管理器处理
      _xmppConnection.scheduleReconnect(reason: DisconnectReason.networkError);
    }
  }

  // ===========================================================================
  // 私有辅助方法
  // ===========================================================================

  /// 构建连接地址
  ///
  /// 根据平台返回不同格式：
  /// - Web: WebSocket URL (ws://domain:5280/ws 或 wss://domain:5443/ws)
  /// - Native: 仅域名 (whixp 自动使用 TCP 5222 + STARTTLS)
  String _buildDefaultWebsocketUrl(String bareJid, {bool useTLS = true}) {
    // 从 JID 提取 domain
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
      // 不要传 URL 格式，否则 whixp 会误认为是 WebSocket
      return domain;
    }
  }

  /// 构建完整 JID（带 resource）
  String _buildFullJid(String bareJid, String resource) {
    // 如果已经有 resource，直接返回
    if (bareJid.contains('/')) {
      return bareJid;
    }

    // 添加 resource
    return '$bareJid/$resource';
  }
}
