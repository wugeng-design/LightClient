/// IM v2 消息处理性能测试
///
/// Phase 7.7: 性能测试
///
/// 测试范围：
/// - 消息解析性能
/// - 消息创建性能
/// - 批量消息处理性能
/// - JID 解析性能
/// - EventBus 事件分发性能
import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import 'package:arise_edx/features/im_v2/core/utils/message_id_generator.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_message.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import 'package:flutter_test/flutter_test.dart';

/// 性能测试结果
class PerformanceResult {
  final String testName;
  final int iterations;
  final Duration totalDuration;
  final Duration warmupDuration;

  PerformanceResult({
    required this.testName,
    required this.iterations,
    required this.totalDuration,
    this.warmupDuration = Duration.zero,
  });

  double get avgMicroseconds =>
      totalDuration.inMicroseconds / iterations.toDouble();
  double get opsPerSecond => 1000000 / avgMicroseconds;

  @override
  String toString() {
    return '$testName: ${avgMicroseconds.toStringAsFixed(2)}µs/op '
        '(${opsPerSecond.toStringAsFixed(0)} ops/sec) '
        'total: ${totalDuration.inMilliseconds}ms';
  }
}

/// 运行性能测试
PerformanceResult runPerformanceTest(
  String name,
  void Function() operation, {
  int iterations = 10000,
  int warmupIterations = 1000,
}) {
  // Warmup phase
  final warmupStopwatch = Stopwatch()..start();
  for (var i = 0; i < warmupIterations; i++) {
    operation();
  }
  warmupStopwatch.stop();

  // Actual test
  final stopwatch = Stopwatch()..start();
  for (var i = 0; i < iterations; i++) {
    operation();
  }
  stopwatch.stop();

  return PerformanceResult(
    testName: name,
    iterations: iterations,
    totalDuration: stopwatch.elapsed,
    warmupDuration: warmupStopwatch.elapsed,
  );
}

