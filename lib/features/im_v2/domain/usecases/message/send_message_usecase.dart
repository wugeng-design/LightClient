/// Send Message UseCase
///
/// 发送消息的业务逻辑层
///
/// 职责：
/// - 权限检查（是否允许发起会话）
/// - 构建 ImMessage 实体
/// - 通过 MessageRepository 发送消息（含持久化）
/// - 更新会话最后一条消息
///
/// 架构位置（Phase R7 更新）：
/// ```
/// UI → SendMessageUseCase → MessageRepository.sendMessage()
///                                    ↓
///                          MessageRepositoryImpl
///                                    ↓
///                            SendCoordinator
///                                    ↓
///                    ┌───────────────┼───────────────┐
///                    ↓               ↓               ↓
///              PersistenceQueue  Serializer   XmppConnection
///                    ↓                               ↓
///                 Database                     XMPP Server
/// ```
///
/// 注意：UseCase 只依赖 Domain 层接口（MessageRepository）
/// 具体实现（SendCoordinator）由 Data 层的 MessageRepositoryImpl 处理
import 'package:arise_edx/features/im_v2/domain/repositories/conversation_repository.dart';
import 'package:arise_edx/features/im_v2/domain/repositories/message_repository.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_message.dart';
import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import 'package:arise_edx/features/im_v2/core/utils/message_id_generator.dart';

/// 发送消息请求
class SendMessageRequest {
  /// 目标 bareJid（单聊=对方 bareJid，群聊=群组 roomBareJid）
  final String toBareJid;
  final String body;
  final bool isGroupChat;
  final String? replyToId; // 回复消息 ID
  final String? replyToBody; // 被回复消息内容（Phase 14.3）
  final String? replyToSenderName; // 被回复消息发送者名称（Phase 14.3）

  const SendMessageRequest({
    required this.toBareJid,
    required this.body,
    this.isGroupChat = false,
    this.replyToId,
    this.replyToBody,
    this.replyToSenderName,
  });
}

/// 发送消息结果
class SendMessageResult {
  final String messageId;
  final bool success;
  final String? errorMessage;

  const SendMessageResult({
    required this.messageId,
    required this.success,
    this.errorMessage,
  });

  factory SendMessageResult.success(String messageId) {
    return SendMessageResult(messageId: messageId, success: true);
  }

  factory SendMessageResult.failure(String messageId, String error) {
    return SendMessageResult(
      messageId: messageId,
      success: false,
      errorMessage: error,
    );
  }
}

/// Send Message UseCase
///
/// Phase R7: 使用 MessageRepository 发送消息
/// UseCase 只依赖 Domain 层接口，符合 Clean Architecture
class SendMessageUseCase {
  final MessageRepository _messageRepository;
  final ConversationRepository _conversationRepository;
  final String _currentUserBareJid;

  SendMessageUseCase({
    required MessageRepository messageRepository,
    required ConversationRepository conversationRepository,
    required String currentUserBareJid,
  })  : _messageRepository = messageRepository,
        _conversationRepository = conversationRepository,
        _currentUserBareJid = currentUserBareJid;

