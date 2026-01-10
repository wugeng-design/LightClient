/// 解析后的 IQ Stanza 基类
///
/// IQ (Info/Query) 用于请求-响应交互，类似 HTTP 的请求响应模式。
///
/// IQ 类型说明:
/// - 'get': 请求信息（类似 HTTP GET）
/// - 'set': 设置信息（类似 HTTP POST/PUT）
/// - 'result': 成功响应
/// - 'error': 错误响应
///
/// 使用场景:
/// - 获取好友列表 (Roster)
/// - 服务发现 (Service Discovery)
/// - 获取用户资料 (vCard)
/// - 消息存档查询 (MAM)
/// - Ping 检测连接
/// - ... 等等
///
/// IQ 必须成对出现:
/// ```xml
/// <!-- 客户端发送 get -->
/// <iq type='get' id='roster1'>
///   <query xmlns='jabber:iq:roster'/>
/// </iq>
///
/// <!-- 服务器响应 result -->
/// <iq type='result' id='roster1'>
///   <query xmlns='jabber:iq:roster'>
///     <item jid='alice@example.com' name='Alice'/>
///   </query>
/// </iq>
/// ```
part of 'parsed_xmpp_stanza.dart';

/// 解析后的 IQ Stanza 基类
sealed class ParsedIQ extends ParsedXmppStanza {
  /// IQ ID（必须，用于匹配请求和响应）
  final String id;

  /// 发送者 JID
  final String? from;

  /// 接收者 JID
  final String? to;

  /// IQ 类型: 'get', 'set', 'result', 'error'
  final String type;

  const ParsedIQ({
    required this.id,
    this.from,
    this.to,
    required this.type,
  });

  /// 是否是请求（get 或 set）
  bool get isRequest => type == 'get' || type == 'set';

  /// 是否是响应（result 或 error）
  bool get isResponse => type == 'result' || type == 'error';

  /// 是否是成功响应
  bool get isSuccess => type == 'result';

  /// 是否是错误响应
  bool get isError => type == 'error';
}

// =============================================================================
// 通用 IQ（未知类型）
// =============================================================================

/// 通用 IQ（用于未实现的 IQ 类型）
class ParsedGenericIQ extends ParsedIQ {
  /// XML 命名空间（用于识别查询类型）
  final String? xmlns;

  /// 原始 XML 数据（需要时保留）
  final Map<String, dynamic>? rawData;

  const ParsedGenericIQ({
    required super.id,
    super.from,
    super.to,
    required super.type,
    this.xmlns,
    this.rawData,
  });

  @override
  String toString() => 'ParsedGenericIQ(xmlns: $xmlns)';
}

// =============================================================================
// IQ 错误响应
// =============================================================================

/// IQ 错误响应
class ParsedErrorIQ extends ParsedIQ {
  /// 错误类型
  /// - 'auth': 认证错误
  /// - 'cancel': 取消操作
  /// - 'continue': 继续操作
  /// - 'modify': 修改后重试
  /// - 'wait': 稍后重试
  final String errorType;

  /// 错误条件
  /// - 'bad-request': 错误请求
  /// - 'forbidden': 禁止访问
  /// - 'item-not-found': 项目未找到
  /// - 'not-allowed': 不允许
  /// - 'not-authorized': 未授权
  /// - 'service-unavailable': 服务不可用
  /// - ...更多
  final String errorCondition;

  /// 错误描述文本
  final String? errorText;

  /// 应用特定错误
  final String? appError;

  const ParsedErrorIQ({
    required super.id,
    super.from,
    super.to,
    required this.errorType,
    required this.errorCondition,
    this.errorText,
    this.appError,
  }) : super(type: 'error');

  @override
  String toString() =>
      'ParsedErrorIQ(errorType: $errorType, condition: $errorCondition, text: $errorText)';
}
