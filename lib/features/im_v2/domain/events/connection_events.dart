part of 'im_event.dart';

// =============================================================================
// 连接管理事件
// =============================================================================
//
// 使用场景:
// - ConnectionStateChanged: 显示连接状态UI（断开/连接中/已连接）
// - StreamResumed: XEP-0198断线重连成功，恢复消息流
// - PingResult: 心跳检测，监控网络质量
//
// 典型流程:
// 1. 应用启动 → ConnectionStateChanged(connecting)
// 2. 认证成功 → ConnectionStateChanged(connected)
// 3. 网络断开 → ConnectionStateChanged(reconnecting)
// 4. 重连成功 → StreamResumed(handledCount) // 服务器确认已处理的消息数
// 5. 定期心跳 → PingResult(success, latency)
// =============================================================================

/// Connection state changed
class ConnectionStateChanged extends IMEvent {
  final ConnectionState state;
  final String? errorMessage;
  final int? reconnectAttempt;
  final int? maxAttempts;
  final DateTime _timestamp;

  /// 已连接的 JID（仅在 connected 状态时有效）
  ///
  /// Phase 15.4: 用于 IM 账号切换时的数据隔离
  final String? connectedJid;

  /// 断开原因（仅在 disconnected/error 状态时有效）
  ///
  /// 用于 UI 显示不同的提示信息：
  /// - conflict: "您的账号在其他设备登录"
  /// - networkError: "网络连接异常，点击重试"
  final DisconnectReason? disconnectReason;

  /// 错误码（仅在 error 状态时有效）
  ///
  /// 用于 Debug 模式显示具体的错误码，方便排查问题
  /// 例如：600004 (Token无效)、600010 (RefreshToken无效)
  final int? errorCode;

  ConnectionStateChanged(
    this.state, {
    this.errorMessage,
    this.reconnectAttempt,
    this.maxAttempts,
    this.connectedJid,
    this.disconnectReason,
    this.errorCode,
  }) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() {
    if (state == ConnectionState.reconnecting && reconnectAttempt != null) {
      return 'ConnectionStateChanged(state: $state, attempt: $reconnectAttempt/$maxAttempts)';
    }
    final codeStr = errorCode != null ? ', code: $errorCode' : '';
    return 'ConnectionStateChanged(state: $state, error: $errorMessage$codeStr)';
  }
}

/// Connection states
enum ConnectionState {
  disconnected,
  connecting,
  connected,
  reconnecting,
  error,
}

/// Stream resumed after reconnection (XEP-0198)
class StreamResumed extends IMEvent {
  final int handledCount; // Number of stanzas server confirmed
  final DateTime _timestamp;

  StreamResumed(this.handledCount) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() => 'StreamResumed(handled: $handledCount)';
}

/// XMPP Ping result (XEP-0199)
class PingResult extends IMEvent {
  final String targetJid;
  final bool success;
  final Duration? latency;
  final String? errorMessage;
  final DateTime _timestamp;

  PingResult(
    this.targetJid,
    this.success, {
    this.latency,
    this.errorMessage,
  }) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() =>
      'PingResult(target: $targetJid, success: $success, latency: ${latency?.inMilliseconds}ms)';
}

/// Phase R15: 连接验证通过事件
///
/// 发送 Presence 后通过 ping 验证服务器已收到，连接真正可用
/// UI 可订阅此事件显示"连接稳定"状态
class ConnectionVerified extends IMEvent {
  final String jid;
  final DateTime _timestamp;

  ConnectionVerified({required this.jid}) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() => 'ConnectionVerified(jid: $jid)';
}

/// Phase R15: 连接不稳定事件
///
/// 连接验证失败或网络不稳定时发出
/// UI 可订阅此事件显示警告或触发重连
class ConnectionUnstable extends IMEvent {
  final String reason;
  final String jid;
  final DateTime _timestamp;

  ConnectionUnstable({
    required this.reason,
    required this.jid,
  }) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() => 'ConnectionUnstable(reason: $reason, jid: $jid)';
}

/// Phase R15: 应用从后台恢复事件
///
/// 当应用从后台回到前台且停留时间超过阈值时发出
/// XmppConnection 监听此事件并验证连接状态
class AppResumedEvent extends IMEvent {
  final DateTime _timestamp;

  AppResumedEvent() : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() => 'AppResumedEvent()';
}

/// Phase R15: 网络恢复事件
///
/// 当网络从断开恢复连接时发出
/// XmppConnection 监听此事件并验证连接状态
class NetworkRestoredEvent extends IMEvent {
  final DateTime _timestamp;

