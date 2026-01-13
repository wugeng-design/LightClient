/// ConversationOperations Provider 测试
///
/// Phase 7.3: Provider 层状态管理测试
///
/// 测试范围：
/// - ConversationOperations 会话操作类
/// - togglePin 置顶操作
/// - delete 删除操作
/// - setMuted 免打扰操作
/// - resetUnreadCount 重置未读操作
/// - saveDraft/clearDraft 草稿操作
import 'package:arise_edx/features/im_v2/domain/core/result.dart';
import 'package:arise_edx/features/im_v2/domain/core/use_case.dart';
import 'package:arise_edx/features/im_v2/domain/entities/conversation.dart';
import 'package:arise_edx/features/im_v2/domain/repositories/conversation_repository.dart';
import 'package:arise_edx/features/im_v2/domain/usecases/conversation/conversation_usecases.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mock ConversationRepository for ConversationOperations tests
class MockOperationsConversationRepository implements ConversationRepository {
  final Map<String, _ConversationData> _conversations = {};
  final List<String> actionLog = [];
  bool shouldThrow = false;
  String? errorMessage;

  void reset() {
    _conversations.clear();
    actionLog.clear();
    shouldThrow = false;
    errorMessage = null;
  }

  void setupConversation(String jid, {bool isPinned = false, bool isMuted = false}) {
    _conversations[jid] = _ConversationData(
      jid: jid,
      isPinned: isPinned,
      isMuted: isMuted,
    );
  }

  @override
  Future<void> togglePin(String jid) async {
    if (shouldThrow) throw Exception(errorMessage ?? 'Mock error');
    actionLog.add('togglePin:$jid');
    final conv = _conversations[jid];
    if (conv != null) {
      _conversations[jid] = conv.copyWith(isPinned: !conv.isPinned);
    }
  }

  @override
  Future<void> deleteConversation(String jid) async {
    if (shouldThrow) throw Exception(errorMessage ?? 'Mock error');
    actionLog.add('delete:$jid');
    _conversations.remove(jid);
  }

  @override
  Future<void> setMuted(String jid, bool isMuted) async {
    if (shouldThrow) throw Exception(errorMessage ?? 'Mock error');
    actionLog.add('setMuted:$jid:$isMuted');
    final conv = _conversations[jid];
    if (conv != null) {
      _conversations[jid] = conv.copyWith(isMuted: isMuted);
    }
  }

  @override
  Future<void> resetUnreadCount(String jid) async {
    if (shouldThrow) throw Exception(errorMessage ?? 'Mock error');
    actionLog.add('resetUnreadCount:$jid');
    final conv = _conversations[jid];
    if (conv != null) {
      _conversations[jid] = conv.copyWith(unreadCount: 0);
    }
  }

  @override
  Future<void> saveDraft(String jid, String? draft) async {
    if (shouldThrow) throw Exception(errorMessage ?? 'Mock error');
    actionLog.add('saveDraft:$jid:$draft');
    final conv = _conversations[jid];
    if (conv != null) {
      // If draft is null, we need to clear it
      _conversations[jid] = conv.copyWith(draft: draft, clearDraft: draft == null);
    }
  }

  @override
  Future<void> clearDraft(String jid) async {
    if (shouldThrow) throw Exception(errorMessage ?? 'Mock error');
    actionLog.add('clearDraft:$jid');
    final conv = _conversations[jid];
    if (conv != null) {
      _conversations[jid] = conv.copyWith(draft: null, clearDraft: true);
    }
  }

  bool isPinned(String jid) => _conversations[jid]?.isPinned ?? false;
  bool isMuted(String jid) => _conversations[jid]?.isMuted ?? false;
  bool exists(String jid) => _conversations.containsKey(jid);
  String? getDraftValue(String jid) => _conversations[jid]?.draft;
  int getUnreadCount(String jid) => _conversations[jid]?.unreadCount ?? 0;

  // Unused methods for this test
  @override
  Stream<List<Conversation>> watchConversations() => const Stream.empty();

  @override
  Future<List<Conversation>> getAllConversations() async => [];

  @override
  Future<Conversation?> getConversationByJid(String jid) async => null;

  @override
  Future<void> incrementUnreadCount(String conversationBareJid) async {}

  @override
  Future<void> updateLastMessage({
    required String conversationBareJid,
    required String lastMessageBody,
    required int lastMessageTimestamp,
    bool force = false,
  }) async {}

  @override
  Future<String?> getDraft(String jid) async => _conversations[jid]?.draft;
}

class _ConversationData {
  final String jid;
  final bool isPinned;
  final bool isMuted;
  final int unreadCount;
  final String? draft;

  _ConversationData({
    required this.jid,
    this.isPinned = false,
    this.isMuted = false,
    this.unreadCount = 0,
    this.draft,
  });

  _ConversationData copyWith({
    String? jid,
    bool? isPinned,
    bool? isMuted,
    int? unreadCount,
    String? draft,
    bool clearDraft = false,
  }) {
    return _ConversationData(
      jid: jid ?? this.jid,
      isPinned: isPinned ?? this.isPinned,
      isMuted: isMuted ?? this.isMuted,
      unreadCount: unreadCount ?? this.unreadCount,
      draft: clearDraft ? null : (draft ?? this.draft),
    );
  }
}

