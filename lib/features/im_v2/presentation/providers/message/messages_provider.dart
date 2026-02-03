/// 消息列表 Provider
///
/// 职责：
/// - 使用 Repository 监听特定会话的消息变化
/// - 提供消息列表给 UI（Domain Entity）
/// - 支持消息操作（发送、删除、标记已读等）
///
/// 架构位置（Repository + UseCase）：
/// ```
/// UI → MessageActions → UseCases → Repositories → Database/XMPP
/// ```
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/messages_dao.dart';
import 'package:arise_edx/features/im_v2/data/module/send_coordinator.dart';
import 'package:arise_edx/features/im_v2/data/mappers/message_mapper.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_message.dart';
import 'package:arise_edx/features/im_v2/domain/usecases/message/send_message_usecase.dart';
import 'package:arise_edx/features/im_v2/domain/usecases/message/mark_message_as_read_usecase.dart';
import 'package:arise_edx/features/im_v2/domain/usecases/message/retract_message_usecase.dart';
import 'package:arise_edx/features/im_v2/domain/usecases/message/edit_message_usecase.dart';
import 'package:arise_edx/features/im_v2/domain/usecases/conversation/refresh_last_message_use_case.dart';
import 'package:arise_edx/features/im_v2/domain/repositories/message_repository.dart';
import 'package:arise_edx/features/im_v2/domain/repositories/conversation_repository.dart';
import 'package:arise_edx/features/im_v2/core/utils/message_id_generator.dart';
import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import '../conversation/conversation_provider.dart' show appDatabaseRequiredProvider, conversationRepositoryProvider;
import '../infrastructure/coordinator_providers.dart';
import '../usecase_providers.dart';
import '../connection/connection_provider.dart' show connectedImJidProvider;

/// MessagesDao Provider
///
/// 提供 DAO 实例，依赖 AppDatabase
/// Phase 15.1: 使用 appDatabaseRequiredProvider 确保数据库已初始化
final messagesDaoProvider = Provider<MessagesDao>((ref) {
  final db = ref.watch(appDatabaseRequiredProvider);
  return MessagesDao(db);
});

/// 会话消息 Provider（带参数）
///
/// 使用 family 模式，每个会话有独立的 Provider 实例。
/// 当进入聊天页面时，watch 该会话的消息。
///
/// 返回 Domain Entity (ImMessage)，不暴露 Drift 数据结构
///
/// 生命周期安全：监听数据库状态，断开时返回空 Stream
///
/// 示例：
/// ```dart
/// final messages = ref.watch(conversationMessagesProvider('user@server'));
/// ```
final conversationMessagesProvider =
    StreamProvider.family<List<ImMessage>, String>((ref, conversationBareJid) {
  final repository = ref.watch(messageRepositoryProvider);
  return repository.watchMessages(conversationBareJid);
});

/// 会话消息预加载 Provider（一次性加载）
///
/// 用于进入聊天页面时预热缓存，避免 StreamProvider 首次订阅时的 loading 闪烁。
/// 返回 FutureProvider，一次性获取消息列表。
///
/// 示例：
/// ```dart
/// // 在 initState 中预加载
/// ref.read(preloadMessagesProvider(conversationId));
/// ```
final preloadMessagesProvider =
    FutureProvider.family<List<ImMessage>, String>((ref, conversationBareJid) async {
  final repository = ref.watch(messageRepositoryProvider);
  return repository.getMessages(conversationBareJid, limit: 50);
});

