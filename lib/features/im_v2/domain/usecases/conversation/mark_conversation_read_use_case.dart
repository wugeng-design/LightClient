import '../../core/result.dart';
import '../../core/use_case.dart';
import '../../repositories/conversation_repository.dart';

/// 标记会话已读 UseCase
///
/// 将指定会话的未读数重置为 0。
/// 通常在用户进入会话详情页时调用。
///
/// **输入**: `String` 会话 JID（bare JID 格式）
/// **输出**: `Result<void>` 成功或失败
///
/// **使用示例**:
/// ```dart
/// final useCase = MarkConversationAsReadUseCase(repository);
/// final result = await useCase.execute('room@conference.example.com');
/// result.fold(
///   onSuccess: (_) => print('已标记为已读'),
///   onFailure: (f) => print('标记失败: ${f.message}'),
/// );
/// ```
class MarkConversationAsReadUseCase extends UseCase<String, void> {
  MarkConversationAsReadUseCase(this._repository);

  final ConversationRepository _repository;

  @override
  Future<Result<void>> execute(String conversationBareJid) async {
    if (conversationBareJid.isEmpty) {
      return Result.failureMessage('conversationBareJid cannot be empty');
    }

    return runCatching(() async {
      // 检查会话是否存在
      final conversation = await _repository.getConversationByJid(
        conversationBareJid,
      );

      if (conversation == null) {
        throw StateError('Conversation not found: $conversationBareJid');
      }

      // 如果已经是 0，无需操作（幂等性）
      if (conversation.unreadCount == 0) {
        return;
      }

      // 重置未读数
      await _repository.resetUnreadCount(conversationBareJid);
    });
  }
}

/// 清除所有会话未读数 UseCase
///
/// 将所有会话的未读数重置为 0。
/// 用于"全部已读"功能。
///
/// **输入**: [NoParams]
/// **输出**: `Result<int>` 被清除的会话数量
class MarkAllConversationsAsReadUseCase extends UseCase<NoParams, int> {
  MarkAllConversationsAsReadUseCase(this._repository);

  final ConversationRepository _repository;

  @override
  Future<Result<int>> execute(NoParams params) async {
    return runCatching(() async {
      final conversations = await _repository.getAllConversations();

      int clearedCount = 0;
      for (final conversation in conversations) {
        if (conversation.unreadCount > 0) {
          await _repository.resetUnreadCount(conversation.id);
          clearedCount++;
        }
      }

      return clearedCount;
    });
  }
}
