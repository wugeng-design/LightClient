import '../../core/result.dart';
import '../../core/use_case.dart';
import '../../repositories/conversation_repository.dart';

/// 置顶会话参数
class PinConversationParams extends ValidatableParams {
  PinConversationParams({required this.roomBareJid});

  /// 会话 JID（bare JID 格式）
  final String roomBareJid;

  @override
  Result<void> validate() {
    if (roomBareJid.isEmpty) {
      return Result.failureMessage('roomBareJid cannot be empty');
    }
    return Result.success(null);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PinConversationParams &&
          runtimeType == other.runtimeType &&
          roomBareJid == other.roomBareJid;

  @override
  int get hashCode => roomBareJid.hashCode;

  @override
  String toString() => 'PinConversationParams(roomBareJid: $roomBareJid)';
}

/// 置顶会话 UseCase
///
/// 将指定会话置顶。如果会话已置顶，则为 no-op（幂等操作）。
///
/// **输入**: [PinConversationParams] 包含会话 JID
/// **输出**: `Result<void>` 成功或失败
///
/// **使用示例**:
/// ```dart
/// final useCase = PinConversationUseCase(repository);
/// final result = await useCase.execute(
///   PinConversationParams(roomBareJid: 'room@conference.example.com'),
/// );
/// result.fold(
///   onSuccess: (_) => print('已置顶'),
///   onFailure: (f) => print('置顶失败: ${f.message}'),
/// );
/// ```
class PinConversationUseCase
    extends ValidatedUseCase<PinConversationParams, void> {
  PinConversationUseCase(this._repository);

  final ConversationRepository _repository;

  @override
  Future<Result<void>> executeValidated(PinConversationParams params) async {
    return runCatching(() async {
      // 检查当前状态，实现幂等性
      final conversation =
          await _repository.getConversationByJid(params.roomBareJid);

      if (conversation == null) {
        throw StateError('Conversation not found: ${params.roomBareJid}');
      }

      // 如果已置顶，无需操作
      if (conversation.isPinned) {
        return;
      }

      // 切换置顶状态（当前未置顶 → 置顶）
      await _repository.togglePin(params.roomBareJid);
    });
  }
}

/// 取消置顶会话 UseCase
///
/// 取消指定会话的置顶状态。如果会话未置顶，则为 no-op（幂等操作）。
///
/// **输入**: [PinConversationParams] 包含会话 JID
/// **输出**: `Result<void>` 成功或失败
class UnpinConversationUseCase
    extends ValidatedUseCase<PinConversationParams, void> {
  UnpinConversationUseCase(this._repository);

  final ConversationRepository _repository;

  @override
  Future<Result<void>> executeValidated(PinConversationParams params) async {
    return runCatching(() async {
      // 检查当前状态，实现幂等性
      final conversation =
          await _repository.getConversationByJid(params.roomBareJid);

      if (conversation == null) {
        throw StateError('Conversation not found: ${params.roomBareJid}');
      }

      // 如果未置顶，无需操作
      if (!conversation.isPinned) {
        return;
      }

      // 切换置顶状态（当前置顶 → 未置顶）
      await _repository.togglePin(params.roomBareJid);
    });
  }
}

/// 切换置顶状态 UseCase
///
/// 切换指定会话的置顶状态（置顶 ↔ 未置顶）。
///
/// **输入**: [PinConversationParams] 包含会话 JID
/// **输出**: `Result<bool>` 新的置顶状态
class TogglePinConversationUseCase
    extends ValidatedUseCase<PinConversationParams, bool> {
  TogglePinConversationUseCase(this._repository);

  final ConversationRepository _repository;

  @override
  Future<Result<bool>> executeValidated(PinConversationParams params) async {
    return runCatching(() async {
      final conversation =
          await _repository.getConversationByJid(params.roomBareJid);

      if (conversation == null) {
        throw StateError('Conversation not found: ${params.roomBareJid}');
      }

      await _repository.togglePin(params.roomBareJid);

      // 返回新状态（取反）
      return !conversation.isPinned;
    });
  }
}
