/// 会话管理 UseCase Providers
///
/// Phase 4.4: Provider 瘦身 - 将业务逻辑下沉到 UseCase 层
/// P6 优化: 移除未使用的便捷 UseCase
///
/// 架构位置：
/// ```
/// UI → ref.read(usecaseProvider) → UseCase → Repository → Database
/// ```
///
/// 提供的 UseCase:
/// - TogglePin: 会话置顶切换
/// - Mute/Unmute: 免打扰开关
/// - Delete: 删除会话
/// - MarkAsRead: 标记已读
/// - HandleNewMessage: 处理新消息
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/services/conversation_sync_handler.dart';
import '../../../domain/usecases/conversation/conversation_usecases.dart';
import 'conversation_provider.dart' show conversationRepositoryProvider;
import '../infrastructure/repository_providers.dart' show messageRepositoryProvider;

// ===========================================================================
// Pin 会话置顶
// ===========================================================================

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

// ===========================================================================
// ConversationListSelfHealingTrigger 会话列表自愈触发器
// ===========================================================================

/// 会话列表自愈触发器 Provider
///
/// 🔧 修复：检测并修复 lastMessage 为空的会话
///
/// 场景：
/// - Bookmarks 同步创建会话时 lastMessage 为空
/// - MAM 同步消息后 lastMessage 元数据未正确更新
/// - 用户在会话列表看到"暂无消息"
///
/// 使用：
/// ```dart
/// // 在 ConversationListPage 中触发自愈
/// ref.watch(conversationListSelfHealingTriggerProvider);
/// ```
///
/// 注意：
/// - 使用 autoDispose 确保每次进入列表页都会检查
/// - 使用 keepAlive 确保检查完成前不会被销毁
final conversationListSelfHealingTriggerProvider = FutureProvider.autoDispose<int>((ref) async {
  // 保持 Provider 存活直到操作完成
  final link = ref.keepAlive();

  try {
    final conversationRepository = ref.read(conversationRepositoryProvider);
    final refreshUseCase = ref.read(refreshConversationLastMessageUseCaseProvider);

    // 获取所有会话
    final conversations = await conversationRepository.getAllConversations();

    int repairedCount = 0;

    for (final conv in conversations) {
      // 检查是否需要修复：lastMessage 为空或时间戳为 0（epoch）
      // Conversation 实体使用 DateTime，epoch 表示未设置
      final needsRepair = (conv.lastMessage?.isEmpty ?? true) ||
          (conv.lastMessageTime.millisecondsSinceEpoch == 0);

      if (!needsRepair) {
        continue;
      }

      // 触发修复（UseCase 内部使用 force=true 跳过时间戳比较）
      final result = await refreshUseCase.execute(
        RefreshLastMessageParams(
          conversationBareJid: conv.id, // Conversation.id 就是 bareJid
        ),
      );

      if (result.isSuccess) {
        repairedCount++;
      }
    }

    return repairedCount;
  } finally {
    // 操作完成后释放 keepAlive
    link.close();
  }
});
