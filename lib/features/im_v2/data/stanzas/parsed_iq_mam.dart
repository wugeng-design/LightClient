/// MAM IQ (XEP-0313)
///
/// 消息存档管理相关的 IQ 类型
part of 'parsed_xmpp_stanza.dart';

// =============================================================================
// XEP-0313: Message Archive Management (MAM)
// =============================================================================

/// MAM 查询（消息存档管理）
///
/// 用于查询服务器上的历史消息
class ParsedMAMQueryIQ extends ParsedIQ {
  /// 查询 ID（用于关联结果）
  final String? queryId;

  /// 结果集
  final List<ParsedMAMResult>? results;

  /// 分页信息
  final MAMResultSet? resultSet;

  /// 查询是否完成
  final bool complete;

  const ParsedMAMQueryIQ({
    required super.id,
    super.from,
    super.to,
    required super.type,
    this.queryId,
    this.results,
    this.resultSet,
    this.complete = false,
  });

  @override
  String toString() =>
      'ParsedMAMQueryIQ(queryId: $queryId, results: ${results?.length}, complete: $complete)';
}

/// MAM 查询结果项
class ParsedMAMResult {
  /// 存档消息 ID
  final String id;

  /// 转发的消息（实际的消息内容）
  final ParsedMessage? forwardedMessage;

  /// 存档时间戳
  final DateTime? timestamp;

  const ParsedMAMResult({
    required this.id,
    this.forwardedMessage,
    this.timestamp,
  });
}

/// MAM 结果集分页信息
class MAMResultSet {
  /// 第一条消息 ID
  final String? first;

  /// 第一条消息在完整结果集中的索引（从 0 开始）
  final int? firstIndex;

  /// 最后一条消息 ID
  final String? last;

  /// 总数
  final int? count;

  const MAMResultSet({
    this.first,
    this.firstIndex,
    this.last,
    this.count,
  });
}

// =============================================================================
// XEP-0313: MAM Metadata (Gap Detection)
// =============================================================================

/// MAM Metadata 响应（存档元数据）
///
/// 用于 Gap Detection：获取服务器 archive 的首条/末条消息信息
/// - 单聊：查询用户自己的 archive
/// - 群聊：查询群聊房间的 archive（from 为 roomBareJid）
class ParsedMAMMetadataIQ extends ParsedIQ {
  /// 首条消息信息
  final MAMMetadataNode? start;

  /// 末条消息信息（最新的 stanzaId）
  final MAMMetadataNode? end;

  const ParsedMAMMetadataIQ({
    required super.id,
    super.from,
    super.to,
    required super.type,
    this.start,
    this.end,
  });

  /// archive 是否为空
  bool get isEmpty => start == null && end == null;

  @override
  String toString() =>
      'ParsedMAMMetadataIQ(start: $start, end: $end, isEmpty: $isEmpty)';
}

/// MAM Metadata 节点信息
///
/// 包含消息的 stanzaId 和时间戳
class MAMMetadataNode {
  /// 消息的 stanzaId
  final String id;

  /// 消息的时间戳（XEP-0082 格式）
  final DateTime? timestamp;

  const MAMMetadataNode({
    required this.id,
    this.timestamp,
  });

  @override
  String toString() => 'MAMMetadataNode(id: $id, timestamp: $timestamp)';
}