  NetworkRestoredEvent() : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() => 'NetworkRestoredEvent()';
}

/// 🔧 优化：预判性重连事件
///
/// 当应用从长时间后台（> 5分钟）恢复时发出
/// 表示将直接断开并重建连接，而非等待 Ping 验证
class PredictiveReconnectEvent extends IMEvent {
  /// 后台持续时间
  final Duration backgroundDuration;

  /// 触发原因描述
  final String reason;

  final DateTime _timestamp;

  PredictiveReconnectEvent({
    required this.backgroundDuration,
    required this.reason,
  }) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() =>
      'PredictiveReconnectEvent(background: ${backgroundDuration.inMinutes}min, reason: $reason)';
}

/// 🔧 优化：快速恢复失败事件
///
/// 当应用从中等时长后台（30s - 5min）恢复后
/// 快速验证 Ping 失败时发出，表示将触发重连
class FastRecoveryFailedEvent extends IMEvent {
  /// 后台持续时间
  final Duration backgroundDuration;

  /// 失败原因描述
  final String reason;

  final DateTime _timestamp;

  FastRecoveryFailedEvent({
    required this.backgroundDuration,
    required this.reason,
  }) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() =>
      'FastRecoveryFailedEvent(background: ${backgroundDuration.inSeconds}s, reason: $reason)';
}

/// System error event
///
/// 用于传播各层捕获的错误，统一错误处理。
/// UI 层可订阅此事件显示错误通知。
///
/// 使用场景：
/// - Pipeline 处理异常
/// - PersistenceQueue 数据库错误
/// - XmppDataSource 网络错误
/// - Provider 业务逻辑错误
class SystemError extends IMEvent {
  /// 错误来源（哪个组件产生的错误）
  final String source;

  /// 错误对象或消息
  final Object error;

  /// 堆栈跟踪（可选）
  final StackTrace? stackTrace;

  /// 错误严重程度
  final ErrorSeverity severity;

  /// 是否可恢复
  final bool recoverable;

  final DateTime _timestamp;

  SystemError({
    required this.source,
    required this.error,
    this.stackTrace,
    this.severity = ErrorSeverity.error,
    this.recoverable = false,
  }) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  /// 获取错误消息（内部使用，包含完整信息）
  String get message => error.toString();

  /// 获取脱敏后的用户消息（显示给用户）
  ///
  /// 隐藏敏感信息：密码、token、JID
  String get userMessage => _sanitize(message);

  /// 脱敏处理
  static String _sanitize(String message) {
    return message
        .replaceAll(RegExp(r'password=\S+'), 'password=***')
        .replaceAll(RegExp(r'token=\S+'), 'token=***')
        .replaceAll(RegExp(r'pwd=\S+'), 'pwd=***')
        .replaceAll(RegExp(r'secret=\S+'), 'secret=***')
        .replaceAll(
            RegExp(r'[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}'), '***@***')
        .replaceAll(RegExp(r'\b\d{6,}\b'), '******'); // 隐藏长数字（可能是密码）
  }

  @override
  String toString() =>
      'SystemError(source: $source, severity: ${severity.name}, error: $userMessage)';
}

/// 错误严重程度
enum ErrorSeverity {
  /// 信息级别（仅记录，不显示给用户）
  info,

  /// 警告级别（可能影响功能，但不致命）
  warning,

  /// 错误级别（功能受损，需要用户注意）
  error,

  /// 致命级别（系统无法继续运行）
  fatal,
}

/// 数据同步完成事件
///
/// Phase 17: 连接成功后的数据初始化完成
/// 包含 Roster、Bookmarks、MAM 历史消息同步
///
/// Phase: 启动性能优化
/// - mamPending=true: Roster+Bookmarks 完成，MAM 在后台继续
/// - mamPending=false: 全部同步完成（包括 MAM）
class DataSyncCompleted extends IMEvent {
  /// MAM 同步是否仍在后台进行
  ///
  /// - true: Roster+Bookmarks 完成，UI 可用，MAM 后台继续
  /// - false: 全部同步完成
  final bool mamPending;

  final DateTime _timestamp;

  DataSyncCompleted({this.mamPending = false}) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() => 'DataSyncCompleted(mamPending: $mamPending)';
}

/// IM Token 过期事件
///
/// Phase 2.3.4: Token 过期处理
///
/// 当 XMPP 认证失败时发出此事件，由 ImTokenRefreshHandler 处理：
/// 1. 调用 getImToken() 获取新 Token
/// 2. 使用新 Token 重新连接
///
/// 认证失败原因包括：
/// - IM Token 过期（JWT 验证失败）
/// - 密码错误
/// - 账号被禁用
class ImTokenExpiredEvent extends IMEvent {
  /// 失败原因（SASL failure 返回的原因）
  final String reason;

