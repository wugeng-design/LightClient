/// 会话 API 端点定义
///
/// API: /api/v2/im/conversations
///
/// 设计原则：
/// - 字段映射是内部实现细节，不对外暴露
/// - 直接返回数据层 DTO（ConversationDto, ConversationListResult）

import '../../../core/utils/jid_helper.dart';
import '../../features/conversations/datasources/conversation_dto.dart';
import '../../features/communities/community_dto.dart';
import '../api_endpoint.dart';
import '../api_exception.dart';
import '../params/conversations_params.dart';

/// 获取会话列表端点（v2 API）
///
/// API: GET /api/v2/im/conversations
/// 返回: ConversationListResult（包含会话列表、社区列表、分页信息）
final getConversationsEndpoint =
    ApiEndpoint<GetConversationsParams, ConversationListResult>(
  path: '/api/v2/im/conversations',
  method: HttpMethod.get,
  buildQueryParams: (params) => {
    'page': params.page.toString(),
    'pageSize': params.pageSize.toString(),
    if (params.communityId != null) 'communityId': params.communityId.toString(),
  },
  parseResponse: _parseConversationsResponse,
);

/// 通过 JID 获取会话端点（v2 API）
///
/// API: GET /api/v2/im/conversations/by-jid/{roomBareJid}
/// 返回: ConversationDto?（可能为 null）
final getConversationByJidEndpoint =
    ApiEndpoint<GetConversationByJidParams, ConversationDto?>(
  path: '/api/v2/im/conversations/by-jid/{roomBareJid}',
  method: HttpMethod.get,
  parseResponse: _parseConversationByJidResponse,
);

// =============================================================================
// 结果类型
// =============================================================================

/// 会话列表结果
class ConversationListResult {
  const ConversationListResult({
    required this.conversations,
    required this.communities,
    required this.total,
    required this.hasMore,
  });

  /// 会话列表
  final List<ConversationDto> conversations;

  /// 社区列表（用于社区聚合显示）
  final List<CommunityDto> communities;

  /// 总数
  final int total;

  /// 是否还有更多
  final bool hasMore;

  /// 通过 communityId 获取社区信息
  CommunityDto? getCommunity(int communityId) {
    for (final community in communities) {
      if (community.id == communityId) {
        return community;
      }
    }
    return null;
  }

  /// 空结果
  static const empty = ConversationListResult(
    conversations: [],
    communities: [],
    total: 0,
    hasMore: false,
  );
}

// =============================================================================
// 内部解析函数
// =============================================================================

/// 解析会话列表响应
///
/// 支持的 API 响应格式：
/// 1. { "data": { "conversationList": [...], "communityList": [...], "total": n, "hasMore": bool } }
/// 2. { "data": { "list": [...], "communityList": [...], "total": n, "hasMore": bool } }
/// 3. { "data": [...] } (无社区信息的简化格式)
ConversationListResult _parseConversationsResponse(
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

  final dataJson = json['data'];
  List<ConversationDto> conversations = [];
  List<CommunityDto> communities = [];
  int total = 0;
  bool hasMore = false;

  if (dataJson is Map<String, dynamic>) {
    // 响应格式: { "data": { "conversationList/list": [...], "communityList": [...], ... } }
    // 优先使用 conversationList，其次使用 list
    final conversationList = dataJson['conversationList'] as List<dynamic>?;
    final list = dataJson['list'] as List<dynamic>?;
    final rawList = conversationList ?? list ?? [];

    conversations = rawList.map((e) {
      return _parseConversationItem(e as Map<String, dynamic>);
    }).toList();

    // 解析社区列表
    final communityList = dataJson['communityList'] as List<dynamic>?;
    if (communityList != null) {
      communities = communityList.map((e) {
        return CommunityDto.fromJson(e as Map<String, dynamic>);
      }).toList();
    }

    total = dataJson['total'] as int? ?? conversations.length;
    hasMore = dataJson['hasMore'] as bool? ?? false;
  } else if (dataJson is List) {
    // 响应格式: { "data": [...] } (无社区信息的简化格式)
    conversations = dataJson.map((e) {
      return _parseConversationItem(e as Map<String, dynamic>);
    }).toList();
    total = json['total'] as int? ?? conversations.length;
    hasMore = json['hasMore'] as bool? ?? false;
  }

  return ConversationListResult(
    conversations: conversations,
    communities: communities,
    total: total,
    hasMore: hasMore,
  );
}

/// 解析单个会话响应
ConversationDto? _parseConversationByJidResponse(
  Map<String, dynamic> json,
  String xmppDomain,
) {
  // 检查 API 响应状态
  final code = json['code'] as int? ?? -1;
  if (code != 0) {
    // code != 0 时返回 null 而不是抛异常（会话可能不存在）
    return null;
  }

  final dataJson = json['data'];
  if (dataJson is Map<String, dynamic> && dataJson.isNotEmpty) {
    return _parseConversationItem(dataJson);
  }

  return null;
}

/// 解析单个会话项
///
/// 字段映射（v2 API）：
/// - 'id' → id（业务系统群组ID，非 XMPP JID）
/// - 'communityId' → communityId
/// - 'name' → name
/// - 'type' → type
/// - 'sourceId' → sourceId
/// - 'avatar' → avatar
/// - 'memberCount' → memberCount
/// - 'memberVersion' → memberVersion
/// - 'roomBareJid' → roomBareJid（规范化为小写）
/// - 'muteAll' → muteAll
/// - 'myRole' → myRole
/// - 'myMuted' → myMuted
ConversationDto _parseConversationItem(Map<String, dynamic> json) {
  // 规范化 JID：转为小写以匹配本地数据库
  final rawJid = json['roomBareJid'] as String? ?? '';
  final normalizedJid = rawJid.isNotEmpty
      ? JidHelper.normalizeBareJid(rawJid)
      : '';

  return ConversationDto(
    id: json['id'] as int,
    communityId: json['communityId'] as int?,
    name: json['name'] as String? ?? '',
    type: json['type'] as int? ?? 1,
    sourceId: json['sourceId'] as int?,
    avatar: json['avatar'] as String?,
    memberCount: json['memberCount'] as int?,
    memberVersion: json['memberVersion'] as int?,
    roomBareJid: normalizedJid,
    muteAll: json['muteAll'] as bool? ?? false,
    myRole: json['myRole'] as int? ?? 0,
    myMuted: json['myMuted'] as bool? ?? false,
  );
}
