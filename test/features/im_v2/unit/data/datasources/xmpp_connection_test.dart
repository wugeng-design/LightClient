import 'package:flutter_test/flutter_test.dart';

import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/xmpp/xmpp_connection.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';

void main() {
  group('XmppConnection', () {
    late XmppConnection connection;
    late EventBus eventBus;

    setUp(() {
      eventBus = EventBus();
      connection = XmppConnection(eventBus: eventBus);
    });

    tearDown(() {
      connection.dispose();
      eventBus.dispose();
    });

    group('初始状态', () {
      test('应初始化为未连接状态', () {
        // Assert
        expect(connection.connectionState, ConnectionState.disconnected);
        expect(connection.isConnected, false);
        expect(connection.currentJid, isNull);
      });
    });

    group('事件流', () {
      test('应暴露 onMessage 事件流', () {
        // Assert
        expect(connection.onMessage, isA<Stream>());
      });

      test('应暴露 onPresence 事件流', () {
        // Assert
        expect(connection.onPresence, isA<Stream>());
      });

      test('应暴露 onIQ 事件流', () {
        // Assert
        expect(connection.onIQ, isA<Stream>());
      });
    });

    group('ConnectionState 事件', () {
      test('应在状态变化时发送事件', () async {
        // 目的：验证即使连接失败，也应该发送状态变化事件
        // 这对于 UI 显示连接进度非常重要

        // Arrange
        final events = <ConnectionStateChanged>[];
        eventBus.on<ConnectionStateChanged>().listen(events.add);

        // Act - 故意使用无效服务器地址触发连接失败
        // 但在失败之前应该先发送 connecting 状态
        try {
          await connection.connect(
            fullJid: 'test@server/resource',
            password: 'password',
            websocketUrl: 'wss://invalid.server/ws',
          );
        } catch (_) {
          // 预期会失败，忽略异常
        }

        // 等待事件处理
        await Future.delayed(const Duration(milliseconds: 50));

        // Assert - 验证在连接失败前发送了 connecting 状态事件
        expect(events.any((e) => e.state == ConnectionState.connecting), true);
      });
    });

    group('dispose', () {
      test('应正确清理资源', () {
        // Act
        connection.dispose();

        // Assert
        expect(connection.connectionState, ConnectionState.disconnected);
        expect(connection.currentJid, isNull);
      });

      test('多次调用 dispose 应安全', () {
        // Act
        connection.dispose();
        connection.dispose();

        // Assert - 没有异常
        expect(true, true);
      });
    });

    group('disconnect', () {
      test('未连接时调用 disconnect 应安全', () async {
        // Act
        await connection.disconnect();

        // Assert
        expect(connection.connectionState, ConnectionState.disconnected);
      });
    });

    group('重连逻辑', () {
      test('cancelReconnect 应取消重连计时器', () {
        // Act
        connection.cancelReconnect();

        // Assert - 没有异常
        expect(true, true);
      });

      test('未连接时调用 manualReconnect 应失败', () async {
        // Act & Assert
        // 没有保存凭证，应该失败（但不抛出异常，只是不执行）
        await connection.manualReconnect();

        // 仍然是 disconnected 状态
        expect(connection.connectionState, ConnectionState.disconnected);
      });
    });
  });
}
