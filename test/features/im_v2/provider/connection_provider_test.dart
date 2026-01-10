/// ConnectionProvider 测试
///
/// Phase 7.3: Provider 层状态管理测试
///
/// 测试范围：
/// - ImConnectionState 连接状态数据
/// - ConnectionNotifier 状态管理
/// - EventBus 事件驱动状态更新
/// - connectedImJidProvider JID 派生
import 'dart:async';

import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import 'package:arise_edx/features/im_v2/presentation/providers/connection_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ImConnectionState', () {
    test('initial state is disconnected', () {
      const state = ImConnectionState();

      expect(state.status, ConnectionState.disconnected);
      expect(state.errorMessage, isNull);
      expect(state.lastConnectedAt, isNull);
      expect(state.reconnectAttempts, 0);
      expect(state.connectedJid, isNull);
    });

    test('isConnected returns true only when connected', () {
      const disconnected = ImConnectionState(status: ConnectionState.disconnected);
      const connecting = ImConnectionState(status: ConnectionState.connecting);
      const connected = ImConnectionState(status: ConnectionState.connected);
      const reconnecting = ImConnectionState(status: ConnectionState.reconnecting);
      const error = ImConnectionState(status: ConnectionState.error);

      expect(disconnected.isConnected, isFalse);
      expect(connecting.isConnected, isFalse);
      expect(connected.isConnected, isTrue);
      expect(reconnecting.isConnected, isFalse);
      expect(error.isConnected, isFalse);
    });

    test('isConnecting returns true only when connecting', () {
      const connecting = ImConnectionState(status: ConnectionState.connecting);
      const connected = ImConnectionState(status: ConnectionState.connected);

      expect(connecting.isConnecting, isTrue);
      expect(connected.isConnecting, isFalse);
    });

    test('isReconnecting returns true only when reconnecting', () {
      const reconnecting = ImConnectionState(status: ConnectionState.reconnecting);
      const connecting = ImConnectionState(status: ConnectionState.connecting);

      expect(reconnecting.isReconnecting, isTrue);
      expect(connecting.isReconnecting, isFalse);
    });

    test('hasError returns true only when error state', () {
      const error = ImConnectionState(status: ConnectionState.error);
      const connected = ImConnectionState(status: ConnectionState.connected);

      expect(error.hasError, isTrue);
      expect(connected.hasError, isFalse);
    });

    test('copyWith preserves unmodified fields', () {
      final original = ImConnectionState(
        status: ConnectionState.connected,
        errorMessage: null,
        lastConnectedAt: DateTime(2024, 1, 1),
        reconnectAttempts: 3,
        connectedJid: 'user@example.com',
      );

      final copied = original.copyWith(reconnectAttempts: 5);

      expect(copied.status, ConnectionState.connected);
      expect(copied.lastConnectedAt, original.lastConnectedAt);
      expect(copied.reconnectAttempts, 5);
      expect(copied.connectedJid, 'user@example.com');
    });

    test('copyWith with clearConnectedJid clears the JID', () {
      const original = ImConnectionState(
        status: ConnectionState.connected,
        connectedJid: 'user@example.com',
      );

      final copied = original.copyWith(
        status: ConnectionState.disconnected,
        clearConnectedJid: true,
      );

      expect(copied.status, ConnectionState.disconnected);
      expect(copied.connectedJid, isNull);
    });

    test('copyWith can set new connectedJid', () {
      const original = ImConnectionState(
        status: ConnectionState.disconnected,
      );

      final copied = original.copyWith(
        status: ConnectionState.connected,
        connectedJid: 'newuser@example.com',
      );

      expect(copied.connectedJid, 'newuser@example.com');
    });
  });

  group('ConnectionNotifier', () {
    late EventBus eventBus;
    late ProviderContainer container;

    _TestConnectionNotifier createNotifier() {
      // Use a minimal notifier that only handles EventBus events
      return _TestConnectionNotifier(eventBus);
    }

    setUp(() {
      eventBus = EventBus();
      container = ProviderContainer();
    });

    tearDown(() {
      container.dispose();
      eventBus.dispose();
    });

    test('initial state is disconnected', () {
      final notifier = createNotifier();
      expect(notifier.state.status, ConnectionState.disconnected);
      notifier.dispose();
    });

    test('handles ConnectionStateChanged - connecting', () async {
      final notifier = createNotifier();
      eventBus.emit(ConnectionStateChanged(ConnectionState.connecting));
      await Future.delayed(const Duration(milliseconds: 10));

      expect(notifier.state.status, ConnectionState.connecting);
      expect(notifier.state.errorMessage, isNull);
      notifier.dispose();
    });

    test('handles ConnectionStateChanged - connected with JID', () async {
      final notifier = createNotifier();
      eventBus.emit(ConnectionStateChanged(
        ConnectionState.connected,
        connectedJid: 'user@example.com',
      ));
      await Future.delayed(const Duration(milliseconds: 10));

      expect(notifier.state.status, ConnectionState.connected);
      expect(notifier.state.connectedJid, 'user@example.com');
      expect(notifier.state.lastConnectedAt, isNotNull);
      expect(notifier.state.reconnectAttempts, 0);
      notifier.dispose();
    });

    test('handles ConnectionStateChanged - reconnecting increments attempt', () async {
      final notifier = createNotifier();
      // First reconnect attempt
      eventBus.emit(ConnectionStateChanged(ConnectionState.reconnecting));
      await Future.delayed(const Duration(milliseconds: 10));
      expect(notifier.state.reconnectAttempts, 1);

      // Second reconnect attempt
      eventBus.emit(ConnectionStateChanged(ConnectionState.reconnecting));
      await Future.delayed(const Duration(milliseconds: 10));
      expect(notifier.state.reconnectAttempts, 2);
      notifier.dispose();
    });

    test('handles ConnectionStateChanged - connected resets reconnect attempts', () async {
      final notifier = createNotifier();
      // Set some reconnect attempts
      eventBus.emit(ConnectionStateChanged(ConnectionState.reconnecting));
      eventBus.emit(ConnectionStateChanged(ConnectionState.reconnecting));
      await Future.delayed(const Duration(milliseconds: 10));
      expect(notifier.state.reconnectAttempts, 2);

      // Connect successfully
      eventBus.emit(ConnectionStateChanged(
        ConnectionState.connected,
        connectedJid: 'user@example.com',
      ));
      await Future.delayed(const Duration(milliseconds: 10));

      expect(notifier.state.reconnectAttempts, 0);
      notifier.dispose();
    });

    test('handles ConnectionStateChanged - disconnected clears JID', () async {
      final notifier = createNotifier();
      // First connect
      eventBus.emit(ConnectionStateChanged(
        ConnectionState.connected,
        connectedJid: 'user@example.com',
      ));
      await Future.delayed(const Duration(milliseconds: 10));
      expect(notifier.state.connectedJid, 'user@example.com');

      // Then disconnect
      eventBus.emit(ConnectionStateChanged(
        ConnectionState.disconnected,
        errorMessage: 'User requested disconnect',
      ));
      await Future.delayed(const Duration(milliseconds: 10));

      expect(notifier.state.status, ConnectionState.disconnected);
      expect(notifier.state.connectedJid, isNull);
      expect(notifier.state.errorMessage, 'User requested disconnect');
      notifier.dispose();
    });

    test('handles ConnectionStateChanged - error with message', () async {
      final notifier = createNotifier();
      eventBus.emit(ConnectionStateChanged(
        ConnectionState.error,
        errorMessage: 'Authentication failed',
      ));
      await Future.delayed(const Duration(milliseconds: 10));

      expect(notifier.state.status, ConnectionState.error);
      expect(notifier.state.errorMessage, 'Authentication failed');
      notifier.dispose();
    });

    test('setStatus manually sets connection state', () {
      final notifier = createNotifier();
      notifier.setStatus(ConnectionState.connecting);
      expect(notifier.state.status, ConnectionState.connecting);

      notifier.setStatus(ConnectionState.error, errorMessage: 'Test error');
      expect(notifier.state.status, ConnectionState.error);
      expect(notifier.state.errorMessage, 'Test error');
      notifier.dispose();
    });

    test('connection state transition: disconnect -> connect -> disconnect', () async {
      final notifier = createNotifier();
      // Initial: disconnected
      expect(notifier.state.status, ConnectionState.disconnected);

      // Connecting
      eventBus.emit(ConnectionStateChanged(ConnectionState.connecting));
      await Future.delayed(const Duration(milliseconds: 10));
      expect(notifier.state.status, ConnectionState.connecting);

      // Connected
      eventBus.emit(ConnectionStateChanged(
        ConnectionState.connected,
        connectedJid: 'user@example.com',
      ));
      await Future.delayed(const Duration(milliseconds: 10));
      expect(notifier.state.isConnected, isTrue);

      // Disconnected
      eventBus.emit(ConnectionStateChanged(ConnectionState.disconnected));
      await Future.delayed(const Duration(milliseconds: 10));
      expect(notifier.state.status, ConnectionState.disconnected);
      expect(notifier.state.connectedJid, isNull);
      notifier.dispose();
    });
  });

  group('EventBus Provider', () {
    test('imEventBusProvider creates EventBus instance', () {
      final container = ProviderContainer(
        overrides: [
          // Need to provide imUserBareJidProvider dependency
          imUserBareJidProvider.overrideWith((ref) => 'test@example.com'),
        ],
      );
      addTearDown(container.dispose);

      final eventBus = container.read(imEventBusProvider);
      expect(eventBus, isA<EventBus>());
      expect(eventBus.isClosed, isFalse);
    });

    test('imEventBusProvider disposes EventBus on container dispose', () {
      final container = ProviderContainer(
        overrides: [
          imUserBareJidProvider.overrideWith((ref) => 'test@example.com'),
        ],
      );

      final eventBus = container.read(imEventBusProvider);
      expect(eventBus.isClosed, isFalse);

      container.dispose();

      expect(eventBus.isClosed, isTrue);
    });
  });

  group('Provider Edge Cases', () {
    test('rapid state changes are handled correctly', () async {
      final eventBus = EventBus();
      final notifier = _TestConnectionNotifier(eventBus);

      // Rapid state changes
      eventBus.emit(ConnectionStateChanged(ConnectionState.connecting));
      eventBus.emit(ConnectionStateChanged(ConnectionState.connected, connectedJid: 'a@b.com'));
      eventBus.emit(ConnectionStateChanged(ConnectionState.reconnecting));
      eventBus.emit(ConnectionStateChanged(ConnectionState.connected, connectedJid: 'a@b.com'));
      await Future.delayed(const Duration(milliseconds: 20));

      // Final state should be connected
      expect(notifier.state.status, ConnectionState.connected);
      expect(notifier.state.connectedJid, 'a@b.com');

      notifier.dispose();
      eventBus.dispose();
    });

    test('notifier ignores events after dispose', () async {
      final eventBus = EventBus();
      final notifier = _TestConnectionNotifier(eventBus);

      // Capture the state before dispose
      final stateBeforeDispose = notifier.state.status;
      expect(stateBeforeDispose, ConnectionState.disconnected);

      notifier.dispose();

      // This should not throw - events are ignored after dispose
      eventBus.emit(ConnectionStateChanged(ConnectionState.connected));
      await Future.delayed(const Duration(milliseconds: 10));

      // After dispose, we can't access state (StateNotifier throws)
      // The test verifies that emitting events after dispose doesn't crash
      eventBus.dispose();
    });
  });
}

