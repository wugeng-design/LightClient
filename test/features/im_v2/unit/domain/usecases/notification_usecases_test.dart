/// 通知管理 UseCase 测试
///
/// Phase 7: 测试覆盖 - Phase 5 通知管理 UseCase
///
/// 测试范围：
/// - UpdateBadgeCountUseCase: 更新未读角标
/// - ToggleNotificationSettingUseCase: 切换通知设置
/// - IncrementBadgeUseCase: 增加未读数（便捷版）
/// - ResetBadgeUseCase: 重置未读数（便捷版）
/// - MuteNotificationUseCase: 开启免打扰（便捷版）
/// - UnmuteNotificationUseCase: 关闭免打扰（便捷版）
/// - ShowLocalNotificationUseCase: 显示本地通知（预留）
/// - HandlePushNotificationUseCase: 处理推送通知（预留）
import 'package:arise_edx/features/im_v2/domain/entities/conversation.dart';
import 'package:arise_edx/features/im_v2/domain/repositories/conversation_repository.dart';
import 'package:arise_edx/features/im_v2/domain/usecases/notification/notification_usecases.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mock ConversationRepository for testing
class MockConversationRepository implements ConversationRepository {
  final Map<String, int> _unreadCounts = {};
  final Map<String, bool> _mutedStatus = {};
  bool shouldThrow = false;
  String? errorMessage;

  final List<String> incrementCalls = [];
  final List<String> resetCalls = [];
  final List<SetMutedCall> setMutedCalls = [];

  void reset() {
    _unreadCounts.clear();
    _mutedStatus.clear();
    shouldThrow = false;
    errorMessage = null;
    incrementCalls.clear();
    resetCalls.clear();
    setMutedCalls.clear();
  }

  int getUnreadCount(String jid) => _unreadCounts[jid] ?? 0;
  bool isMuted(String jid) => _mutedStatus[jid] ?? false;

  @override
  Future<void> incrementUnreadCount(String conversationBareJid) async {
    if (shouldThrow) {
      throw Exception(errorMessage ?? 'Mock error');
    }
    incrementCalls.add(conversationBareJid);
    _unreadCounts[conversationBareJid] =
        (_unreadCounts[conversationBareJid] ?? 0) + 1;
  }

  @override
  Future<void> resetUnreadCount(String conversationBareJid) async {
    if (shouldThrow) {
      throw Exception(errorMessage ?? 'Mock error');
    }
    resetCalls.add(conversationBareJid);
    _unreadCounts[conversationBareJid] = 0;
  }

  @override
  Future<void> setMuted(String conversationBareJid, bool isMuted) async {
    if (shouldThrow) {
      throw Exception(errorMessage ?? 'Mock error');
    }
    setMutedCalls.add(SetMutedCall(conversationBareJid, isMuted));
    _mutedStatus[conversationBareJid] = isMuted;
  }

  // Unused methods for this test
  @override
  Stream<List<Conversation>> watchConversations() => const Stream.empty();

  @override
  Future<List<Conversation>> getAllConversations() async => [];

  @override
  Future<Conversation?> getConversationByJid(String jid) async => null;

  @override
  Future<void> togglePin(String jid) async {}

  @override
  Future<void> deleteConversation(String jid) async {}

  @override
  Future<void> updateLastMessage({
    required String conversationBareJid,
    required String lastMessageBody,
    required int lastMessageTimestamp,
    bool force = false,
  }) async {}

  @override
  Future<void> saveDraft(String jid, String? draft) async {}

  @override
  Future<String?> getDraft(String jid) async => null;

  @override
  Future<void> clearDraft(String conversationBareJid) async {}
}

class SetMutedCall {
  final String jid;
  final bool isMuted;

  SetMutedCall(this.jid, this.isMuted);
}

