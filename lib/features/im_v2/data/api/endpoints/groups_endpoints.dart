/// 群组操作 API 端点定义
///
/// API: /api/v2/im/conversations
///
/// 设计原则：
/// - 字段映射是内部实现细节，不对外暴露
/// - 直接返回操作结果类型

import '../api_endpoint.dart';
import '../api_exception.dart';
import '../params/groups_params.dart';

/// 创建群组端点（v2 API）
///
/// API: POST /api/v2/im/conversations
/// 返回: CreateGroupResult
final createGroupEndpoint = ApiEndpoint<CreateGroupParams, CreateGroupResult>(
  path: '/api/v2/im/conversations',
  method: HttpMethod.post,
  buildBody: (params) => {
    'name': params.name,
    'memberUserIds': params.memberUserIds,
    if (params.description != null) 'description': params.description,
  },
  parseResponse: _parseCreateGroupResponse,
);

/// 退出群组端点（v2 API）
///
/// API: POST /api/v2/im/conversations/{conversationId}/quit
/// 返回: GroupOperationResult
final quitGroupEndpoint = ApiEndpoint<QuitGroupParams, GroupOperationResult>(
  path: '/api/v2/im/conversations/{conversationId}/quit',
  method: HttpMethod.post,
  parseResponse: _parseOperationResponse,
);

/// 解散群组端点（v2 API）
///
/// API: DELETE /api/v2/im/conversations/{conversationId}
/// 返回: GroupOperationResult
final disbandGroupEndpoint = ApiEndpoint<DisbandGroupParams, GroupOperationResult>(
  path: '/api/v2/im/conversations/{conversationId}',
  method: HttpMethod.delete,
  buildBody: (params) => {
    if (params.reason != null) 'reason': params.reason,
  },
  parseResponse: _parseOperationResponse,
);

/// 更新群名称端点（v2 API）
///
/// API: PUT /api/v2/im/conversations/{conversationId}
/// 返回: GroupOperationResult
final updateGroupNameEndpoint =
    ApiEndpoint<UpdateGroupNameParams, GroupOperationResult>(
  path: '/api/v2/im/conversations/{conversationId}',
  method: HttpMethod.put,
  buildBody: (params) => {
    'name': params.name,
  },
  parseResponse: _parseOperationResponse,
);

/// 设置群公告端点（v2 API）
///
/// API: PUT /api/v2/im/conversations/{conversationId}
/// 返回: GroupOperationResult
final setAnnouncementEndpoint =
    ApiEndpoint<SetAnnouncementParams, GroupOperationResult>(
  path: '/api/v2/im/conversations/{conversationId}',
  method: HttpMethod.put,
  buildBody: (params) => {
    'announcement': params.announcement,
  },
  parseResponse: _parseOperationResponse,
);

/// 设置全员禁言端点（v2 API）
///
/// API: PUT /api/v2/im/conversations/{conversationId}/mute-all
/// 返回: GroupOperationResult
final setMuteAllEndpoint = ApiEndpoint<SetMuteAllParams, GroupOperationResult>(
  path: '/api/v2/im/conversations/{conversationId}/mute-all',
  method: HttpMethod.put,
  buildBody: (params) => {
    'muteAll': params.muteAll,
  },
  parseResponse: _parseOperationResponse,
);

/// 修改我的群内昵称端点（v2 API）
///
/// API: PUT /api/v2/im/conversations/{conversationId}/my-nickname
/// 返回: GroupOperationResult
final updateMyNicknameEndpoint =
    ApiEndpoint<UpdateMyNicknameParams, GroupOperationResult>(
  path: '/api/v2/im/conversations/{conversationId}/my-nickname',
  method: HttpMethod.put,
  buildBody: (params) => {
    'nickname': params.nickname,
  },
  parseResponse: _parseOperationResponse,
);

/// 转让群主端点（v2 API）
///
/// API: PUT /api/v2/im/conversations/{conversationId}/transfer
/// 返回: GroupOperationResult
final transferOwnerEndpoint =
    ApiEndpoint<TransferOwnerParams, GroupOperationResult>(
  path: '/api/v2/im/conversations/{conversationId}/transfer',
  method: HttpMethod.put,
  buildBody: (params) => {
    'newOwnerUserId': params.newOwnerUserId,
  },
  parseResponse: _parseOperationResponse,
);

// =============================================================================
// 结果类型
// =============================================================================

/// 创建群组结果
class CreateGroupResult {
  const CreateGroupResult({
    required this.success,
    this.roomBareJid,
    this.conversationId,
    this.message,
  });

  /// 是否成功
  final bool success;

  /// 群 JID（成功时返回）
  final String? roomBareJid;

  /// 会话业务 ID（成功时返回）
  final String? conversationId;

  /// 错误消息（失败时返回）
  final String? message;

  factory CreateGroupResult.fromSuccess({
    required String roomBareJid,
    String? conversationId,
  }) {
    return CreateGroupResult(
      success: true,
      roomBareJid: roomBareJid,
      conversationId: conversationId,
    );
  }

  factory CreateGroupResult.fromFailure(String message) {
    return CreateGroupResult(
      success: false,
      message: message,
    );
  }
}

/// 群组操作通用结果
class GroupOperationResult {
  const GroupOperationResult({
    required this.success,
    this.message,
  });

  /// 是否成功
  final bool success;

  /// 消息（成功时可能是确认消息，失败时是错误消息）
  final String? message;

  factory GroupOperationResult.fromSuccess({String? message}) {
    return GroupOperationResult(success: true, message: message);
  }

  factory GroupOperationResult.fromFailure(String message) {
    return GroupOperationResult(success: false, message: message);
  }
}

// =============================================================================
// 内部解析函数
// =============================================================================

/// 解析创建群组响应
CreateGroupResult _parseCreateGroupResponse(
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

  final data = json['data'] as Map<String, dynamic>?;
  final roomBareJid = data?['roomBareJid'] as String?;
  final conversationId = data?['id']?.toString();

  if (roomBareJid == null || roomBareJid.isEmpty) {
    throw const ApiException(
      code: -1,
      message: 'Missing roomBareJid in response',
    );
  }

  return CreateGroupResult.fromSuccess(
    roomBareJid: roomBareJid,
    conversationId: conversationId,
  );
}

/// 解析通用操作响应
GroupOperationResult _parseOperationResponse(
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

  return GroupOperationResult.fromSuccess(
    message: json['message'] as String?,
  );
}
