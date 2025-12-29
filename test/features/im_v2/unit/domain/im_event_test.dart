import 'package:flutter_test/flutter_test.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_message.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_presence.dart';
import 'package:arise_edx/features/im_v2/domain/entities/chat_state.dart';

void main() {
  group('IMEvent', () {
    group('MessageReceived', () {
      test('should create event with message', () {
        final message = ImMessage(
          id: 'msg-123',
          fromJid: 'alice@example.com',
          toJid: 'bob@example.com',
          body: 'Hello',
          timestamp: DateTime(2025, 11, 17, 10, 30),
          type: 'chat',
          isSentByMe: false,
        );

        final event = MessageReceived(message);

        expect(event.message, equals(message));
        expect(event.timestamp, equals(message.timestamp));
        expect(event.eventType, equals('MessageReceived'));
      });

      test('should provide meaningful toString', () {
        final message = ImMessage(
          id: 'msg-456',
          fromJid: 'alice@example.com',
          toJid: 'bob@example.com',
          body: 'Test',
          timestamp: DateTime.now(),
          type: 'chat',
          isSentByMe: false,
        );

        final event = MessageReceived(message);
        final str = event.toString();

        expect(str, contains('MessageReceived'));
        expect(str, contains('msg-456'));
        expect(str, contains('alice@example.com'));
      });
    });

    group('MessageStatusUpdated', () {
      test('should create event with status', () {
        final event = MessageStatusUpdated('msg-123', 'delivered');

        expect(event.messageId, equals('msg-123'));
        expect(event.newStatus, equals('delivered'));
        expect(event.errorMessage, isNull);
        expect(event.timestamp, isNotNull);
      });

      test('should include error message when provided', () {
        final event = MessageStatusUpdated(
          'msg-123',
          'failed',
          errorMessage: 'Network error',
        );

        expect(event.newStatus, equals('failed'));
        expect(event.errorMessage, equals('Network error'));
      });

      test('should have current timestamp', () {
        final before = DateTime.now();
        final event = MessageStatusUpdated('msg-123', 'sent');
        final after = DateTime.now();

        expect(event.timestamp.isAfter(before) || event.timestamp == before, isTrue);
        expect(event.timestamp.isBefore(after) || event.timestamp == after, isTrue);
      });
    });

    group('ConversationUpdated', () {
      test('should create event with jid only', () {
        final event = ConversationUpdated('alice@example.com');

        expect(event.conversationBareJid, equals('alice@example.com'));
        expect(event.lastMessagePreview, isNull);
        expect(event.unreadDelta, isNull);
      });

      test('should include optional fields', () {
        final event = ConversationUpdated(
          'alice@example.com',
          lastMessagePreview: 'Hello there!',
          unreadDelta: 1,
        );

        expect(event.lastMessagePreview, equals('Hello there!'));
        expect(event.unreadDelta, equals(1));
      });

      test('should support negative unread delta for mark as read', () {
        final event = ConversationUpdated(
          'alice@example.com',
          unreadDelta: -5,
        );

        expect(event.unreadDelta, equals(-5));
      });
    });

    group('ChatStateChanged', () {
      test('should create event with composing state', () {
        final event = ChatStateChanged('alice@example.com', ChatState.composing);

        expect(event.conversationBareJid, equals('alice@example.com'));
        expect(event.state, equals(ChatState.composing));
      });

      test('should handle all chat states', () {
        for (final state in ChatState.values) {
          final event = ChatStateChanged('user@example.com', state);
          expect(event.state, equals(state));
        }
      });
    });

    group('PresenceChanged', () {
      test('should create event with presence', () {
        final presence = ImPresence(
          from: 'alice@example.com',
          show: 'away',
          status: 'Be right back',
          priority: 5,
        );

        final event = PresenceChanged('alice@example.com', presence);

        expect(event.userBareJid, equals('alice@example.com'));
        expect(event.presence, equals(presence));
      });

      test('should provide meaningful toString', () {
        final presence = ImPresence(
          from: 'alice@example.com',
          show: 'dnd',
          status: 'Do not disturb',
          priority: 10,
        );

        final event = PresenceChanged('alice@example.com', presence);
        final str = event.toString();

        expect(str, contains('PresenceChanged'));
        expect(str, contains('dnd'));
        expect(str, contains('Do not disturb'));
      });
    });

    group('MessageEdited', () {
      test('should create event with new body', () {
        final event = MessageEdited('msg-123', 'Updated message');

        expect(event.originalMessageId, equals('msg-123'));
        expect(event.newBody, equals('Updated message'));
        expect(event.editedAt, isNotNull);
      });

      test('should use provided editedAt', () {
        final editTime = DateTime(2025, 11, 17, 10, 30);
        final event = MessageEdited('msg-123', 'Updated', editedAt: editTime);

        expect(event.editedAt, equals(editTime));
      });
    });

    group('MessageRetracted', () {
      test('should create event with message id', () {
        final event = MessageRetracted('msg-123');

        expect(event.messageId, equals('msg-123'));
        expect(event.timestamp, isNotNull);
      });
    });

    group('ConnectionStateChanged', () {
      test('should create event with state', () {
        final event = ConnectionStateChanged(ConnectionState.connected);

        expect(event.state, equals(ConnectionState.connected));
        expect(event.errorMessage, isNull);
      });

      test('should include error message for error state', () {
        final event = ConnectionStateChanged(
          ConnectionState.error,
          errorMessage: 'Authentication failed',
        );

        expect(event.state, equals(ConnectionState.error));
        expect(event.errorMessage, equals('Authentication failed'));
      });

      test('should handle all connection states', () {
        for (final state in ConnectionState.values) {
          final event = ConnectionStateChanged(state);
          expect(event.state, equals(state));
        }
      });
    });

    group('GroupEventReceived', () {
      test('should create event with room and type', () {
        final event = GroupEventReceived(
          'room@conference.example.com',
          GroupEventType.memberJoined,
          {'nickname': 'alice'},
        );

        expect(event.roomBareJid, equals('room@conference.example.com'));
        expect(event.groupEventType, equals(GroupEventType.memberJoined));
        expect(event.data['nickname'], equals('alice'));
      });

      test('should handle all group event types', () {
        for (final type in GroupEventType.values) {
          final event = GroupEventReceived('room@muc.example.com', type, {});
          expect(event.groupEventType, equals(type));
        }
      });
    });

    group('MessageProcessingError', () {
      test('should create error event', () {
        final event = MessageProcessingError(
          'PARSE_ERROR',
          'Invalid XML structure',
        );

        expect(event.errorCode, equals('PARSE_ERROR'));
        expect(event.errorMessage, equals('Invalid XML structure'));
        expect(event.messageId, isNull);
      });

      test('should include message id when provided', () {
        final event = MessageProcessingError(
          'DELIVERY_FAILED',
          'Recipient not found',
          messageId: 'msg-123',
        );

        expect(event.messageId, equals('msg-123'));
      });
    });

    group('sealed class pattern matching', () {
      test('should support exhaustive switch', () {
        final event = MessageReceived(
          ImMessage(
            id: 'test',
            fromJid: 'a@b.com',
            toJid: 'c@d.com',
            body: 'Hi',
            timestamp: DateTime.now(),
            type: 'chat',
            isSentByMe: false,
          ),
        );

        final result = switch (event) {
          MessageReceived() => 'received',
          MessageStatusUpdated() => 'status',
          ConversationUpdated() => 'conversation',
          ChatStateChanged() => 'chat_state',
          PresenceChanged() => 'presence',
          MessageEdited() => 'edited',
          MessageRetracted() => 'retracted',
          ConnectionStateChanged() => 'connection',
          GroupEventReceived() => 'group',
          MessageProcessingError() => 'error',
          GroupInvitationReceived() => 'invitation',
          RosterUpdated() => 'roster',
          FileUploadProgress() => 'upload',
          HistorySyncCompleted() => 'history',
          BookmarksUpdated() => 'bookmarks',
          StreamResumed() => 'stream',
          VCardUpdated() => 'vcard',
          AvatarUpdated() => 'avatar',
          LastActivityReceived() => 'last_activity',
          CapabilitiesDiscovered() => 'capabilities',
          ServiceDiscovered() => 'discovery',
          PubSubEventReceived() => 'pubsub',
          BlockListUpdated() => 'block',
          ChatMarkerReceived() => 'marker',
          PingResult() => 'ping',
          RegistrationResult() => 'registration',
          EncryptionStateChanged() => 'encryption',
          DeviceListUpdated() => 'device_list',
          PushNotificationRegistered() => 'push',
          AttentionReceived() => 'attention',
          UserTuneUpdated() => 'tune',
          BitsOfBinaryReceived() => 'bob',
          ExternalServiceDiscovered() => 'external',
          JingleSessionEvent() => 'jingle',
          DataFormReceived() => 'form',
        };

        expect(result, equals('received'));
      });

      test('should extract data in switch', () {
        final event = MessageStatusUpdated('msg-123', 'delivered');

        final messageId = switch (event) {
          MessageStatusUpdated(:final messageId) => messageId,
          _ => null,
        };

        expect(messageId, equals('msg-123'));
      });
    });

    group('event immutability', () {
      test('MessageReceived message should be final', () {
        final message = ImMessage(
          id: 'msg-123',
          fromJid: 'alice@example.com',
          toJid: 'bob@example.com',
          body: 'Hello',
          timestamp: DateTime.now(),
          type: 'chat',
          isSentByMe: false,
        );

        final event = MessageReceived(message);

        // message field is final, can't be reassigned
        expect(event.message.id, equals('msg-123'));
      });
    });
  });
}
