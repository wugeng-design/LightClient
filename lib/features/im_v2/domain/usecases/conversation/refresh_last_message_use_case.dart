/// 刷新会话最后消息 UseCase
///
/// 用于删除消息后重新计算会话的 lastMessage。
///
/// 场景：
/// - 用户删除消息，且被删除的是该会话的最后一条消息
/// - 需要重新查询剩余消息中的最新一条，更新会话预览
///
/// 设计说明：
/// - 使用 force=true 强制更新，因为删除消息后需要用更旧的时间戳覆盖
/// - 如果会话没有消息了，清空预览（body='', timestamp=0）
library;

import '../../core/result.dart';
import '../../core/use_case.dart';
import '../../entities/im_message.dart';
import '../../repositories/conversation_repository.dart';
import '../../repositories/message_repository.dart';

/// 刷新参数
class RefreshLastMessageParams {
  const RefreshLastMessageParams({
    required this.conversationBareJid,
  });

  /// 会话 JID
  final String conversationBareJid;
}

/// 刷新会话最后消息 UseCase
///
/// 使用示例：
/// ```dart
/// final useCase = RefreshConversationLastMessageUseCase(
///   conversationRepository: repo,
///   messageRepository: msgRepo,
/// );
///
/// await useCase.execute(RefreshLastMessageParams(
///   conversationBareJid: 'user@server.com',
/// ));
/// ```
class RefreshConversationLastMessageUseCase
    extends UseCase<RefreshLastMessageParams, void> {
  RefreshConversationLastMessageUseCase({
    required ConversationRepository conversationRepository,
    required MessageRepository messageRepository,
  })  : _conversationRepository = conversationRepository,
        _messageRepository = messageRepository;

  final ConversationRepository _conversationRepository;
  final MessageRepository _messageRepository;

  @override
  Future<Result<void>> execute(RefreshLastMessageParams params) async {
    if (params.conversationBareJid.isEmpty) {
      return Result.failureMessage('conversationBareJid cannot be empty');
    }

    return runCatching(() async {
      // 获取会话最新的一条消息
      final messages = await _messageRepository.getMessages(
        params.conversationBareJid,
        limit: 1,
      );

      if (messages.isEmpty) {
        // 会话没有消息了，清空预览
        await _conversationRepository.updateLastMessage(
          conversationBareJid: params.conversationBareJid,
          lastMessageBody: '',
          lastMessageTimestamp: 0,
          force: true, // 强制更新，跳过时间戳比较
        );
      } else {
        // 使用最新消息更新预览
        final lastMessage = messages.first;
        final displayBody = _getMessagePreview(lastMessage);

        await _conversationRepository.updateLastMessage(
          conversationBareJid: params.conversationBareJid,
          lastMessageBody: displayBody,
          lastMessageTimestamp: lastMessage.timestamp.millisecondsSinceEpoch,
          force: true, // 强制更新，跳过时间戳比较
        );
      }
    });
  }

  /// 获取消息预览文本
  String _getMessagePreview(ImMessage message) {
    // 撤回消息
    if (message.isRetracted) {
      return message.isSentByMe ? '你撤回了一条消息' : '对方撤回了一条消息';
    }

    // 媒体消息类型
    switch (message.contentType) {
      case MessageContentType.image:
        return '[图片]';
      case MessageContentType.file:
        return '[文件]';
      case MessageContentType.audio:
        return '[语音]';
      case MessageContentType.video:
        return '[视频]';
      case MessageContentType.system:
        return '[系统消息]';
      case MessageContentType.text:
        // 截断长文本
        final body = message.body;
        if (body.length > 100) {
          return '${body.substring(0, 100)}...';
        }
        return body;
    }
  }
}
