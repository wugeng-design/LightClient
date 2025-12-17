/// XMPP 工具函数
///
/// 职责：
/// - 提供 XMPP 连接相关的静态工具函数
/// - 数据库路径生成
/// - 连接参数解析
library;

import 'package:arise_edx/core/config/environment_config.dart';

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

  /// 解析连接参数
  ///
  /// 返回 (host, port, useTLS)
  /// - Native端: websocketUrl 是纯域名/IP，使用 TCP + STARTTLS
  /// - Web端: websocketUrl 是 ws/wss URL，解析协议和端口
  ///
  /// 端口配置从 EnvironmentConfig 获取:
  /// - 开发环境: TCP 5222, WS 5280, WSS 5443
  /// - 预发环境: TCP 6222, WS 6280, WSS 6443
  /// - 正式环境: 待配置
  ///
  /// [websocketUrl] 连接 URL 或域名
  /// [jid] 用户 JID（用于提取域名作为后备）
  static ({String host, int port, bool useTLS}) parseConnectionParams(
    String websocketUrl,
    String userBareJid,
  ) {
    // 检查是否是 WebSocket URL 格式
    if (websocketUrl.startsWith('wss://')) {
      // Web端 TLS 连接
      final uri = Uri.parse(websocketUrl);
      return (
        host: uri.host,
        port: uri.hasPort ? uri.port : EnvironmentConfig.xmppWssPort,
        useTLS: true,
      );
    } else if (websocketUrl.startsWith('ws://')) {
      // Web端非 TLS 连接
      final uri = Uri.parse(websocketUrl);
      return (
        host: uri.host,
        port: uri.hasPort ? uri.port : EnvironmentConfig.xmppWsPort,
        useTLS: false,
      );
    } else {
      // Native端：websocketUrl 是纯域名/IP
      // 使用 TCP 端口 + STARTTLS（useTLS=false）
      String host = websocketUrl;

      // 如果 websocketUrl 为空，从 JID 提取域名
      if (host.isEmpty && userBareJid.contains('@')) {
        final parts = userBareJid.split('@');
        if (parts.length >= 2) {
          host = parts[1];
        }
      }

      // Native端：从 EnvironmentConfig 获取 TCP 端口
      return (host: host, port: EnvironmentConfig.xmppTcpPort, useTLS: false);
    }
  }
}