/// 消息操作 Provider
///
/// Phase 11.3: 重构为使用 UseCases
/// Phase R1: 添加 SendCoordinator 用于消息重发
/// Phase 14: 添加 RetractMessageUseCase 用于消息撤回
/// Phase 14: 添加 EditMessageUseCase 用于消息编辑
/// Phase 20 Bugfix: 添加 MessageRepository 用于媒体消息重发
/// Phase R19: 添加 currentUserBareJid 用于消息转发
final messageActionsProvider = Provider<MessageActions>((ref) {
  final sendMessageUseCase = ref.watch(sendMessageUseCaseProvider);
  final markAsReadUseCase = ref.watch(markMessageAsReadUseCaseProvider);
  final retractMessageUseCase = ref.watch(retractMessageUseCaseProvider);
  final editMessageUseCase = ref.watch(editMessageUseCaseProvider);
  final refreshLastMessageUseCase = ref.watch(refreshConversationLastMessageUseCaseProvider);
  final sendCoordinator = ref.watch(sendCoordinatorProvider);
  final messageRepository = ref.watch(messageRepositoryProvider);
  final conversationRepository = ref.watch(conversationRepositoryProvider);
  final dao = ref.watch(messagesDaoProvider);
  final currentUserBareJid = ref.watch(connectedImJidProvider) ?? '';

  return MessageActions(
    sendMessageUseCase: sendMessageUseCase,
    markAsReadUseCase: markAsReadUseCase,
    retractMessageUseCase: retractMessageUseCase,
    editMessageUseCase: editMessageUseCase,
    refreshLastMessageUseCase: refreshLastMessageUseCase,
    sendCoordinator: sendCoordinator,
    messageRepository: messageRepository,
    conversationRepository: conversationRepository,
    dao: dao,
    currentUserBareJid: currentUserBareJid,
  );
});

/// 消息操作类
///
/// Phase 11.3: 集成 UseCases，业务逻辑在 Domain 层
/// Phase R1: 添加 SendCoordinator 用于消息重发
/// Phase 14: 添加 RetractMessageUseCase 用于消息撤回
/// Phase 14: 添加 EditMessageUseCase 用于消息编辑
/// Phase 20 Bugfix: 添加 MessageRepository 用于媒体消息重发
/// Phase R19: 添加 ConversationRepository 和 currentUserBareJid 用于消息转发
class MessageActions {
  final SendMessageUseCase _sendMessageUseCase;
  final MarkMessageAsReadUseCase _markAsReadUseCase;
  final RetractMessageUseCase _retractMessageUseCase;
  final EditMessageUseCase _editMessageUseCase;
  final RefreshConversationLastMessageUseCase _refreshLastMessageUseCase;
  final SendCoordinator _sendCoordinator;
  final MessageRepository _messageRepository;
  final ConversationRepository _conversationRepository;
  final MessagesDao _dao;
  final String _currentUserBareJid;

  MessageActions({
    required SendMessageUseCase sendMessageUseCase,
    required MarkMessageAsReadUseCase markAsReadUseCase,
    required RetractMessageUseCase retractMessageUseCase,
    required EditMessageUseCase editMessageUseCase,
    required RefreshConversationLastMessageUseCase refreshLastMessageUseCase,
    required SendCoordinator sendCoordinator,
    required MessageRepository messageRepository,
    required ConversationRepository conversationRepository,
    required MessagesDao dao,
    required String currentUserBareJid,
  })  : _sendMessageUseCase = sendMessageUseCase,
        _markAsReadUseCase = markAsReadUseCase,
        _retractMessageUseCase = retractMessageUseCase,
        _editMessageUseCase = editMessageUseCase,
        _refreshLastMessageUseCase = refreshLastMessageUseCase,
        _sendCoordinator = sendCoordinator,
        _messageRepository = messageRepository,
        _conversationRepository = conversationRepository,
        _dao = dao,
        _currentUserBareJid = currentUserBareJid;

  /// 发送文本消息
  ///
  /// Phase 11.3: 使用 SendMessageUseCase
  /// Phase 14.3: 支持回复消息 (replyToId, replyToBody, replyToSenderName)
  Future<SendMessageResult> sendMessage({
    required String toBareJid,
    required String body,
    bool isGroupChat = false,
    String? replyToId,
    String? replyToBody,
    String? replyToSenderName,
  }) async {
    final request = SendMessageRequest(
      toBareJid: toBareJid,
      body: body,
      isGroupChat: isGroupChat,
      replyToId: replyToId,
      replyToBody: replyToBody,
      replyToSenderName: replyToSenderName,
    );

    return await _sendMessageUseCase.execute(request);
  }

