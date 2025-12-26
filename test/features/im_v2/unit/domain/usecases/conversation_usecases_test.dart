import 'package:arise_edx/features/im_v2/domain/core/result.dart';
import 'package:arise_edx/features/im_v2/domain/entities/conversation.dart';
import 'package:arise_edx/features/im_v2/domain/repositories/conversation_repository.dart';
import 'package:arise_edx/features/im_v2/domain/usecases/conversation/pin_conversation_use_case.dart';
import 'package:arise_edx/features/im_v2/domain/usecases/conversation/toggle_mute_conversation_use_case.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mock ConversationRepository for testing
class MockConversationRepository implements ConversationRepository {
  MockConversationRepository();

  final Map<String, Conversation> _conversations = {};
  bool shouldThrow = false;
  String? throwError;

  void addConversation(Conversation conversation) {
    _conversations[conversation.id] = conversation;
  }

  void reset() {
    _conversations.clear();
    shouldThrow = false;
    throwError = null;
  }

  @override
  Future<Conversation?> getConversationByJid(String conversationBareJid) async {
    if (shouldThrow) {
      throw Exception(throwError ?? 'Mock error');
    }
    return _conversations[conversationBareJid];
  }

  @override
  Future<void> togglePin(String conversationBareJid) async {
    if (shouldThrow) {
      throw Exception(throwError ?? 'Mock error');
    }
    final conv = _conversations[conversationBareJid];
    if (conv != null) {
      _conversations[conversationBareJid] = conv.copyWith(
        isPinned: !conv.isPinned,
      );
    }
  }

  @override
  Future<void> setMuted(String conversationBareJid, bool isMuted) async {
    if (shouldThrow) {
      throw Exception(throwError ?? 'Mock error');
    }
    final conv = _conversations[conversationBareJid];
    if (conv != null) {
      _conversations[conversationBareJid] = conv.copyWith(isMuted: isMuted);
    }
  }

  // Not used in current tests
  @override
  Stream<List<Conversation>> watchConversations() => const Stream.empty();

  @override
  Future<List<Conversation>> getAllConversations() async =>
      _conversations.values.toList();

  @override
  Future<void> deleteConversation(String conversationBareJid) async {}

  @override
  Future<void> updateLastMessage({
    required String conversationBareJid,
    required String lastMessageBody,
    required int lastMessageTimestamp,
  }) async {}

  @override
  Future<void> incrementUnreadCount(String conversationBareJid) async {}

  @override
  Future<void> resetUnreadCount(String conversationBareJid) async {}

  @override
  Future<void> saveDraft(String conversationBareJid, String draft) async {}

  @override
  Future<String?> getDraft(String conversationBareJid) async => null;

  @override
  Future<void> clearDraft(String conversationBareJid) async {}
}

