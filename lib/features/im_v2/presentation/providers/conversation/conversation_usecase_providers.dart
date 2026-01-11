/// 会话管理 UseCase Providers
///
/// Phase 4.4: Provider 瘦身 - 将业务逻辑下沉到 UseCase 层
///
/// 架构位置：
/// ```
/// UI → ref.read(usecaseProvider) → UseCase → Repository → Database
/// ```
///
/// 提供的 UseCase:
/// - Pin/Unpin/TogglePin: 会话置顶
/// - Mute/Unmute/ToggleMute: 免打扰
/// - Delete: 删除会话
/// - MarkAsRead: 标记已读
/// - HandleNewMessage: 处理新消息
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/services/conversation_sync_handler.dart';
import '../../../domain/usecases/conversation/conversation_usecases.dart';
import 'conversation_provider.dart' show conversationRepositoryProvider;
import '../infrastructure/repository_providers.dart' show messageRepositoryProvider;

// ===========================================================================
// Pin/Unpin 会话置顶
// ===========================================================================

/// PinConversationUseCase Provider
///
/// 置顶会话（幂等操作）
final pinConversationUseCaseProvider = Provider<PinConversationUseCase>((ref) {
  final repository = ref.watch(conversationRepositoryProvider);
  return PinConversationUseCase(repository);
});

/// UnpinConversationUseCase Provider
///
/// 取消置顶（幂等操作）
final unpinConversationUseCaseProvider = Provider<UnpinConversationUseCase>((ref) {
  final repository = ref.watch(conversationRepositoryProvider);
  return UnpinConversationUseCase(repository);
});

/// TogglePinConversationUseCase Provider
///
/// 切换置顶状态，返回新状态
final togglePinConversationUseCaseProvider = Provider<TogglePinConversationUseCase>((ref) {
  final repository = ref.watch(conversationRepositoryProvider);
  return TogglePinConversationUseCase(repository);
});

// ===========================================================================
// Mute/Unmute 免打扰
// ===========================================================================

/// MuteConversationUseCase Provider
///
/// 开启免打扰（幂等操作）
final muteConversationUseCaseProvider = Provider<MuteConversationUseCase>((ref) {
  final repository = ref.watch(conversationRepositoryProvider);
  return MuteConversationUseCase(repository);
});

/// UnmuteConversationUseCase Provider
///
/// 关闭免打扰（幂等操作）
final unmuteConversationUseCaseProvider = Provider<UnmuteConversationUseCase>((ref) {
  final repository = ref.watch(conversationRepositoryProvider);
  return UnmuteConversationUseCase(repository);
});

/// ToggleMuteConversationUseCase Provider
///
/// 切换免打扰状态
final toggleMuteConversationUseCaseProvider = Provider<ToggleMuteConversationUseCase>((ref) {
  final repository = ref.watch(conversationRepositoryProvider);
  return ToggleMuteConversationUseCase(repository);
});

// ===========================================================================
// Delete 删除会话
// ===========================================================================

/// DeleteConversationUseCase Provider
///
/// 删除会话及相关数据
final deleteConversationUseCaseProvider = Provider<DeleteConversationUseCase>((ref) {
  final repository = ref.watch(conversationRepositoryProvider);
  return DeleteConversationUseCase(repository);
});

// ===========================================================================
// MarkAsRead 标记已读
// ===========================================================================

/// MarkConversationAsReadUseCase Provider
///
/// 标记单个会话已读（重置未读数）
final markConversationAsReadUseCaseProvider = Provider<MarkConversationAsReadUseCase>((ref) {
  final repository = ref.watch(conversationRepositoryProvider);
  return MarkConversationAsReadUseCase(repository);
});

/// MarkAllConversationsAsReadUseCase Provider
///
/// 标记所有会话已读
final markAllConversationsAsReadUseCaseProvider = Provider<MarkAllConversationsAsReadUseCase>((ref) {
  final repository = ref.watch(conversationRepositoryProvider);
  return MarkAllConversationsAsReadUseCase(repository);
});

// ===========================================================================
// HandleNewMessage 处理新消息
// ===========================================================================

/// HandleNewMessageInConversationUseCase Provider
///
/// 处理新消息：更新会话最后消息、未读数、排序
final handleNewMessageUseCaseProvider = Provider<HandleNewMessageInConversationUseCase>((ref) {
  final repository = ref.watch(conversationRepositoryProvider);
  return HandleNewMessageInConversationUseCase(repository);
});

/// HandleBatchMessagesUseCase Provider
///
/// 批量处理消息（历史消息同步场景）
final handleBatchMessagesUseCaseProvider = Provider<HandleBatchMessagesUseCase>((ref) {
  final repository = ref.watch(conversationRepositoryProvider);
  return HandleBatchMessagesUseCase(repository);
});

// ===========================================================================
// RefreshLastMessage 刷新最后消息
// ===========================================================================

/// RefreshConversationLastMessageUseCase Provider
///
/// 刷新会话最后消息（删除消息后使用）
final refreshConversationLastMessageUseCaseProvider =
    Provider<RefreshConversationLastMessageUseCase>((ref) {
  final conversationRepository = ref.watch(conversationRepositoryProvider);
  final messageRepository = ref.watch(messageRepositoryProvider);
  return RefreshConversationLastMessageUseCase(
    conversationRepository: conversationRepository,
    messageRepository: messageRepository,
  );
});

// ===========================================================================
// ConversationSyncHandler 会话同步处理器
// ===========================================================================

/// ConversationSyncHandler Provider
///
/// 统一处理消息操作后的会话同步。
/// 所有消息操作（发送、编辑、撤回、删除、转发）完成后，
/// 都应调用此处理器来同步会话的 lastMessage。
///
/// 使用示例：
/// ```dart
/// final syncHandler = ref.read(conversationSyncHandlerProvider);
/// await syncHandler.syncAfterOperation(
///   RetractOperation(messageId: id, conversationBareJid: jid),
/// );
/// ```
final conversationSyncHandlerProvider = Provider<ConversationSyncHandler>((ref) {
  final conversationRepository = ref.watch(conversationRepositoryProvider);
  final messageRepository = ref.watch(messageRepositoryProvider);
  return ConversationSyncHandler(
    conversationRepository: conversationRepository,
    messageRepository: messageRepository,
  );
});