  /// 执行发送消息
  ///
  /// Phase R7 更新流程：
  /// 1. 生成消息 ID
  /// 2. 构建 ImMessage 实体
  /// 3. 调用 MessageRepository.sendMessage()（内部处理 DB + XMPP）
  /// 4. 更新会话最后一条消息
  ///
  /// 注意：DB 操作和状态更新由 MessageRepository 实现层处理
  Future<SendMessageResult> execute(SendMessageRequest request) async {
    // 1. 生成客户端消息 ID
    final messageId = MessageIdGenerator.generate();
    final now = DateTime.now().toUtc();

    // 2. 计算会话 JID（单聊=对方bare JID，群聊=群组bare JID）
    final conversationBareJid = JidHelper.toBareJid(request.toBareJid);

    // 3. 构建回复信息（Phase 14.3）
    MessageReplyInfo? replyInfo;
    if (request.replyToId != null) {
      replyInfo = MessageReplyInfo(
        replyToId: request.replyToId!,
        replyToBody: request.replyToBody,
        replyToSenderName: request.replyToSenderName,
      );
    }

    // 4. 构建消息实体
    final message = ImMessage(
      id: messageId,
      fromJid: _currentUserBareJid,
      toJid: request.toBareJid,
      body: request.body,
      timestamp: now,
      type: request.isGroupChat ? 'groupchat' : 'chat',
      isSentByMe: true,
      status: MessageStatus.sending,
      isRead: false,
      contentType: MessageContentType.text,
      reply: replyInfo,
    );

    // 🔧 修复：检查连接状态
    if (_currentUserBareJid.isEmpty) {
      return SendMessageResult.failure(messageId, '未连接到服务器');
    }

    try {
      // 4. 通过 MessageRepository 发送
      // Repository 实现层会：
      // - 保存消息到数据库（status=sending）
      // - 序列化为 XMPP XML
      // - 发送到 XMPP 服务器
      // - 失败时更新状态为 failed
      await _messageRepository.sendMessage(message);

      // 🔧 修复：验证消息是否真正发送成功
      // message_sender.send() 在连接不可用时静默失败（不抛异常）
      // 需要检查消息最终状态来确定是否成功
      // 给 PersistenceQueue 一点时间处理状态更新
      await Future.delayed(const Duration(milliseconds: 50));
      final savedMessage = await _messageRepository.getMessageById(messageId);
      if (savedMessage != null && savedMessage.status == MessageStatus.failed) {
        return SendMessageResult.failure(messageId, '发送失败，请检查网络');
      }

      // 5. 更新会话的最后一条消息
      //
      // ⚠️ 顺序保证说明：
      // 虽然这两个 await 看起来是顺序执行，但实际上它们都是通过
      // PersistenceQueue 进行数据库操作。PersistenceQueue 是串行处理的，
      // 所以消息保存和会话更新会按顺序执行，不存在竞态条件。
      await _conversationRepository.updateLastMessage(
        conversationBareJid: conversationBareJid,
        lastMessageBody: request.body,
        lastMessageTimestamp: now.millisecondsSinceEpoch,
      );

      return SendMessageResult.success(messageId);
    } catch (e) {
      // Repository 实现层已经处理了 failed 状态更新
      // 这里只需要返回失败结果
      return SendMessageResult.failure(messageId, e.toString());
    }
  }

  /// 重发失败的消息
  ///
  /// Phase R7 更新：
  /// 使用 MessageRepository.resendMessage()，消息已在数据库中
  ///
  /// 流程：
  /// 1. 调用 MessageRepository.resendMessage()（内部更新状态 + 发送）
  /// 2. 更新会话最后一条消息
  ///
  /// 注意：resend 需要 ImMessage 实体，由调用方从数据库获取
  Future<SendMessageResult> resendWithMessage(ImMessage message) async {
    final now = DateTime.now().toUtc();
    final conversationBareJid = JidHelper.toBareJid(message.toJid);

    try {
      // 1. 通过 MessageRepository 重发
      // Repository 实现层会：
      // - 更新消息状态为 sending
      // - 序列化为 XMPP XML
      // - 发送到 XMPP 服务器
      // - 失败时更新状态为 failed
      await _messageRepository.resendMessage(message);

      // 2. 更新会话的最后一条消息
      await _conversationRepository.updateLastMessage(
        conversationBareJid: conversationBareJid,
        lastMessageBody: message.body,
        lastMessageTimestamp: now.millisecondsSinceEpoch,
      );

      return SendMessageResult.success(message.id);
    } catch (e) {
      // Repository 实现层已经处理了 failed 状态更新
      return SendMessageResult.failure(message.id, e.toString());
    }
  }
}