void main() {
  group('Message Processing Performance', () {
    test('ImMessage creation performance', () {
      final result = runPerformanceTest(
        'ImMessage.create',
        () {
          ImMessage(
            id: 'msg_${DateTime.now().microsecondsSinceEpoch}',
            fromJid: 'sender@example.com',
            toJid: 'receiver@example.com',
            body: 'This is a test message body',
            timestamp: DateTime.now(),
            type: 'chat',
            isSentByMe: false,
            status: MessageStatus.delivered,
          );
        },
        iterations: 10000,
      );

      // 打印结果
      // ignore: avoid_print
      print(result);

      // 断言性能要求：每条消息创建应该 < 100µs
      expect(result.avgMicroseconds, lessThan(100),
          reason: 'Message creation should be < 100µs');
    });

    test('ImMessage copyWith performance', () {
      final message = ImMessage(
        id: 'msg_123',
        fromJid: 'sender@example.com',
        toJid: 'receiver@example.com',
        body: 'Original message',
        timestamp: DateTime.now(),
        type: 'chat',
        isSentByMe: true,
        status: MessageStatus.sending,
      );

      final result = runPerformanceTest(
        'ImMessage.copyWith',
        () {
          message.copyWith(
            status: MessageStatus.delivered,
            body: 'Updated message body',
          );
        },
        iterations: 10000,
      );

      // ignore: avoid_print
      print(result);

      // 断言性能要求：copyWith 应该 < 50µs
      expect(result.avgMicroseconds, lessThan(50),
          reason: 'copyWith should be < 50µs');
    });

    test('Batch message creation performance (1000 messages)', () {
      final stopwatch = Stopwatch()..start();
      final messages = <ImMessage>[];

      for (var i = 0; i < 1000; i++) {
        messages.add(ImMessage(
          id: 'msg_$i',
          fromJid: 'sender@example.com',
          toJid: 'receiver@example.com',
          body: 'Message #$i: This is test content for performance testing',
          timestamp: DateTime.now().add(Duration(milliseconds: i)),
          type: 'chat',
          isSentByMe: i.isEven,
          status: MessageStatus.delivered,
        ));
      }

      stopwatch.stop();

      // ignore: avoid_print
      print('Batch creation (1000 messages): ${stopwatch.elapsedMilliseconds}ms');
      // ignore: avoid_print
      print('Average per message: ${stopwatch.elapsedMicroseconds / 1000}µs');

      // 断言：1000 条消息创建应该 < 500ms
      expect(stopwatch.elapsedMilliseconds, lessThan(500),
          reason: 'Batch creation of 1000 messages should be < 500ms');
      expect(messages.length, equals(1000));
    });
  });

  group('JID Processing Performance', () {
    test('JID parsing performance', () {
      final result = runPerformanceTest(
        'JidHelper.toBareJid',
        () {
          JidHelper.toBareJid('user@example.com/resource');
        },
        iterations: 50000,
      );

      // ignore: avoid_print
      print(result);

      // JID 解析应该非常快 < 10µs
      expect(result.avgMicroseconds, lessThan(10),
          reason: 'JID parsing should be < 10µs');
    });

    test('JID validation performance', () {
      final testJids = [
        'user@example.com',
        'user@example.com/resource',
        'invalid-jid',
        'user@sub.domain.example.com/long-resource-name',
      ];

      final result = runPerformanceTest(
        'JidHelper.isValidJid',
        () {
          for (final jid in testJids) {
            JidHelper.isValidJid(jid);
          }
        },
        iterations: 10000,
      );

      // ignore: avoid_print
      print('${result.testName}: ${result.avgMicroseconds / testJids.length}µs per JID');

      // 每个 JID 验证应该 < 5µs
      expect(result.avgMicroseconds / testJids.length, lessThan(5),
          reason: 'JID validation should be < 5µs per JID');
    });

    test('Batch JID normalization performance', () {
      final jids = List.generate(
        1000,
        (i) => 'user$i@example.com/resource$i',
      );

      final stopwatch = Stopwatch()..start();
      final normalized = <String>[];

      for (final jid in jids) {
        normalized.add(JidHelper.toBareJid(jid));
      }

      stopwatch.stop();

      // ignore: avoid_print
      print('Normalize 1000 JIDs: ${stopwatch.elapsedMilliseconds}ms');

      // 1000 个 JID 标准化应该 < 100ms
      expect(stopwatch.elapsedMilliseconds, lessThan(100),
          reason: 'Normalizing 1000 JIDs should be < 100ms');
      expect(normalized.length, equals(1000));
    });
  });

  group('Message ID Generation Performance', () {
    test('UUID generation performance', () {
      final result = runPerformanceTest(
        'MessageIdGenerator.generate',
        () {
          MessageIdGenerator.generate();
        },
        iterations: 10000,
      );

      // ignore: avoid_print
      print(result);

      // UUID 生成使用 Random.secure()（加密安全），性能较慢但安全
      // 目标 < 500µs（考虑到加密安全的随机数生成）
      expect(result.avgMicroseconds, lessThan(500),
          reason: 'Secure UUID generation should be < 500µs');
    });

    test('Unique ID generation under high load', () {
      final ids = <String>{};
      final stopwatch = Stopwatch()..start();

      for (var i = 0; i < 10000; i++) {
        ids.add(MessageIdGenerator.generate());
      }

      stopwatch.stop();

      // ignore: avoid_print
      print('Generate 10000 unique IDs: ${stopwatch.elapsedMilliseconds}ms');

      // 所有 ID 应该唯一
      expect(ids.length, equals(10000),
          reason: 'All generated IDs should be unique');
      // 10000 个加密安全 ID 生成应该 < 5000ms
      expect(stopwatch.elapsedMilliseconds, lessThan(5000),
          reason: 'Generating 10000 secure IDs should be < 5000ms');
    });
  });

  group('EventBus Performance', () {
    test('Event emission performance', () {
      final eventBus = EventBus();
      addTearDown(eventBus.dispose);

      // 注册监听器
      eventBus.on<MessageReceived>().listen((_) {});

      final message = ImMessage(
        id: 'msg_test',
        fromJid: 'sender@example.com',
        toJid: 'receiver@example.com',
        body: 'Test message',
        timestamp: DateTime.now(),
        type: 'chat',
        isSentByMe: false,
        status: MessageStatus.sending,
      );

      final result = runPerformanceTest(
        'EventBus.emit',
        () {
          eventBus.emit(MessageReceived(message));
        },
        iterations: 10000,
      );

      // ignore: avoid_print
      print(result);

      // 事件发送应该 < 100µs
      expect(result.avgMicroseconds, lessThan(100),
          reason: 'Event emission should be < 100µs');
    });

    test('Multiple listeners performance', () {
      final eventBus = EventBus();
      addTearDown(eventBus.dispose);

      var listenersTriggered = 0;

      // 注册 10 个监听器
      for (var i = 0; i < 10; i++) {
        eventBus.on<MessageReceived>().listen((_) {
          listenersTriggered++;
        });
      }

      final message = ImMessage(
        id: 'msg_test',
        fromJid: 'sender@example.com',
        toJid: 'receiver@example.com',
        body: 'Test message',
        timestamp: DateTime.now(),
        type: 'chat',
        isSentByMe: false,
        status: MessageStatus.sending,
      );

      final stopwatch = Stopwatch()..start();

      for (var i = 0; i < 1000; i++) {
        eventBus.emit(MessageReceived(message));
      }

      stopwatch.stop();

      // ignore: avoid_print
      print('Emit 1000 events with 10 listeners: ${stopwatch.elapsedMilliseconds}ms');

      // 1000 事件 × 10 监听器应该 < 500ms
      expect(stopwatch.elapsedMilliseconds, lessThan(500),
          reason: '1000 events with 10 listeners should complete in < 500ms');
    });

    test('Event filtering performance', () {
      final eventBus = EventBus();
      addTearDown(eventBus.dispose);

      // 注册多种类型的监听器
      eventBus.on<MessageReceived>().listen((_) {});
      eventBus.on<ConnectionStateChanged>().listen((_) {});
      eventBus.on<PresenceChanged>().listen((_) {});

      final message = ImMessage(
        id: 'msg_test',
        fromJid: 'sender@example.com',
        toJid: 'receiver@example.com',
        body: 'Test message',
        timestamp: DateTime.now(),
        type: 'chat',
        isSentByMe: false,
        status: MessageStatus.sending,
      );

      final result = runPerformanceTest(
        'EventBus with type filtering',
        () {
          eventBus.emit(MessageReceived(message));
        },
        iterations: 10000,
      );

      // ignore: avoid_print
      print(result);

      // 类型过滤应该不影响性能太多 < 150µs
      expect(result.avgMicroseconds, lessThan(150),
          reason: 'Event emission with type filtering should be < 150µs');
    });
  });

  group('Memory Efficiency', () {
    test('Message object memory usage estimate', () {
      // 创建大量消息对象来估算内存使用
      final messages = <ImMessage>[];

      for (var i = 0; i < 10000; i++) {
        messages.add(ImMessage(
          id: 'msg_$i',
          fromJid: 'sender@example.com',
          toJid: 'receiver@example.com',
          body: 'Message content #$i with some reasonable length text',
          timestamp: DateTime.now(),
          type: 'chat',
          isSentByMe: i.isEven,
          status: MessageStatus.delivered,
        ));
      }

      // 这里我们只验证可以创建大量对象
      expect(messages.length, equals(10000));

      // ignore: avoid_print
      print('Successfully created 10000 message objects');
    });

    test('EventBus cleanup efficiency', () {
      final eventBus = EventBus();

      // 模拟创建和清理
      final stopwatch = Stopwatch()..start();

      for (var i = 0; i < 100; i++) {
        final subscription = eventBus.on<MessageReceived>().listen((_) {});
        subscription.cancel();
      }

      stopwatch.stop();

      // ignore: avoid_print
      print('100 subscribe/unsubscribe cycles: ${stopwatch.elapsedMilliseconds}ms');

      eventBus.dispose();

      // 应该在合理时间内完成
      expect(stopwatch.elapsedMilliseconds, lessThan(100),
          reason: '100 subscribe/unsubscribe cycles should be < 100ms');
    });
  });

  group('Performance Summary', () {
    test('Print performance summary', () {
      // ignore: avoid_print
      print('\n════════════════════════════════════════════════════════');
      // ignore: avoid_print
      print('IM v2 性能测试摘要');
      // ignore: avoid_print
      print('════════════════════════════════════════════════════════');
      // ignore: avoid_print
      print('');
      // ignore: avoid_print
      print('性能基准：');
      // ignore: avoid_print
      print('  • 消息创建：< 100µs/条');
      // ignore: avoid_print
      print('  • JID 解析：< 10µs/条');
      // ignore: avoid_print
      print('  • 安全 ID 生成：< 500µs/条 (使用 Random.secure())');
      // ignore: avoid_print
      print('  • 事件发送：< 100µs/条');
      // ignore: avoid_print
      print('');
      // ignore: avoid_print
      print('批量处理基准：');
      // ignore: avoid_print
      print('  • 1000 条消息创建：< 500ms');
      // ignore: avoid_print
      print('  • 1000 个 JID 标准化：< 100ms');
      // ignore: avoid_print
      print('  • 10000 个安全 ID 生成：< 5000ms');
      // ignore: avoid_print
      print('════════════════════════════════════════════════════════');
    });
  });
}
