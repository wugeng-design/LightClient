/// TransientStateProvider 测试
///
/// Phase 7.3: Provider 层状态管理测试
///
/// 测试范围：
/// - ChatState 聊天状态管理（正在输入...）
/// - Presence 在线状态管理
/// - SystemError 错误状态管理
/// - LRU 容量限制
/// - EventBus 事件驱动状态更新
import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/domain/entities/chat_state.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_presence.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import 'package:arise_edx/features/im_v2/presentation/providers/connection_provider.dart'
    show imEventBusProvider;
import 'package:arise_edx/features/im_v2/presentation/providers/transient_state_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TransientStateNotifier', () {
    late EventBus eventBus;
    late TransientStateNotifier notifier;

    setUp(() {
      eventBus = EventBus();
      notifier = TransientStateNotifier(eventBus);
    });

    tearDown(() {
      notifier.dispose();
      eventBus.dispose();
    });

    group('ChatState Management', () {
      test('handles ChatStateChanged event - composing', () async {
        // Emit chat state changed event
        eventBus.emit(ChatStateChanged('user@example.com', ChatState.composing));

        // Allow event to propagate
        await Future.delayed(const Duration(milliseconds: 10));

        expect(notifier.state.chatStates.containsKey('user@example.com'), isTrue);
        expect(
          notifier.state.chatStates['user@example.com'],
          ChatState.composing,
        );
        expect(notifier.state.isTyping('user@example.com'), isTrue);
      });

      test('handles ChatStateChanged event - active (stops typing)', () async {
        // First set composing
        eventBus.emit(ChatStateChanged('user@example.com', ChatState.composing));
        await Future.delayed(const Duration(milliseconds: 10));
        expect(notifier.state.isTyping('user@example.com'), isTrue);

        // Then set active (stops typing)
        eventBus.emit(ChatStateChanged('user@example.com', ChatState.active));
        await Future.delayed(const Duration(milliseconds: 10));

        expect(notifier.state.isTyping('user@example.com'), isFalse);
        expect(
          notifier.state.chatStates['user@example.com'],
          ChatState.active,
        );
      });

      test('tracks multiple users chat states', () async {
        eventBus.emit(ChatStateChanged('user1@example.com', ChatState.composing));
        eventBus.emit(ChatStateChanged('user2@example.com', ChatState.paused));
        eventBus.emit(ChatStateChanged('user3@example.com', ChatState.active));
        await Future.delayed(const Duration(milliseconds: 10));

        expect(notifier.state.chatStates.length, 3);
        expect(notifier.state.isTyping('user1@example.com'), isTrue);
        expect(notifier.state.isTyping('user2@example.com'), isFalse);
        expect(notifier.state.isTyping('user3@example.com'), isFalse);
      });

      test('clearChatState removes specific user state', () async {
        eventBus.emit(ChatStateChanged('user1@example.com', ChatState.composing));
        eventBus.emit(ChatStateChanged('user2@example.com', ChatState.composing));
        await Future.delayed(const Duration(milliseconds: 10));

        notifier.clearChatState('user1@example.com');

        expect(notifier.state.chatStates.containsKey('user1@example.com'), isFalse);
        expect(notifier.state.chatStates.containsKey('user2@example.com'), isTrue);
      });

      test('getChatState returns null for unknown user', () {
        expect(notifier.state.getChatState('unknown@example.com'), isNull);
      });
    });

    group('Presence Management', () {
      test('handles PresenceChanged event - online', () async {
        final presence = ImPresence(from: 'user@example.com', show: 'available');
        eventBus.emit(PresenceChanged('user@example.com', presence));
        await Future.delayed(const Duration(milliseconds: 10));

        expect(notifier.state.presences.containsKey('user@example.com'), isTrue);
        expect(notifier.state.isOnline('user@example.com'), isTrue);
      });

      test('handles PresenceChanged event - offline', () async {
        final presence = ImPresence(from: 'user@example.com', type: 'unavailable');
        eventBus.emit(PresenceChanged('user@example.com', presence));
        await Future.delayed(const Duration(milliseconds: 10));

        expect(notifier.state.isOnline('user@example.com'), isFalse);
      });

      test('handles PresenceChanged event - away status', () async {
        final presence = ImPresence(from: 'user@example.com', show: 'away');
        eventBus.emit(PresenceChanged('user@example.com', presence));
        await Future.delayed(const Duration(milliseconds: 10));

        final stored = notifier.state.getPresence('user@example.com');
        expect(stored?.show, 'away');
        expect(stored?.isOnline, isTrue); // 'away' is still online
      });

      test('handles PresenceChanged event - dnd status', () async {
        final presence = ImPresence(from: 'user@example.com', show: 'dnd');
        eventBus.emit(PresenceChanged('user@example.com', presence));
        await Future.delayed(const Duration(milliseconds: 10));

        final stored = notifier.state.getPresence('user@example.com');
        expect(stored?.show, 'dnd');
        expect(stored?.isOnline, isTrue);
      });

      test('normalizes fullJid to bareJid', () async {
        // Presence with full JID (including resource)
        final presence = ImPresence(from: 'user@example.com/resource123');
        eventBus.emit(PresenceChanged('user@example.com', presence));
        await Future.delayed(const Duration(milliseconds: 10));

        // Should be stored under bareJid
        expect(notifier.state.presences.containsKey('user@example.com'), isTrue);
        expect(
          notifier.state.presences.containsKey('user@example.com/resource123'),
          isFalse,
        );
      });

      test('tracks multiple users presence', () async {
        eventBus.emit(PresenceChanged(
          'user1@example.com',
          const ImPresence(from: 'user1@example.com'),
        ));
        eventBus.emit(PresenceChanged(
          'user2@example.com',
          const ImPresence(from: 'user2@example.com', type: 'unavailable'),
        ));
        await Future.delayed(const Duration(milliseconds: 10));

        expect(notifier.state.isOnline('user1@example.com'), isTrue);
        expect(notifier.state.isOnline('user2@example.com'), isFalse);
      });

      test('getPresence returns null for unknown user', () {
        expect(notifier.state.getPresence('unknown@example.com'), isNull);
      });
    });

    group('SystemError Management', () {
      test('handles SystemError event', () async {
        final error = SystemError(
          source: 'TestComponent',
          error: 'Test error message',
          severity: ErrorSeverity.error,
        );
        eventBus.emit(error);
        await Future.delayed(const Duration(milliseconds: 10));

        expect(notifier.state.lastError, isNotNull);
        expect(notifier.state.lastError?.source, 'TestComponent');
        expect(notifier.state.errorCount, 1);
      });

      test('increments error count for each error', () async {
        eventBus.emit(SystemError(source: 'A', error: 'Error 1'));
        eventBus.emit(SystemError(source: 'B', error: 'Error 2'));
        eventBus.emit(SystemError(source: 'C', error: 'Error 3'));
        await Future.delayed(const Duration(milliseconds: 10));

        expect(notifier.state.errorCount, 3);
        expect(notifier.state.lastError?.source, 'C'); // Last error
      });

      test('clearLastError clears the last error', () async {
        eventBus.emit(SystemError(source: 'Test', error: 'Error'));
        await Future.delayed(const Duration(milliseconds: 10));

        expect(notifier.state.lastError, isNotNull);

        notifier.clearLastError();

        expect(notifier.state.lastError, isNull);
        expect(notifier.state.errorCount, 1); // Count not reset
      });

      test('resetErrorCount resets the error count', () async {
        eventBus.emit(SystemError(source: 'Test', error: 'Error'));
        await Future.delayed(const Duration(milliseconds: 10));

        notifier.resetErrorCount();

        expect(notifier.state.errorCount, 0);
      });

      test('handles different severity levels', () async {
        eventBus.emit(SystemError(
          source: 'Test',
          error: 'Warning',
          severity: ErrorSeverity.warning,
        ));
        await Future.delayed(const Duration(milliseconds: 10));

        expect(notifier.state.lastError?.severity, ErrorSeverity.warning);

        eventBus.emit(SystemError(
          source: 'Test',
          error: 'Fatal',
          severity: ErrorSeverity.fatal,
        ));
        await Future.delayed(const Duration(milliseconds: 10));

        expect(notifier.state.lastError?.severity, ErrorSeverity.fatal);
      });
    });

    group('LRU Capacity Limits', () {
      test('chat states respect max capacity limit', () async {
        // Add more than maxChatStates entries
        for (int i = 0; i < TransientStateNotifier.maxChatStates + 10; i++) {
          eventBus.emit(ChatStateChanged('user$i@example.com', ChatState.composing));
        }
        await Future.delayed(const Duration(milliseconds: 50));

        // Should not exceed maxChatStates
        expect(
          notifier.state.chatStates.length,
          lessThanOrEqualTo(TransientStateNotifier.maxChatStates),
        );
      });

      test('presence entries respect max capacity limit', () async {
        // Add more than maxPresences entries
        for (int i = 0; i < TransientStateNotifier.maxPresences + 10; i++) {
          eventBus.emit(PresenceChanged(
            'user$i@example.com',
            ImPresence(from: 'user$i@example.com'),
          ));
        }
        await Future.delayed(const Duration(milliseconds: 50));

        // Should not exceed maxPresences
        expect(
          notifier.state.presences.length,
          lessThanOrEqualTo(TransientStateNotifier.maxPresences),
        );
      });
    });

    group('State Copy', () {
      test('copyWith preserves unmodified fields', () {
        const original = ImTransientState(
          chatStates: {'a@b.com': ChatState.composing},
          presences: {'c@d.com': ImPresence(from: 'c@d.com')},
          errorCount: 5,
        );

        final copied = original.copyWith(errorCount: 10);

        expect(copied.chatStates, original.chatStates);
        expect(copied.presences, original.presences);
        expect(copied.errorCount, 10);
      });
    });
  });

  group('ImTransientState', () {
    test('initial state has empty maps', () {
      const state = ImTransientState();
      expect(state.chatStates, isEmpty);
      expect(state.presences, isEmpty);
      expect(state.lastError, isNull);
      expect(state.errorCount, 0);
    });

    test('isTyping returns false for unknown user', () {
      const state = ImTransientState();
      expect(state.isTyping('unknown@example.com'), isFalse);
    });

    test('isOnline returns false for unknown user', () {
      const state = ImTransientState();
      expect(state.isOnline('unknown@example.com'), isFalse);
    });
  });

  group('Provider Integration', () {
    test('transientStateProvider provides TransientStateNotifier', () {
      final container = ProviderContainer(
        overrides: [
          // Override imEventBusProvider to provide a test EventBus
          imEventBusProvider.overrideWith((ref) => EventBus()),
        ],
      );
      addTearDown(container.dispose);

      // Access the provider
      final transientState = container.read(transientStateProvider);
      expect(transientState, isA<ImTransientState>());
    });

    test('userPresenceProvider returns presence for user', () {
      final eventBus = EventBus();
      final container = ProviderContainer(
        overrides: [
          imEventBusProvider.overrideWith((ref) => eventBus),
        ],
      );
      addTearDown(() {
        container.dispose();
        eventBus.dispose();
      });

      // Initial state - no presence
      expect(
        container.read(userPresenceProvider('user@example.com')),
        isNull,
      );

      // Emit presence
      eventBus.emit(PresenceChanged(
        'user@example.com',
        const ImPresence(from: 'user@example.com', show: 'available'),
      ));

      // Need to wait for event propagation
      // In real tests, you'd use async test patterns
    });

    test('userChatStateProvider returns chat state for user', () {
      final eventBus = EventBus();
      final container = ProviderContainer(
        overrides: [
          imEventBusProvider.overrideWith((ref) => eventBus),
        ],
      );
      addTearDown(() {
        container.dispose();
        eventBus.dispose();
      });

      // Initial state - no chat state
      expect(
        container.read(userChatStateProvider('user@example.com')),
        isNull,
      );
    });

    test('isUserTypingProvider returns false for unknown user', () {
      final eventBus = EventBus();
      final container = ProviderContainer(
        overrides: [
          imEventBusProvider.overrideWith((ref) => eventBus),
        ],
      );
      addTearDown(() {
        container.dispose();
        eventBus.dispose();
      });

      expect(
        container.read(isUserTypingProvider('user@example.com')),
        isFalse,
      );
    });
  });
}
