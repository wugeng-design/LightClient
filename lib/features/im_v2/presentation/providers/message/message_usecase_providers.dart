/// Message UseCase Providers - 消息相关业务逻辑
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/usecases/connection/connect_usecase.dart';
import '../../../domain/usecases/message/edit_message_usecase.dart';
import '../../../domain/usecases/message/get_conversation_messages_usecase.dart';
import '../../../domain/usecases/message/mark_message_as_read_usecase.dart';
import '../../../domain/usecases/message/retract_message_usecase.dart';
import '../../../domain/usecases/message/send_message_usecase.dart';
import '../connection/connection_provider.dart';
import '../conversation/conversation_provider.dart';
import '../conversation/conversation_usecase_providers.dart' show conversationSyncHandlerProvider;
import '../infrastructure/repository_providers.dart';

// ===========================================================================
// Basic Message UseCases
// ===========================================================================

/// SendMessageUseCase Provider - 发送消息
final sendMessageUseCaseProvider = Provider<SendMessageUseCase>((ref) {
  final messageRepository = ref.watch(messageRepositoryProvider);
  final conversationRepository = ref.watch(conversationRepositoryProvider);
  final currentUserBareJid = ref.watch(connectedImJidProvider) ?? '';

  return SendMessageUseCase(
    messageRepository: messageRepository,
    conversationRepository: conversationRepository,
    currentUserBareJid: currentUserBareJid,
  );
});

/// ConnectUseCase Provider - XMPP 连接
final connectUseCaseProvider = Provider<ConnectUseCase>((ref) {
  final connectionRepository = ref.watch(connectionRepositoryProvider);
  return ConnectUseCase(connectionRepository: connectionRepository);
});

/// MarkMessageAsReadUseCase Provider - 标记已读
final markMessageAsReadUseCaseProvider = Provider<MarkMessageAsReadUseCase>((ref) {
  final messageRepository = ref.watch(messageRepositoryProvider);
  final conversationRepository = ref.watch(conversationRepositoryProvider);

  return MarkMessageAsReadUseCase(
    messageRepository: messageRepository,
    conversationRepository: conversationRepository,
  );
});

/// GetConversationMessagesUseCase Provider - 查询消息
final getConversationMessagesUseCaseProvider = Provider<GetConversationMessagesUseCase>((ref) {
  final messageRepository = ref.watch(messageRepositoryProvider);
  return GetConversationMessagesUseCase(messageRepository: messageRepository);
});

// ===========================================================================
// Message Enhancement UseCases (Phase 14)
// ===========================================================================

/// RetractMessageUseCase Provider - 消息撤回 (XEP-0424)
///
/// P2-2 改进: 添加 ConversationSyncHandler 用于同步会话 lastMessage
final retractMessageUseCaseProvider = Provider<RetractMessageUseCase>((ref) {
  final messageRepository = ref.watch(messageRepositoryProvider);
  final syncHandler = ref.watch(conversationSyncHandlerProvider);
  final currentUserBareJid = ref.watch(connectedImJidProvider) ?? '';

  return RetractMessageUseCase(
    messageRepository: messageRepository,
    syncHandler: syncHandler,
    currentUserBareJid: currentUserBareJid,
  );
});

/// EditMessageUseCase Provider - 消息编辑 (XEP-0308)
///
/// 注意: 使用 connectedImJidProvider（真实 XMPP JID）
/// P2-2 改进: 添加 ConversationSyncHandler 用于同步会话 lastMessage
final editMessageUseCaseProvider = Provider<EditMessageUseCase>((ref) {
  final messageRepository = ref.watch(messageRepositoryProvider);
  final syncHandler = ref.watch(conversationSyncHandlerProvider);
  final currentUserBareJid = ref.watch(connectedImJidProvider) ?? '';

  return EditMessageUseCase(
    messageRepository: messageRepository,
    syncHandler: syncHandler,
    currentUserBareJid: currentUserBareJid,
  );
});