  /// 失败时的用户 JID
  final String userBareJid;

  final DateTime _timestamp;

  ImTokenExpiredEvent({
    required this.reason,
    required this.userBareJid,
  }) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() =>
      'ImTokenExpiredEvent(reason: $reason, jid: $userBareJid)';
}

/// Roster 同步完成事件
///
/// IQProcessor 处理完 Roster 响应后发送
/// DataSyncCoordinator 等待此事件而非固定延时
class RosterSyncCompleted extends IMEvent {
  /// 同步到的联系人数量
  final int contactCount;
  final DateTime _timestamp;

  RosterSyncCompleted(this.contactCount) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() => 'RosterSyncCompleted(count: $contactCount)';
}

/// Bookmarks 同步完成事件
///
/// IQProcessor 处理完 Bookmarks 响应后发送
/// DataSyncCoordinator 等待此事件而非固定延时
class BookmarksSyncCompleted extends IMEvent {
  /// 同步到的群组数量
  final int groupCount;
  final DateTime _timestamp;

  BookmarksSyncCompleted(this.groupCount) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() => 'BookmarksSyncCompleted(count: $groupCount)';
}

/// MAM 分页完成事件
///
/// IQProcessor 处理完 MAM Fin 响应后发送
/// MamManager 等待此事件来判断是否继续分页
class MamPageCompleted extends IMEvent {
  /// 查询 ID（用于关联请求和响应）
  final String queryId;

  /// 是否查询完成（没有更多消息）
  final bool complete;

  /// 最后一条消息的 stanzaId（用于下一页查询）
  final String? lastStanzaId;

  /// 第一条消息的 stanzaId（用于反向分页时记录最新消息）
  /// Phase R11: 反向分页时，第一页的第一条是服务器最新消息
  final String? firstStanzaId;

  /// 本页消息数量
  final int messageCount;

  /// 会话 JID
  final String? conversationBareJid;

  final DateTime _timestamp;

  MamPageCompleted({
    required this.queryId,
    required this.complete,
    this.lastStanzaId,
    this.firstStanzaId,
    this.messageCount = 0,
    this.conversationBareJid,
  }) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() =>
      'MamPageCompleted(queryId: $queryId, complete: $complete, count: $messageCount)';
}

/// MAM 查询错误事件
///
/// 当 MAM 查询返回错误响应时发送（如 item-not-found）
/// MamTaskExecutor 监听此事件来立即失败，而不是等待超时
class MamQueryError extends IMEvent {
  /// 查询 ID（从 IQ id 中提取，格式为 mam_xxx）
  final String queryId;

  /// 错误条件（如 item-not-found, not-allowed）
  final String errorCondition;

  /// 错误描述文本
  final String? errorText;

  /// 会话 JID（群聊为 roomBareJid）
  final String? conversationBareJid;

  final DateTime _timestamp;

  MamQueryError({
    required this.queryId,
    required this.errorCondition,
    this.errorText,
    this.conversationBareJid,
  }) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() =>
      'MamQueryError(queryId: $queryId, error: $errorCondition, text: $errorText)';
}

/// MAM Metadata 接收事件
///
/// IQProcessor 处理完 MAM Metadata 响应后发送
/// MamManager 使用此事件进行 Gap Detection
class MamMetadataReceived extends IMEvent {
  /// 会话 JID（群聊为 roomBareJid，单聊为 null）
  ///
  /// 单聊 Metadata 查询发送到自己的 archive，from 为空
  /// 群聊 Metadata 查询发送到 roomBareJid，from 为 roomBareJid
  final String? conversationBareJid;

  /// 服务器 archive 中最新消息的 stanzaId
  final String? latestStanzaId;

  /// 服务器 archive 中最新消息的时间戳
  final DateTime? latestTimestamp;

  /// 服务器 archive 中最早消息的 stanzaId
  final String? earliestStanzaId;

  /// 服务器 archive 中最早消息的时间戳
  final DateTime? earliestTimestamp;

  /// archive 是否为空
  final bool isEmpty;

  final DateTime _timestamp;

  MamMetadataReceived({
    this.conversationBareJid,
    this.latestStanzaId,
    this.latestTimestamp,
    this.earliestStanzaId,
    this.earliestTimestamp,
    this.isEmpty = false,
  }) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() =>
      'MamMetadataReceived(jid: $conversationBareJid, latest: $latestStanzaId, empty: $isEmpty)';
}