  /// 转发消息（支持媒体消息）
  ///
  /// Phase R19: 转发消息到新的目标，保留原始媒体信息
  ///
  /// 流程：
  /// 1. 检查连接状态（currentUserBareJid 不为空）
  /// 2. 创建新消息（新 ID、新目标、保留媒体）
  /// 3. 使用 MessageRepository.sendMessage() 保存并发送
  /// 4. 验证消息状态（确保真正发送成功）
  /// 5. 更新目标会话的最后消息
  ///
  /// [message] 原消息
  /// [toBareJid] 目标 JID
  /// [isGroupChat] 是否群聊
  Future<SendMessageResult> forwardMessage({
    required ImMessage message,
    required String toBareJid,
    required bool isGroupChat,
  }) async {
    const tag = '转发消息';

    // 🔧 修复：检查连接状态
    if (_currentUserBareJid.isEmpty) {
      imLogWarn('连接断开，无法转发', tag: tag);
      return SendMessageResult.failure('', '未连接到服务器');
    }

    // 创建新消息 ID
    final newMessageId = MessageIdGenerator.generate();
    final now = DateTime.now().toUtc();

    // 🔍 诊断日志：打印原始消息信息
    final media = message.media;
    final fileUrlPreview = media != null && media.fileUrl.isNotEmpty
        ? media.fileUrl.substring(0, media.fileUrl.length.clamp(0, 50))
        : 'null';
    imLog(
      '开始转发: id=${message.id}, contentType=${message.contentType}, '
      'hasMedia=${media != null}, fileUrl=$fileUrlPreview...',
      tag: tag,
    );

    // 构建转发消息（新 ID、新目标、保留媒体）
    final forwardedMessage = ImMessage(
      id: newMessageId,
      fromJid: _currentUserBareJid, // Phase R19: 正确设置发送者
      toJid: toBareJid,
      body: message.body,
      timestamp: now,
      type: isGroupChat ? 'groupchat' : 'chat',
      isSentByMe: true,
      status: MessageStatus.sending,
      contentType: message.contentType,
      media: message.media, // 保留原始媒体信息
    );

    try {
      // Phase R19: 使用 sendMessage（新消息），不是 resendMessage（已有消息）
      imLog('发送转发消息: newId=$newMessageId, to=$toBareJid', tag: tag);
      await _messageRepository.sendMessage(forwardedMessage);

      // 🔧 修复：验证消息是否真正发送成功
      // message_sender.send() 在连接不可用时静默失败（不抛异常）
      // 需要检查消息最终状态来确定是否成功
      // 给 PersistenceQueue 一点时间处理状态更新
      await Future.delayed(const Duration(milliseconds: 50));
      final savedMessage = await _dao.getById(newMessageId);
      if (savedMessage != null && savedMessage.status == 'failed') {
        final error = savedMessage.errorMessage ?? '发送失败';
        imLogError('转发失败: status=failed, error=$error', tag: tag);
        return SendMessageResult.failure(newMessageId, error);
      }

      // 更新目标会话的最后消息
      final conversationBareJid = JidHelper.toBareJid(toBareJid);
      await _conversationRepository.updateLastMessage(
        conversationBareJid: conversationBareJid,
        lastMessageBody: message.body,
        lastMessageTimestamp: now.millisecondsSinceEpoch,
      );

      imLogSuccess('转发成功: newId=$newMessageId', tag: tag);
      return SendMessageResult.success(newMessageId);
    } catch (e, stack) {
      imLogError('转发异常', tag: tag, error: e, stackTrace: stack);
      return SendMessageResult.failure(newMessageId, e.toString());
    }
  }

  /// 标记消息已读
  ///
  /// Phase 11.3: 使用 MarkMessageAsReadUseCase
  Future<MarkAsReadResult> markAsRead(String conversationBareJid, String messageId) async {
    final request = MarkAsReadRequest(
      conversationBareJid: conversationBareJid,
      messageId: messageId,
    );

    return await _markAsReadUseCase.execute(request);
  }

