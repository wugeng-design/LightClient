/// XMPP 工具函数
///
/// 职责：
/// - 提供 XMPP 连接相关的静态工具函数
/// - 数据库路径生成
/// - 连接参数解析
library;

import 'package:arise_edx/features/im_v2/core/config/im_config.dart';

// ============================================================================
// XmppConnectionParams - 连接参数构建器
// ============================================================================

/// XMPP 连接参数
///
/// 从 ImConfig 的预定义 URL 解析连接参数，底层直接使用。
///
/// 设计决策：
/// 1. URL 在 AppSettings 中定义（6 个 = 3 环境 × 2 传输类型）
/// 2. 本类仅解析 URL，不再拼接参数
/// 3. MUC/Upload 域名从用户 JID 动态获取（见 JidHelper）
///
/// 使用示例：
/// ```dart
/// final params = XmppConnectionParams.fromConfig(config);
///
/// _whixp = Whixp(
///   host: params.host,
///   port: params.port,
///   websocketUrl: params.websocketUrl,  // 仅 WebSocket 模式有值
///   useTLS: params.useTLS,
///   ...
/// );
/// ```
class XmppConnectionParams {
  /// 服务器主机名
  final String host;

  /// 连接端口
  final int port;

  /// 是否使用 TLS（TCP 模式：STARTTLS；WS 模式：始终 true）
  final bool useTLS;

  /// WebSocket URL（仅 WebSocket 模式有值）
  ///
  /// - WebSocket 模式：完整的 `wss://` URL
  /// - TCP 模式：null
  final String? websocketUrl;

  /// 是否禁用 STARTTLS（WebSocket 模式始终禁用）
  final bool disableStartTLS;

  const XmppConnectionParams._({
    required this.host,
    required this.port,
    required this.useTLS,
    this.websocketUrl,
    this.disableStartTLS = false,
  });

  /// 是否使用 WebSocket 传输
  bool get isWebSocket => websocketUrl != null;

  /// 从 ImConfig 构建连接参数
  ///
  /// 根据 transportType 选择 TCP 或 WebSocket URL，并解析为连接参数
  factory XmppConnectionParams.fromConfig(ImConfig config) {
    if (config.transportType == XmppTransport.websocket) {
      return _buildWebSocketParams(config.xmppWebsocketUrl);
    } else {
      return _buildTcpParams(config.xmppTcpUrl);
    }
  }

  /// 兼容旧 API（逐步废弃）
  ///
  /// [serverUrl] 被忽略，使用 config 中的预定义 URL
  @Deprecated('使用 XmppConnectionParams.fromConfig(config) 替代')
  factory XmppConnectionParams.build({
    required String serverUrl,
    required String bareJid,
    required ImConfig config,
  }) {
    return XmppConnectionParams.fromConfig(config);
  }

  /// 构建 WebSocket 模式参数
  static XmppConnectionParams _buildWebSocketParams(String wsUrl) {
    final uri = Uri.parse(wsUrl);
    final host = uri.host;
    final port = uri.hasPort ? uri.port : 443;

    return XmppConnectionParams._(
      host: host,
      port: port,
      useTLS: true,  // WebSocket 通过 WSS 加密
      websocketUrl: wsUrl,
      disableStartTLS: true,  // WebSocket 不使用 STARTTLS
    );
  }

  /// 构建 TCP 模式参数
  static XmppConnectionParams _buildTcpParams(String tcpUrl) {
    // 格式: host:port
    final parts = tcpUrl.split(':');
    final host = parts[0];
    final port = parts.length > 1 ? int.tryParse(parts[1]) ?? 5222 : 5222;

    return XmppConnectionParams._(
      host: host,
      port: port,
      useTLS: false,  // TCP + STARTTLS 模式，初始不加密
      websocketUrl: null,
      disableStartTLS: false,
    );
  }

  @override
  String toString() {
    if (isWebSocket) {
      return 'XmppConnectionParams(WebSocket: $websocketUrl)';
    } else {
      return 'XmppConnectionParams(TCP: $host:$port, useTLS: $useTLS)';
    }
  }
}

// ============================================================================
// XmppUtils - 工具函数
// ============================================================================

/// XMPP 工具函数集
class XmppUtils {
  XmppUtils._();

  /// 生成每用户独立的 whixp 数据库路径
  ///
  /// 格式: `{storagePath}/whixp_{jidSanitized}_{jidHash}`
  /// 参考 v1 实现，确保多用户切换时数据隔离
  ///
  /// [storagePath] 应用文档目录路径
  /// [jid] 用户 JID
  static String generateWhixpDatabasePath(String storagePath, String userBareJid) {
    // JID hash 用于唯一标识
    final jidHash = userBareJid.hashCode.toRadixString(36);
    // JID 清理：移除特殊字符，限制长度
    final jidSanitized = userBareJid
        .replaceAll('@', '_')
        .replaceAll('/', '_')
        .replaceAll(':', '_')
        .substring(0, userBareJid.length > 20 ? 20 : userBareJid.length);
    final whixpDatabasePath = '$storagePath/whixp_${jidSanitized}_$jidHash';
    return whixpDatabasePath;
  }
}