void main() {
  group('UpdateBadgeCountUseCase', () {
    late MockConversationRepository repository;
    late UpdateBadgeCountUseCase useCase;

    setUp(() {
      repository = MockConversationRepository();
      useCase = UpdateBadgeCountUseCase(repository);
    });

    test('increment operation increases unread count', () async {
      final result = await useCase.execute(
        UpdateBadgeParams.increment(conversationBareJid: 'user@example.com'),
      );

      expect(result.isSuccess, isTrue);
      expect(repository.incrementCalls, ['user@example.com']);
      expect(repository.getUnreadCount('user@example.com'), 1);
    });

    test('multiple increments accumulate correctly', () async {
      await useCase.execute(
        UpdateBadgeParams.increment(conversationBareJid: 'user@example.com'),
      );
      await useCase.execute(
        UpdateBadgeParams.increment(conversationBareJid: 'user@example.com'),
      );
      await useCase.execute(
        UpdateBadgeParams.increment(conversationBareJid: 'user@example.com'),
      );

      expect(repository.getUnreadCount('user@example.com'), 3);
    });

    test('reset operation sets unread count to zero', () async {
      // First increment
      await useCase.execute(
        UpdateBadgeParams.increment(conversationBareJid: 'user@example.com'),
      );
      expect(repository.getUnreadCount('user@example.com'), 1);

      // Then reset
      final result = await useCase.execute(
        UpdateBadgeParams.reset(conversationBareJid: 'user@example.com'),
      );

      expect(result.isSuccess, isTrue);
      expect(repository.resetCalls, ['user@example.com']);
      expect(repository.getUnreadCount('user@example.com'), 0);
    });

    test('set operation with count > 0 sets specific value', () async {
      final result = await useCase.execute(
        UpdateBadgeParams.set(
          conversationBareJid: 'user@example.com',
          count: 5,
        ),
      );

      expect(result.isSuccess, isTrue);
      // Set is implemented as reset + N increments
      expect(repository.resetCalls.length, 1);
      expect(repository.incrementCalls.length, 5);
      expect(repository.getUnreadCount('user@example.com'), 5);
    });

    test('set operation with count = 0 resets to zero', () async {
      await useCase.execute(
        UpdateBadgeParams.increment(conversationBareJid: 'user@example.com'),
      );

      final result = await useCase.execute(
        UpdateBadgeParams.set(
          conversationBareJid: 'user@example.com',
          count: 0,
        ),
      );

      expect(result.isSuccess, isTrue);
      expect(repository.getUnreadCount('user@example.com'), 0);
    });

    test('handles exception during increment', () async {
      repository.shouldThrow = true;

      final result = await useCase.execute(
        UpdateBadgeParams.increment(conversationBareJid: 'user@example.com'),
      );

      expect(result.isFailure, isTrue);
    });

    test('handles exception during reset', () async {
      repository.shouldThrow = true;

      final result = await useCase.execute(
        UpdateBadgeParams.reset(conversationBareJid: 'user@example.com'),
      );

      expect(result.isFailure, isTrue);
    });
  });

  group('ToggleNotificationSettingUseCase', () {
    late MockConversationRepository repository;
    late ToggleNotificationSettingUseCase useCase;

    setUp(() {
      repository = MockConversationRepository();
      useCase = ToggleNotificationSettingUseCase(repository);
    });

    test('mutes conversation when isMuted is true', () async {
      final result = await useCase.execute(
        NotificationSettingParams.mute(conversationBareJid: 'user@example.com'),
      );

      expect(result.isSuccess, isTrue);
      expect(repository.setMutedCalls.length, 1);
      expect(repository.setMutedCalls.first.jid, 'user@example.com');
      expect(repository.setMutedCalls.first.isMuted, isTrue);
      expect(repository.isMuted('user@example.com'), isTrue);
    });

    test('unmutes conversation when isMuted is false', () async {
      // First mute
      await useCase.execute(
        NotificationSettingParams.mute(conversationBareJid: 'user@example.com'),
      );

      // Then unmute
      final result = await useCase.execute(
        NotificationSettingParams.unmute(
          conversationBareJid: 'user@example.com',
        ),
      );

      expect(result.isSuccess, isTrue);
      expect(repository.isMuted('user@example.com'), isFalse);
    });

    test('handles exception during setMuted', () async {
      repository.shouldThrow = true;

      final result = await useCase.execute(
        NotificationSettingParams.mute(conversationBareJid: 'user@example.com'),
      );

      expect(result.isFailure, isTrue);
    });
  });

  group('IncrementBadgeUseCase', () {
    late MockConversationRepository repository;
    late IncrementBadgeUseCase useCase;

    setUp(() {
      repository = MockConversationRepository();
      useCase = IncrementBadgeUseCase(repository);
    });

    test('increments unread count for conversation', () async {
      final result = await useCase.execute('user@example.com');

      expect(result.isSuccess, isTrue);
      expect(repository.getUnreadCount('user@example.com'), 1);
    });

    test('handles exception', () async {
      repository.shouldThrow = true;

      final result = await useCase.execute('user@example.com');

      expect(result.isFailure, isTrue);
    });
  });

  group('ResetBadgeUseCase', () {
    late MockConversationRepository repository;
    late ResetBadgeUseCase useCase;

    setUp(() {
      repository = MockConversationRepository();
      useCase = ResetBadgeUseCase(repository);
    });

    test('resets unread count for conversation', () async {
      // First set some unread count
      await repository.incrementUnreadCount('user@example.com');
      await repository.incrementUnreadCount('user@example.com');
      expect(repository.getUnreadCount('user@example.com'), 2);

      // Reset
      final result = await useCase.execute('user@example.com');

      expect(result.isSuccess, isTrue);
      expect(repository.getUnreadCount('user@example.com'), 0);
    });

    test('handles exception', () async {
      repository.shouldThrow = true;

      final result = await useCase.execute('user@example.com');

      expect(result.isFailure, isTrue);
    });
  });

  group('MuteNotificationUseCase', () {
    late MockConversationRepository repository;
    late MuteNotificationUseCase useCase;

    setUp(() {
      repository = MockConversationRepository();
      useCase = MuteNotificationUseCase(repository);
    });

    test('mutes conversation', () async {
      final result = await useCase.execute('user@example.com');

      expect(result.isSuccess, isTrue);
      expect(repository.isMuted('user@example.com'), isTrue);
    });

    test('handles exception', () async {
      repository.shouldThrow = true;

      final result = await useCase.execute('user@example.com');

      expect(result.isFailure, isTrue);
    });
  });

  group('UnmuteNotificationUseCase', () {
    late MockConversationRepository repository;
    late UnmuteNotificationUseCase useCase;

    setUp(() {
      repository = MockConversationRepository();
      useCase = UnmuteNotificationUseCase(repository);
    });

    test('unmutes conversation', () async {
      // First mute
      await repository.setMuted('user@example.com', true);
      expect(repository.isMuted('user@example.com'), isTrue);

      // Unmute
      final result = await useCase.execute('user@example.com');

      expect(result.isSuccess, isTrue);
      expect(repository.isMuted('user@example.com'), isFalse);
    });

    test('handles exception', () async {
      repository.shouldThrow = true;

      final result = await useCase.execute('user@example.com');

      expect(result.isFailure, isTrue);
    });
  });

  group('ShowLocalNotificationUseCase', () {
    test('returns failure when notification service is null', () async {
      final useCase = ShowLocalNotificationUseCase(null);

      final result = await useCase.execute(
        const ShowNotificationParams(
          id: 1,
          title: 'Test',
          body: 'Test body',
        ),
      );

      expect(result.isFailure, isTrue);
    });
  });

  group('HandlePushNotificationUseCase', () {
    test('returns failure as not implemented', () async {
      final useCase = HandlePushNotificationUseCase();

      final result = await useCase.execute(
        PushNotificationData.fromMap({
          'type': 'message',
          'sender_jid': 'sender@example.com',
        }),
      );

      expect(result.isFailure, isTrue);
    });
  });

  group('ShowNotificationParams', () {
    test('fromMessage creates correct params', () {
      final params = ShowNotificationParams.fromMessage(
        senderName: 'John',
        messageBody: 'Hello!',
        conversationJid: 'john@example.com',
      );

      expect(params.title, 'John');
      expect(params.body, 'Hello!');
      expect(params.payload, 'john@example.com');
      expect(params.id, 'john@example.com'.hashCode);
    });
  });

  group('PushNotificationData', () {
    test('fromMap parses all fields correctly', () {
      final data = PushNotificationData.fromMap({
        'type': 'message',
        'sender_jid': 'sender@example.com',
        'conversation_jid': 'room@conference.example.com',
        'message': 'Hello!',
      });

      expect(data.type, 'message');
      expect(data.senderJid, 'sender@example.com');
      expect(data.conversationJid, 'room@conference.example.com');
      expect(data.messageBody, 'Hello!');
    });

    test('fromMap handles missing fields', () {
      final data = PushNotificationData.fromMap({});

      expect(data.type, 'unknown');
      expect(data.senderJid, isNull);
      expect(data.conversationJid, isNull);
      expect(data.messageBody, isNull);
    });
  });

  group('UpdateBadgeParams', () {
    test('increment factory creates correct params', () {
      final params = UpdateBadgeParams.increment(
        conversationBareJid: 'user@example.com',
      );

      expect(params.conversationBareJid, 'user@example.com');
      expect(params.operation, BadgeOperation.increment);
      expect(params.count, isNull);
    });

    test('reset factory creates correct params', () {
      final params = UpdateBadgeParams.reset(
        conversationBareJid: 'user@example.com',
      );

      expect(params.conversationBareJid, 'user@example.com');
      expect(params.operation, BadgeOperation.reset);
      expect(params.count, isNull);
    });

    test('set factory creates correct params', () {
      final params = UpdateBadgeParams.set(
        conversationBareJid: 'user@example.com',
        count: 10,
      );

      expect(params.conversationBareJid, 'user@example.com');
      expect(params.operation, BadgeOperation.set);
      expect(params.count, 10);
    });
  });

  group('NotificationSettingParams', () {
    test('mute factory creates correct params', () {
      final params = NotificationSettingParams.mute(
        conversationBareJid: 'user@example.com',
      );

      expect(params.conversationBareJid, 'user@example.com');
      expect(params.isMuted, isTrue);
    });

    test('unmute factory creates correct params', () {
      final params = NotificationSettingParams.unmute(
        conversationBareJid: 'user@example.com',
      );

      expect(params.conversationBareJid, 'user@example.com');
      expect(params.isMuted, isFalse);
    });
  });
}
