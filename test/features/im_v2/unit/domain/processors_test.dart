import 'package:flutter_test/flutter_test.dart';
import 'package:arise_edx/features/im_v2/data/protocol/processors/message_processor.dart';
import 'package:arise_edx/features/im_v2/data/protocol/processors/presence_processor.dart';
import 'package:arise_edx/features/im_v2/data/protocol/processors/iq_processor.dart';
import 'package:arise_edx/features/im_v2/data/protocol/processors/stanza_processor.dart';
import 'package:arise_edx/features/im_v2/data/protocol/stanzas/parsed_xmpp_stanza.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import 'package:arise_edx/features/im_v2/domain/actions/persistence_action.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_message.dart';
import 'package:arise_edx/features/im_v2/domain/entities/chat_state.dart';

void main() {
  group('Processor', () {
    group('MessageProcessor', () {
      const currentUserJid = 'bob@example.com';
      late MessageProcessor processor;

      setUp(() {
        processor = MessageProcessor(currentUserJid);
      });

      test('should process normal chat message', () {
        final stanza = ParsedMessage(
          id: 'msg-1',
          from: 'alice@example.com',
          to: currentUserJid,
          type: 'chat',
          body: 'Hello Bob!',
        );

        final result = processor.process(stanza);

        expect(result.hasResults, isTrue);
        expect(result.events, hasLength(2)); // MessageReceived, ConversationUpdated
        // 优化后合并为 SaveMessageWithUnread + UpdateConversationMetadata
        expect(result.actions, hasLength(2));

        // 检查事件
        final event = result.events[0] as MessageReceived;
        expect(event.message.body, equals('Hello Bob!'));
        expect(event.message.isSentByMe, isFalse);

        // 检查操作
        expect(result.actions[0], isA<SaveMessageWithUnread>());
        expect(result.actions[1], isA<UpdateConversationMetadata>());
      });

      test('should process groupchat message', () {
        final stanza = ParsedMessage(
          id: 'msg-2',
          from: 'room@conference.example.com/Alice',
          to: currentUserJid,
          type: 'groupchat',
          body: 'Hello everyone!',
          senderNickname: 'Alice',
        );

        final result = processor.process(stanza);

        expect(result.hasResults, isTrue);
        final event = result.events[0] as MessageReceived;
        expect(event.message.senderNickname, equals('Alice'));
        expect(event.message.type, equals('groupchat'));
      });

      test('should process message from self', () {
        final stanza = ParsedMessage(
          id: 'msg-3',
          from: currentUserJid,
          to: 'alice@example.com',
          type: 'chat',
          body: 'Hello Alice!',
        );

        final result = processor.process(stanza);

        // 自己发送的消息不应该增加未读数
        expect(result.actions.whereType<IncrementUnreadCount>(), isEmpty);

        final event = result.events[0] as MessageReceived;
        expect(event.message.isSentByMe, isTrue);
        expect(event.message.status, equals(MessageStatus.sent));
      });

      test('should process receipt message', () {
        final stanza = ParsedMessage(
          id: 'receipt-1',
          from: 'alice@example.com',
          to: currentUserJid,
          type: 'chat',
          receiptId: 'msg-original',
        );

        final result = processor.process(stanza);

        expect(result.events, hasLength(1));
        expect(result.events[0], isA<MessageStatusUpdated>());
        expect(result.actions, hasLength(1));
        expect(result.actions[0], isA<UpdateMessageStatus>());

        final event = result.events[0] as MessageStatusUpdated;
        expect(event.messageId, equals('msg-original'));
        expect(event.newStatus, equals('delivered'));
      });

      test('should process chat marker (displayed)', () {
        final stanza = ParsedMessage(
          id: 'marker-1',
          from: 'alice@example.com',
          to: currentUserJid,
          type: 'chat',
          markerId: 'msg-123',
          markerType: 'displayed',
        );

        final result = processor.process(stanza);

        expect(result.events, hasLength(1));
        expect(result.events[0], isA<ChatMarkerReceived>());

        final event = result.events[0] as ChatMarkerReceived;
        expect(event.messageId, equals('msg-123'));
        expect(event.markerType, equals(ChatMarkerType.displayed));

        // displayed 标记应该更新消息状态为已读
        expect(result.actions, hasLength(1));
        expect(result.actions[0], isA<UpdateMessageStatus>());
      });

      test('should process message retraction', () {
        final stanza = ParsedMessage(
          id: 'retract-1',
          from: 'alice@example.com',
          to: currentUserJid,
          type: 'chat',
          retractedId: 'msg-to-retract',
        );

        final result = processor.process(stanza);

        expect(result.events, hasLength(1));
        expect(result.events[0], isA<MessageRetracted>());
        expect(result.actions, hasLength(1));
        expect(result.actions[0], isA<RetractMessage>());
      });

      test('should process chat state only', () {
        final stanza = ParsedMessage(
          id: 'state-1',
          from: 'alice@example.com',
          to: currentUserJid,
          type: 'chat',
          chatState: ChatState.composing,
        );

        final result = processor.process(stanza);

        expect(result.events, hasLength(1));
        expect(result.events[0], isA<ChatStateChanged>());

        final event = result.events[0] as ChatStateChanged;
        expect(event.conversationBareJid, equals('alice@example.com'));
        expect(event.state, equals(ChatState.composing));
      });

      test('should process message correction', () {
        final stanza = ParsedMessage(
          id: 'correction-1',
          from: 'alice@example.com',
          to: currentUserJid,
          type: 'chat',
          body: 'Corrected text',
          replaceId: 'msg-original',
        );

        final result = processor.process(stanza);

        expect(result.events, hasLength(1));
        expect(result.events[0], isA<MessageEdited>());
        expect(result.actions, hasLength(1));
        expect(result.actions[0], isA<UpdateMessageContent>());

        final event = result.events[0] as MessageEdited;
        expect(event.originalMessageId, equals('msg-original'));
        expect(event.newBody, equals('Corrected text'));
      });

      test('should process error message', () {
        final stanza = ParsedMessage(
          id: 'error-1',
          from: 'alice@example.com',
          to: currentUserJid,
          type: 'error',
          errorCondition: 'recipient-unavailable',
          errorText: 'User is offline',
        );

        final result = processor.process(stanza);

        expect(result.events, hasLength(1));
        expect(result.events[0], isA<MessageProcessingError>());

        final event = result.events[0] as MessageProcessingError;
        expect(event.errorCode, equals('recipient-unavailable'));
        expect(event.errorMessage, equals('User is offline'));
      });

      test('should process file transfer message', () {
        final stanza = ParsedMessage(
          id: 'file-1',
          from: 'alice@example.com',
          to: currentUserJid,
          type: 'chat',
          body: 'Check this image',
          fileUrl: 'https://example.com/image.jpg',
          fileName: 'image.jpg',
          fileSize: 102400,
          mimeType: 'image/jpeg',
        );

        final result = processor.process(stanza);

        expect(result.hasResults, isTrue);
        final event = result.events[0] as MessageReceived;
        expect(event.message.contentType, equals(MessageContentType.image));
        expect(event.message.media, isNotNull);
        expect(event.message.media!.fileUrl,
            equals('https://example.com/image.jpg'));
      });

      test('should process reply message', () {
        final stanza = ParsedMessage(
          id: 'reply-1',
          from: 'alice@example.com',
          to: currentUserJid,
          type: 'chat',
          body: 'Re: your question',
          replyToId: 'msg-original',
        );

        final result = processor.process(stanza);

        expect(result.hasResults, isTrue);
        final event = result.events[0] as MessageReceived;
        expect(event.message.reply, isNotNull);
        expect(event.message.reply!.replyToId, equals('msg-original'));
      });
    });

    group('PresenceProcessor', () {
      late PresenceProcessor processor;

      setUp(() {
        processor = PresenceProcessor();
      });

      test('should process online presence', () {
        final stanza = ParsedPresence(
          from: 'alice@example.com/mobile',
          show: 'chat',
          status: 'Available',
          priority: 10,
        );

        final result = processor.process(stanza);

        expect(result.events, hasLength(1));
        expect(result.events[0], isA<PresenceChanged>());
        expect(result.actions, hasLength(1));
        expect(result.actions[0], isA<SavePresence>());

        final event = result.events[0] as PresenceChanged;
        expect(event.userBareJid, equals('alice@example.com'));
        expect(event.presence.show, equals('chat'));
      });

      test('should process unavailable presence', () {
        final stanza = ParsedPresence(
          from: 'alice@example.com',
          type: 'unavailable',
        );

        final result = processor.process(stanza);

        expect(result.events, hasLength(1));
        expect(result.actions, hasLength(1));
        expect(result.actions[0], isA<DeletePresence>());
      });

      test('should process subscription request', () {
        final stanza = ParsedPresence(
          from: 'alice@example.com',
          type: 'subscribe',
        );

        final result = processor.process(stanza);

        expect(result.events, hasLength(1));
        expect(result.events[0], isA<PresenceChanged>());

        final event = result.events[0] as PresenceChanged;
        expect(event.presence.type, equals('subscribe'));
      });

      test('should process presence with avatar update', () {
        final stanza = ParsedPresence(
          from: 'alice@example.com',
          photoHash: 'abc123',
        );

        final result = processor.process(stanza);

        // 应该有 PresenceChanged 和 AvatarUpdated 两个事件
        expect(result.events.length, greaterThanOrEqualTo(1));
        expect(result.events.whereType<AvatarUpdated>(), isNotEmpty);

        final avatarEvent = result.events.whereType<AvatarUpdated>().first;
        expect(avatarEvent.avatarHash, equals('abc123'));
      });

      test('should process presence with capabilities', () {
        final stanza = ParsedPresence(
          from: 'alice@example.com/mobile',
          capsNode: 'http://example.com/client',
          capsVer: 'QgayPKawpkPSDYmwT',
          capsHash: 'sha-1',
        );

        final result = processor.process(stanza);

        expect(result.events.whereType<CapabilitiesDiscovered>(), isNotEmpty);

        final capsEvent =
            result.events.whereType<CapabilitiesDiscovered>().first;
        expect(capsEvent.node, equals('http://example.com/client'));
        expect(capsEvent.verificationString, equals('QgayPKawpkPSDYmwT'));
      });

      test('should process MUC presence - room created', () {
        final stanza = ParsedPresence(
          from: 'room@conference.example.com/Alice',
          mucRole: 'moderator',
          mucAffiliation: 'owner',
          mucStatusCodes: [201], // room created
        );

        final result = processor.process(stanza);

        expect(result.events, hasLength(1));
        expect(result.events[0], isA<GroupEventReceived>());

        final event = result.events[0] as GroupEventReceived;
        expect(event.groupEventType, equals(GroupEventType.roomCreated));
        expect(event.roomBareJid, equals('room@conference.example.com'));
      });

      test('should process MUC presence - member joined', () {
        final stanza = ParsedPresence(
          from: 'room@conference.example.com/Bob',
          mucRole: 'participant',
          mucAffiliation: 'member',
          mucJid: 'bob@example.com',
        );

        final result = processor.process(stanza);

        expect(result.events, hasLength(1));
        final event = result.events[0] as GroupEventReceived;
        expect(event.groupEventType, equals(GroupEventType.memberJoined));

        expect(result.actions.whereType<SaveGroupMember>(), isNotEmpty);
      });

      test('should process MUC presence - member kicked', () {
        final stanza = ParsedPresence(
          from: 'room@conference.example.com/Bob',
          mucStatusCodes: [307], // kicked
          mucJid: 'bob@example.com',
          mucRole: 'none', // Required to detect as MUC presence
          mucAffiliation: 'none',
        );

        final result = processor.process(stanza);

        expect(result.events, hasLength(1));
        final event = result.events[0] as GroupEventReceived;
        expect(event.groupEventType, equals(GroupEventType.memberKicked));

        expect(result.actions.whereType<DeleteGroupMember>(), isNotEmpty);
      });

      test('should process MUC presence - nickname changed', () {
        final stanza = ParsedPresence(
          from: 'room@conference.example.com/NewNick',
          mucStatusCodes: [303], // nickname change
          mucRole: 'participant',
          mucAffiliation: 'member',
        );

        final result = processor.process(stanza);

        expect(result.events, hasLength(1));
        final event = result.events[0] as GroupEventReceived;
        expect(event.groupEventType, equals(GroupEventType.nicknameChanged));
      });

      test('should process MUC presence - member left', () {
        final stanza = ParsedPresence(
          from: 'room@conference.example.com/Bob',
          type: 'unavailable',
          mucJid: 'bob@example.com',
          mucRole: 'none',
          mucAffiliation: 'none',
        );

        final result = processor.process(stanza);

        expect(result.events, hasLength(1));
        final event = result.events[0] as GroupEventReceived;
        expect(event.groupEventType, equals(GroupEventType.memberLeft));

        // Phase 27: 成员离开改为 SetGroupMemberOffline（根据 affiliation 决定是否删除）
        expect(result.actions.whereType<SetGroupMemberOffline>(), isNotEmpty);
      });
    });

    group('IQProcessor', () {
      late IQProcessor processor;

      setUp(() {
        processor = IQProcessor();
      });

      test('should skip IQ requests', () {
        final stanza = ParsedPingIQ(
          id: 'ping-1',
          type: 'get',
        );

        final result = processor.process(stanza);

        expect(result.isEmpty, isTrue);
      });

      test('should process roster IQ', () {
        final stanza = ParsedRosterIQ(
          id: 'roster-1',
          type: 'result',
          items: [
            ParsedRosterItem(
              xmppJid: 'alice@example.com',
              name: 'Alice',
              subscription: 'both',
              groups: ['Friends'],
            ),
            ParsedRosterItem(
              xmppJid: 'bob@example.com',
              subscription: 'from',
              groups: [],
            ),
          ],
          ver: 'ver7',
        );

        final result = processor.process(stanza);

        // 2 个 RosterUpdated + 1 个 RosterSyncCompleted
        expect(result.events, hasLength(3));
        expect(result.actions, hasLength(2));

        expect(result.events[0], isA<RosterUpdated>());
        expect(result.events[2], isA<RosterSyncCompleted>());
        expect(result.actions[0], isA<SaveRosterItem>());

        final event = result.events[0] as RosterUpdated;
        expect(event.updateType, equals(RosterUpdateType.contactUpdated));
        expect(event.contactBareJid, equals('alice@example.com'));
      });

      test('should process roster item removal', () {
        final stanza = ParsedRosterIQ(
          id: 'roster-2',
          type: 'result',
          items: [
            ParsedRosterItem(
              xmppJid: 'alice@example.com',
              subscription: 'remove',
              groups: [],
            ),
          ],
        );

        final result = processor.process(stanza);

        // 1 个 RosterUpdated + 1 个 RosterSyncCompleted
        expect(result.events, hasLength(2));
        final event = result.events[0] as RosterUpdated;
        expect(event.updateType, equals(RosterUpdateType.contactRemoved));

        expect(result.actions, hasLength(1));
        expect(result.actions[0], isA<DeleteRosterItem>());
      });

      test('should process disco info IQ', () {
        final stanza = ParsedDiscoInfoIQ(
          id: 'disco-1',
          from: 'alice@example.com',
          type: 'result',
          identities: [
            DiscoIdentity(
              category: 'client',
              type: 'pc',
              name: 'Exodus 0.9.1',
            ),
          ],
          features: [
            'http://jabber.org/protocol/disco#info',
            'http://jabber.org/protocol/muc',
          ],
        );

        final result = processor.process(stanza);

        expect(result.events, hasLength(1));
        expect(result.events[0], isA<ServiceDiscovered>());

        final event = result.events[0] as ServiceDiscovered;
        expect(event.userBareJid, equals('alice@example.com'));
        expect(event.identities, hasLength(1));
        expect(
            event.features, contains('http://jabber.org/protocol/muc'));
      });

      test('should process vCard IQ', () {
        final stanza = ParsedVCardIQ(
          id: 'vcard-1',
          from: 'alice@example.com',
          type: 'result',
          nickname: 'Alice',
          fullName: 'Alice Smith',
          email: 'alice@example.com',
          photoData: 'base64encodeddata',
        );

        final result = processor.process(stanza);

        expect(result.events, hasLength(1));
        expect(result.events[0], isA<VCardUpdated>());

        final event = result.events[0] as VCardUpdated;
        expect(event.userBareJid, equals('alice@example.com'));
        expect(event.nickname, equals('Alice'));
        expect(event.fullName, equals('Alice Smith'));
      });

      test('should process bookmarks IQ', () {
        final stanza = ParsedBookmarksIQ(
          id: 'bookmarks-1',
          type: 'result',
          conferences: [
            ConferenceBookmark(
              xmppJid: 'room1@conference.example.com',
              name: 'Room 1',
              autojoin: true,
            ),
            ConferenceBookmark(
              xmppJid: 'room2@conference.example.com',
              name: 'Room 2',
              autojoin: false,
            ),
          ],
          urls: [],
        );

        final result = processor.process(stanza);

        // 2 个 BookmarksUpdated + 1 个 BookmarksSyncCompleted
        expect(result.events, hasLength(3));
        expect(result.events[0], isA<BookmarksUpdated>());
        expect(result.events[1], isA<BookmarksUpdated>());
        expect(result.events[2], isA<BookmarksSyncCompleted>());

        final event1 = result.events[0] as BookmarksUpdated;
        expect(event1.updateType, equals(BookmarkUpdateType.added));
        expect(event1.roomJid, equals('room1@conference.example.com'));
        expect(event1.autoJoin, isTrue);

        // 每个书签生成 SaveGroupInfo + UpsertConversation，共 4 个 action
        expect(result.actions, hasLength(4));
        expect(result.actions[0], isA<SaveGroupInfo>());
        expect(result.actions[1], isA<UpsertConversation>());
        expect(result.actions[2], isA<SaveGroupInfo>());
        expect(result.actions[3], isA<UpsertConversation>());
      });

      test('should process ping IQ', () {
        final stanza = ParsedPingIQ(
          id: 'ping-1',
          from: 'server.example.com',
          type: 'result',
        );

        final result = processor.process(stanza);

        expect(result.events, hasLength(1));
        expect(result.events[0], isA<PingResult>());

        final event = result.events[0] as PingResult;
        expect(event.targetJid, equals('server.example.com'));
        expect(event.success, isTrue);
      });

      test('should process error IQ', () {
        final stanza = ParsedErrorIQ(
          id: 'req-1',
          from: 'server.example.com',
          errorType: 'cancel',
          errorCondition: 'item-not-found',
          errorText: 'The item was not found',
        );

        final result = processor.process(stanza);

        expect(result.events, hasLength(1));
        expect(result.events[0], isA<MessageProcessingError>());

        final event = result.events[0] as MessageProcessingError;
        expect(event.errorCode, equals('item-not-found'));
        expect(event.errorMessage, equals('The item was not found'));
      });
    });
  });
}
