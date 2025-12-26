import '../../core/result.dart';
import '../../core/use_case.dart';
import '../../entities/conversation.dart';
import '../../entities/im_message.dart';
import '../../repositories/conversation_repository.dart';

/// 新消息处理参数
///
/// 包含新消息和相关的上下文信息
class NewMessageParams extends ValidatableParams {
  NewMessageParams({
    required this.message,
    required this.conversationBareJid,
    this.isActiveConversation = false,
  });

  /// 新收到的消息
  final ImMessage message;

  /// 会话 JID（bare JID 格式）
  ///
  /// 对于单聊：对方的 bare JID
  /// 对于群聊：房间的 bare JID
  final String conversationBareJid;

  /// 是否是当前活跃会话（用户正在查看）
  ///
  /// 如果为 true，则不增加未读数
  final bool isActiveConversation;

  @override
  Result<void> validate() {
    if (message.id.isEmpty) {
      return Result.failureMessage('message.id cannot be empty');
    }
    if (conversationBareJid.isEmpty) {
      return Result.failureMessage('conversationBareJid cannot be empty');
    }
    return Result.success(null);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NewMessageParams &&
          runtimeType == other.runtimeType &&
          message.id == other.message.id &&
          conversationBareJid == other.conversationBareJid &&
          isActiveConversation == other.isActiveConversation;

  @override
  int get hashCode =>
      message.id.hashCode ^
      conversationBareJid.hashCode ^
      isActiveConversation.hashCode;

  @override
  String toString() => 'NewMessageParams('
      'messageId: ${message.id}, '
      'conversationBareJid: $conversationBareJid, '
      'isActiveConversation: $isActiveConversation)';
}

/// 处理新消息 UseCase
///
/// 当收到新消息时，更新对应会话的状态：
/// - 更新 lastMessage（消息预览）
/// - 更新 lastMessageTime
/// - 增加 unreadCount（如果不是活跃会话）
///
/// 这个 UseCase 是 Domain 层的抽象，封装了会话更新的业务逻辑。
/// 实际的消息处理流程在 Data 层的 MessageProcessor 中，
/// 但这个 UseCase 可以被 Presentation 层直接调用（如处理本地发送的消息）。
///
/// **输入**: [NewMessageParams] 包含消息和会话信息
/// **输出**: `Result<Conversation>` 更新后的会话
///
/// **使用示例**:
/// ```dart
/// final useCase = HandleNewMessageInConversationUseCase(repository);
/// final result = await useCase.execute(NewMessageParams(
///   message: newMessage,
///   conversationBareJid: 'room@conference.example.com',
///   isActiveConversation: false,
/// ));
/// result.fold(
///   onSuccess: (conv) => print('会话已更新: ${conv.lastMessage}'),
///   onFailure: (f) => print('更新失败: ${f.message}'),
/// );
/// ```
class HandleNewMessageInConversationUseCase
    extends ValidatedUseCase<NewMessageParams, Conversation> {
  HandleNewMessageInConversationUseCase(this._repository);

  final ConversationRepository _repository;

  @override
  Future<Result<Conversation>> executeValidated(
      NewMessageParams params) async {
    return runCatching(() async {
      // 1. 获取消息预览文本
      final messagePreview = _getMessagePreview(params.message);

      // 2. 更新会话的最后消息和时间
      await _repository.updateLastMessage(
        conversationBareJid: params.conversationBareJid,
        lastMessageBody: messagePreview,
        lastMessageTimestamp: params.message.timestamp.millisecondsSinceEpoch,
      );

      // 3. 如果不是活跃会话且不是自己发送的消息，增加未读数
      if (!params.isActiveConversation && !params.message.isSentByMe) {
        await _repository.incrementUnreadCount(params.conversationBareJid);
      }

      // 4. 获取更新后的会话并返回
      final updatedConversation = await _repository.getConversationByJid(
        params.conversationBareJid,
      );

      if (updatedConversation == null) {
        // 会话可能在处理过程中被删除，抛出异常
        throw StateError(
            'Conversation not found after update: ${params.conversationBareJid}');
      }

      return updatedConversation;
    });
  }

  /// 获取消息预览文本
  ///
  /// 根据消息类型返回适当的预览：
  /// - 撤回消息：显示撤回提示
  /// - 图片消息：[图片]
  /// - 文件消息：[文件]
  /// - 音频消息：[语音]
  /// - 视频消息：[视频]
  /// - 文本消息：原文（截断）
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
        // 截断长文本（保持在 100 字符内）
        final body = message.body;
        if (body.length > 100) {
          return '${body.substring(0, 100)}...';
        }
        return body;
    }
  }
}

/// 批量处理新消息 UseCase（用于 MAM 同步）
///
/// 处理多条历史消息时的优化版本，减少数据库操作次数。
///
/// **输入**: 消息列表和会话 JID
/// **输出**: `Result<void>` 成功或失败
class HandleBatchMessagesUseCase extends UseCase<BatchMessagesParams, void> {
  HandleBatchMessagesUseCase(this._repository);

  final ConversationRepository _repository;

  @override
  Future<Result<void>> execute(BatchMessagesParams params) async {
    if (params.messages.isEmpty) {
      return Result.success(null);
    }

    if (params.conversationBareJid.isEmpty) {
      return Result.failureMessage('conversationBareJid cannot be empty');
    }

    return runCatching(() async {
      // 找到最新的消息
      final latestMessage = params.messages.reduce((a, b) =>
          a.timestamp.isAfter(b.timestamp) ? a : b);

      // 只用最新消息更新会话的 lastMessage
      await _repository.updateLastMessage(
        conversationBareJid: params.conversationBareJid,
        lastMessageBody: _getMessagePreview(latestMessage),
        lastMessageTimestamp: latestMessage.timestamp.millisecondsSinceEpoch,
      );

      // 注意：批量同步时通常不增加未读数，因为这些是历史消息
      // 未读数的增加应该由 Data 层的 SaveMessageWithUnread 原子操作处理
    });
  }

  String _getMessagePreview(ImMessage message) {
    if (message.isRetracted) {
      return message.isSentByMe ? '你撤回了一条消息' : '对方撤回了一条消息';
    }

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
        final body = message.body;
        if (body.length > 100) {
          return '${body.substring(0, 100)}...';
        }
        return body;
    }
  }
}

/// 批量消息参数
class BatchMessagesParams {
  BatchMessagesParams({
    required this.messages,
    required this.conversationBareJid,
  });

  /// 消息列表
  final List<ImMessage> messages;

  /// 会话 JID
  final String conversationBareJid;
}
