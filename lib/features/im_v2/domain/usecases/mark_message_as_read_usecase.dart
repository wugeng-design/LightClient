/// Mark Message As Read UseCase
///
/// 标记消息已读的业务逻辑
///
/// 职责：
/// - 更新本地数据库（消息状态=已读）
/// - 发送已读回执到 XMPP 服务器（Chat Marker）
/// - 更新会话未读数
///
/// 架构位置（Phase R7 更新）：
/// ```
/// UI → MarkMessageAsReadUseCase → MessageRepository (标记 + 发送回执)
///                                        ↓
///                              MessageRepositoryImpl
///                                        ↓
///                              MessagesDao + SendCoordinator
///                                        ↓
///                              ConversationRepository (更新未读数)
/// ```
///
/// 注意：UseCase 只依赖 Domain 层接口（MessageRepository + ConversationRepository）
import 'package:arise_edx/features/im_v2/domain/repositories/message_repository.dart';
import 'package:arise_edx/features/im_v2/domain/repositories/conversation_repository.dart';

/// 标记已读请求
class MarkAsReadRequest {
  final String conversationBareJid;
  final String? messageId; // null = 标记会话所有消息已读

  const MarkAsReadRequest({
    required this.conversationBareJid,
    this.messageId,
  });
}

/// 标记已读结果
class MarkAsReadResult {
  final bool success;
  final String? errorMessage;

  const MarkAsReadResult({
    required this.success,
    this.errorMessage,
  });

  factory MarkAsReadResult.success() {
    return const MarkAsReadResult(success: true);
  }

  factory MarkAsReadResult.failure(String error) {
    return MarkAsReadResult(success: false, errorMessage: error);
  }
}

/// Mark Message As Read UseCase
///
/// Phase R7: 使用 MessageRepository 统一处理消息已读
class MarkMessageAsReadUseCase {
  final MessageRepository _messageRepository;
  final ConversationRepository _conversationRepository;

  MarkMessageAsReadUseCase({
    required MessageRepository messageRepository,
    required ConversationRepository conversationRepository,
  })  : _messageRepository = messageRepository,
        _conversationRepository = conversationRepository;

  /// 执行标记已读
  ///
  /// Phase R7 更新流程：
  /// 1. 通过 MessageRepository 标记已读（本地 + 发送回执）
  /// 2. 重置会话未读数
  Future<MarkAsReadResult> execute(MarkAsReadRequest request) async {
    try {
      if (request.messageId != null) {
        // 1a. 标记单条消息已读
        // MessageRepository 内部会：
        // - 更新本地数据库
        // - 发送已读回执 (Chat Marker XEP-0333)
        await _messageRepository.markAsRead(
          messageId: request.messageId!,
          fromJid: request.conversationBareJid,
        );
      } else {
        // 1b. 标记会话所有消息已读
        // MessageRepository 内部会：
        // - 更新本地数据库
        // - 发送最后一条消息的已读回执（如果需要）
        await _messageRepository.markConversationAsRead(
          request.conversationBareJid,
        );
      }

      // 2. 重置会话未读数
      await _conversationRepository.resetUnreadCount(request.conversationBareJid);

      return MarkAsReadResult.success();
    } catch (e) {
      return MarkAsReadResult.failure(e.toString());
    }
  }
}