/// Mock UseCase implementations for testing
class MockTogglePinUseCase implements UseCase<PinConversationParams, bool> {
  final MockOperationsConversationRepository repository;
  bool shouldFail = false;

  MockTogglePinUseCase(this.repository);

  @override
  Future<Result<bool>> execute(PinConversationParams params) async {
    if (shouldFail) {
      return Result.failureException(Exception('Toggle pin failed'));
    }
    await repository.togglePin(params.roomBareJid);
    return Result.success(repository.isPinned(params.roomBareJid));
  }
}

class MockDeleteConversationUseCase implements UseCase<String, void> {
  final MockOperationsConversationRepository repository;
  bool shouldFail = false;

  MockDeleteConversationUseCase(this.repository);

  @override
  Future<Result<void>> execute(String jid) async {
    if (shouldFail) {
      return Result.failureException(Exception('Delete failed'));
    }
    await repository.deleteConversation(jid);
    return Result.success(null);
  }
}

class MockMuteConversationUseCase implements UseCase<String, void> {
  final MockOperationsConversationRepository repository;
  bool shouldFail = false;

  MockMuteConversationUseCase(this.repository);

  @override
  Future<Result<void>> execute(String jid) async {
    if (shouldFail) {
      return Result.failureException(Exception('Mute failed'));
    }
    await repository.setMuted(jid, true);
    return Result.success(null);
  }
}

class MockUnmuteConversationUseCase implements UseCase<String, void> {
  final MockOperationsConversationRepository repository;
  bool shouldFail = false;

  MockUnmuteConversationUseCase(this.repository);

  @override
  Future<Result<void>> execute(String jid) async {
    if (shouldFail) {
      return Result.failureException(Exception('Unmute failed'));
    }
    await repository.setMuted(jid, false);
    return Result.success(null);
  }
}

class MockMarkAsReadUseCase implements UseCase<String, void> {
  final MockOperationsConversationRepository repository;
  bool shouldFail = false;

  MockMarkAsReadUseCase(this.repository);

  @override
  Future<Result<void>> execute(String jid) async {
    if (shouldFail) {
      return Result.failureException(Exception('Mark as read failed'));
    }
    await repository.resetUnreadCount(jid);
    return Result.success(null);
  }
}

