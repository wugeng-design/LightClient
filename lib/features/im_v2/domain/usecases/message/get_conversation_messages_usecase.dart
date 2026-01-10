/// Get Conversation Messages UseCase
///
/// 获取会话消息列表的业务逻辑
///
/// 职责：
/// - 从数据库查询指定会话的消息
/// - 支持分页加载
/// - 按时间排序（降序）
///
/// 架构位置（Phase R7 更新）：
/// ```
/// UI → GetConversationMessagesUseCase → MessageRepository → MessagesDao
///                                              ↓
///                                    MessageRepositoryImpl
/// ```
///
/// 注意：UseCase 只依赖 Domain 层接口（MessageRepository）
import 'package:arise_edx/features/im_v2/domain/repositories/message_repository.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_message.dart';

/// 获取消息请求
class GetMessagesRequest {
  final String conversationBareJid;
  final int limit;
  final int offset;

  const GetMessagesRequest({
    required this.conversationBareJid,
    this.limit = 50,
    this.offset = 0,
  });
}

/// 获取消息结果
class GetMessagesResult {
  final List<ImMessage> messages;
  final bool hasMore;

  const GetMessagesResult({
    required this.messages,
    required this.hasMore,
  });
}

/// Get Conversation Messages UseCase
///
/// Phase R7: 使用 MessageRepository 获取消息
class GetConversationMessagesUseCase {
  final MessageRepository _messageRepository;

  GetConversationMessagesUseCase({
    required MessageRepository messageRepository,
  }) : _messageRepository = messageRepository;

  /// 执行获取消息
  ///
  /// Phase R7 更新流程：
  /// 1. 通过 MessageRepository 查询消息
  /// 2. 判断是否还有更多消息
  Future<GetMessagesResult> execute(GetMessagesRequest request) async {
    // 1. 查询消息（多查 1 条，用于判断 hasMore）
    // MessageRepository.getMessages 返回的已经是 ImMessage 列表
    final messages = await _messageRepository.getMessages(
      request.conversationBareJid,
      limit: request.limit + 1,
    );

    // 2. 判断是否还有更多
    final hasMore = messages.length > request.limit;

    // 3. 返回结果（去掉多查的那一条）
    final resultMessages = hasMore
        ? messages.sublist(0, request.limit)
        : messages;

    return GetMessagesResult(
      messages: resultMessages,
      hasMore: hasMore,
    );
  }

  /// 监听会话消息变化（响应式）
  ///
  /// 返回 Stream，UI 可以 watch 实时更新
  /// MessageRepository.watchMessages 返回的已经是 ImMessage 列表
  Stream<List<ImMessage>> watch(String conversationBareJid) {
    return _messageRepository.watchMessages(conversationBareJid);
  }
}
