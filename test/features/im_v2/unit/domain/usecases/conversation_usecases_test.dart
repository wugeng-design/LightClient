import 'package:arise_edx/features/im_v2/domain/core/result.dart';
import 'package:arise_edx/features/im_v2/domain/entities/conversation.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_message.dart';
import 'package:arise_edx/features/im_v2/domain/repositories/conversation_repository.dart';
import 'package:arise_edx/features/im_v2/domain/usecases/conversation/pin_conversation_use_case.dart';
import 'package:arise_edx/features/im_v2/domain/usecases/conversation/toggle_mute_conversation_use_case.dart';
import 'package:arise_edx/features/im_v2/domain/usecases/conversation/handle_new_message_use_case.dart';
import 'package:arise_edx/features/im_v2/domain/usecases/conversation/mark_conversation_read_use_case.dart';
import 'package:arise_edx/features/im_v2/domain/usecases/conversation/delete_conversation_use_case.dart';
import 'package:arise_edx/features/im_v2/domain/core/use_case.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mock ConversationRepository for testing
class MockConversationRepository implements ConversationRepository {
  MockConversationRepository();

  final Map<String, Conversation> _conversations = {};
  bool shouldThrow = false;
  String? throwError;

  // Track calls for verification
  final List<UpdateLastMessageCall> updateLastMessageCalls = [];
  final List<String> incrementUnreadCountCalls = [];
  final List<String> resetUnreadCountCalls = [];
  final List<String> deleteConversationCalls = [];

  void addConversation(Conversation conversation) {
    _conversations[conversation.id] = conversation;
  }

  void reset() {
    _conversations.clear();
    shouldThrow = false;
    throwError = null;
    updateLastMessageCalls.clear();
    incrementUnreadCountCalls.clear();
    resetUnreadCountCalls.clear();
    deleteConversationCalls.clear();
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
  Future<void> deleteConversation(String conversationBareJid) async {
    if (shouldThrow) {
      throw Exception(throwError ?? 'Mock error');
    }
    deleteConversationCalls.add(conversationBareJid);
    _conversations.remove(conversationBareJid);
  }

  @override
  Future<void> updateLastMessage({
    required String conversationBareJid,
    required String lastMessageBody,
    required int lastMessageTimestamp,
    bool force = false,
  }) async {
    if (shouldThrow) {
      throw Exception(throwError ?? 'Mock error');
    }
    updateLastMessageCalls.add(UpdateLastMessageCall(
      conversationBareJid: conversationBareJid,
      lastMessageBody: lastMessageBody,
      lastMessageTimestamp: lastMessageTimestamp,
    ));
    // Update conversation in mock store
    final conv = _conversations[conversationBareJid];
    if (conv != null) {
      _conversations[conversationBareJid] = conv.copyWith(
        lastMessage: lastMessageBody,
        lastMessageTime: DateTime.fromMillisecondsSinceEpoch(lastMessageTimestamp),
      );
    }
  }

  @override
  Future<void> incrementUnreadCount(String conversationBareJid) async {
    if (shouldThrow) {
      throw Exception(throwError ?? 'Mock error');
    }
    incrementUnreadCountCalls.add(conversationBareJid);
    // Update conversation in mock store
    final conv = _conversations[conversationBareJid];
    if (conv != null) {
      _conversations[conversationBareJid] = conv.copyWith(
        unreadCount: conv.unreadCount + 1,
      );
    }
  }

  @override
  Future<void> resetUnreadCount(String conversationBareJid) async {
    if (shouldThrow) {
      throw Exception(throwError ?? 'Mock error');
    }
    resetUnreadCountCalls.add(conversationBareJid);
    // Update conversation in mock store
    final conv = _conversations[conversationBareJid];
    if (conv != null) {
      _conversations[conversationBareJid] = conv.copyWith(unreadCount: 0);
    }
  }

  @override
  Future<void> saveDraft(String conversationBareJid, String draft) async {}

  @override
  Future<String?> getDraft(String conversationBareJid) async => null;

  @override
  Future<void> clearDraft(String conversationBareJid) async {}
}

/// Helper class to track updateLastMessage calls
class UpdateLastMessageCall {
  UpdateLastMessageCall({
    required this.conversationBareJid,
    required this.lastMessageBody,
    required this.lastMessageTimestamp,
  });

