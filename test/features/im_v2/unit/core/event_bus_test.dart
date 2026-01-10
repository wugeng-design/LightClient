import 'package:flutter_test/flutter_test.dart';

import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import 'package:arise_edx/features/im_v2/core/events/im_event_base.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_message.dart';
import 'package:arise_edx/features/im_v2/domain/entities/chat_state.dart';

void main() {
  group('EventBus', () {
    late EventBus eventBus;

    setUp(() {
      eventBus = EventBus();
    });

    tearDown(() {
      eventBus.dispose();
    });

    group('emit', () {
      test('应发送事件到流', () async {
        // Arrange
        final events = <IMEventBase>[];
        eventBus.stream.listen(events.add);

        // Act
        final event = MessageStatusUpdated('msg1', 'delivered');
        eventBus.emit(event);

        // 等待事件处理
        await Future.delayed(const Duration(milliseconds: 10));

        // Assert
        expect(events.length, 1);
        expect(events.first, event);
      });

      test('不应在关闭后发送事件', () async {
        // Arrange
        final events = <IMEventBase>[];
        eventBus.stream.listen(events.add);

        // Act
        eventBus.dispose();
        eventBus.emit(MessageStatusUpdated('msg1', 'delivered'));

        // 等待事件处理
        await Future.delayed(const Duration(milliseconds: 10));

        // Assert
        expect(events.isEmpty, true);
      });
    });

    group('emitAll', () {
      test('应按顺序发送多个事件', () async {
        // Arrange
        final events = <IMEventBase>[];
        eventBus.stream.listen(events.add);

        // Act
        final event1 = MessageStatusUpdated('msg1', 'delivered');
        final event2 = MessageStatusUpdated('msg2', 'read');
        final event3 = ChatStateChanged('user@server', ChatState.composing);
        eventBus.emitAll([event1, event2, event3]);

        // 等待事件处理
        await Future.delayed(const Duration(milliseconds: 10));

        // Assert
        expect(events.length, 3);
        expect(events[0], event1);
        expect(events[1], event2);
        expect(events[2], event3);
      });
    });

    group('on<T>', () {
      test('应只返回指定类型的事件', () async {
        // Arrange
        final statusEvents = <MessageStatusUpdated>[];
        eventBus.on<MessageStatusUpdated>().listen(statusEvents.add);

        // Act
        eventBus.emit(MessageStatusUpdated('msg1', 'delivered'));
        eventBus.emit(ChatStateChanged('user@server', ChatState.composing));
        eventBus.emit(MessageStatusUpdated('msg2', 'read'));

        // 等待事件处理
        await Future.delayed(const Duration(milliseconds: 10));

        // Assert
        expect(statusEvents.length, 2);
        expect(statusEvents[0].messageId, 'msg1');
        expect(statusEvents[1].messageId, 'msg2');
      });

      test('应支持多个类型过滤器', () async {
        // Arrange
        final statusEvents = <MessageStatusUpdated>[];
        final stateEvents = <ChatStateChanged>[];
        eventBus.on<MessageStatusUpdated>().listen(statusEvents.add);
        eventBus.on<ChatStateChanged>().listen(stateEvents.add);

        // Act
        eventBus.emit(MessageStatusUpdated('msg1', 'delivered'));
        eventBus.emit(ChatStateChanged('user@server', ChatState.composing));

        // 等待事件处理
        await Future.delayed(const Duration(milliseconds: 10));

        // Assert
        expect(statusEvents.length, 1);
        expect(stateEvents.length, 1);
      });
    });

    group('stream', () {
      test('应支持多个订阅者', () async {
        // Arrange
        final subscriber1 = <IMEventBase>[];
        final subscriber2 = <IMEventBase>[];
        eventBus.stream.listen(subscriber1.add);
        eventBus.stream.listen(subscriber2.add);

        // Act
        final event = MessageStatusUpdated('msg1', 'delivered');
        eventBus.emit(event);

        // 等待事件处理
        await Future.delayed(const Duration(milliseconds: 10));

        // Assert
        expect(subscriber1.length, 1);
        expect(subscriber2.length, 1);
      });

      test('应支持取消订阅', () async {
        // Arrange
        final events = <IMEventBase>[];
        final subscription = eventBus.stream.listen(events.add);

        // Act
        eventBus.emit(MessageStatusUpdated('msg1', 'delivered'));
        await Future.delayed(const Duration(milliseconds: 10));

        await subscription.cancel();

        eventBus.emit(MessageStatusUpdated('msg2', 'read'));
        await Future.delayed(const Duration(milliseconds: 10));

        // Assert
        expect(events.length, 1);
        expect((events.first as MessageStatusUpdated).messageId, 'msg1');
      });
    });

    group('isClosed', () {
      test('应在关闭前返回 false', () {
        expect(eventBus.isClosed, false);
      });

      test('应在关闭后返回 true', () {
        eventBus.dispose();
        expect(eventBus.isClosed, true);
      });
    });

    group('MessageReceived 事件', () {
      test('应正确发送消息接收事件', () async {
        // Arrange
        final events = <MessageReceived>[];
        eventBus.on<MessageReceived>().listen(events.add);

        // 创建测试消息
        final message = ImMessage(
          id: 'msg1',
          fromJid: 'alice@server',
          toJid: 'bob@server',
          body: 'Hello',
          timestamp: DateTime.now(),
          type: 'chat',
        );

        // Act
        eventBus.emit(MessageReceived(message));

        // 等待事件处理
        await Future.delayed(const Duration(milliseconds: 10));

        // Assert
        expect(events.length, 1);
        expect(events.first.message.id, 'msg1');
        expect(events.first.message.body, 'Hello');
      });
    });

    group('ConversationUpdated 事件', () {
      test('应正确发送会话更新事件', () async {
        // Arrange
        final events = <ConversationUpdated>[];
        eventBus.on<ConversationUpdated>().listen(events.add);

        // Act
        eventBus.emit(ConversationUpdated(
          'alice@server',
          lastMessagePreview: 'Hello',
          unreadDelta: 1,
        ));

        // 等待事件处理
        await Future.delayed(const Duration(milliseconds: 10));

        // Assert
        expect(events.length, 1);
        expect(events.first.conversationBareJid, 'alice@server');
        expect(events.first.lastMessagePreview, 'Hello');
        expect(events.first.unreadDelta, 1);
      });
    });
  });
}