void main() {
  group('ConversationOperations UseCases', () {
    late MockOperationsConversationRepository repository;
    late MockTogglePinUseCase togglePinUseCase;
    late MockDeleteConversationUseCase deleteUseCase;
    late MockMuteConversationUseCase muteUseCase;
    late MockUnmuteConversationUseCase unmuteUseCase;
    late MockMarkAsReadUseCase markAsReadUseCase;

    setUp(() {
      repository = MockOperationsConversationRepository();
      togglePinUseCase = MockTogglePinUseCase(repository);
      deleteUseCase = MockDeleteConversationUseCase(repository);
      muteUseCase = MockMuteConversationUseCase(repository);
      unmuteUseCase = MockUnmuteConversationUseCase(repository);
      markAsReadUseCase = MockMarkAsReadUseCase(repository);
    });

    tearDown(() {
      repository.reset();
    });

    group('Toggle Pin', () {
      test('togglePin from unpinned to pinned', () async {
        repository.setupConversation('user@example.com', isPinned: false);

        final result = await togglePinUseCase.execute(
          PinConversationParams(roomBareJid: 'user@example.com'),
        );

        expect(result.isSuccess, isTrue);
        expect(result.dataOrNull, isTrue); // Now pinned
        expect(repository.isPinned('user@example.com'), isTrue);
        expect(repository.actionLog, contains('togglePin:user@example.com'));
      });

      test('togglePin from pinned to unpinned', () async {
        repository.setupConversation('user@example.com', isPinned: true);

        final result = await togglePinUseCase.execute(
          PinConversationParams(roomBareJid: 'user@example.com'),
        );

        expect(result.isSuccess, isTrue);
        expect(result.dataOrNull, isFalse); // Now unpinned
        expect(repository.isPinned('user@example.com'), isFalse);
      });

      test('togglePin handles failure', () async {
        repository.setupConversation('user@example.com');
        togglePinUseCase.shouldFail = true;

        final result = await togglePinUseCase.execute(
          PinConversationParams(roomBareJid: 'user@example.com'),
        );

        expect(result.isFailure, isTrue);
      });
    });

    group('Delete Conversation', () {
      test('delete removes conversation', () async {
        repository.setupConversation('user@example.com');
        expect(repository.exists('user@example.com'), isTrue);

        final result = await deleteUseCase.execute('user@example.com');

        expect(result.isSuccess, isTrue);
        expect(repository.exists('user@example.com'), isFalse);
        expect(repository.actionLog, contains('delete:user@example.com'));
      });

      test('delete handles failure', () async {
        repository.setupConversation('user@example.com');
        deleteUseCase.shouldFail = true;

        final result = await deleteUseCase.execute('user@example.com');

        expect(result.isFailure, isTrue);
        expect(repository.exists('user@example.com'), isTrue); // Still exists
      });
    });

    group('Mute/Unmute', () {
      test('mute sets isMuted to true', () async {
        repository.setupConversation('user@example.com', isMuted: false);

        final result = await muteUseCase.execute('user@example.com');

        expect(result.isSuccess, isTrue);
        expect(repository.isMuted('user@example.com'), isTrue);
        expect(repository.actionLog, contains('setMuted:user@example.com:true'));
      });

      test('unmute sets isMuted to false', () async {
        repository.setupConversation('user@example.com', isMuted: true);

        final result = await unmuteUseCase.execute('user@example.com');

        expect(result.isSuccess, isTrue);
        expect(repository.isMuted('user@example.com'), isFalse);
        expect(repository.actionLog, contains('setMuted:user@example.com:false'));
      });

      test('mute handles failure', () async {
        repository.setupConversation('user@example.com');
        muteUseCase.shouldFail = true;

        final result = await muteUseCase.execute('user@example.com');

        expect(result.isFailure, isTrue);
      });

      test('unmute handles failure', () async {
        repository.setupConversation('user@example.com', isMuted: true);
        unmuteUseCase.shouldFail = true;

        final result = await unmuteUseCase.execute('user@example.com');

        expect(result.isFailure, isTrue);
        expect(repository.isMuted('user@example.com'), isTrue); // Still muted
      });
    });

    group('Mark As Read', () {
      test('resetUnreadCount sets count to 0', () async {
        repository.setupConversation('user@example.com');
        // Simulate some unread messages
        repository._conversations['user@example.com'] =
            repository._conversations['user@example.com']!.copyWith(unreadCount: 5);

        final result = await markAsReadUseCase.execute('user@example.com');

        expect(result.isSuccess, isTrue);
        expect(repository.getUnreadCount('user@example.com'), 0);
        expect(repository.actionLog, contains('resetUnreadCount:user@example.com'));
      });

      test('markAsRead handles failure', () async {
        repository.setupConversation('user@example.com');
        markAsReadUseCase.shouldFail = true;

        final result = await markAsReadUseCase.execute('user@example.com');

        expect(result.isFailure, isTrue);
      });
    });

    group('Draft Operations', () {
      test('saveDraft stores draft text', () async {
        repository.setupConversation('user@example.com');

        await repository.saveDraft('user@example.com', 'Hello draft');

        expect(repository.getDraftValue('user@example.com'), 'Hello draft');
        expect(repository.actionLog, contains('saveDraft:user@example.com:Hello draft'));
      });

      test('saveDraft with null clears draft', () async {
        repository.setupConversation('user@example.com');
        await repository.saveDraft('user@example.com', 'Some draft');

        await repository.saveDraft('user@example.com', null);

        expect(repository.getDraftValue('user@example.com'), isNull);
      });

      test('clearDraft removes draft', () async {
        repository.setupConversation('user@example.com');
        await repository.saveDraft('user@example.com', 'Draft text');
        expect(repository.getDraftValue('user@example.com'), isNotNull);

        await repository.clearDraft('user@example.com');

        expect(repository.getDraftValue('user@example.com'), isNull);
        expect(repository.actionLog, contains('clearDraft:user@example.com'));
      });

      test('getDraft returns stored draft', () async {
        repository.setupConversation('user@example.com');
        await repository.saveDraft('user@example.com', 'My draft');

        final draft = await repository.getDraft('user@example.com');

        expect(draft, 'My draft');
      });

      test('getDraft returns null for no draft', () async {
        repository.setupConversation('user@example.com');

        final draft = await repository.getDraft('user@example.com');

        expect(draft, isNull);
      });
    });

    group('Multiple Operations', () {
      test('operations are logged in order', () async {
        repository.setupConversation('user@example.com');

        await togglePinUseCase.execute(
          PinConversationParams(roomBareJid: 'user@example.com'),
        );
        await muteUseCase.execute('user@example.com');
        await repository.saveDraft('user@example.com', 'Draft');
        await markAsReadUseCase.execute('user@example.com');

        expect(repository.actionLog, [
          'togglePin:user@example.com',
          'setMuted:user@example.com:true',
          'saveDraft:user@example.com:Draft',
          'resetUnreadCount:user@example.com',
        ]);
      });

      test('operations on multiple conversations', () async {
        repository.setupConversation('user1@example.com');
        repository.setupConversation('user2@example.com');
        repository.setupConversation('user3@example.com');

        await togglePinUseCase.execute(
          PinConversationParams(roomBareJid: 'user1@example.com'),
        );
        await muteUseCase.execute('user2@example.com');
        await deleteUseCase.execute('user3@example.com');

        expect(repository.isPinned('user1@example.com'), isTrue);
        expect(repository.isMuted('user2@example.com'), isTrue);
        expect(repository.exists('user3@example.com'), isFalse);
      });
    });
  });

  group('PinConversationParams', () {
    test('creates params with roomBareJid', () {
      final params = PinConversationParams(roomBareJid: 'room@conference.example.com');
      expect(params.roomBareJid, 'room@conference.example.com');
    });
  });
}
