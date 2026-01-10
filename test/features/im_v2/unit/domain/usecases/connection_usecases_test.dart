/// 连接管理 UseCase 测试
///
/// Phase 7: 测试覆盖 - Phase 5 连接管理 UseCase
///
/// 测试范围：
/// - CheckConnectionStatusUseCase: 检查连接状态
/// - ReconnectUseCase: 手动触发重连
/// - HandleNetworkChangeUseCase: 处理网络变化
/// - HandleAppLifecycleUseCase: 处理应用生命周期
import 'dart:async';

import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/events/im_event_base.dart';
import 'package:arise_edx/features/im_v2/domain/core/use_case.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import 'package:arise_edx/features/im_v2/domain/repositories/connection_repository.dart';
import 'package:arise_edx/features/im_v2/domain/usecases/connection/connection_usecases.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mock ConnectionRepository for testing
class MockConnectionRepository implements ConnectionRepository {
  ConnectionState _currentState = ConnectionState.disconnected;
  bool _isConnected = false;
  String? _currentUserBareJid;
  bool shouldThrowOnReconnect = false;
  bool shouldThrowOnPing = false;
  bool pingResult = true;
  int pingCallCount = 0;
  int reconnectCallCount = 0;
  bool hasCredentials = true;

  final _stateController = StreamController<ConnectionStateChanged>.broadcast();

  void setConnected({required String userJid}) {
    _currentState = ConnectionState.connected;
    _isConnected = true;
    _currentUserBareJid = userJid;
  }

  void setDisconnected() {
    _currentState = ConnectionState.disconnected;
    _isConnected = false;
    _currentUserBareJid = null;
  }

  void setError() {
    _currentState = ConnectionState.error;
    _isConnected = false;
  }

  void reset() {
    _currentState = ConnectionState.disconnected;
    _isConnected = false;
    _currentUserBareJid = null;
    shouldThrowOnReconnect = false;
    shouldThrowOnPing = false;
    pingResult = true;
    pingCallCount = 0;
    reconnectCallCount = 0;
    hasCredentials = true;
  }

  void dispose() {
    _stateController.close();
  }

  @override
  ConnectionState get currentState => _currentState;

  @override
  bool get isConnected => _isConnected;

  @override
  String? get currentUserBareJid => _currentUserBareJid;

  @override
  Stream<ConnectionStateChanged> get onConnectionStateChanged =>
      _stateController.stream;

  @override
  Future<bool> ping({Duration timeout = const Duration(seconds: 5)}) async {
    pingCallCount++;
    if (shouldThrowOnPing) {
      throw Exception('Ping failed');
    }
    return pingResult;
  }

  @override
  Future<void> reconnect() async {
    reconnectCallCount++;
    if (!hasCredentials) {
      throw StateError('No credentials available');
    }
    if (shouldThrowOnReconnect) {
      throw Exception('Reconnect failed');
    }
    setConnected(userJid: 'user@example.com');
  }

  @override
  Future<void> connect(ConnectionCredentials credentials) async {
    setConnected(userJid: credentials.bareJid);
  }

  @override
  Future<void> disconnect() async {
    setDisconnected();
  }

  @override
  void setHeartbeatActiveMode() {}

  @override
  void setHeartbeatIdleMode() {}

  @override
  void enterLowPingTimeoutMode() {}

  @override
  void scheduleDelayedPing() {}

  @override
  void cancelDelayedPing() {}
}

/// Mock EventBus for testing
class MockEventBus implements EventBus {
  final List<IMEventBase> emittedEvents = [];
  final _controller = StreamController<IMEventBase>.broadcast();
  final Map<String, StreamSubscription<IMEventBase>> _subscriptions = {};

  void reset() {
    emittedEvents.clear();
  }

  @override
  void emit(IMEventBase event) {
    emittedEvents.add(event);
    if (!_controller.isClosed) {
      _controller.add(event);
    }
  }

  @override
  void emitAll(List<IMEventBase> events) {
    for (final event in events) {
      emit(event);
    }
  }

  @override
  Stream<T> on<T extends IMEventBase>() =>
      stream.where((event) => event is T).cast<T>();

  @override
  Stream<IMEventBase> get stream => _controller.stream;

  @override
  bool get isClosed => _controller.isClosed;

  @override
  int get subscriptionCount => _subscriptions.length;

  @override
  List<String> get subscriptionKeys => _subscriptions.keys.toList();

  @override
  void subscribe<T extends IMEventBase>(
      String key, void Function(T event) handler) {
    unsubscribe(key);
    final subscription = on<T>().listen(handler);
    _subscriptions[key] = subscription as StreamSubscription<IMEventBase>;
  }

  @override
  void unsubscribe(String key) {
    final subscription = _subscriptions.remove(key);
    subscription?.cancel();
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions.values) {
      subscription.cancel();
    }
    _subscriptions.clear();
    _controller.close();
  }
}