  /// 标记会话所有消息已读
  ///
  /// Phase 11.3: 使用 MarkMessageAsReadUseCase
  Future<MarkAsReadResult> markConversationAsRead(String conversationBareJid) async {
    final request = MarkAsReadRequest(
      conversationBareJid: conversationBareJid,
      messageId: null, // null = 标记所有
    );

    return await _markAsReadUseCase.execute(request);
  }

  /// 删除消息并更新会话最后消息（仅在删除的是 lastMessage 时）
  ///
  /// 使用 RefreshConversationLastMessageUseCase 处理 lastMessage 更新
  /// [conversationBareJid] 可选，如果提供则检查并更新该会话的最后消息
  Future<void> deleteMessage(String messageId, {String? conversationBareJid}) async {
    // 1. 如果提供了会话 JID，先检查被删除的是否是 lastMessage
    bool needRefreshLastMessage = false;
    if (conversationBareJid != null && conversationBareJid.isNotEmpty) {
      final normalizedJid = JidHelper.normalizeBareJid(conversationBareJid);
      final currentLastMessage = await _dao.getLastMessage(normalizedJid);
      // 只有当被删除的消息是 lastMessage 时才需要刷新
      needRefreshLastMessage = currentLastMessage?.id == messageId;
    }

    // 2. 删除消息
    await _dao.deleteMessage(messageId);

    // 3. 如果删除的是 lastMessage，使用 UseCase 刷新会话预览
    if (needRefreshLastMessage) {
      final normalizedJid = JidHelper.normalizeBareJid(conversationBareJid!);
      final result = await _refreshLastMessageUseCase.execute(
        RefreshLastMessageParams(conversationBareJid: normalizedJid),
      );
      if (result.isFailure) {
        imLogError('刷新会话最后消息失败', tag: 'MessageActions', error: result.failureOrNull?.message);
      }
    }
  }

  /// 删除会话所有消息（直接使用 DAO，无业务逻辑）
  Future<void> deleteConversationMessages(String conversationBareJid) async {
    await _dao.deleteConversationMessages(conversationBareJid);
  }

  /// 搜索消息
  ///
  /// 返回 Domain Entity (ImMessage)
  Future<List<ImMessage>> searchMessages(String keyword) async {
    final driftMessages = await _dao.searchMessages(keyword);
    return driftMessages.map((m) => MessageMapper.toDomain(m)).toList();
  }

  /// 重发失败的消息
  ///
  /// Phase R1: 使用 SendCoordinator 正确架构
  /// Phase 20 Bugfix: 智能区分文本消息和媒体消息
  ///
  /// 流程：
  /// 1. 获取原消息信息
  /// 2. 检查是否是媒体消息且需要重新上传
  /// 3. 媒体消息使用 MessageRepository.retryMediaMessage（重新上传）
  /// 4. 文本消息使用 SendCoordinator.resendMessage（直接重发）
  Future<SendMessageResult> resendMessage(String messageId) async {
    // 获取原消息
    final driftMessage = await _dao.getById(messageId);
    if (driftMessage == null) {
      return SendMessageResult.failure(messageId, 'Message not found');
    }

    // 转换为 ImMessage
    final message = MessageMapper.toDomain(driftMessage);

    try {
      // Phase 20 Bugfix: 检查是否是媒体消息且需要重新上传
      // 条件：是媒体消息 + fileUrl 为空或是本地路径（不是远程 URL）
      //
      // 🐛 Bug Fix: 当 fileUrl 为空时（上传失败），也需要重新上传
      // 之前的逻辑会在 fileUrl 为空时直接 resendMessage，导致发送纯文本 [文件] xxx
      final fileUrl = message.media?.fileUrl;
      final isMediaNeedsReupload = message.isFileMessage &&
          (fileUrl == null ||
           fileUrl.isEmpty ||
           (!fileUrl.startsWith('http://') && !fileUrl.startsWith('https://')));

      if (isMediaNeedsReupload) {
        // 媒体消息需要重新上传
        await _messageRepository.retryMediaMessage(messageId);
      } else {
        // 文本消息或已上传成功的媒体消息，直接重发
        await _sendCoordinator.resendMessage(message);
      }
      return SendMessageResult.success(messageId);
    } catch (e) {
      return SendMessageResult.failure(messageId, e.toString());
    }
  }

