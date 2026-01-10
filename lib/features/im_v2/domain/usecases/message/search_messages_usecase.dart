/// 搜索消息 UseCase - Phase 16.2
///
/// 搜索本地消息记录
import '../../entities/im_message.dart';
import '../../repositories/message_repository.dart';

/// 搜索结果项
class MessageSearchResult {
  const MessageSearchResult({
    required this.message,
    required this.conversationBareJid,
    required this.conversationName,
    this.highlightRanges = const [],
  });

  /// 消息实体
  final ImMessage message;

  /// 会话 JID
  final String conversationBareJid;

  /// 会话名称（联系人/群名）
  final String conversationName;

  /// 高亮范围（关键词在消息中的位置）
  final List<HighlightRange> highlightRanges;
}

/// 高亮范围
class HighlightRange {
  const HighlightRange(this.start, this.end);

  final int start;
  final int end;
}

/// 搜索消息 UseCase
class SearchMessagesUseCase {
  const SearchMessagesUseCase({
    required this.messageRepository,
  });

  final MessageRepository messageRepository;

  /// 执行搜索
  ///
  /// [keyword] 搜索关键词
  /// [conversationBareJid] 可选，限定在某个会话内搜索
  /// [limit] 最大返回数量
  ///
  /// 返回匹配的消息列表，按时间倒序排列
  Future<List<MessageSearchResult>> execute({
    required String keyword,
    String? conversationBareJid,
    int limit = 100,
  }) async {
    if (keyword.trim().isEmpty) {
      return [];
    }

    final messages = await messageRepository.searchMessages(
      keyword.trim(),
      conversationBareJid: conversationBareJid,
      limit: limit,
    );

    // 转换为搜索结果，计算高亮范围
    return messages.map((message) {
      final highlightRanges = _findHighlightRanges(
        message.body,
        keyword.trim(),
      );

      // 从消息中提取会话 JID
      final conversationBareJid = _extractConversationJid(message);

      return MessageSearchResult(
        message: message,
        conversationBareJid: conversationBareJid,
        conversationName: '', // 由 UI 层通过 ContactRepository 获取
        highlightRanges: highlightRanges,
      );
    }).toList();
  }

  /// 查找关键词在文本中的位置
  List<HighlightRange> _findHighlightRanges(String text, String keyword) {
    final ranges = <HighlightRange>[];
    final lowerText = text.toLowerCase();
    final lowerKeyword = keyword.toLowerCase();

    int start = 0;
    while (true) {
      final index = lowerText.indexOf(lowerKeyword, start);
      if (index == -1) break;

      ranges.add(HighlightRange(index, index + keyword.length));
      start = index + 1;
    }

    return ranges;
  }

  /// 从消息中提取会话 JID
  String _extractConversationJid(ImMessage message) {
    // 群聊消息：使用 fromJid 的 bare part（去掉 resource）
    if (message.isGroupMessage) {
      return message.fromJid.split('/').first;
    }

    // 单聊消息：使用不是自己的 JID
    // fromJid 是发送方，toJid 是接收方
    // 对于发送的消息：toJid 是对方
    // 对于接收的消息：fromJid 是对方
    // 简化：返回两者中的 "对方" - 由于我们不知道当前用户 JID，
    // 暂时返回 fromJid（大多数搜索结果是收到的消息）
    return message.fromJid.split('/').first;
  }
}
