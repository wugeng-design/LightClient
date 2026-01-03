/// XMPP 工具函数
///
/// 职责：
/// - 提供 XMPP 连接相关的静态工具函数
/// - 数据库路径生成
/// - 连接参数解析
library;

import 'package:arise_edx/features/im_v2/core/im_config.dart';

// ============================================================================
// XmppConnectionParams - 连接参数构建器
// ============================================================================

/// XMPP 连接参数
///
/// 封装 TCP 和 WebSocket 两种传输模式的参数处理，统一处理：
/// - 后端下发完整 URL（如 `wss://light.walkinlight.ai/im/ws`）
/// - 后端下发纯域名（如 `light.walkinlight.ai`）
/// - 从 JID 提取域名（兜底）
///
/// 使用示例：
/// ```dart
/// final params = XmppConnectionParams.build(
///   serverUrl: 'wss://light.walkinlight.ai/im/ws',
///   bareJid: 'user@domain.com',
///   config: imConfig,
/// );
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
  /// - WebSocket 模式：完整的 `wss://` 或 `ws://` URL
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

  /// 构建连接参数
  ///
  /// [serverUrl] 后端下发的 URL（完整 wss:// URL 或纯域名）
  /// [bareJid] 用户 bare JID（用于提取域名作为兜底）
  /// [config] IM 配置（包含端口和传输类型）
  factory XmppConnectionParams.build({
    required String serverUrl,
    required String bareJid,
    required ImConfig config,
  }) {
    // 1. 解析 host
    final host = _extractHost(serverUrl, bareJid);

    // 2. 根据传输类型构建参数
    if (config.transportType == TransportType.websocket) {
      return _buildWebSocketParams(serverUrl, host, config);
    } else {
      return _buildTcpParams(host, config);
    }
  }

  /// 构建 WebSocket 模式参数
  static XmppConnectionParams _buildWebSocketParams(
    String serverUrl,
    String host,
    ImConfig config,
  ) {
    // WebSocket URL 处理：
    // - 完整 URL（wss://...）：直接使用
    // - 纯域名：拼接为 wss://host:port/ws
    final String wsUrl;
    final int port;

    if (serverUrl.startsWith('wss://') || serverUrl.startsWith('ws://')) {
      // 后端下发完整 URL（如 wss://light.walkinlight.ai/im/ws）
      wsUrl = serverUrl;
      final uri = Uri.parse(serverUrl);
      port = uri.hasPort ? uri.port : (serverUrl.startsWith('wss://') ? 443 : 80);
    } else {
      // 纯域名，拼接 URL
      wsUrl = 'wss://$host:${config.xmppWssPort}/ws';
      port = config.xmppWssPort;
    }

    return XmppConnectionParams._(
      host: host,
      port: port,
      useTLS: true,  // WebSocket 通过 WSS 加密
      websocketUrl: wsUrl,
      disableStartTLS: true,  // WebSocket 不使用 STARTTLS
    );
  }

  /// 构建 TCP 模式参数
  static XmppConnectionParams _buildTcpParams(
    String host,
    ImConfig config,
  ) {
    return XmppConnectionParams._(
      host: host,
      port: config.xmppTcpPort,
      useTLS: false,  // TCP + STARTTLS 模式，初始不加密
      websocketUrl: null,
      disableStartTLS: false,
    );
  }

  /// 从 URL 或域名中提取 host
  static String _extractHost(String url, String bareJid) {
    // 完整 URL：解析 host
    if (url.startsWith('wss://') || url.startsWith('ws://')) {
      return Uri.parse(url).host;
    }

    // 纯域名：直接使用
    if (url.isNotEmpty) {
      return url;
    }

    // 兜底：从 JID 提取域名
    if (bareJid.contains('@')) {
      final parts = bareJid.split('@');
      if (parts.length >= 2) {
        return parts[1];
      }
    }

    return '';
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