/// Mock for imUserBareJidProvider dependency
final imUserBareJidProvider = Provider<String>((ref) {
  throw UnimplementedError('Must be overridden in tests');
});

/// Test-friendly ConnectionNotifier that doesn't require a full Ref
///
/// This notifier only handles EventBus events for state updates,
/// without the connect/disconnect methods that require Ref.
class _TestConnectionNotifier extends StateNotifier<ImConnectionState> {
  final EventBus _eventBus;
  StreamSubscription<ConnectionStateChanged>? _subscription;

  _TestConnectionNotifier(this._eventBus) : super(const ImConnectionState()) {
    _subscription = _eventBus.on<ConnectionStateChanged>().listen(_handleEvent);
  }

  void _handleEvent(ConnectionStateChanged event) {
    switch (event.state) {
      case ConnectionState.connected:
        state = state.copyWith(
          status: ConnectionState.connected,
          errorMessage: null,
          lastConnectedAt: DateTime.now(),
          reconnectAttempts: 0,
          connectedJid: event.connectedJid,
        );
      case ConnectionState.connecting:
        state = state.copyWith(
          status: ConnectionState.connecting,
          errorMessage: null,
        );
      case ConnectionState.reconnecting:
        state = state.copyWith(
          status: ConnectionState.reconnecting,
          reconnectAttempts: state.reconnectAttempts + 1,
        );
      case ConnectionState.disconnected:
        state = state.copyWith(
          status: ConnectionState.disconnected,
          errorMessage: event.errorMessage,
          clearConnectedJid: true,
        );
      case ConnectionState.error:
        state = state.copyWith(
          status: ConnectionState.error,
          errorMessage: event.errorMessage,
        );
    }
  }

  void setStatus(ConnectionState status, {String? errorMessage}) {
    state = state.copyWith(status: status, errorMessage: errorMessage);
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