  /// 撤回消息
  ///
  /// Phase 14: 使用 RetractMessageUseCase
  ///
  /// 流程：
  /// 1. UseCase 验证是否是自己发送的消息
  /// 2. UseCase 验证是否在 2 分钟内
  /// 3. 调用 MessageRepository 撤回消息
  Future<RetractMessageResult> retractMessage(String messageId) async {
    final request = RetractMessageRequest(messageId: messageId);
    return await _retractMessageUseCase.execute(request);
  }

  /// 检查消息是否可以撤回
  ///
  /// Phase 14: 用于 UI 判断是否显示撤回按钮
  Future<bool> canRetractMessage(String messageId) async {
    return await _retractMessageUseCase.canRetract(messageId);
  }

  /// 编辑消息
  ///
  /// Phase 14: 使用 EditMessageUseCase
  ///
  /// 流程：
  /// 1. UseCase 验证是否是自己发送的消息
  /// 2. UseCase 验证消息是否可编辑
  /// 3. 调用 MessageRepository 编辑消息
  Future<EditMessageResult> editMessage(String messageId, String newBody) async {
    final request = EditMessageRequest(messageId: messageId, newBody: newBody);
    return await _editMessageUseCase.execute(request);
  }

  /// 检查消息是否可以编辑
  ///
  /// Phase 14: 用于 UI 判断是否显示编辑按钮
  Future<bool> canEditMessage(String messageId) async {
    return await _editMessageUseCase.canEdit(messageId);
  }
}

/// 当前聊天会话 JID
///
/// 用于追踪用户当前正在查看的会话。
/// ChatPage 进入时设置，退出时清空。
final currentConversationProvider = StateProvider<String?>((ref) => null);

// ===========================================================================
// 跳转到消息模式 Provider
// ===========================================================================

/// 跳转到消息的参数
///
/// 用于从搜索结果跳转到具体消息
class JumpToMessageParams {
  final String conversationBareJid;
  final String targetMessageId;

  const JumpToMessageParams({
    required this.conversationBareJid,
    required this.targetMessageId,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JumpToMessageParams &&
          conversationBareJid == other.conversationBareJid &&
          targetMessageId == other.targetMessageId;

  @override
  int get hashCode => conversationBareJid.hashCode ^ targetMessageId.hashCode;
}

/// 跳转到消息 Provider
///
/// 用于"跳转到消息"场景（如搜索结果跳转）
///
/// 加载目标消息及其周围上下文，返回：
/// - 目标消息之前的 25 条（更旧）
/// - 目标消息本身
/// - 目标消息之后的 25 条（更新）
///
/// 与 conversationMessagesProvider 不同：
/// - 正常模式：Stream 驱动，从最新消息开始
/// - 跳转模式：一次性加载，围绕目标消息
final jumpToMessagesProvider = FutureProvider.family<List<ImMessage>, JumpToMessageParams>(
  (ref, params) async {
    final repository = ref.watch(messageRepositoryProvider);

    // 1. 获取目标消息
    final targetMessage = await repository.getMessageById(params.targetMessageId);
    if (targetMessage == null) {
      return [];
    }

    // 2. 加载目标消息之前的消息（更旧）
    final olderMessages = await repository.getMessages(
      params.conversationBareJid,
      beforeMessageId: params.targetMessageId,
      limit: 25,
    );

    // 3. 加载目标消息之后的消息（更新）
    final newerMessages = await repository.getMessages(
      params.conversationBareJid,
      afterMessageId: params.targetMessageId,
      limit: 25,
    );

    // 4. 合并：older(旧→新) + target + newer(旧→新)
    // 注意：getMessages 返回的是按时间倒序（新→旧），需要反转 older
    final result = <ImMessage>[
      ...olderMessages.reversed, // 反转为旧→新
      targetMessage,
      ...newerMessages.reversed, // 反转为旧→新
    ];

    return result;
  },
);

