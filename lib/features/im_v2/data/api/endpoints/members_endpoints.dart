/// 群成员 API 端点定义
///
/// API: /api/v2/im/conversations/:id/members
/// 内部字段映射：使用 'userId' 字段（v2 API 规范）
///
/// 设计原则：
/// - 字段映射是内部实现细节，不对外暴露
/// - 直接返回数据层 DTO（MemberDto, MemberSyncResult）
/// - v2 API 明确使用 'userId' 字段，不做 'id'/'uid' 兼容

import '../../../core/utils/jid_helper.dart';
import '../../features/conversations/datasources/member_dto.dart';
import '../api_endpoint.dart';
import '../api_exception.dart';
import '../params/members_params.dart';

/// 获取群成员端点（v2 API）
///
/// API: GET /api/v2/im/conversations/{conversationId}/members
/// 返回: MemberSyncResult（包含分页和版本信息）
///
/// 内部字段映射：
/// - 使用 'userId' 字段（v2 API 规范）
/// - 不使用 'id' 或 'uid'
final getMembersEndpoint = ApiEndpoint<GetMembersParams, MemberSyncResult>(
  path: '/api/v2/im/conversations/{conversationId}/members',
  method: HttpMethod.get,
  buildQueryParams: (params) => {
    if (params.version != null) 'version': params.version.toString(),
    'page': params.page.toString(),
    'pageSize': params.pageSize.toString(),
  },
  parseResponse: _parseMembersResponse,
);

/// 邀请成员端点（v2 API）
///
/// API: POST /api/v2/im/conversations/{conversationId}/members
/// 返回: InviteMembersResult
///
/// 请求体：{ userIds: [int] }
final inviteMembersEndpoint = ApiEndpoint<InviteMembersParams, InviteMembersResult>(
  path: '/api/v2/im/conversations/{conversationId}/members',
  method: HttpMethod.post,
  buildBody: (params) => {
    'userIds': params.userIds,
  },
  parseResponse: _parseInviteMembersResponse,
);

/// 移除成员端点（v2 API）
///
/// API: DELETE /api/v2/im/conversations/{conversationId}/members/{userId}
/// 返回: RemoveMemberResult
final removeMemberEndpoint = ApiEndpoint<RemoveMemberParams, RemoveMemberResult>(
  path: '/api/v2/im/conversations/{conversationId}/members/{userId}',
  method: HttpMethod.delete,
  buildBody: (params) => {
    if (params.reason != null) 'reason': params.reason,
  },
  parseResponse: _parseRemoveMemberResponse,
);

/// 批量移除成员端点（v2 API）
///
/// API: DELETE /api/v2/im/conversations/{conversationId}/members/batch
/// 返回: RemoveMembersBatchResult
///
/// 请求体：{ userIds: [int] }（1-100个用户ID）
final removeMembersBatchEndpoint = ApiEndpoint<RemoveMembersBatchParams, RemoveMembersBatchResult>(
  path: '/api/v2/im/conversations/{conversationId}/members/batch',
  method: HttpMethod.delete,
  buildBody: (params) => {
    'userIds': params.userIds,
  },
  parseResponse: _parseRemoveMembersBatchResponse,
);

/// 设置成员角色端点（v2 API）
///
/// API: PUT /api/v2/im/conversations/{conversationId}/members/{userId}/role
/// 返回: SetMemberRoleResult
final setMemberRoleEndpoint = ApiEndpoint<SetMemberRoleParams, SetMemberRoleResult>(
  path: '/api/v2/im/conversations/{conversationId}/members/{userId}/role',
  method: HttpMethod.put,
  buildBody: (params) => {
    'role': params.role,
  },
  parseResponse: _parseSetMemberRoleResponse,
);

/// 禁言成员端点（v2 API）
///
/// API: PUT /api/v2/im/conversations/{conversationId}/members/{userId}/mute
/// 返回: MuteMemberResult
final muteMemberEndpoint = ApiEndpoint<MuteMemberParams, MuteMemberResult>(
  path: '/api/v2/im/conversations/{conversationId}/members/{userId}/mute',
  method: HttpMethod.put,
  buildBody: (params) => {
    'muted': params.muted,
    if (params.duration != null) 'duration': params.duration,
  },
  parseResponse: _parseMuteMemberResponse,
);

// =============================================================================
// 结果类型
// =============================================================================

/// 邀请成员结果
class InviteMembersResult {
  const InviteMembersResult({
    required this.success,
    required this.invitedCount,
    this.message,
  });

  final bool success;
  final int invitedCount;
  final String? message;

  factory InviteMembersResult.fromSuccess(int count) {
    return InviteMembersResult(success: true, invitedCount: count);
  }

  factory InviteMembersResult.fromFailure(String message) {
    return InviteMembersResult(success: false, invitedCount: 0, message: message);
  }
}

/// 移除成员结果
class RemoveMemberResult {
  const RemoveMemberResult({
    required this.success,
    this.message,
  });

  final bool success;
  final String? message;

  factory RemoveMemberResult.fromSuccess() {
    return const RemoveMemberResult(success: true);
  }

  factory RemoveMemberResult.fromFailure(String message) {
    return RemoveMemberResult(success: false, message: message);
  }
}

/// 批量移除成员结果
class RemoveMembersBatchResult {
  const RemoveMembersBatchResult({
    required this.success,
    this.message,
  });

  final bool success;
  final String? message;

