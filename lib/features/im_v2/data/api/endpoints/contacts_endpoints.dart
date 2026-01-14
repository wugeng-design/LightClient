/// 联系人 API 端点定义
///
/// API: /api/v1/contacts
/// 内部字段映射：使用 'id' 字段（v1 API UserBrief 规范）
///
/// 设计原则：
/// - 字段映射是内部实现细节，不对外暴露
/// - 直接返回 Domain Entity（ContactsPageResult）

import '../../../core/utils/jid_helper.dart';
import '../../../domain/entities/contact_info.dart';
import '../../../domain/repositories/contact_repository.dart';
import '../api_endpoint.dart';
import '../api_exception.dart';
import '../params/contacts_params.dart';

/// 联系人列表端点（v1 API）
///
/// API: GET /api/v1/contacts
/// 返回: ContactsPageResult（Domain Entity）
///
/// 内部字段映射：
/// - 使用 'id' 字段作为用户 ID（v1 API 规范）
/// - 不使用 'uid' 或 'userId'
final contactsListEndpoint = ApiEndpoint<ContactsListParams, ContactsPageResult>(
  path: '/api/v1/contacts',
  method: HttpMethod.get,
  buildQueryParams: (params) => {
    if (params.classId != null) 'classId': params.classId.toString(),
    if (params.keyword != null && params.keyword!.isNotEmpty)
      'keyword': params.keyword,
    if (params.cursor != null) 'cursor': params.cursor.toString(),
    'limit': params.limit.toString(),
  },
  parseResponse: _parseContactsListResponse,
);

/// 联系人搜索端点（v1 API）
///
/// API: GET /api/v1/contacts?keyword=xxx
/// 返回: ContactsPageResult（Domain Entity）
///
/// 复用同一 API 路径和解析逻辑
final contactsSearchEndpoint = ApiEndpoint<ContactsSearchParams, ContactsPageResult>(
  path: '/api/v1/contacts',
  method: HttpMethod.get,
  buildQueryParams: (params) => {
    'keyword': params.keyword,
    if (params.cursor != null) 'cursor': params.cursor.toString(),
    'limit': params.limit.toString(),
  },
  parseResponse: _parseContactsListResponse,
);

// =============================================================================
// 内部解析函数（字段映射在这里，不对外暴露）
// =============================================================================

/// 解析联系人列表响应
///
/// 内部字段映射：
/// - v1 API 使用 'id' 字段（UserBrief 对象）
/// - 明确绑定，不做 'uid'/'userId' 兼容
ContactsPageResult _parseContactsListResponse(
  Map<String, dynamic> json,
  String xmppDomain,
) {
  // 检查 API 响应状态
  final code = json['code'] as int? ?? -1;
  if (code != 0) {
    throw ApiException(
      code: code,
      message: json['message'] as String? ?? 'Unknown error',
    );
  }

  final dataList = json['data'] as List<dynamic>? ?? [];
  final hasMore = json['has_more'] as bool? ?? false;

  // 解析联系人列表
  final contacts = dataList.map((item) {
    return _parseContactItem(item as Map<String, dynamic>, xmppDomain);
  }).toList();

  return ContactsPageResult(
    contacts: contacts,
    hasMore: hasMore,
    nextCursor: contacts.isNotEmpty ? contacts.last.uid : null,
  );
}

/// 解析单个联系人项
///
/// 内部字段映射（v1 API UserBrief）：
/// - 'id' → uid（✅ 明确绑定，不使用 uid/userId）
/// - 'nickname' → nickname
/// - 'avatar' → avatar
/// - 'gender' → gender
/// - 'role' → role
/// - 'class_name' → className
/// - 'bareJid' → userBareJid（可选，后端可能不下发）
ContactInfo _parseContactItem(
  Map<String, dynamic> json,
  String xmppDomain,
) {
  // ✅ v1 API 明确使用 'id' 字段
  // 不做 'uid'/'userId' 兼容（这是设计的核心目的）
  final id = json['id'] as int? ?? 0;

  // 构建 bareJid
  final String userBareJid;
  final bareJid = json['bareJid'] as String?;
  if (bareJid != null && bareJid.isNotEmpty) {
    userBareJid = JidHelper.normalizeBareJid(bareJid);
  } else {
    // 后端未下发 bareJid 时，手动构建
    userBareJid = JidHelper.normalizeBareJid('$id@$xmppDomain');
  }

  // 解析 updatedAt
  final updatedAtStr = json['updated_at'] as String?;
  final updatedAt = updatedAtStr != null ? DateTime.tryParse(updatedAtStr) : null;

  return ContactInfo(
    uid: id,
    userBareJid: userBareJid,
    nickname: json['nickname'] as String? ?? '',
    avatar: json['avatar'] as String?,
    gender: Gender.fromInt(json['gender'] as int? ?? 0),
    email: json['email'] as String?,
    role: UserRole.fromString(json['role'] as String? ?? 'student'),
    className: json['class_name'] as String?,
    updatedAt: updatedAt,
  );
}
