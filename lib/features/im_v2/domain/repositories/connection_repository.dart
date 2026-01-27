/// Connection Repository Interface
///
/// XMPP 连接管理的领域层抽象接口
///
/// 职责：
/// - 定义连接生命周期管理契约
/// - 隐藏底层 XMPP 连接细节
/// - 为 UseCase 提供统一的连接操作接口
///
/// 架构位置：
/// ```
/// UseCase → ConnectionRepository (interface) ← ConnectionRepositoryImpl
///                                                        ↓
///                                                  XmppConnection
/// ```
///
/// 设计原则：
/// - 依赖倒置：UseCase 依赖抽象接口
/// - 单一职责：只处理连接相关操作
/// - 关注点分离：连接管理与消息处理分离
library;

import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';

/// 连接凭证
///
/// 封装 XMPP 连接所需的认证信息。
class ConnectionCredentials {
  /// 用户 JID（如 user123@chat.example.com）
  final String bareJid;

  /// 认证密码
  final String password;

  /// 资源标识（如 mobile、web、desktop）
  final String resource;

  /// WebSocket URL（可选，用于覆盖默认配置）
  final String? websocketUrl;

  /// 是否使用 TLS 加密（仅 Web 端有效）
  ///
  /// - Web: true → wss://5443/ws, false → ws://5280/ws
  /// - Native: 忽略此参数，始终使用 TCP 5222 (STARTTLS)
  final bool useTLS;

  const ConnectionCredentials({
    required this.bareJid,
    required this.password,
    this.resource = 'mobile',
    this.websocketUrl,
    this.useTLS = true,
  });
}

/// 连接仓库接口
///
/// 提供 XMPP 连接的完整生命周期管理。
///
/// 使用示例：
/// ```dart
/// class ConnectUseCase {
///   final ConnectionRepository _repository;
///
///   Future<void> execute(ConnectionCredentials credentials) async {
///     await _repository.connect(credentials);
///   }
/// }
/// ```
abstract class ConnectionRepository {
  // ===========================================================================
  // 连接管理
  // ===========================================================================

  /// 连接到 XMPP 服务器
  ///
  /// [credentials] 连接凭证
  ///
  /// Throws:
  /// - [AuthenticationException] 认证失败（密码错误、账号不存在等）
  /// - [ConnectionException] 连接失败（网络问题、服务器不可达等）
  Future<void> connect(ConnectionCredentials credentials);

  /// 断开 XMPP 连接
  ///
  /// 优雅断开连接，清理资源。
  /// 调用后 [connectionState] 将变为 [ConnectionState.disconnected]。
  Future<void> disconnect();

  /// 快速断开 XMPP 连接
  ///
  /// 不等待队列消费完成，立即断开。
  /// 用于用户主动注销等需要快速响应的场景。
  /// 丢失的消息可以通过重连后 MAM 恢复。
  Future<void> disconnectFast();

  /// 手动触发重连
  ///
  /// 用于用户主动重连（如点击"重试"按钮）。
  /// 会重置重连计数器，使用上次成功连接的凭证。
  ///
  /// Throws:
  /// - [StateError] 如果没有上次连接的凭证
  Future<void> reconnect();

  // ===========================================================================
  // 状态查询
  // ===========================================================================

  /// 当前是否已连接
  bool get isConnected;

  /// 当前连接状态
  ConnectionState get currentState;

  /// 当前用户 JID（已连接时有效）
  String? get currentUserBareJid;

  // ===========================================================================
  // 状态监听
  // ===========================================================================

  /// 监听连接状态变化
  ///
  /// 返回连接状态流，状态变化时自动推送。
  ///
  /// 状态包括：
  /// - [ConnectionState.disconnected] 未连接
  /// - [ConnectionState.connecting] 正在连接
  /// - [ConnectionState.connected] 已连接
  /// - [ConnectionState.reconnecting] 正在重连
  /// - [ConnectionState.error] 连接错误
  Stream<ConnectionStateChanged> get onConnectionStateChanged;

  // ===========================================================================
  // 网络检测
  // ===========================================================================

  /// 发送心跳检测
  ///
  /// 检测连接是否仍然有效。
  ///
  /// [timeout] 超时时间，默认 5 秒
  ///
  /// 返回 true 表示连接正常，false 表示连接可能已断开。
  Future<bool> ping({Duration timeout = const Duration(seconds: 5)});

  // ===========================================================================
  // 心跳模式控制（Phase 2.5）
  // ===========================================================================

  /// 切换到活跃 Ping 模式
  ///
  /// 使用较短的 Ping 间隔（30s）确保消息及时性。
  /// 适用于：应用在前台且用户正在交互时。
  void setHeartbeatActiveMode();

  /// 切换到空闲 Ping 模式
  ///
  /// 使用较长的 Ping 间隔（300s）节省电量。
  /// 适用于：应用在后台或长时间无交互时。
  void setHeartbeatIdleMode();

  /// 进入低 Ping 超时模式
  ///
  /// 使用 1s 超时快速验证连接是否存活。
  /// 适用于：收到推送通知后需要快速验证连接状态。
  ///
  /// 注意：会在一个正常 Ping 周期后自动恢复正常超时模式。
  void enterLowPingTimeoutMode();

  /// 调度延迟 Ping
  ///
  /// 网络恢复后延迟验证连接，避免网络刚恢复时的误判。
  /// 默认延迟 30 秒（可在 ImConfig 中配置）。
  void scheduleDelayedPing();

  /// 取消延迟 Ping
  ///
  /// 取消正在等待的延迟 Ping（如果有）。
  void cancelDelayedPing();

  // ===========================================================================
  // 🔧 前台恢复优化
  // ===========================================================================

  /// 快速恢复 Ping
  ///
  /// 使用短超时（2s）快速验证连接是否存活。
  /// 单次失败即触发重连（不等待第二次失败）。
  ///
  /// 适用于：应用从中等时长后台（30s - 5min）恢复时。
  ///
  /// 返回 true 表示连接正常，false 表示验证失败（会触发重连）。
  Future<bool> fastRecoveryPing();

  /// 预判性重连
  ///
  /// 直接断开当前连接并重新连接。
  /// 不依赖 Ping 验证，最快恢复连接。
  ///
  /// 适用于：应用从长时间后台（> 5min）恢复时。
  /// 原因：长时间后台后 TCP 连接很可能已被 NAT/防火墙静默关闭。
  Future<void> predictiveReconnect();
}
