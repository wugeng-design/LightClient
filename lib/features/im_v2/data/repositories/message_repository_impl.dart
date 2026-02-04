/// Message Repository Implementation
///
/// MessageRepository 接口的具体实现
///
/// 职责：
/// - 实现 Domain 层定义的消息访问契约
/// - 协调 SendCoordinator（写操作）和 MessagesDao（读操作）
/// - 处理 Domain Entity 与 Data Model 的转换
///
/// 架构位置：
/// ```
/// Domain 层                          Data 层
/// ┌──────────────────┐              ┌───────────────────────────────┐
/// │ MessageRepository│ ◄─implements─│ MessageRepositoryImpl         │
/// │   (interface)    │              │   ├─ SendCoordinator (写)      │
/// │                  │              │   └─ MessagesDao (读)          │
/// └──────────────────┘              └───────────────────────────────┘
/// ```
library;

import 'dart:io';

import '../../core/logging/im_logger.dart';
import '../../core/utils/jid_helper.dart';
import '../../domain/entities/im_message.dart';
import '../../domain/repositories/message_repository.dart';
import '../module/send_coordinator.dart';
import '../features/messaging/senders/media_message_sender.dart';
import '../infrastructure/database/app_database.dart' show Message;
import '../infrastructure/database/daos/messages_dao.dart';
import '../mappers/message_mapper.dart';

/// 消息仓库实现
///
/// 使用 SendCoordinator 处理写操作，MessagesDao 处理读操作。
class MessageRepositoryImpl implements MessageRepository {
  final SendCoordinator _sendCoordinator;
  final MessagesDao _messagesDao;
  final MediaMessageSender _mediaMessageSender;

  // 保留用于未来功能（如消息过滤、权限检查）
  // ignore: unused_field
  final String _currentUserBareJid;

  MessageRepositoryImpl({
    required SendCoordinator sendCoordinator,
    required MessagesDao messagesDao,
    required MediaMessageSender mediaMessageSender,
    required String currentUserBareJid,
  })  : _sendCoordinator = sendCoordinator,
        _messagesDao = messagesDao,
        _mediaMessageSender = mediaMessageSender,
        _currentUserBareJid = currentUserBareJid;

  // ===========================================================================
  // 写操作 - 委托给 SendCoordinator
  // ===========================================================================

  @override
  Future<void> sendMessage(ImMessage message) async {
    await _sendCoordinator.sendMessage(message);
  }

  @override
  Future<void> resendMessage(ImMessage message) async {
    await _sendCoordinator.resendMessage(message);
  }

  @override
  Future<void> retryMediaMessage(String messageId) async {
    const tag = '重试媒体消息';
    imLog('开始重试媒体消息: $messageId', tag: tag);

    // 1. 获取消息信息
    final dbMessage = await _messagesDao.getById(messageId);
    if (dbMessage == null) {
      const errorMsg = '消息不存在';
      imLogError('$errorMsg: $messageId', tag: tag);
      throw Exception(errorMsg);
    }

    final message = MessageMapper.toDomain(dbMessage);

    // 2. 检查是否是媒体消息
    if (!message.isFileMessage) {
      const errorMsg = '不是媒体消息';
      imLogError('$errorMsg: $messageId, contentType: ${message.contentType}', tag: tag);
      throw Exception(errorMsg);
    }

    // 3. 获取本地文件路径
    // 优先使用 localFilePath，如果为空则尝试 fileUrl（非远程 URL 的情况）
    String? localFilePath = message.media?.localFilePath;

    // 如果 localFilePath 为空，尝试使用 fileUrl
    if (localFilePath == null || localFilePath.isEmpty) {
      final fileUrl = message.media?.fileUrl;
      // 检查 fileUrl 是否是远程 URL
      if (fileUrl != null && fileUrl.isNotEmpty) {
        if (fileUrl.startsWith('http://') || fileUrl.startsWith('https://')) {
          // 已上传成功，无需重试
          imLog('消息已上传成功，无需重试: $messageId', tag: tag);
          return;
        }
        // fileUrl 是本地路径
        localFilePath = fileUrl;
      }
    }

    if (localFilePath == null || localFilePath.isEmpty) {
      const errorMsg = '本地文件路径为空';
      imLogError('$errorMsg: $messageId', tag: tag);
      throw Exception(errorMsg);
    }

    final file = File(localFilePath);
    if (!file.existsSync()) {
      const errorMsg = '本地文件已删除';
      imLogError('$errorMsg: $localFilePath', tag: tag);
      throw Exception(errorMsg);
    }

    // 4. 根据消息类型调用对应的重试方法
    try {
      if (message.isImageMessage) {
        await _mediaMessageSender.retrySendImage(
          messageId: messageId,
          file: file,
          toJid: message.toJid,
          fromJid: message.fromJid,
          type: message.type,
        );
        imLog('图片消息重试成功: $messageId', tag: tag);
      } else if (message.isVideoMessage) {
        await _mediaMessageSender.retrySendVideo(
          messageId: messageId,
          file: file,
          toJid: message.toJid,
          fromJid: message.fromJid,
          type: message.type,
        );
        imLog('视频消息重试成功: $messageId', tag: tag);
      } else if (message.isDocumentMessage) {
        await _mediaMessageSender.retrySendFile(
          messageId: messageId,
          file: file,
          toJid: message.toJid,
          fromJid: message.fromJid,
          displayName: message.media?.fileName,
          type: message.type,
        );
        imLog('文件消息重试成功: $messageId', tag: tag);
      } else {
        const errorMsg = '不支持的媒体类型';
        imLogError('$errorMsg: ${message.contentType}', tag: tag);
        throw Exception(errorMsg);
      }
    } catch (e, stack) {
      imLogError('媒体消息重试失败: $messageId', tag: tag, error: e, stackTrace: stack);
      rethrow;
    }
  }

