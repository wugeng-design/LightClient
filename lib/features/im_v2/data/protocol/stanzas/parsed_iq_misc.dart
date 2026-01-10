/// 其他 IQ 类型
///
/// 包含较小的 XEP 协议:
/// - XEP-0092: Software Version
/// - XEP-0012: Last Activity
/// - XEP-0199: XMPP Ping
/// - XEP-0048: Bookmarks
/// - XEP-0363: HTTP File Upload
part of 'parsed_xmpp_stanza.dart';

// =============================================================================
// XEP-0092: Software Version
// =============================================================================

/// 软件版本查询（XEP-0092）
///
/// 用于查询客户端/服务器的软件版本信息
class ParsedVersionIQ extends ParsedIQ {
  /// 软件名称（如：'Exodus', 'Spark'）
  final String? name;

  /// 版本号（如：'0.9.1'）
  final String? version;

  /// 操作系统（如：'Windows', 'Linux'）
  final String? os;

  const ParsedVersionIQ({
    required super.id,
    super.from,
    super.to,
    required super.type,
    this.name,
    this.version,
    this.os,
  });

  @override
  String toString() =>
      'ParsedVersionIQ(name: $name, version: $version, os: $os)';
}

// =============================================================================
// XEP-0012: Last Activity
// =============================================================================

/// 最后活动时间查询（XEP-0012）
///
/// 用于查询用户最后活跃的时间
class ParsedLastActivityIQ extends ParsedIQ {
  /// 最后活动的秒数（相对于当前时间）
  final int? seconds;

  /// 状态文本
  final String? status;

  const ParsedLastActivityIQ({
    required super.id,
    super.from,
    super.to,
    required super.type,
    this.seconds,
    this.status,
  });

  @override
  String toString() => 'ParsedLastActivityIQ(seconds: $seconds)';
}

// =============================================================================
// XEP-0199: XMPP Ping
// =============================================================================

/// Ping 查询（XEP-0199）
///
/// 用于检测连接是否存活
class ParsedPingIQ extends ParsedIQ {
  const ParsedPingIQ({
    required super.id,
    super.from,
    super.to,
    required super.type,
  });

  @override
  String toString() => 'ParsedPingIQ(id: $id, type: $type)';
}

// =============================================================================
// XEP-0048: Bookmarks (书签/群组收藏)
// =============================================================================

/// Bookmarks 查询（书签/收藏的群组）
class ParsedBookmarksIQ extends ParsedIQ {
  /// 会议室书签列表
  final List<ConferenceBookmark> conferences;

  /// URL 书签列表
  final List<UrlBookmark> urls;

  const ParsedBookmarksIQ({
    required super.id,
    super.from,
    super.to,
    required super.type,
    required this.conferences,
    required this.urls,
  });

  @override
  String toString() =>
      'ParsedBookmarksIQ(conferences: ${conferences.length}, urls: ${urls.length})';
}

/// 会议室书签
class ConferenceBookmark {
  /// 房间 JID（XMPP 协议层，通常是 roomBareJid）
  final String xmppJid;

  /// 房间名称
  final String? name;

  /// 是否自动加入
  final bool autojoin;

  /// 加入时使用的昵称
  final String? nickname;

  /// 房间密码
  final String? password;

  const ConferenceBookmark({
    required this.xmppJid,
    this.name,
    this.autojoin = false,
    this.nickname,
    this.password,
  });
}

/// URL 书签
class UrlBookmark {
  /// URL 地址
  final String url;

  /// 书签名称
  final String? name;

  const UrlBookmark({
    required this.url,
    this.name,
  });
}

// =============================================================================
// XEP-0363: HTTP File Upload
// =============================================================================

/// HTTP 文件上传请求（获取上传 URL）
class ParsedFileUploadIQ extends ParsedIQ {
  /// 上传 URL (PUT)
  final String? putUrl;

  /// 下载 URL (GET)
  final String? getUrl;

  /// 上传需要的 HTTP 头
  final Map<String, String>? headers;

  const ParsedFileUploadIQ({
    required super.id,
    super.from,
    super.to,
    required super.type,
    this.putUrl,
    this.getUrl,
    this.headers,
  });

  @override
  String toString() => 'ParsedFileUploadIQ(putUrl: $putUrl, getUrl: $getUrl)';
}
