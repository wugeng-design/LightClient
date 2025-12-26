import '../../core/result.dart';
import '../../core/use_case.dart';
import '../../repositories/conversation_repository.dart';

/// 切换免打扰参数
class ToggleMuteParams extends ValidatableParams {
  ToggleMuteParams({
    required this.roomBareJid,
    required this.muted,
  });

  /// 会话 JID（bare JID 格式）
  final String roomBareJid;

  /// 是否免打扰
  final bool muted;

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
      other is ToggleMuteParams &&
          runtimeType == other.runtimeType &&
          roomBareJid == other.roomBareJid &&
          muted == other.muted;

  @override
  int get hashCode => roomBareJid.hashCode ^ muted.hashCode;

  @override
  String toString() =>
      'ToggleMuteParams(roomBareJid: $roomBareJid, muted: $muted)';
}

/// 设置免打扰 UseCase
///
/// 设置指定会话的免打扰状态。
///
/// **输入**: [ToggleMuteParams] 包含会话 JID 和目标状态
/// **输出**: `Result<void>` 成功或失败
///
/// **使用示例**:
/// ```dart
/// final useCase = ToggleMuteConversationUseCase(repository);
/// final result = await useCase.execute(
///   ToggleMuteParams(roomBareJid: 'room@conference.example.com', muted: true),
/// );
/// result.fold(
///   onSuccess: (_) => print('已设置免打扰'),
///   onFailure: (f) => print('设置失败: ${f.message}'),
/// );
/// ```
class ToggleMuteConversationUseCase
    extends ValidatedUseCase<ToggleMuteParams, void> {
  ToggleMuteConversationUseCase(this._repository);

  final ConversationRepository _repository;

  @override
  Future<Result<void>> executeValidated(ToggleMuteParams params) async {
    return runCatching(() async {
      // 检查会话是否存在
      final conversation =
          await _repository.getConversationByJid(params.roomBareJid);

      if (conversation == null) {
        throw StateError('Conversation not found: ${params.roomBareJid}');
      }

      // 如果状态已经是目标状态，无需操作（幂等性）
      if (conversation.isMuted == params.muted) {
        return;
      }

      // 设置免打扰状态
      await _repository.setMuted(params.roomBareJid, params.muted);
    });
  }
}

/// 开启免打扰 UseCase（便捷版）
///
/// 将指定会话设为免打扰。
class MuteConversationUseCase extends UseCase<String, void> {
  MuteConversationUseCase(this._repository);

  final ConversationRepository _repository;

  @override
  Future<Result<void>> execute(String roomBareJid) async {
    if (roomBareJid.isEmpty) {
      return Result.failureMessage('roomBareJid cannot be empty');
    }

    return runCatching(() async {
      await _repository.setMuted(roomBareJid, true);
    });
  }
}

/// 关闭免打扰 UseCase（便捷版）
///
/// 将指定会话取消免打扰。
class UnmuteConversationUseCase extends UseCase<String, void> {
  UnmuteConversationUseCase(this._repository);

  final ConversationRepository _repository;

  @override
  Future<Result<void>> execute(String roomBareJid) async {
    if (roomBareJid.isEmpty) {
      return Result.failureMessage('roomBareJid cannot be empty');
    }

    return runCatching(() async {
      await _repository.setMuted(roomBareJid, false);
    });
  }
}
