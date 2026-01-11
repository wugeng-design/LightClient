/// Edit Message UseCase
///
/// 编辑消息的业务逻辑层
///
/// 职责：
/// - 验证消息是否是自己发送的
/// - 验证消息是否可编辑（未撤回）
/// - 验证新内容是否与原内容不同
/// - 调用 MessageRepository 编辑消息
///
/// 架构位置：
/// ```
/// UI → EditMessageUseCase → MessageRepository.editMessage()
///                                   ↓
///                         MessageRepositoryImpl
///                                   ↓
///                           SendCoordinator
///                                   ↓
///                 ┌─────────────────┼─────────────────┐
///                 ↓                 ↓                 ↓
///           PersistenceQueue   Serializer      XmppConnection
///                 ↓                                   ↓
///              Database                         XMPP Server
/// ```
///
/// XEP-0308: Last Message Correction
library;

import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import 'package:arise_edx/features/im_v2/domain/operations/message_operation.dart';
import 'package:arise_edx/features/im_v2/domain/repositories/message_repository.dart';
import 'package:arise_edx/features/im_v2/domain/services/conversation_sync_handler.dart';

/// 编辑消息请求
class EditMessageRequest {
  final String messageId;
  final String newBody;

  const EditMessageRequest({
    required this.messageId,
    required this.newBody,
  });
}

/// 编辑消息结果
sealed class EditMessageResult {
  const EditMessageResult();
}

/// 编辑成功
class EditSuccess extends EditMessageResult {
  const EditSuccess();
}

/// 编辑失败
class EditFailure extends EditMessageResult {
  final EditFailureReason reason;
  final String? message;

  const EditFailure(this.reason, [this.message]);
}

/// 编辑失败原因
enum EditFailureReason {
  /// 消息不存在
  messageNotFound,

  /// 不是自己发送的消息
  notSentByMe,

  /// 消息已撤回
  alreadyRetracted,

  /// 内容相同（无需编辑）
  sameContent,

  /// 内容为空
  emptyContent,

  /// 发送编辑请求失败
  sendFailed,
}

/// Edit Message UseCase
///
/// Phase 14: 消息编辑功能
/// XEP-0308: Last Message Correction
///
/// P2-2 改进: 编辑成功后自动同步会话 lastMessage
class EditMessageUseCase {
  final MessageRepository _messageRepository;
  final ConversationSyncHandler _syncHandler;
  final String _currentUserBareJid;

  EditMessageUseCase({
    required MessageRepository messageRepository,
    required ConversationSyncHandler syncHandler,
    required String currentUserBareJid,
  })  : _messageRepository = messageRepository,
        _syncHandler = syncHandler,
        _currentUserBareJid = currentUserBareJid;

  /// 执行编辑消息
  ///
  /// 流程：
  /// 1. 获取消息详情
  /// 2. 验证是否是自己发送的
  /// 3. 验证消息状态（未撤回）
  /// 4. 验证内容不同
  /// 5. 调用 MessageRepository.editMessage()
  Future<EditMessageResult> execute(EditMessageRequest request) async {
    // 1. 验证新内容不为空
    final trimmedBody = request.newBody.trim();
    if (trimmedBody.isEmpty) {
      return const EditFailure(EditFailureReason.emptyContent);
    }

    // 2. 获取消息
    final message = await _messageRepository.getMessageById(request.messageId);

    if (message == null) {
      return const EditFailure(EditFailureReason.messageNotFound);
    }

    // 3. 验证是否已撤回
    if (message.isRetracted) {
      return const EditFailure(EditFailureReason.alreadyRetracted);
    }

    // 4. 验证是否是自己发送的
    // 比较 bare JID（忽略 resource 部分）
    final messageFromBare = JidHelper.toBareJid(message.fromJid);
    final currentUserBare = JidHelper.toBareJid(_currentUserBareJid);

    if (messageFromBare != currentUserBare) {
      return const EditFailure(EditFailureReason.notSentByMe);
    }

    // 5. 验证内容是否不同
    if (message.body.trim() == trimmedBody) {
      return const EditFailure(EditFailureReason.sameContent);
    }

    // 6. 执行编辑
    try {
      await _messageRepository.editMessage(
        messageId: request.messageId,
        newBody: trimmedBody,
      );

      // 7. P2-2: 同步会话 lastMessage（如果编辑的是 lastMessage）
      await _syncHandler.syncAfterOperation(
        EditOperation(
          messageId: request.messageId,
          newBody: trimmedBody,
          conversationBareJid: message.conversationBareJid,
        ),
      );

      return const EditSuccess();
    } catch (e) {
      return EditFailure(
        EditFailureReason.sendFailed,
        e.toString(),
      );
    }
  }

  /// 检查消息是否可以编辑
  ///
  /// 用于 UI 层判断是否显示编辑按钮
  Future<bool> canEdit(String messageId) async {
    final message = await _messageRepository.getMessageById(messageId);

    if (message == null || message.isRetracted) {
      return false;
    }

    // 检查是否是自己发送的
    final messageFromBare = JidHelper.toBareJid(message.fromJid);
    final currentUserBare = JidHelper.toBareJid(_currentUserBareJid);

    return messageFromBare == currentUserBare;
  }
}
