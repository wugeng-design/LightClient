import 'package:flutter_test/flutter_test.dart';
import 'package:arise_edx/features/im_v2/domain/actions/persistence_action.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_message.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_presence.dart';

void main() {
  group('PersistenceAction', () {
    group('Message Actions', () {
      test('SaveMessage should create action with message', () {
        final message = ImMessage(
          id: 'msg-123',
          fromJid: 'alice@example.com',
          toJid: 'bob@example.com',
          body: 'Hello',
          timestamp: DateTime(2025, 11, 18, 10, 0),
          type: 'chat',
          isSentByMe: false,
        );

        final action = SaveMessage(message);

        expect(action.message, equals(message));
        expect(action.toString(), contains('SaveMessage'));
        expect(action.toString(), contains('msg-123'));
      });

      test('UpdateMessageStatus should create action with status', () {
        final action = UpdateMessageStatus(
          messageId: 'msg-456',
          newStatus: MessageStatus.delivered,
        );

        expect(action.messageId, equals('msg-456'));
        expect(action.newStatus, equals(MessageStatus.delivered));
        expect(action.errorMessage, isNull);
        expect(action.toString(), contains('delivered'));
      });

      test('UpdateMessageStatus should include error message', () {
        final action = UpdateMessageStatus(
          messageId: 'msg-789',
          newStatus: MessageStatus.failed,
          errorMessage: 'Network error',
        );

        expect(action.newStatus, equals(MessageStatus.failed));
        expect(action.errorMessage, equals('Network error'));
      });

      test('MarkMessageAsRead should create action', () {
        final action = MarkMessageAsRead('msg-123');

        expect(action.messageId, equals('msg-123'));
        expect(action.toString(), contains('msg-123'));
      });

      test('MarkConversationAsRead should create action', () {
        final action = MarkConversationAsRead('alice@example.com');

        expect(action.conversationBareJid, equals('alice@example.com'));
        expect(action.toString(), contains('alice@example.com'));
      });

      test('UpdateMessageContent should create action', () {
        final editTime = DateTime(2025, 11, 18, 10, 30);
        final action = UpdateMessageContent(
          messageId: 'msg-123',
          newBody: 'Updated message',
          editedAt: editTime,
        );

        expect(action.messageId, equals('msg-123'));
        expect(action.newBody, equals('Updated message'));
        expect(action.editedAt, equals(editTime));
      });

      test('RetractMessage should create action', () {
        final action = RetractMessage('msg-123');

        expect(action.messageId, equals('msg-123'));
        expect(action.toString(), contains('RetractMessage'));
      });

      test('DeleteMessage should create action', () {
        final action = DeleteMessage('msg-123');

        expect(action.messageId, equals('msg-123'));
        expect(action.toString(), contains('DeleteMessage'));
      });

      test('DeleteConversationMessages should create action', () {
        final action = DeleteConversationMessages('alice@example.com');

        expect(action.conversationBareJid, equals('alice@example.com'));
        expect(action.toString(), contains('alice@example.com'));
      });
    });

    group('Conversation Actions', () {
      test('UpdateConversationMetadata should create action with all fields',
          () {
        final lastTime = DateTime(2025, 11, 18, 10, 0);
        final action = UpdateConversationMetadata(
          conversationBareJid: 'alice@example.com',
          lastMessagePreview: 'Hello there!',
          lastMessageTime: lastTime,
          unreadCount: 5,
        );

        expect(action.conversationBareJid, equals('alice@example.com'));
        expect(action.lastMessagePreview, equals('Hello there!'));
        expect(action.lastMessageTime, equals(lastTime));
        expect(action.unreadCount, equals(5));
        expect(action.toString(), contains('unread: 5'));
      });

      test('UpdateConversationMetadata should work with partial fields', () {
        final action = UpdateConversationMetadata(
          conversationBareJid: 'bob@example.com',
          unreadCount: 0,
        );

        expect(action.conversationBareJid, equals('bob@example.com'));
        expect(action.lastMessagePreview, isNull);
        expect(action.lastMessageTime, isNull);
        expect(action.unreadCount, equals(0));
      });

      test('IncrementUnreadCount should create action with delta', () {
        final action = IncrementUnreadCount('alice@example.com', delta: 3);

        expect(action.conversationBareJid, equals('alice@example.com'));
        expect(action.delta, equals(3));
        expect(action.toString(), contains('delta: 3'));
      });

      test('IncrementUnreadCount should default to delta 1', () {
        final action = IncrementUnreadCount('bob@example.com');

        expect(action.delta, equals(1));
      });

      test('DeleteConversation should create action', () {
        final action = DeleteConversation('alice@example.com');

        expect(action.conversationBareJid, equals('alice@example.com'));
        expect(action.toString(), contains('DeleteConversation'));
      });
    });

    group('Presence Actions', () {
      test('SavePresence should create action with presence', () {
        final presence = ImPresence(
          from: 'alice@example.com',
          show: 'away',
          status: 'Be right back',
          priority: 5,
        );

        final action = SavePresence(presence);

        expect(action.presence, equals(presence));
        expect(action.toString(), contains('alice@example.com'));
      });

      test('DeletePresence should create action', () {
        final action = DeletePresence('alice@example.com');

        expect(action.userBareJid, equals('alice@example.com'));
        expect(action.toString(), contains('alice@example.com'));
      });
    });

    group('Roster Actions', () {
      test('SaveRosterItem should create action', () {
        final item = RosterItem(
          contactBareJid: 'alice@example.com',
          name: 'Alice',
          subscription: 'both',
          groups: ['Friends', 'Colleagues'],
        );

        final action = SaveRosterItem(item);

        expect(action.item.contactBareJid, equals('alice@example.com'));
        expect(action.item.name, equals('Alice'));
        expect(action.item.subscription, equals('both'));
        expect(action.item.groups, hasLength(2));
        expect(action.toString(), contains('alice@example.com'));
      });

      test('RosterItem should serialize to JSON', () {
        final item = RosterItem(
          contactBareJid: 'bob@example.com',
          name: 'Bob',
          subscription: 'to',
          groups: ['Work'],
        );

        final json = item.toJson();

        expect(json['jid'], equals('bob@example.com'));
        expect(json['name'], equals('Bob'));
        expect(json['subscription'], equals('to'));
        expect(json['groups'], equals(['Work']));
      });

      test('RosterItem should omit null name in JSON', () {
        final item = RosterItem(
          contactBareJid: 'carol@example.com',
          subscription: 'none',
        );

        final json = item.toJson();

        expect(json.containsKey('name'), isFalse);
        expect(json['jid'], equals('carol@example.com'));
      });

      test('DeleteRosterItem should create action', () {
        final action = DeleteRosterItem('alice@example.com');

        expect(action.contactBareJid, equals('alice@example.com'));
        expect(action.toString(), contains('alice@example.com'));
      });

      test('UpdateRosterItemName should create action', () {
        final action = UpdateRosterItemName('alice@example.com', 'Alice Smith');

        expect(action.contactBareJid, equals('alice@example.com'));
        expect(action.name, equals('Alice Smith'));
        expect(action.toString(), contains('Alice Smith'));
      });
    });

    group('Group Actions', () {
      test('SaveGroupInfo should create action', () {
        final info = GroupInfo(
          roomBareJid: 'room@conference.example.com',
          name: 'Team Room',
          subject: 'Daily Standup',
          description: 'Our team chat',
          memberCount: 10,
        );

        final action = SaveGroupInfo(info);

        expect(action.info.roomBareJid, equals('room@conference.example.com'));
        expect(action.info.name, equals('Team Room'));
        expect(action.info.subject, equals('Daily Standup'));
        expect(action.info.memberCount, equals(10));
        expect(action.toString(), contains('room@conference.example.com'));
      });

      test('GroupInfo should serialize to JSON', () {
        final info = GroupInfo(
          roomBareJid: 'room@muc.example.com',
          name: 'Test Room',
          memberCount: 5,
        );

        final json = info.toJson();

        expect(json['roomBareJid'], equals('room@muc.example.com'));
        expect(json['name'], equals('Test Room'));
        expect(json['memberCount'], equals(5));
        expect(json.containsKey('subject'), isFalse);
        expect(json.containsKey('description'), isFalse);
      });

      test('SaveGroupMember should create action', () {
        final member = GroupMember(
          roomBareJid: 'room@conference.example.com',
          memberBareJid: 'alice@example.com',
          nickname: 'Alice',
          role: 'participant',
          affiliation: 'member',
        );

        final action = SaveGroupMember(member);

        expect(action.member.roomBareJid, equals('room@conference.example.com'));
        expect(action.member.memberBareJid, equals('alice@example.com'));
        expect(action.member.nickname, equals('Alice'));
        expect(action.member.role, equals('participant'));
        expect(action.member.affiliation, equals('member'));
      });

      test('GroupMember should serialize to JSON', () {
        final member = GroupMember(
          roomBareJid: 'room@muc.example.com',
          memberBareJid: 'bob@example.com',
          role: 'moderator',
          affiliation: 'admin',
        );

        final json = member.toJson();

        expect(json['roomBareJid'], equals('room@muc.example.com'));
        expect(json['memberBareJid'], equals('bob@example.com'));
        expect(json['role'], equals('moderator'));
        expect(json['affiliation'], equals('admin'));
        expect(json.containsKey('nickname'), isFalse);
      });

      test('DeleteGroupMember should create action', () {
        final action = DeleteGroupMember(
          'room@conference.example.com',
          'alice@example.com',
        );

        expect(action.roomBareJid, equals('room@conference.example.com'));
        expect(action.memberBareJid, equals('alice@example.com'));
        expect(action.toString(), contains('alice@example.com'));
      });

      test('DeleteGroup should create action', () {
        final action = DeleteGroup('room@conference.example.com');

        expect(action.roomBareJid, equals('room@conference.example.com'));
        expect(action.toString(), contains('DeleteGroup'));
      });
    });

    group('Batch Actions', () {
      test('BatchActions should create action with multiple actions', () {
        final actions = [
          SaveMessage(ImMessage(
            id: 'msg-1',
            fromJid: 'alice@example.com',
            toJid: 'bob@example.com',
            body: 'Hello',
            timestamp: DateTime.now(),
            type: 'chat',
            isSentByMe: false,
          )),
          IncrementUnreadCount('alice@example.com'),
          UpdateConversationMetadata(
            conversationBareJid: 'alice@example.com',
            unreadCount: 1,
          ),
        ];

        final batchAction = BatchActions(actions);

        expect(batchAction.actions, hasLength(3));
        expect(batchAction.actions[0], isA<SaveMessage>());
        expect(batchAction.actions[1], isA<IncrementUnreadCount>());
        expect(batchAction.actions[2], isA<UpdateConversationMetadata>());
        expect(batchAction.toString(), contains('count: 3'));
      });

      test('BatchActions should work with empty list', () {
        final batchAction = BatchActions([]);

        expect(batchAction.actions, isEmpty);
      });
    });

    group('sealed class pattern matching', () {
      test('should support exhaustive switch', () {
        final action = SaveMessage(ImMessage(
          id: 'test',
          fromJid: 'a@b.com',
          toJid: 'c@d.com',
          body: 'Hi',
          timestamp: DateTime.now(),
          type: 'chat',
          isSentByMe: false,
        ));

        final result = switch (action) {
          SaveMessage() => 'save_message',
          UpdateMessageStatus() => 'update_status',
          MarkMessageAsRead() => 'mark_read',
          MarkConversationAsRead() => 'mark_conversation_read',
          UpdateMessageContent() => 'update_content',
          RetractMessage() => 'retract',
          DeleteMessage() => 'delete_message',
          DeleteConversationMessages() => 'delete_conversation_messages',
          UpdateConversationMetadata() => 'update_metadata',
          IncrementUnreadCount() => 'increment_unread',
          DeleteConversation() => 'delete_conversation',
          SavePresence() => 'save_presence',
          DeletePresence() => 'delete_presence',
          SaveRosterItem() => 'save_roster',
          DeleteRosterItem() => 'delete_roster',
          UpdateRosterItemName() => 'update_roster_name',
          SaveGroupInfo() => 'save_group_info',
          SaveGroupMember() => 'save_group_member',
          DeleteGroupMember() => 'delete_group_member',
          DeleteGroup() => 'delete_group',
          BatchActions() => 'batch',
        };

        expect(result, equals('save_message'));
      });

      test('should extract data in switch', () {
        final action = UpdateMessageStatus(
          messageId: 'msg-123',
          newStatus: MessageStatus.delivered,
        );

        final messageId = switch (action) {
          UpdateMessageStatus(:final messageId) => messageId,
          _ => null,
        };

        expect(messageId, equals('msg-123'));
      });

      test('should extract nested data in switch', () {
        final item = RosterItem(
          contactBareJid: 'alice@example.com',
          name: 'Alice',
          subscription: 'both',
        );
        final action = SaveRosterItem(item);

        final contactBareJid = switch (action) {
          SaveRosterItem(:final item) => item.contactBareJid,
          _ => null,
        };

        expect(contactBareJid, equals('alice@example.com'));
      });
    });

    group('action immutability', () {
      test('SaveMessage action should be immutable', () {
        final message = ImMessage(
          id: 'msg-123',
          fromJid: 'alice@example.com',
          toJid: 'bob@example.com',
          body: 'Hello',
          timestamp: DateTime.now(),
          type: 'chat',
          isSentByMe: false,
        );

        final action = SaveMessage(message);

        // Fields are final, can't be reassigned
        expect(action.message.id, equals('msg-123'));
      });
    });
  });
}