  final String conversationBareJid;
  final String lastMessageBody;
  final int lastMessageTimestamp;
}

void main() {
  late MockConversationRepository repository;

  Conversation createTestConversation({
    String id = 'room@conference.example.com',
    bool isPinned = false,
    bool isMuted = false,
    int unreadCount = 0,
  }) {
    return Conversation(
      id: id,
      name: 'Test Conversation',
      lastMessageTime: DateTime.now(),
      isPinned: isPinned,
      isMuted: isMuted,
      unreadCount: unreadCount,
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

  // ===========================================================================
  // HandleNewMessageInConversationUseCase Tests
  // ===========================================================================

  group('NewMessageParams', () {
    ImMessage createTestMessage({
      String id = 'msg-001',
      String body = 'Hello World',
      bool isSentByMe = false,
      MessageContentType contentType = MessageContentType.text,
      bool isRetracted = false,
    }) {
      return ImMessage(
        id: id,
        fromJid: 'user@example.com',
        toJid: 'room@conference.example.com',
        body: body,
        timestamp: DateTime.now(),
        type: 'groupchat',
        isSentByMe: isSentByMe,
        contentType: contentType,
        isRetracted: isRetracted,
      );
    }

    test('validates empty message id', () {
      final params = NewMessageParams(
        message: createTestMessage(id: ''),
        conversationBareJid: 'room@conference.example.com',
      );
      final result = params.validate();

      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.message, contains('message.id cannot be empty'));
    });

    test('validates empty conversationBareJid', () {
      final params = NewMessageParams(
        message: createTestMessage(),
        conversationBareJid: '',
      );
      final result = params.validate();

      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.message, contains('conversationBareJid cannot be empty'));
    });

    test('validates valid params', () {
      final params = NewMessageParams(
        message: createTestMessage(),
        conversationBareJid: 'room@conference.example.com',
      );
      final result = params.validate();

      expect(result.isSuccess, isTrue);
    });

    test('equality works', () {
      final msg = createTestMessage(id: 'msg-001');
      final params1 = NewMessageParams(
        message: msg,
        conversationBareJid: 'room@example.com',
        isActiveConversation: false,
      );
      final params2 = NewMessageParams(
        message: msg,
        conversationBareJid: 'room@example.com',
        isActiveConversation: false,
      );
      final params3 = NewMessageParams(
        message: msg,
        conversationBareJid: 'room@example.com',
        isActiveConversation: true,
      );

      expect(params1, equals(params2));
      expect(params1, isNot(equals(params3)));
    });
  });

  group('HandleNewMessageInConversationUseCase', () {
    late HandleNewMessageInConversationUseCase useCase;

    ImMessage createTestMessage({
      String id = 'msg-001',
      String body = 'Hello World',
      bool isSentByMe = false,
      MessageContentType contentType = MessageContentType.text,
      bool isRetracted = false,
      DateTime? timestamp,
    }) {
      return ImMessage(
        id: id,
        fromJid: 'user@example.com',
        toJid: 'room@conference.example.com',
        body: body,
        timestamp: timestamp ?? DateTime.now(),
        type: 'groupchat',
        isSentByMe: isSentByMe,
        contentType: contentType,
        isRetracted: isRetracted,
      );
    }

    setUp(() {
      useCase = HandleNewMessageInConversationUseCase(repository);
    });

    test('updates conversation lastMessage for text message', () async {
      repository.addConversation(createTestConversation());

      final result = await useCase.execute(NewMessageParams(
        message: createTestMessage(body: 'New message content'),
        conversationBareJid: 'room@conference.example.com',
      ));

      expect(result.isSuccess, isTrue);
      expect(repository.updateLastMessageCalls, hasLength(1));
      expect(
        repository.updateLastMessageCalls.first.lastMessageBody,
        equals('New message content'),
      );
    });

    test('increments unread count for non-active conversation', () async {
      repository.addConversation(createTestConversation());

      await useCase.execute(NewMessageParams(
        message: createTestMessage(isSentByMe: false),
        conversationBareJid: 'room@conference.example.com',
        isActiveConversation: false,
      ));

      expect(repository.incrementUnreadCountCalls, hasLength(1));
      expect(
        repository.incrementUnreadCountCalls.first,
        equals('room@conference.example.com'),
      );
    });

    test('does NOT increment unread count for active conversation', () async {
      repository.addConversation(createTestConversation());

      await useCase.execute(NewMessageParams(
        message: createTestMessage(isSentByMe: false),
        conversationBareJid: 'room@conference.example.com',
        isActiveConversation: true,
      ));

      expect(repository.incrementUnreadCountCalls, isEmpty);
    });

    test('does NOT increment unread count for own message', () async {
      repository.addConversation(createTestConversation());

      await useCase.execute(NewMessageParams(
        message: createTestMessage(isSentByMe: true),
        conversationBareJid: 'room@conference.example.com',
        isActiveConversation: false,
      ));

      expect(repository.incrementUnreadCountCalls, isEmpty);
    });

    test('returns updated conversation', () async {
      repository.addConversation(createTestConversation());
      final timestamp = DateTime.now();

      final result = await useCase.execute(NewMessageParams(
        message: createTestMessage(body: 'Updated', timestamp: timestamp),
        conversationBareJid: 'room@conference.example.com',
      ));

      expect(result.isSuccess, isTrue);
      expect(result.dataOrNull?.lastMessage, equals('Updated'));
    });

    test('fails for non-existent conversation', () async {
      final result = await useCase.execute(NewMessageParams(
        message: createTestMessage(),
        conversationBareJid: 'nonexistent@example.com',
      ));

      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.message, contains('not found'));
    });

    test('returns failure on repository error', () async {
      repository.addConversation(createTestConversation());
      repository.shouldThrow = true;
      repository.throwError = 'Database error';

      final result = await useCase.execute(NewMessageParams(
        message: createTestMessage(),
        conversationBareJid: 'room@conference.example.com',
      ));

      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.message, contains('Database error'));
    });

    // Message preview tests
    group('message preview', () {
      test('text message shows truncated body', () async {
        repository.addConversation(createTestConversation());
        final longText = 'A' * 150; // More than 100 chars

        await useCase.execute(NewMessageParams(
          message: createTestMessage(body: longText),
          conversationBareJid: 'room@conference.example.com',
        ));

        expect(repository.updateLastMessageCalls.first.lastMessageBody.length, equals(103));
        expect(repository.updateLastMessageCalls.first.lastMessageBody.endsWith('...'), isTrue);
      });

      test('image message shows [图片]', () async {
        repository.addConversation(createTestConversation());

        await useCase.execute(NewMessageParams(
          message: createTestMessage(contentType: MessageContentType.image),
          conversationBareJid: 'room@conference.example.com',
        ));

        expect(
          repository.updateLastMessageCalls.first.lastMessageBody,
          equals('[图片]'),
        );
      });

      test('file message shows [文件]', () async {
        repository.addConversation(createTestConversation());

        await useCase.execute(NewMessageParams(
          message: createTestMessage(contentType: MessageContentType.file),
          conversationBareJid: 'room@conference.example.com',
        ));

        expect(
          repository.updateLastMessageCalls.first.lastMessageBody,
          equals('[文件]'),
        );
      });

      test('audio message shows [语音]', () async {
        repository.addConversation(createTestConversation());

        await useCase.execute(NewMessageParams(
          message: createTestMessage(contentType: MessageContentType.audio),
          conversationBareJid: 'room@conference.example.com',
        ));

        expect(
          repository.updateLastMessageCalls.first.lastMessageBody,
          equals('[语音]'),
        );
      });

      test('video message shows [视频]', () async {
        repository.addConversation(createTestConversation());

        await useCase.execute(NewMessageParams(
          message: createTestMessage(contentType: MessageContentType.video),
          conversationBareJid: 'room@conference.example.com',
        ));

        expect(
          repository.updateLastMessageCalls.first.lastMessageBody,
          equals('[视频]'),
        );
      });

      test('retracted message shows 你撤回了一条消息 for own message', () async {
        repository.addConversation(createTestConversation());

        await useCase.execute(NewMessageParams(
          message: createTestMessage(isRetracted: true, isSentByMe: true),
          conversationBareJid: 'room@conference.example.com',
        ));

        expect(
          repository.updateLastMessageCalls.first.lastMessageBody,
          equals('你撤回了一条消息'),
        );
      });

      test('retracted message shows 对方撤回了一条消息 for other message', () async {
        repository.addConversation(createTestConversation());

        await useCase.execute(NewMessageParams(
          message: createTestMessage(isRetracted: true, isSentByMe: false),
          conversationBareJid: 'room@conference.example.com',
        ));

        expect(
          repository.updateLastMessageCalls.first.lastMessageBody,
          equals('对方撤回了一条消息'),
        );
      });
    });
  });

  group('HandleBatchMessagesUseCase', () {
    late HandleBatchMessagesUseCase useCase;

    ImMessage createTestMessage({
      String id = 'msg-001',
      String body = 'Hello',
      DateTime? timestamp,
    }) {
      return ImMessage(
        id: id,
        fromJid: 'user@example.com',
        toJid: 'room@conference.example.com',
        body: body,
        timestamp: timestamp ?? DateTime.now(),
        type: 'groupchat',
      );
    }

    setUp(() {
      useCase = HandleBatchMessagesUseCase(repository);
    });

    test('succeeds with empty message list', () async {
      final result = await useCase.execute(BatchMessagesParams(
        messages: [],
        conversationBareJid: 'room@conference.example.com',
      ));

      expect(result.isSuccess, isTrue);
      expect(repository.updateLastMessageCalls, isEmpty);
    });

    test('fails with empty conversationBareJid', () async {
      final result = await useCase.execute(BatchMessagesParams(
        messages: [createTestMessage()],
        conversationBareJid: '',
      ));

      expect(result.isFailure, isTrue);
    });

    test('updates lastMessage with latest message only', () async {
      repository.addConversation(createTestConversation());

      final oldTimestamp = DateTime(2024, 1, 1);
      final newTimestamp = DateTime(2024, 1, 2);

      await useCase.execute(BatchMessagesParams(
        messages: [
          createTestMessage(id: 'msg-1', body: 'Old message', timestamp: oldTimestamp),
          createTestMessage(id: 'msg-2', body: 'New message', timestamp: newTimestamp),
        ],
        conversationBareJid: 'room@conference.example.com',
      ));

      expect(repository.updateLastMessageCalls, hasLength(1));
      expect(
        repository.updateLastMessageCalls.first.lastMessageBody,
        equals('New message'),
      );
    });

    test('does not increment unread count', () async {
      repository.addConversation(createTestConversation());

      await useCase.execute(BatchMessagesParams(
        messages: [createTestMessage(), createTestMessage(id: 'msg-2')],
        conversationBareJid: 'room@conference.example.com',
      ));

      expect(repository.incrementUnreadCountCalls, isEmpty);
    });
  });

  // ===========================================================================
  // MarkConversationAsReadUseCase Tests
  // ===========================================================================

  group('MarkConversationAsReadUseCase', () {
    late MarkConversationAsReadUseCase useCase;

    setUp(() {
      useCase = MarkConversationAsReadUseCase(repository);
    });

    test('resets unread count for conversation with unread messages', () async {
      repository.addConversation(createTestConversation(unreadCount: 5));

      final result = await useCase.execute('room@conference.example.com');

      expect(result.isSuccess, isTrue);
      expect(repository.resetUnreadCountCalls, hasLength(1));
      expect(
        repository.resetUnreadCountCalls.first,
        equals('room@conference.example.com'),
      );
      final updated = await repository.getConversationByJid(
        'room@conference.example.com',
      );
      expect(updated?.unreadCount, equals(0));
    });

    test('is idempotent - resetting already zero unread count succeeds', () async {
      repository.addConversation(createTestConversation(unreadCount: 0));

      final result = await useCase.execute('room@conference.example.com');

      expect(result.isSuccess, isTrue);
      // Should not call resetUnreadCount when already 0
      expect(repository.resetUnreadCountCalls, isEmpty);
    });

    test('fails with empty conversationBareJid', () async {
      final result = await useCase.execute('');

      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.message, contains('cannot be empty'));
    });

    test('fails for non-existent conversation', () async {
      final result = await useCase.execute('nonexistent@example.com');

      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.message, contains('not found'));
    });

    test('returns failure on repository error', () async {
      repository.addConversation(createTestConversation(unreadCount: 3));
      repository.shouldThrow = true;
      repository.throwError = 'Database error';

      final result = await useCase.execute('room@conference.example.com');

      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.message, contains('Database error'));
    });
  });

  group('MarkAllConversationsAsReadUseCase', () {
    late MarkAllConversationsAsReadUseCase useCase;

    setUp(() {
      useCase = MarkAllConversationsAsReadUseCase(repository);
    });

    test('clears unread count for all conversations with unread messages', () async {
      repository.addConversation(createTestConversation(
        id: 'room1@example.com',
        unreadCount: 5,
      ));
      repository.addConversation(createTestConversation(
        id: 'room2@example.com',
        unreadCount: 3,
      ));
      repository.addConversation(createTestConversation(
        id: 'room3@example.com',
        unreadCount: 0, // Already read
      ));

      final result = await useCase.execute(const NoParams());

      expect(result.isSuccess, isTrue);
      expect(result.dataOrNull, equals(2)); // Only 2 had unread
      expect(repository.resetUnreadCountCalls, hasLength(2));
    });

    test('returns 0 when no conversations have unread messages', () async {
      repository.addConversation(createTestConversation(
        id: 'room1@example.com',
        unreadCount: 0,
      ));
      repository.addConversation(createTestConversation(
        id: 'room2@example.com',
        unreadCount: 0,
      ));

      final result = await useCase.execute(const NoParams());

      expect(result.isSuccess, isTrue);
      expect(result.dataOrNull, equals(0));
      expect(repository.resetUnreadCountCalls, isEmpty);
    });

    test('returns 0 when no conversations exist', () async {
      final result = await useCase.execute(const NoParams());

      expect(result.isSuccess, isTrue);
      expect(result.dataOrNull, equals(0));
    });

    test('returns failure on repository error', () async {
      repository.addConversation(createTestConversation(unreadCount: 5));
      repository.shouldThrow = true;
      repository.throwError = 'Database error';

      final result = await useCase.execute(const NoParams());

      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.message, contains('Database error'));
    });
  });

  // ===========================================================================
  // DeleteConversationUseCase Tests
  // ===========================================================================

  group('DeleteConversationUseCase', () {
    late DeleteConversationUseCase useCase;

    setUp(() {
      useCase = DeleteConversationUseCase(repository);
    });

    test('deletes existing conversation', () async {
      repository.addConversation(createTestConversation());

      final result = await useCase.execute('room@conference.example.com');

      expect(result.isSuccess, isTrue);
      expect(repository.deleteConversationCalls, hasLength(1));
      expect(
        repository.deleteConversationCalls.first,
        equals('room@conference.example.com'),
      );
      final deleted = await repository.getConversationByJid(
        'room@conference.example.com',
      );
      expect(deleted, isNull);
    });

    test('is idempotent - deleting non-existent conversation succeeds', () async {
      // No conversation added - deleting should still succeed
      final result = await useCase.execute('nonexistent@example.com');

      expect(result.isSuccess, isTrue);
      expect(repository.deleteConversationCalls, hasLength(1));
    });

    test('fails with empty conversationBareJid', () async {
      final result = await useCase.execute('');

      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.message, contains('cannot be empty'));
    });

    test('returns failure on repository error', () async {
      repository.addConversation(createTestConversation());
      repository.shouldThrow = true;
      repository.throwError = 'Database error';

      final result = await useCase.execute('room@conference.example.com');

      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.message, contains('Database error'));
    });
  });

  group('DeleteConversationParams', () {
    test('validates empty conversationBareJid', () {
      final params = DeleteConversationParams(conversationBareJid: '');
      final result = params.validate();

      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.message, contains('cannot be empty'));
    });

    test('validates valid params', () {
      final params = DeleteConversationParams(
        conversationBareJid: 'room@example.com',
      );
      final result = params.validate();

      expect(result.isSuccess, isTrue);
    });

    test('equality works', () {
      final params1 = DeleteConversationParams(
        conversationBareJid: 'room@example.com',
        alsoDeleteMessages: false,
      );
      final params2 = DeleteConversationParams(
        conversationBareJid: 'room@example.com',
        alsoDeleteMessages: false,
      );
      final params3 = DeleteConversationParams(
        conversationBareJid: 'room@example.com',
        alsoDeleteMessages: true,
      );

      expect(params1, equals(params2));
      expect(params1, isNot(equals(params3)));
    });

    test('default alsoDeleteMessages is false', () {
      final params = DeleteConversationParams(
        conversationBareJid: 'room@example.com',
      );

      expect(params.alsoDeleteMessages, isFalse);
    });
  });
}
