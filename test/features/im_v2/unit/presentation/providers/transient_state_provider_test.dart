/// TransientStateProvider 单元测试
///
/// 测试内容：
/// - ImTransientState 状态类
/// - TransientStateNotifier 事件处理
/// - ChatState、Presence、SystemError 处理
import 'package:flutter_test/flutter_test.dart';

import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import 'package:arise_edx/features/im_v2/domain/entities/chat_state.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_presence.dart';
import 'package:arise_edx/features/im_v2/presentation/providers/transient_state_provider.dart';

void main() {
  group('ImTransientState', () {
    test('should have correct default values', () {
      const state = ImTransientState();

      expect(state.chatStates, isEmpty);
      expect(state.presences, isEmpty);
      expect(state.lastError, isNull);
      expect(state.errorCount, 0);
    });

    test('should correctly get chat state', () {
      const state = ImTransientState(
        chatStates: {'user@server': ChatState.composing},
      );

      expect(state.getChatState('user@server'), ChatState.composing);
      expect(state.getChatState('unknown@server'), isNull);
    });

    test('should correctly get presence', () {
      final presence = ImPresence(from: 'user@server', show: 'available');
      final state = ImTransientState(
        presences: {'user@server': presence},
      );

      expect(state.getPresence('user@server'), presence);
      expect(state.getPresence('unknown@server'), isNull);
    });

    test('should correctly check if user is typing', () {
      const state = ImTransientState(
        chatStates: {
          'typing@server': ChatState.composing,
          'paused@server': ChatState.paused,
          'active@server': ChatState.active,
        },
      );

      expect(state.isTyping('typing@server'), true);
      expect(state.isTyping('paused@server'), false);
      expect(state.isTyping('active@server'), false);
      expect(state.isTyping('unknown@server'), false);
    });

    test('should correctly check if user is online', () {
      // XMPP: type=null → 在线, type='unavailable' → 离线
      final online = ImPresence(from: 'online@server', show: 'available');
      final away = ImPresence(from: 'away@server', show: 'away');
      final offline = ImPresence(from: 'offline@server', type: 'unavailable');

      final state = ImTransientState(
        presences: {
          'online@server': online,
          'away@server': away,
          'offline@server': offline,
        },
      );

      expect(state.isOnline('online@server'), true);
      expect(state.isOnline('away@server'), true); // away is still online
      expect(state.isOnline('offline@server'), false);
      expect(state.isOnline('unknown@server'), false);
    });

    test('should correctly copy with new values', () {
      const original = ImTransientState(errorCount: 5);

      final error = SystemError(
        source: 'Test',
        error: 'Test error',
        severity: ErrorSeverity.error,
      );

      final updated = original.copyWith(
        lastError: error,
        errorCount: 6,
      );

      expect(updated.lastError, error);
      expect(updated.errorCount, 6);
      expect(updated.chatStates, isEmpty);
      expect(updated.presences, isEmpty);
    });
  });

  group('TransientStateNotifier - ChatState', () {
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

    test('should handle ChatStateChanged event', () async {
      eventBus.emit(ChatStateChanged('user@server', ChatState.composing));
      await Future.microtask(() {});

      expect(notifier.state.getChatState('user@server'), ChatState.composing);
      expect(notifier.state.isTyping('user@server'), true);
    });

    test('should update chat state for same user', () async {
      eventBus.emit(ChatStateChanged('user@server', ChatState.composing));
      await Future.microtask(() {});
      expect(notifier.state.isTyping('user@server'), true);

      eventBus.emit(ChatStateChanged('user@server', ChatState.paused));
      await Future.microtask(() {});
      expect(notifier.state.isTyping('user@server'), false);
      expect(notifier.state.getChatState('user@server'), ChatState.paused);
    });

    test('should handle multiple users chat states', () async {
      eventBus.emit(ChatStateChanged('user1@server', ChatState.composing));
      await Future.microtask(() {});
      eventBus.emit(ChatStateChanged('user2@server', ChatState.active));
      await Future.microtask(() {});
      eventBus.emit(ChatStateChanged('user3@server', ChatState.gone));
      await Future.microtask(() {});

      expect(notifier.state.getChatState('user1@server'), ChatState.composing);
      expect(notifier.state.getChatState('user2@server'), ChatState.active);
      expect(notifier.state.getChatState('user3@server'), ChatState.gone);
    });

    test('clearChatState should remove user chat state', () async {
      eventBus.emit(ChatStateChanged('user@server', ChatState.composing));
      await Future.microtask(() {});
      expect(notifier.state.getChatState('user@server'), ChatState.composing);

      notifier.clearChatState('user@server');
      expect(notifier.state.getChatState('user@server'), isNull);
    });
  });

  group('TransientStateNotifier - Presence', () {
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

    test('should handle PresenceChanged event', () async {
      final presence = ImPresence(from: 'user@server', show: 'available', status: 'Online');
      eventBus.emit(PresenceChanged('user@server', presence));
      await Future.microtask(() {});

      final savedPresence = notifier.state.getPresence('user@server');
      expect(savedPresence, isNotNull);
      expect(savedPresence!.show, 'available');
      expect(savedPresence.status, 'Online');
    });

    test('should update presence for same user', () async {
      final online = ImPresence(from: 'user@server', show: 'available');
      final away = ImPresence(from: 'user@server', show: 'away', status: 'AFK');

      eventBus.emit(PresenceChanged('user@server', online));
      await Future.microtask(() {});
      expect(notifier.state.isOnline('user@server'), true);

      eventBus.emit(PresenceChanged('user@server', away));
      await Future.microtask(() {});
      expect(notifier.state.getPresence('user@server')!.show, 'away');
      expect(notifier.state.getPresence('user@server')!.status, 'AFK');
    });

    test('should handle multiple users presences', () async {
      // XMPP: type=null → 在线, type='unavailable' → 离线
      final user1 = ImPresence(from: 'user1@server', show: 'available');
      final user2 = ImPresence(from: 'user2@server', show: 'dnd');
      final user3 = ImPresence(from: 'user3@server', type: 'unavailable');

      eventBus.emit(PresenceChanged('user1@server', user1));
      await Future.microtask(() {});
      eventBus.emit(PresenceChanged('user2@server', user2));
      await Future.microtask(() {});
      eventBus.emit(PresenceChanged('user3@server', user3));
      await Future.microtask(() {});

      expect(notifier.state.isOnline('user1@server'), true);
      expect(notifier.state.isOnline('user2@server'), true);
      expect(notifier.state.isOnline('user3@server'), false);
    });
  });

  group('TransientStateNotifier - SystemError', () {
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

    test('should handle SystemError event', () async {
      final error = SystemError(
        source: 'TestSource',
        error: 'Test error message',
        severity: ErrorSeverity.error,
        recoverable: true,
      );

      eventBus.emit(error);
      await Future.microtask(() {});

      expect(notifier.state.lastError, error);
      expect(notifier.state.lastError!.source, 'TestSource');
      expect(notifier.state.lastError!.message, 'Test error message');
      expect(notifier.state.errorCount, 1);
    });

    test('should increment error count for multiple errors', () async {
      for (int i = 0; i < 5; i++) {
        eventBus.emit(SystemError(
          source: 'Test',
          error: 'Error $i',
          severity: ErrorSeverity.warning,
        ));
        await Future.microtask(() {});
      }

      expect(notifier.state.errorCount, 5);
    });

    test('clearLastError should clear the last error', () async {
      eventBus.emit(SystemError(
        source: 'Test',
        error: 'Error',
        severity: ErrorSeverity.error,
      ));
      await Future.microtask(() {});

      expect(notifier.state.lastError, isNotNull);

      notifier.clearLastError();
      expect(notifier.state.lastError, isNull);
      expect(notifier.state.errorCount, 1); // Count should remain
    });

    test('resetErrorCount should reset the error count', () async {
      for (int i = 0; i < 3; i++) {
        eventBus.emit(SystemError(
          source: 'Test',
          error: 'Error',
          severity: ErrorSeverity.error,
        ));
        await Future.microtask(() {});
      }

      expect(notifier.state.errorCount, 3);

      notifier.resetErrorCount();
      expect(notifier.state.errorCount, 0);
    });

    test('should handle different error severities', () async {
      eventBus.emit(SystemError(
        source: 'Test',
        error: 'Info',
        severity: ErrorSeverity.info,
      ));
      await Future.microtask(() {});
      expect(notifier.state.lastError!.severity, ErrorSeverity.info);

      eventBus.emit(SystemError(
        source: 'Test',
        error: 'Warning',
        severity: ErrorSeverity.warning,
      ));
      await Future.microtask(() {});
      expect(notifier.state.lastError!.severity, ErrorSeverity.warning);

      eventBus.emit(SystemError(
        source: 'Test',
        error: 'Fatal',
        severity: ErrorSeverity.fatal,
      ));
      await Future.microtask(() {});
      expect(notifier.state.lastError!.severity, ErrorSeverity.fatal);
    });
  });

  group('TransientStateNotifier - Combined Events', () {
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

    test('should handle mixed event types', () async {
      // Chat state
      eventBus.emit(ChatStateChanged('user@server', ChatState.composing));
      await Future.microtask(() {});

      // Presence
      eventBus.emit(PresenceChanged(
        'user@server',
        ImPresence(from: 'user@server', show: 'available'),
      ));
      await Future.microtask(() {});

      // Error
      eventBus.emit(SystemError(
        source: 'Test',
        error: 'Error',
        severity: ErrorSeverity.warning,
      ));
      await Future.microtask(() {});

      expect(notifier.state.isTyping('user@server'), true);
      expect(notifier.state.isOnline('user@server'), true);
      expect(notifier.state.errorCount, 1);
    });

    test('should not lose data when handling rapid events', () async {
      // Emit multiple events rapidly
      for (int i = 0; i < 10; i++) {
        eventBus.emit(ChatStateChanged('user$i@server', ChatState.composing));
        eventBus.emit(PresenceChanged(
          'user$i@server',
          ImPresence(from: 'user$i@server', show: 'available'),
        ));
      }
      // Wait for all events to be processed
      await Future.delayed(const Duration(milliseconds: 50));

      expect(notifier.state.chatStates.length, 10);
      expect(notifier.state.presences.length, 10);
    });
  });
}