  @override
  Future<void> retractMessage({
    required String messageId,
    required String toJid,
  }) async {
    // 获取消息类型（单聊/群聊）
    final message = await _messagesDao.getById(messageId);
    final type = message?.type ?? 'chat';

    await _sendCoordinator.retractMessage(messageId, toJid, type);
  }

  @override
  Future<void> editMessage({
    required String messageId,
    required String newBody,
  }) async {
    // 获取原消息
    final driftMessage = await _messagesDao.getById(messageId);
    if (driftMessage == null) {
      throw StateError('Message not found: $messageId');
    }

    final originalMessage = MessageMapper.toDomain(driftMessage);

    // 使用 SendCoordinator 更新本地 + 发送到服务器
    await _sendCoordinator.editMessage(
      originalMessage: originalMessage,
      newBody: newBody,
    );
  }

  @override
  Future<void> markAsRead({
    required String messageId,
    required String fromJid,
  }) async {
    // 获取消息类型（单聊/群聊）
    final message = await _messagesDao.getById(messageId);
    final type = message?.type ?? 'chat';

    await _sendCoordinator.sendReadReceipt(messageId, fromJid, type: type);
  }

  @override
  Future<void> markConversationAsRead(
    String rawConversationBareJid, {
    String? untilMessageId,
  }) async {
    // 规范化 JID（小写化）确保与存储一致
    final conversationBareJid = JidHelper.normalizeBareJid(rawConversationBareJid);

    // 标记本地消息为已读
    await _messagesDao.markConversationAsRead(conversationBareJid);

    // 如果指定了消息 ID，发送已读回执
    if (untilMessageId != null) {
      final message = await _messagesDao.getById(untilMessageId);
      final type = message?.type ?? 'chat';
      await _sendCoordinator.sendReadReceipt(
        untilMessageId,
        conversationBareJid,
        type: type,
      );
    }
  }

  @override
  Future<void> deleteLocalMessage(String messageId) async {
    await _messagesDao.deleteMessage(messageId);
  }

  @override
  Future<void> deleteConversationMessages(String rawConversationBareJid) async {
    // 规范化 JID（小写化）确保与存储一致
    final conversationBareJid = JidHelper.normalizeBareJid(rawConversationBareJid);
    await _messagesDao.deleteConversationMessages(conversationBareJid);
  }

  // ===========================================================================
  // 读操作 - 委托给 MessagesDao
  // ===========================================================================

  @override
  Stream<List<ImMessage>> watchMessages(String rawConversationBareJid) {
    // 规范化 JID（小写化）确保与存储一致
    final conversationBareJid = JidHelper.normalizeBareJid(rawConversationBareJid);
    return _messagesDao.watchConversationMessages(conversationBareJid).map(
          (driftMessages) => MessageMapper.toDomainList(driftMessages),
        );
  }

