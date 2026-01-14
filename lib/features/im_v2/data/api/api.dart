/// IM API 模块
///
/// 提供统一的 API 客户端和端点定义
///
/// ## 架构设计
///
/// ```
/// ┌─────────────────────────────────────────────────────────┐
/// │                    ApiEndpoint<T>                       │
/// ├─────────────────────────────────────────────────────────┤
/// │  path: String                                           │
/// │  method: HttpMethod                                     │
/// │  buildRequest(params) → RequestConfig                   │
/// │  parseResponse(json) → Domain Entity / DTO              │
/// │                         (内部字段映射，不暴露)          │
/// └─────────────────────────────────────────────────────────┘
/// ```
///
/// ## 字段映射规则
///
/// | API 版本 | 端点 | 用户 ID 字段 |
/// |----------|------|--------------|
/// | v1 | /api/v1/contacts | `id` (UserBrief) |
/// | v2 | /api/v2/im/conversations/:id/members | `userId` (Member) |
///
/// ## 使用方式
///
/// ```dart
/// // 获取 ImApiClient
/// final apiClient = ref.watch(imApiClientProvider);
///
/// // 执行端点请求
/// final result = await apiClient.execute(
///   contactsListEndpoint,
///   ContactsListParams(limit: 50),
/// );
/// ```
library;

// 核心
export 'api_endpoint.dart';
export 'api_exception.dart';
export 'im_api_client.dart';

// 端点定义
export 'endpoints/endpoints.dart';

// 请求参数
export 'params/params.dart';
