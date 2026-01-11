/// 会话同步处理器
///
/// 统一处理消息操作后的会话同步逻辑。
/// 所有消息操作（发送、编辑、撤回、删除、转发）完成后，
/// 都应调用此处理器来同步会话的 lastMessage。
///
/// 设计目标：
/// - 避免会话更新逻辑分散在各处
/// - 确保不遗漏任何需要更新的场景
/// - 提供统一的消息预览生成逻辑
///
/// 使用示例：
/// ```dart
/// final handler = ConversationSyncHandler(
///   conversationRepository: conversationRepo,
///   messageRepository: messageRepo,
/// );
///
/// // 发送消息后
/// await handler.syncAfterOperation(
///   SendOperation(message: sentMessage),
/// );
///
/// // 撤回消息后
/// await handler.syncAfterOperation(
///   RetractOperation(
///     messageId: retractedId,
///     conversationBareJid: conversationJid,
///   ),
/// );
/// ```
library;

import '../entities/im_message.dart';
import '../operations/message_operation.dart';
import '../repositories/conversation_repository.dart';
import '../repositories/message_repository.dart';

/// 会话同步处理器
///
/// 统一处理消息操作后的会话 lastMessage 同步。
class ConversationSyncHandler {
  ConversationSyncHandler({
    required ConversationRepository conversationRepository,
    required MessageRepository messageRepository,
  })  : _conversationRepository = conversationRepository,
        _messageRepository = messageRepository;

  final ConversationRepository _conversationRepository;
  final MessageRepository _messageRepository;

  /// 操作完成后同步会话状态
  ///
  /// 根据操作类型决定是否需要更新会话的 lastMessage。
  ///
  /// - [SendOperation]: 用新消息更新 lastMessage
  /// - [EditOperation]: 如果编辑的是 lastMessage，更新预览
  /// - [RetractOperation]: 如果撤回的是 lastMessage，刷新为次新消息
  /// - [DeleteOperation]: 如果删除的是 lastMessage，刷新为次新消息
  /// - [ForwardOperation]: 更新目标会话的 lastMessage
  Future<void> syncAfterOperation(MessageOperation operation) async {
    if (!operation.affectsLastMessage) return;

    final conversationJid = operation.conversationBareJid;

    switch (operation) {
      case SendOperation(:final message):
        await _handleSendOperation(conversationJid, message);

      case EditOperation(:final messageId, :final newBody):
        await _handleEditOperation(conversationJid, messageId, newBody);

      case RetractOperation(:final messageId):
        await _handleRetractOperation(conversationJid, messageId);

      case DeleteOperation(:final messageId):
        await _handleDeleteOperation(conversationJid, messageId);

      case ForwardOperation(:final message, :final targetBareJid):
        await _handleForwardOperation(targetBareJid, message);
    }
  }

  /// 处理发送消息操作
  ///
  /// 用新消息更新会话的 lastMessage。
  Future<void> _handleSendOperation(
    String conversationJid,
    ImMessage message,
  ) async {
    await _conversationRepository.updateLastMessage(
      conversationBareJid: conversationJid,
      lastMessageBody: getMessagePreview(message),
      lastMessageTimestamp: message.timestamp.millisecondsSinceEpoch,
    );
  }

  /// 处理编辑消息操作
  ///
  /// 如果编辑的是会话的 lastMessage，更新预览为编辑后的内容。
  Future<void> _handleEditOperation(
    String conversationJid,
    String messageId,
    String newBody,
  ) async {
    // 检查是否是 lastMessage
    if (await _isLastMessage(conversationJid, messageId)) {
      await _conversationRepository.updateLastMessage(
        conversationBareJid: conversationJid,
        lastMessageBody: newBody.length > 100
            ? '${newBody.substring(0, 100)}...'
            : newBody,
        lastMessageTimestamp: DateTime.now().millisecondsSinceEpoch,
        force: true, // 强制更新，因为时间戳可能不变
      );
    }
  }

  /// 处理撤回消息操作
  ///
  /// 如果撤回的是会话的 lastMessage，刷新为次新消息。
  Future<void> _handleRetractOperation(
    String conversationJid,
    String messageId,
  ) async {
    // 检查是否是 lastMessage
    if (await _isLastMessage(conversationJid, messageId)) {
      await _refreshLastMessage(conversationJid);
    }
  }

  /// 处理删除消息操作
  ///
  /// 如果删除的是会话的 lastMessage，刷新为次新消息。
  Future<void> _handleDeleteOperation(
    String conversationJid,
    String messageId,
  ) async {
    // 删除操作需要在删除之前检查是否是 lastMessage
    // 因此这里假设调用方已经确认需要刷新
    // 直接刷新 lastMessage
    await _refreshLastMessage(conversationJid);
  }

  /// 处理转发消息操作
  ///
  /// 更新目标会话的 lastMessage。
  Future<void> _handleForwardOperation(
    String targetJid,
    ImMessage message,
  ) async {
    await _conversationRepository.updateLastMessage(
      conversationBareJid: targetJid,
      lastMessageBody: getMessagePreview(message),
      lastMessageTimestamp: message.timestamp.millisecondsSinceEpoch,
    );
  }

  /// 判断消息是否是会话的最后一条消息
  ///
  /// 通过获取会话最新的一条消息，比较消息 ID 来判断。
  Future<bool> _isLastMessage(String conversationJid, String messageId) async {
    final messages = await _messageRepository.getMessages(
      conversationJid,
      limit: 1,
    );

    if (messages.isEmpty) return false;
    return messages.first.id == messageId;
  }

  /// 刷新会话的 lastMessage 为次新消息
  ///
  /// 用于撤回或删除最后一条消息后的场景。
  Future<void> _refreshLastMessage(String conversationJid) async {
    final messages = await _messageRepository.getMessages(
      conversationJid,
      limit: 1,
    );

    if (messages.isEmpty) {
      // 会话没有消息了，清空预览
      await _conversationRepository.updateLastMessage(
        conversationBareJid: conversationJid,
        lastMessageBody: '',
        lastMessageTimestamp: 0,
        force: true,
      );
    } else {
      // 使用最新消息更新预览
      final lastMessage = messages.first;
      await _conversationRepository.updateLastMessage(
        conversationBareJid: conversationJid,
        lastMessageBody: getMessagePreview(lastMessage),
        lastMessageTimestamp: lastMessage.timestamp.millisecondsSinceEpoch,
        force: true,
      );
    }
  }

  /// 获取消息预览文本
  ///
  /// 根据消息类型和状态生成适合显示的预览文本。
  /// 此方法是公开的，以便其他组件复用相同的预览逻辑。
  String getMessagePreview(ImMessage message) {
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
