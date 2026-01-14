/// 会话 API 请求参数
///
/// 用于 v2 API: /api/v2/im/conversations

/// 获取会话列表参数
///
/// API: GET /api/v2/im/conversations
class GetConversationsParams {
  const GetConversationsParams({
    this.page = 1,
    this.pageSize = 50,
    this.communityId,
  });

  /// 页码（默认 1）
  final int page;

  /// 每页数量（默认 50）
  final int pageSize;

  /// 社区 ID（可选，用于过滤特定社区的会话）
  final int? communityId;
}

/// 通过 JID 获取会话参数
///
/// API: GET /api/v2/im/conversations/by-jid/:roomBareJid
class GetConversationByJidParams {
  const GetConversationByJidParams({
    required this.roomBareJid,
  });

  /// 群 JID（路径参数）
  final String roomBareJid;
}
