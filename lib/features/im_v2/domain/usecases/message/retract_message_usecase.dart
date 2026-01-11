/// Retract Message UseCase
///
/// 撤回消息的业务逻辑层
///
/// 职责：
/// - 验证消息是否是自己发送的
/// - 验证是否在 2 分钟时间限制内
/// - 调用 MessageRepository 撤回消息
/// - 同步会话的 lastMessage（如果撤回的是 lastMessage）
///
/// 架构位置：
/// ```
/// UI → RetractMessageUseCase → MessageRepository.retractMessage()
///                                       ↓
///                             MessageRepositoryImpl
///                                       ↓
///                               SendCoordinator
///                                       ↓
///                   ┌───────────────────┼───────────────────┐
///                   ↓                   ↓                   ↓
///             PersistenceQueue     Serializer        XmppConnection
///                   ↓                                       ↓
///                Database                            XMPP Server
/// ```
///
/// XEP-0424: Message Retraction
library;

import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import 'package:arise_edx/features/im_v2/domain/operations/message_operation.dart';
import 'package:arise_edx/features/im_v2/domain/repositories/message_repository.dart';
import 'package:arise_edx/features/im_v2/domain/services/conversation_sync_handler.dart';

/// 撤回消息请求
class RetractMessageRequest {
  final String messageId;

  const RetractMessageRequest({required this.messageId});
}

/// 撤回消息结果
sealed class RetractMessageResult {
  const RetractMessageResult();
}

/// 撤回成功
class RetractSuccess extends RetractMessageResult {
  const RetractSuccess();
}

/// 撤回失败
class RetractFailure extends RetractMessageResult {
  final RetractFailureReason reason;
  final String? message;

  const RetractFailure(this.reason, [this.message]);
}

/// 撤回失败原因
enum RetractFailureReason {
  /// 消息不存在
  messageNotFound,

  /// 不是自己发送的消息
  notSentByMe,

  /// 超过时间限制（2分钟）
  timeLimitExceeded,

  /// 消息已撤回
  alreadyRetracted,

  /// 发送撤回请求失败
  sendFailed,
}

/// Retract Message UseCase
///
/// Phase 14: 消息撤回功能
/// XEP-0424: Message Retraction
///
/// P2-2 改进: 撤回成功后自动同步会话 lastMessage
class RetractMessageUseCase {
  final MessageRepository _messageRepository;
  final ConversationSyncHandler _syncHandler;
  final String _currentUserBareJid;

  /// 撤回时间限制（秒）
  /// 默认 2 分钟 = 120 秒
  final int timeLimitSeconds;

  RetractMessageUseCase({
    required MessageRepository messageRepository,
    required ConversationSyncHandler syncHandler,
    required String currentUserBareJid,
    this.timeLimitSeconds = 120,
  })  : _messageRepository = messageRepository,
        _syncHandler = syncHandler,
        _currentUserBareJid = currentUserBareJid;

  /// 执行撤回消息
  ///
  /// 流程：
  /// 1. 获取消息详情
  /// 2. 验证是否是自己发送的
  /// 3. 验证时间限制（2分钟）
  /// 4. 调用 MessageRepository.retractMessage()
  Future<RetractMessageResult> execute(RetractMessageRequest request) async {
    // 1. 获取消息
    final message = await _messageRepository.getMessageById(request.messageId);

    if (message == null) {
      return const RetractFailure(RetractFailureReason.messageNotFound);
    }

    // 2. 验证是否已撤回
    if (message.isRetracted) {
      return const RetractFailure(RetractFailureReason.alreadyRetracted);
    }

    // 3. 验证是否是自己发送的
    // 比较 bare JID（忽略 resource 部分）
    final messageFromBare = JidHelper.toBareJid(message.fromJid);
    final currentUserBare = JidHelper.toBareJid(_currentUserBareJid);

    if (messageFromBare != currentUserBare) {
      return const RetractFailure(RetractFailureReason.notSentByMe);
    }

    // 4. 验证时间限制
    final now = DateTime.now().toUtc();
    final messageTime = message.timestamp;
    final elapsed = now.difference(messageTime);

    if (elapsed.inSeconds > timeLimitSeconds) {
      return RetractFailure(
        RetractFailureReason.timeLimitExceeded,
        '消息发送已超过 ${timeLimitSeconds ~/ 60} 分钟，无法撤回',
      );
    }

    // 5. 执行撤回
    try {
      await _messageRepository.retractMessage(
        messageId: request.messageId,
        toJid: message.toJid,
      );

      // 6. P2-2: 同步会话 lastMessage（如果撤回的是 lastMessage）
      await _syncHandler.syncAfterOperation(
        RetractOperation(
          messageId: request.messageId,
          conversationBareJid: message.conversationBareJid,
        ),
      );

      return const RetractSuccess();
    } catch (e) {
      return RetractFailure(
        RetractFailureReason.sendFailed,
        e.toString(),
      );
    }
  }

  /// 检查消息是否可以撤回
  ///
  /// 用于 UI 层判断是否显示撤回按钮
  Future<bool> canRetract(String messageId) async {
    final message = await _messageRepository.getMessageById(messageId);

    if (message == null || message.isRetracted) {
      return false;
    }

    // 检查是否是自己发送的
    final messageFromBare = JidHelper.toBareJid(message.fromJid);
    final currentUserBare = JidHelper.toBareJid(_currentUserBareJid);

    if (messageFromBare != currentUserBare) {
      return false;
    }

    // 检查时间限制
    final now = DateTime.now().toUtc();
    final elapsed = now.difference(message.timestamp);

    return elapsed.inSeconds <= timeLimitSeconds;
  }

  /// 获取剩余可撤回时间（秒）
  ///
  /// 返回 null 表示不可撤回
  /// 返回 0 或负数表示已超时
  Future<int?> getRemainingTime(String messageId) async {
    final message = await _messageRepository.getMessageById(messageId);

    if (message == null || message.isRetracted) {
      return null;
    }

    // 检查是否是自己发送的
    final messageFromBare = JidHelper.toBareJid(message.fromJid);
    final currentUserBare = JidHelper.toBareJid(_currentUserBareJid);

    if (messageFromBare != currentUserBare) {
      return null;
    }

    final now = DateTime.now().toUtc();
    final elapsed = now.difference(message.timestamp);
    final remaining = timeLimitSeconds - elapsed.inSeconds;

    return remaining;
  }
}