  factory RemoveMembersBatchResult.fromSuccess() {
    return const RemoveMembersBatchResult(success: true);
  }

  factory RemoveMembersBatchResult.fromFailure(String message) {
    return RemoveMembersBatchResult(success: false, message: message);
  }
}

/// 设置成员角色结果
class SetMemberRoleResult {
  const SetMemberRoleResult({
    required this.success,
    this.message,
  });

  final bool success;
  final String? message;

  factory SetMemberRoleResult.fromSuccess() {
    return const SetMemberRoleResult(success: true);
  }

  factory SetMemberRoleResult.fromFailure(String message) {
    return SetMemberRoleResult(success: false, message: message);
  }
}

/// 禁言成员结果
class MuteMemberResult {
  const MuteMemberResult({
    required this.success,
    this.message,
  });

  final bool success;
  final String? message;

  factory MuteMemberResult.fromSuccess() {
    return const MuteMemberResult(success: true);
  }

  factory MuteMemberResult.fromFailure(String message) {
    return MuteMemberResult(success: false, message: message);
  }
}

// =============================================================================
// 内部解析函数（字段映射在这里，不对外暴露）
// =============================================================================

/// 解析群成员列表响应
///
/// 内部字段映射：
/// - v2 API 使用 'userId' 字段（Member 对象）
/// - 明确绑定，不做 'id'/'uid' 兼容
MemberSyncResult _parseMembersResponse(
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

  final data = json['data'] as Map<String, dynamic>? ?? {};
  final list = data['list'] as List<dynamic>? ?? [];

  // 解析成员列表（内部字段映射）
  final members = list.map((item) {
    return _parseMemberItem(item as Map<String, dynamic>);
  }).toList();

  return MemberSyncResult(
    total: data['total'] as int? ?? 0,
    version: data['version'] as int? ?? 0,
    hasMore: data['hasMore'] as bool? ?? false,
    members: members,
  );
}

/// 解析单个成员项
///
/// 内部字段映射（v2 API Member）：
/// - 'userId' → userId（✅ v2 API 明确使用 'userId'，不使用 'id'/'uid'）
/// - 'userName' → userName
/// - 'userAvatar' → userAvatar
/// - 'bareJid' → bareJid
/// - 'role' → role
/// - 'roleName' → roleName
/// - 'nickname' → nickname
/// - 'muted' → muted
/// - 'joinedAt' → joinedAt
MemberDto _parseMemberItem(Map<String, dynamic> json) {
  // ✅ v2 API 明确使用 'userId' 字段
  // 不做 'id'/'uid' 兼容（这是设计的核心目的）
  final userId = json['userId'] as int;

  // 规范化 JID：转为小写以匹配本地数据库
  final rawJid = json['bareJid'] as String? ?? '';
  final normalizedJid = rawJid.isNotEmpty
      ? JidHelper.normalizeBareJid(rawJid)
      : '';

  return MemberDto(
    userId: userId,
    userName: json['userName'] as String? ?? '',
    userAvatar: json['userAvatar'] as String?,
    bareJid: normalizedJid,
    role: json['role'] as int? ?? 0,
    roleName: json['roleName'] as String?,
    nickname: json['nickname'] as String?,
    muted: json['muted'] as bool? ?? false,
    joinedAt: json['joinedAt'] as int?,
  );
}

/// 解析邀请成员响应
InviteMembersResult _parseInviteMembersResponse(
  Map<String, dynamic> json,
  String xmppDomain,
) {
  final code = json['code'] as int? ?? -1;
  if (code != 0) {
    throw ApiException(
      code: code,
      message: json['message'] as String? ?? 'Unknown error',
    );
  }

  // API 可能返回邀请数量，或不返回
  final data = json['data'] as Map<String, dynamic>?;
  final invitedCount = data?['invitedCount'] as int? ?? 0;

  return InviteMembersResult.fromSuccess(invitedCount);
}

/// 解析移除成员响应
RemoveMemberResult _parseRemoveMemberResponse(
  Map<String, dynamic> json,
  String xmppDomain,
) {
  final code = json['code'] as int? ?? -1;
  if (code != 0) {
    throw ApiException(
      code: code,
      message: json['message'] as String? ?? 'Unknown error',
    );
  }

  return RemoveMemberResult.fromSuccess();
}

/// 解析批量移除成员响应
RemoveMembersBatchResult _parseRemoveMembersBatchResponse(
  Map<String, dynamic> json,
  String xmppDomain,
) {
  final code = json['code'] as int? ?? -1;
  if (code != 0) {
    throw ApiException(
      code: code,
      message: json['message'] as String? ?? 'Unknown error',
    );
  }

  return RemoveMembersBatchResult.fromSuccess();
}

/// 解析设置成员角色响应
SetMemberRoleResult _parseSetMemberRoleResponse(
  Map<String, dynamic> json,
  String xmppDomain,
) {
  final code = json['code'] as int? ?? -1;
  if (code != 0) {
    throw ApiException(
      code: code,
      message: json['message'] as String? ?? 'Unknown error',
    );
  }

  return SetMemberRoleResult.fromSuccess();
}

/// 解析禁言成员响应
MuteMemberResult _parseMuteMemberResponse(
  Map<String, dynamic> json,
  String xmppDomain,
) {
  final code = json['code'] as int? ?? -1;
  if (code != 0) {
    throw ApiException(
      code: code,
      message: json['message'] as String? ?? 'Unknown error',
    );
  }

  return MuteMemberResult.fromSuccess();
}
