/// API 端点抽象定义
///
/// 每个端点自包含：
/// - API 路径和方法
/// - 请求参数构造
/// - 响应解析（内部字段映射，直接返回 Domain Entity）

/// HTTP 方法枚举
enum HttpMethod { get, post, put, delete, patch }

/// API 端点配置
///
/// [TParams] 请求参数类型
/// [TResult] 返回结果类型（Domain Entity）
///
/// 设计原则：
/// - 端点内部处理 API 字段映射（实现细节，不对外暴露）
/// - 直接返回 Domain Entity（简化架构）
/// - 替换现有 Datasource 层
///
/// 示例：
/// ```dart
/// final contactsListEndpoint = ApiEndpoint<ContactsListParams, ContactsPageResult>(
///   path: '/api/v1/contacts',
///   method: HttpMethod.get,
///   buildQueryParams: (params) => {...},
///   parseResponse: (json, xmppDomain) {
///     // 内部字段映射：v1 API 使用 'id' 字段
///     final id = json['id'] as int;  // 明确绑定
///     return ContactInfo(uid: id, ...);
///   },
/// );
/// ```
class ApiEndpoint<TParams, TResult> {
  const ApiEndpoint({
    required this.path,
    this.method = HttpMethod.get,
    this.buildQueryParams,
    this.buildBody,
    required this.parseResponse,
  });

  /// API 路径
  ///
  /// 可包含路径参数，如 `/api/v2/conversations/{conversationId}/members`
  /// 路径参数通过 `ImApiClient.execute()` 的 `pathParams` 替换
  final String path;

  /// HTTP 方法
  final HttpMethod method;

  /// 构造查询参数（用于 GET/DELETE）
  ///
  /// 返回 `null` 表示无查询参数
  final Map<String, dynamic>? Function(TParams params)? buildQueryParams;

  /// 构造请求体（用于 POST/PUT/PATCH）
  ///
  /// 返回 `null` 表示无请求体
  final Map<String, dynamic>? Function(TParams params)? buildBody;

  /// 解析响应为 Domain Entity
  ///
  /// [json] API 响应的 JSON 数据
  /// [xmppDomain] XMPP 域名（用于构建 bareJid）
  ///
  /// 内部处理字段映射，直接返回业务类型
  final TResult Function(Map<String, dynamic> json, String xmppDomain) parseResponse;
}

/// 空参数（用于无参数的端点）
class EmptyParams {
  const EmptyParams();
}