void main() {
  group('CheckConnectionStatusUseCase', () {
    late MockConnectionRepository repository;
    late CheckConnectionStatusUseCase useCase;

    setUp(() {
      repository = MockConnectionRepository();
      useCase = CheckConnectionStatusUseCase(repository);
    });

    test('returns disconnected status when not connected', () async {
      repository.setDisconnected();

      final result = await useCase.execute(
        const CheckConnectionStatusParams(),
      );

      expect(result.isSuccess, isTrue);
      result.onSuccess((status) {
        expect(status.isConnected, isFalse);
        expect(status.state, ConnectionState.disconnected);
        expect(status.userBareJid, isNull);
      });
    });

    test('returns connected status with user JID when connected', () async {
      repository.setConnected(userJid: 'user@example.com');

      final result = await useCase.execute(
        const CheckConnectionStatusParams(),
      );

      expect(result.isSuccess, isTrue);
      result.onSuccess((status) {
        expect(status.isConnected, isTrue);
        expect(status.state, ConnectionState.connected);
        expect(status.userBareJid, 'user@example.com');
      });
    });

    test('performs health check when requested and connected', () async {
      repository.setConnected(userJid: 'user@example.com');
      repository.pingResult = true;

      final result = await useCase.execute(
        const CheckConnectionStatusParams(includeHealthCheck: true),
      );

      expect(result.isSuccess, isTrue);
      expect(repository.pingCallCount, 1);
      result.onSuccess((status) {
        expect(status.isHealthy, isTrue);
        expect(status.latencyMs, isNotNull);
      });
    });

    test('skips health check when not connected', () async {
      repository.setDisconnected();

      final result = await useCase.execute(
        const CheckConnectionStatusParams(includeHealthCheck: true),
      );

      expect(result.isSuccess, isTrue);
      expect(repository.pingCallCount, 0);
      result.onSuccess((status) {
        expect(status.isHealthy, isNull);
        expect(status.latencyMs, isNull);
      });
    });

    test('handles ping failure gracefully', () async {
      repository.setConnected(userJid: 'user@example.com');
      repository.pingResult = false;

      final result = await useCase.execute(
        const CheckConnectionStatusParams(includeHealthCheck: true),
      );

      expect(result.isSuccess, isTrue);
      result.onSuccess((status) {
        expect(status.isHealthy, isFalse);
        expect(status.latencyMs, isNull);
      });
    });

    test('handles exception during status check', () async {
      repository.setConnected(userJid: 'user@example.com');
      repository.shouldThrowOnPing = true;

      final result = await useCase.execute(
        const CheckConnectionStatusParams(includeHealthCheck: true),
      );

      expect(result.isFailure, isTrue);
    });
  });

  group('ReconnectUseCase', () {
    late MockConnectionRepository repository;
    late ReconnectUseCase useCase;

    setUp(() {
      repository = MockConnectionRepository();
      useCase = ReconnectUseCase(repository);
    });

    test('successfully reconnects when disconnected', () async {
      repository.setDisconnected();

      final result = await useCase.execute(NoParams());

      expect(result.isSuccess, isTrue);
      expect(repository.reconnectCallCount, 1);
      expect(repository.isConnected, isTrue);
    });

    test('returns failure when already connected', () async {
      repository.setConnected(userJid: 'user@example.com');

      final result = await useCase.execute(NoParams());

      expect(result.isFailure, isTrue);
      expect(repository.reconnectCallCount, 0);
    });

    test('returns failure when no credentials available', () async {
      repository.setDisconnected();
      repository.hasCredentials = false;

      final result = await useCase.execute(NoParams());

      expect(result.isFailure, isTrue);
    });

    test('handles reconnect exception', () async {
      repository.setDisconnected();
      repository.shouldThrowOnReconnect = true;

      final result = await useCase.execute(NoParams());

      expect(result.isFailure, isTrue);
    });
  });

  group('HandleNetworkChangeUseCase', () {
    late MockEventBus eventBus;
    late MockConnectionRepository repository;
    late HandleNetworkChangeUseCase useCase;

    setUp(() {
      eventBus = MockEventBus();
      repository = MockConnectionRepository();
      useCase = HandleNetworkChangeUseCase(eventBus, repository);
    });

    test('emits NetworkRestoredEvent when network restored from disconnected',
        () async {
      repository.setDisconnected();

      final result = await useCase.execute(
        const NetworkChangeParams(
          isConnected: true,
          previouslyDisconnected: true,
        ),
      );

      expect(result.isSuccess, isTrue);
      result.onSuccess((networkResult) {
        expect(networkResult.eventEmitted, isTrue);
        expect(networkResult.needsReconnect, isTrue);
      });
      expect(eventBus.emittedEvents.length, 1);
      expect(eventBus.emittedEvents.first, isA<NetworkRestoredEvent>());
    });

    test('does not emit event when network was not previously disconnected',
        () async {
      repository.setConnected(userJid: 'user@example.com');

      final result = await useCase.execute(
        const NetworkChangeParams(
          isConnected: true,
          previouslyDisconnected: false,
        ),
      );

      expect(result.isSuccess, isTrue);
      result.onSuccess((networkResult) {
        expect(networkResult.eventEmitted, isFalse);
        expect(networkResult.needsReconnect, isFalse);
      });
      expect(eventBus.emittedEvents, isEmpty);
    });

    test('does not emit event when network disconnects', () async {
      final result = await useCase.execute(
        const NetworkChangeParams(
          isConnected: false,
          previouslyDisconnected: false,
        ),
      );

      expect(result.isSuccess, isTrue);
      result.onSuccess((networkResult) {
        expect(networkResult.eventEmitted, isFalse);
        expect(networkResult.needsReconnect, isFalse);
      });
      expect(eventBus.emittedEvents, isEmpty);
    });

    test('indicates reconnect needed when in error state', () async {
      repository.setError();

      final result = await useCase.execute(
        const NetworkChangeParams(
          isConnected: true,
          previouslyDisconnected: true,
        ),
      );

      expect(result.isSuccess, isTrue);
      result.onSuccess((networkResult) {
        expect(networkResult.needsReconnect, isTrue);
      });
    });
  });

  group('HandleAppLifecycleUseCase', () {
    late MockEventBus eventBus;
    late MockConnectionRepository repository;
    late HandleAppLifecycleUseCase useCase;

    setUp(() {
      eventBus = MockEventBus();
      repository = MockConnectionRepository();
      useCase = HandleAppLifecycleUseCase(eventBus, repository);
    });

    test('emits AppResumedEvent when resuming after long background time',
        () async {
      repository.setConnected(userJid: 'user@example.com');

      final result = await useCase.execute(
        AppLifecycleParams.resumed(
          backgroundDuration: const Duration(minutes: 5),
        ),
      );

      expect(result.isSuccess, isTrue);
      result.onSuccess((lifecycleResult) {
        expect(lifecycleResult.eventEmitted, isTrue);
        expect(lifecycleResult.connectionVerified, isNotNull);
      });
      expect(eventBus.emittedEvents.length, 1);
      expect(eventBus.emittedEvents.first, isA<AppResumedEvent>());
    });

    test('does not emit event for short background duration', () async {
      final result = await useCase.execute(
        AppLifecycleParams.resumed(
          backgroundDuration: const Duration(seconds: 10),
        ),
      );

      expect(result.isSuccess, isTrue);
      result.onSuccess((lifecycleResult) {
        expect(lifecycleResult.eventEmitted, isFalse);
        expect(lifecycleResult.connectionVerified, isNull);
      });
      expect(eventBus.emittedEvents, isEmpty);
    });

    test('does not emit event when paused', () async {
      final result = await useCase.execute(AppLifecycleParams.paused());

      expect(result.isSuccess, isTrue);
      result.onSuccess((lifecycleResult) {
        expect(lifecycleResult.eventEmitted, isFalse);
      });
      expect(eventBus.emittedEvents, isEmpty);
    });

    test('verifies connection when resuming and connected', () async {
      repository.setConnected(userJid: 'user@example.com');
      repository.pingResult = true;

      final result = await useCase.execute(
        AppLifecycleParams.resumed(
          backgroundDuration: const Duration(minutes: 1),
        ),
      );

      expect(result.isSuccess, isTrue);
      expect(repository.pingCallCount, 1);
      result.onSuccess((lifecycleResult) {
        expect(lifecycleResult.connectionVerified, isTrue);
      });
    });

    test('does not verify connection when not connected', () async {
      repository.setDisconnected();

      final result = await useCase.execute(
        AppLifecycleParams.resumed(
          backgroundDuration: const Duration(minutes: 1),
        ),
      );

      expect(result.isSuccess, isTrue);
      expect(repository.pingCallCount, 0);
      result.onSuccess((lifecycleResult) {
        expect(lifecycleResult.connectionVerified, isNull);
      });
    });

    test('does not emit event when no background duration provided', () async {
      final result = await useCase.execute(
        const AppLifecycleParams(state: AppLifecycleState.resumed),
      );

      expect(result.isSuccess, isTrue);
      result.onSuccess((lifecycleResult) {
        expect(lifecycleResult.eventEmitted, isFalse);
      });
    });
  });

  group('ConnectionStatusInfo', () {
    test('toString returns readable format', () {
      const info = ConnectionStatusInfo(
        state: ConnectionState.connected,
        isConnected: true,
        userBareJid: 'user@example.com',
        isHealthy: true,
        latencyMs: 50,
      );

      final str = info.toString();
      expect(str, contains('connected'));
      expect(str, contains('user@example.com'));
      expect(str, contains('50ms'));
    });
  });
}