void main() {
  late MockConversationRepository repository;

  Conversation createTestConversation({
    String id = 'room@conference.example.com',
    bool isPinned = false,
    bool isMuted = false,
  }) {
    return Conversation(
      id: id,
      name: 'Test Conversation',
      lastMessageTime: DateTime.now(),
      isPinned: isPinned,
      isMuted: isMuted,
    );
  }

  setUp(() {
    repository = MockConversationRepository();
  });

  tearDown(() {
    repository.reset();
  });

  group('PinConversationParams', () {
    test('validates empty roomBareJid', () {
      final params = PinConversationParams(roomBareJid: '');
      final result = params.validate();

      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.message, contains('cannot be empty'));
    });

    test('validates valid roomBareJid', () {
      final params =
          PinConversationParams(roomBareJid: 'room@conference.example.com');
      final result = params.validate();

      expect(result.isSuccess, isTrue);
    });

    test('equality works', () {
      final params1 = PinConversationParams(roomBareJid: 'room@example.com');
      final params2 = PinConversationParams(roomBareJid: 'room@example.com');
      final params3 = PinConversationParams(roomBareJid: 'other@example.com');

      expect(params1, equals(params2));
      expect(params1, isNot(equals(params3)));
    });
  });

  group('PinConversationUseCase', () {
    late PinConversationUseCase useCase;

    setUp(() {
      useCase = PinConversationUseCase(repository);
    });

    test('pins unpinned conversation', () async {
      repository.addConversation(createTestConversation(isPinned: false));

      final result = await useCase.execute(
        PinConversationParams(roomBareJid: 'room@conference.example.com'),
      );

      expect(result.isSuccess, isTrue);
      final updated = await repository
          .getConversationByJid('room@conference.example.com');
      expect(updated?.isPinned, isTrue);
    });

    test('is idempotent - pinning already pinned conversation succeeds', () async {
      repository.addConversation(createTestConversation(isPinned: true));

      final result = await useCase.execute(
        PinConversationParams(roomBareJid: 'room@conference.example.com'),
      );

      expect(result.isSuccess, isTrue);
      final updated = await repository
          .getConversationByJid('room@conference.example.com');
      expect(updated?.isPinned, isTrue); // Still pinned
    });

    test('fails for non-existent conversation', () async {
      final result = await useCase.execute(
        PinConversationParams(roomBareJid: 'nonexistent@example.com'),
      );

      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.message, contains('not found'));
    });

    test('fails with empty roomBareJid', () async {
      final result = await useCase.execute(
        PinConversationParams(roomBareJid: ''),
      );

      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.message, contains('cannot be empty'));
    });

    test('returns failure on repository error', () async {
      repository.addConversation(createTestConversation(isPinned: false));
      repository.shouldThrow = true;
      repository.throwError = 'Database error';

      final result = await useCase.execute(
        PinConversationParams(roomBareJid: 'room@conference.example.com'),
      );

      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.message, contains('Database error'));
    });
  });

  group('UnpinConversationUseCase', () {
    late UnpinConversationUseCase useCase;

    setUp(() {
      useCase = UnpinConversationUseCase(repository);
    });

    test('unpins pinned conversation', () async {
      repository.addConversation(createTestConversation(isPinned: true));

      final result = await useCase.execute(
        PinConversationParams(roomBareJid: 'room@conference.example.com'),
      );

      expect(result.isSuccess, isTrue);
      final updated = await repository
          .getConversationByJid('room@conference.example.com');
      expect(updated?.isPinned, isFalse);
    });

    test('is idempotent - unpinning already unpinned conversation succeeds', () async {
      repository.addConversation(createTestConversation(isPinned: false));

      final result = await useCase.execute(
        PinConversationParams(roomBareJid: 'room@conference.example.com'),
      );

      expect(result.isSuccess, isTrue);
      final updated = await repository
          .getConversationByJid('room@conference.example.com');
      expect(updated?.isPinned, isFalse); // Still unpinned
    });

    test('fails for non-existent conversation', () async {
      final result = await useCase.execute(
        PinConversationParams(roomBareJid: 'nonexistent@example.com'),
      );

      expect(result.isFailure, isTrue);
    });
  });

  group('TogglePinConversationUseCase', () {
    late TogglePinConversationUseCase useCase;

    setUp(() {
      useCase = TogglePinConversationUseCase(repository);
    });

    test('toggles unpinned to pinned and returns new state', () async {
      repository.addConversation(createTestConversation(isPinned: false));

      final result = await useCase.execute(
        PinConversationParams(roomBareJid: 'room@conference.example.com'),
      );

      expect(result.isSuccess, isTrue);
      expect(result.dataOrNull, isTrue); // New state is pinned
    });

    test('toggles pinned to unpinned and returns new state', () async {
      repository.addConversation(createTestConversation(isPinned: true));

      final result = await useCase.execute(
        PinConversationParams(roomBareJid: 'room@conference.example.com'),
      );

      expect(result.isSuccess, isTrue);
      expect(result.dataOrNull, isFalse); // New state is unpinned
    });
  });

  group('ToggleMuteParams', () {
    test('validates empty roomBareJid', () {
      final params = ToggleMuteParams(roomBareJid: '', muted: true);
      final result = params.validate();

      expect(result.isFailure, isTrue);
    });

    test('validates valid params', () {
      final params =
          ToggleMuteParams(roomBareJid: 'room@example.com', muted: true);
      final result = params.validate();

      expect(result.isSuccess, isTrue);
    });

    test('equality works', () {
      final params1 =
          ToggleMuteParams(roomBareJid: 'room@example.com', muted: true);
      final params2 =
          ToggleMuteParams(roomBareJid: 'room@example.com', muted: true);
      final params3 =
          ToggleMuteParams(roomBareJid: 'room@example.com', muted: false);

      expect(params1, equals(params2));
      expect(params1, isNot(equals(params3)));
    });
  });

  group('ToggleMuteConversationUseCase', () {
    late ToggleMuteConversationUseCase useCase;

    setUp(() {
      useCase = ToggleMuteConversationUseCase(repository);
    });

    test('mutes unmuted conversation', () async {
      repository.addConversation(createTestConversation(isMuted: false));

      final result = await useCase.execute(
        ToggleMuteParams(
          roomBareJid: 'room@conference.example.com',
          muted: true,
        ),
      );

      expect(result.isSuccess, isTrue);
      final updated = await repository
          .getConversationByJid('room@conference.example.com');
      expect(updated?.isMuted, isTrue);
    });

    test('unmutes muted conversation', () async {
      repository.addConversation(createTestConversation(isMuted: true));

      final result = await useCase.execute(
        ToggleMuteParams(
          roomBareJid: 'room@conference.example.com',
          muted: false,
        ),
      );

      expect(result.isSuccess, isTrue);
      final updated = await repository
          .getConversationByJid('room@conference.example.com');
      expect(updated?.isMuted, isFalse);
    });

    test('is idempotent - muting already muted conversation succeeds', () async {
      repository.addConversation(createTestConversation(isMuted: true));

      final result = await useCase.execute(
        ToggleMuteParams(
          roomBareJid: 'room@conference.example.com',
          muted: true,
        ),
      );

      expect(result.isSuccess, isTrue);
    });

    test('fails for non-existent conversation', () async {
      final result = await useCase.execute(
        ToggleMuteParams(
          roomBareJid: 'nonexistent@example.com',
          muted: true,
        ),
      );

      expect(result.isFailure, isTrue);
    });
  });

  group('MuteConversationUseCase', () {
    late MuteConversationUseCase useCase;

    setUp(() {
      useCase = MuteConversationUseCase(repository);
    });

    test('mutes conversation', () async {
      repository.addConversation(createTestConversation(isMuted: false));

      final result =
          await useCase.execute('room@conference.example.com');

      expect(result.isSuccess, isTrue);
      final updated = await repository
          .getConversationByJid('room@conference.example.com');
      expect(updated?.isMuted, isTrue);
    });

    test('fails with empty jid', () async {
      final result = await useCase.execute('');

      expect(result.isFailure, isTrue);
    });
  });

  group('UnmuteConversationUseCase', () {
    late UnmuteConversationUseCase useCase;

    setUp(() {
      useCase = UnmuteConversationUseCase(repository);
    });

    test('unmutes conversation', () async {
      repository.addConversation(createTestConversation(isMuted: true));

      final result =
          await useCase.execute('room@conference.example.com');

      expect(result.isSuccess, isTrue);
      final updated = await repository
          .getConversationByJid('room@conference.example.com');
      expect(updated?.isMuted, isFalse);
    });
  });
}
