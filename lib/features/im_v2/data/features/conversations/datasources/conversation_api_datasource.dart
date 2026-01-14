/// 会话列表 API 数据源
///
/// 提供会话列表的 API 调用接口（v2 API）
///
/// API 端点:
/// - GET /api/v2/im/conversations - 获取会话列表
/// - GET /api/v2/im/conversations/by-jid/:roomBareJid - 通过 JID 获取会话
/// - GET /api/v2/im/conversations/:id/members - 获取群成员

import '../../communities/community_dto.dart';
import 'conversation_dto.dart';
import 'member_dto.dart';

/// 会话列表 API 数据源接口
abstract class ConversationApiDatasource {
  /// 获取会话列表
  ///
  /// 参数:
  /// - page: 页码（默认 1）
  /// - pageSize: 每页数量（默认 50）
  /// - communityId: 社区 ID（可选，用于过滤特定社区的会话）
  ///
  /// 返回:
  /// - ConversationListResponse: API 响应
  Future<ConversationListResponse> getConversations({
    int page = 1,
    int pageSize = 50,
    int? communityId,
  });

  /// 通过 JID 获取会话信息
  ///
  /// 用于 XMPP 发现新群时补充业务信息
  ///
  /// 参数:
  /// - roomBareJid: 群 JID
  ///
  /// 返回:
  /// - ConversationDto?: 会话信息，不存在返回 null
  Future<ConversationDto?> getConversationByJid(String roomBareJid);

  /// 获取群成员列表
  ///
  /// 参数:
  /// - conversationId: 会话业务 ID
  /// - version: 版本号（用于增量同步，null 返回全量）
  /// - page: 页码（默认 1）
  /// - pageSize: 每页数量（默认 20）
  ///
  /// 返回:
  /// - MemberSyncResult: 成员列表（包含版本号和分页信息）
  Future<MemberSyncResult> getMembers({
    required int conversationId,
    int? version,
    int page = 1,
    int pageSize = 20,
  });
}

// =============================================================================
// API 响应模型
// =============================================================================

/// 会话列表响应
class ConversationListResponse {
  const ConversationListResponse({
    required this.code,
    required this.message,
    required this.data,
    this.communities = const [],
    required this.total,
    required this.hasMore,
  });

  /// 响应码（0 表示成功）
  final int code;

  /// 响应消息
  final String message;

  /// 会话列表
  final List<ConversationDto> data;

  /// 社区列表
  ///
  /// API 响应中的 communityList 字段
  /// 用于社区聚合显示（仅 apiIncremental 模式使用）
  final List<CommunityDto> communities;

  /// 总数
  final int total;

  /// 是否还有更多
  final bool hasMore;

  /// 是否成功
  bool get isSuccess => code == 0;

  /// 通过 communityId 获取社区信息
  CommunityDto? getCommunity(int communityId) {
    for (final community in communities) {
      if (community.id == communityId) {
        return community;
      }
    }
    return null;
  }

  /// 从 JSON 创建
  ///
  /// 支持的 API 响应格式：
  /// 1. { "data": { "conversationList": [...], "communityList": [...], "total": n, "hasMore": bool } }
  /// 2. { "data": { "list": [...], "communityList": [...], "total": n, "hasMore": bool } }
  /// 3. { "data": [...] } (无社区信息的简化格式)
  factory ConversationListResponse.fromJson(Map<String, dynamic> json) {
    final dataJson = json['data'];
    List<ConversationDto> conversations = [];
    List<CommunityDto> communities = [];

    if (dataJson is Map<String, dynamic>) {
      // 响应格式: { "data": { "conversationList/list": [...], "communityList": [...], ... } }
      // 优先使用 conversationList，其次使用 list
      final conversationList = dataJson['conversationList'] as List<dynamic>?;
      final list = dataJson['list'] as List<dynamic>?;
      final rawList = conversationList ?? list ?? [];

      conversations = rawList
          .map((e) => ConversationDto.fromJson(e as Map<String, dynamic>))
          .toList();

      // 解析社区列表
      final communityList = dataJson['communityList'] as List<dynamic>?;
      if (communityList != null) {
        communities = communityList
            .map((e) => CommunityDto.fromJson(e as Map<String, dynamic>))
            .toList();
      }

      return ConversationListResponse(
        code: json['code'] as int? ?? 0,
        message: json['message'] as String? ?? '',
        data: conversations,
        communities: communities,
        total: dataJson['total'] as int? ?? conversations.length,
        hasMore: dataJson['hasMore'] as bool? ?? false,
      );
    } else if (dataJson is List) {
      // 响应格式: { "data": [...] } (无社区信息的简化格式)
      conversations = dataJson
          .map((e) => ConversationDto.fromJson(e as Map<String, dynamic>))
          .toList();
      return ConversationListResponse(
        code: json['code'] as int? ?? 0,
        message: json['message'] as String? ?? '',
        data: conversations,
        communities: [],
        total: json['total'] as int? ?? conversations.length,
        hasMore: json['hasMore'] as bool? ?? false,
      );
    }

    return ConversationListResponse(
      code: json['code'] as int? ?? 0,
      message: json['message'] as String? ?? '',
      data: [],
      communities: [],
      total: 0,
      hasMore: false,
    );
  }

  /// 错误响应
  factory ConversationListResponse.error({
    required int code,
    required String message,
  }) {
    return ConversationListResponse(
      code: code,
      message: message,
      data: [],
      total: 0,
      hasMore: false,
    );
  }
}

/// 单个会话响应
class ConversationResponse {
  const ConversationResponse({
    required this.code,
    required this.message,
    this.data,
  });

  /// 响应码（0 表示成功）
  final int code;

  /// 响应消息
  final String message;

  /// 会话数据
  final ConversationDto? data;

  /// 是否成功
  bool get isSuccess => code == 0;

  /// 从 JSON 创建
  factory ConversationResponse.fromJson(Map<String, dynamic> json) {
    final dataJson = json['data'];
    ConversationDto? conversation;

    if (dataJson is Map<String, dynamic> && dataJson.isNotEmpty) {
      conversation = ConversationDto.fromJson(dataJson);
    }

    return ConversationResponse(
      code: json['code'] as int? ?? 0,
      message: json['message'] as String? ?? '',
      data: conversation,
    );
  }

  /// 错误响应
  factory ConversationResponse.error({
    required int code,
    required String message,
  }) {
    return ConversationResponse(
      code: code,
      message: message,
      data: null,
    );
  }
}

/// 成员列表响应
class MemberListResponse {
  const MemberListResponse({
    required this.code,
    required this.message,
    required this.data,
  });

  /// 响应码（0 表示成功）
  final int code;

  /// 响应消息
  final String message;

  /// 成员同步结果
  final MemberSyncResult data;

  /// 是否成功
  bool get isSuccess => code == 0;

  /// 从 JSON 创建
  factory MemberListResponse.fromJson(Map<String, dynamic> json) {
    final dataJson = json['data'];
    MemberSyncResult result = MemberSyncResult.empty;

    if (dataJson is Map<String, dynamic>) {
      result = MemberSyncResult.fromJson(dataJson);
    }

    return MemberListResponse(
      code: json['code'] as int? ?? 0,
      message: json['message'] as String? ?? '',
      data: result,
    );
  }

  /// 错误响应
  factory MemberListResponse.error({
    required int code,
    required String message,
  }) {
    return MemberListResponse(
      code: code,
      message: message,
      data: MemberSyncResult.empty,
    );
  }
}