  @override
  Future<List<ImMessage>> getMessages(
    String rawConversationBareJid, {
    int limit = 50,
    String? beforeMessageId,
    String? afterMessageId,
  }) async {
    // 规范化 JID（小写化）确保与存储一致
    final conversationBareJid = JidHelper.normalizeBareJid(rawConversationBareJid);

    // 参数校验：beforeMessageId 和 afterMessageId 互斥
    assert(
      beforeMessageId == null || afterMessageId == null,
      'beforeMessageId and afterMessageId cannot be used together',
    );

    List<Message> driftMessages;

    if (beforeMessageId != null) {
      // 加载历史（更早）：高效分页，用时间戳查询
      final refMessage = await _messagesDao.getById(beforeMessageId);
      if (refMessage != null) {
        driftMessages = await _messagesDao.getMessagesBefore(
          conversationBareJid,
          beforeTimestamp: refMessage.timestamp,
          limit: limit,
        );
      } else {
        // 参考消息不存在，返回最新消息
        driftMessages = await _messagesDao.getConversationMessages(
          conversationBareJid,
          limit: limit,
        );
      }
    } else if (afterMessageId != null) {
      // 加载更新的消息：用于"跳转到消息"场景
      final refMessage = await _messagesDao.getById(afterMessageId);
      if (refMessage != null) {
        driftMessages = await _messagesDao.getMessagesAfter(
          conversationBareJid,
          afterTimestamp: refMessage.timestamp,
          limit: limit,
        );
      } else {
        // 参考消息不存在，返回最新消息
        driftMessages = await _messagesDao.getConversationMessages(
          conversationBareJid,
          limit: limit,
        );
      }
    } else {
      // 无分页参数，获取最新消息
      driftMessages = await _messagesDao.getConversationMessages(
        conversationBareJid,
        limit: limit,
      );
    }

    return MessageMapper.toDomainList(driftMessages);
  }

  @override
  Future<List<ImMessage>> searchMessages(
    String keyword, {
    String? conversationBareJid,
    int limit = 100,
  }) async {
    List<Message> driftMessages;

    if (conversationBareJid != null) {
      // SQL 层筛选：使用 DAO 的会话内搜索方法（性能更好）
      driftMessages = await _messagesDao.searchMessagesInConversation(
        keyword,
        conversationBareJid: conversationBareJid,
        limit: limit,
      );
    } else {
      // 全局搜索
      driftMessages = await _messagesDao.searchMessages(keyword, limit: limit);
    }

    return MessageMapper.toDomainList(driftMessages);
  }

  @override
  Future<List<ImMessage>> searchMessagesPaginated(
    String keyword, {
    int? beforeTimestamp,
    String? conversationBareJid,
    int limit = 50,
  }) async {
    final driftMessages = await _messagesDao.searchMessagesPaginated(
      keyword,
      beforeTimestamp: beforeTimestamp,
      conversationBareJid: conversationBareJid,
      limit: limit,
    );
    return MessageMapper.toDomainList(driftMessages);
  }

  @override
  Future<ImMessage?> getMessageById(String messageId) async {
    final driftMessage = await _messagesDao.getById(messageId);
    return driftMessage != null ? MessageMapper.toDomain(driftMessage) : null;
  }

  @override
  Future<int> getUnreadCount(String rawConversationBareJid) async {
    // 规范化 JID（小写化）确保与存储一致
    final conversationBareJid = JidHelper.normalizeBareJid(rawConversationBareJid);
    return await _messagesDao.getUnreadCount(conversationBareJid);
  }

  @override
  Future<int> getTotalUnreadCount() async {
    // 需要 MessagesDao 添加获取总未读数的方法
    // 目前先返回 0
    // TODO: 实现总未读数查询
    imLogWarn('getTotalUnreadCount 暂未实现', tag: 'MessageRepo');
    return 0;
  }

  // ===========================================================================
  // 同步操作 - MAM 历史消息
  // ===========================================================================

  @override
  Future<bool> syncHistory(
    String rawConversationBareJid, {
    DateTime? since,
    DateTime? until,
    int limit = 50,
  }) async {
    // 规范化 JID（小写化）确保与存储一致
    final conversationBareJid = JidHelper.normalizeBareJid(rawConversationBareJid);

    try {
      // 使用 SendCoordinator 发送 MAM 查询
      await _sendCoordinator.requestMamHistory(
        with_: conversationBareJid,
        after: since,
        before: until,
        max: limit,
      );

      // MAM 响应通过 ReceiveCoordinator 处理，会自动存储到数据库
      // 返回 true 表示请求已发送
      // 注意：这里无法知道是否还有更多历史，需要通过 MAM 响应判断
      return true;
    } catch (e) {
      imLogError('同步历史失败', tag: 'MessageRepo', error: e);
      return false;
    }
  }

  @override
  Future<void> syncAllConversations({DateTime? since}) async {
    // 获取所有会话的 JID
    // 需要依赖 ConversationsDao，目前简化处理
    imLogWarn('syncAllConversations 需要 ConversationsDao 依赖', tag: 'MessageRepo');

    // TODO: 实现批量同步
    // 1. 获取所有会话列表
    // 2. 对每个会话调用 syncHistory
  }
}
