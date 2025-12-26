import '../../core/result.dart';
import '../../core/use_case.dart';
import '../../repositories/conversation_repository.dart';

/// 删除会话 UseCase
///
/// 从会话列表中删除指定会话。
///
/// **注意**: 此操作仅删除会话元数据（从会话列表移除），
/// 不会删除关联的消息记录。如需同时删除消息，
/// 请结合使用 MessageRepository。
///
/// **输入**: `String` 会话 JID（bare JID 格式）
/// **输出**: `Result<void>` 成功或失败
///
/// **使用示例**:
/// ```dart
/// final useCase = DeleteConversationUseCase(repository);
/// final result = await useCase.execute('room@conference.example.com');
/// result.fold(
///   onSuccess: (_) => print('会话已删除'),
///   onFailure: (f) => print('删除失败: ${f.message}'),
/// );
/// ```
class DeleteConversationUseCase extends UseCase<String, void> {
  DeleteConversationUseCase(this._repository);

  final ConversationRepository _repository;

  @override
  Future<Result<void>> execute(String conversationBareJid) async {
    if (conversationBareJid.isEmpty) {
      return Result.failureMessage('conversationBareJid cannot be empty');
    }

    return runCatching(() async {
      // 检查会话是否存在（可选，取决于业务需求）
      // 这里选择不检查，删除不存在的会话视为成功（幂等性）
      await _repository.deleteConversation(conversationBareJid);
    });
  }
}

/// 删除会话参数（带确认）
///
/// 用于需要额外确认的删除场景
class DeleteConversationParams extends ValidatableParams {
  DeleteConversationParams({
    required this.conversationBareJid,
    this.alsoDeleteMessages = false,
  });

  /// 会话 JID（bare JID 格式）
  final String conversationBareJid;

  /// 是否同时删除消息
  ///
  /// 注意：此参数目前仅作为标记，实际删除消息需要
  /// 额外调用 MessageRepository
  final bool alsoDeleteMessages;

  @override
  Result<void> validate() {
    if (conversationBareJid.isEmpty) {
      return Result.failureMessage('conversationBareJid cannot be empty');
    }
    return Result.success(null);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DeleteConversationParams &&
          runtimeType == other.runtimeType &&
          conversationBareJid == other.conversationBareJid &&
          alsoDeleteMessages == other.alsoDeleteMessages;

  @override
  int get hashCode => conversationBareJid.hashCode ^ alsoDeleteMessages.hashCode;

  @override
  String toString() => 'DeleteConversationParams('
      'conversationBareJid: $conversationBareJid, '
      'alsoDeleteMessages: $alsoDeleteMessages)';
}
