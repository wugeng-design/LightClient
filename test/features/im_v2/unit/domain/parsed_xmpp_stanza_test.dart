import 'package:flutter_test/flutter_test.dart';
import 'package:arise_edx/features/im_v2/data/protocol/stanzas/parsed_xmpp_stanza.dart';
import 'package:arise_edx/features/im_v2/domain/entities/chat_state.dart';

void main() {
  group('ParsedXmppStanza', () {
    group('ParsedMessage', () {
      test('should create basic chat message', () {
        final message = ParsedMessage(
          id: 'msg-123',
          from: 'alice@example.com/resource',
          to: 'bob@example.com',
          type: 'chat',
          body: 'Hello Bob!',
        );

        expect(message.id, equals('msg-123'));
        expect(message.from, equals('alice@example.com/resource'));
        expect(message.to, equals('bob@example.com'));
        expect(message.type, equals('chat'));
        expect(message.body, equals('Hello Bob!'));
        expect(message.isError, isFalse);
        expect(message.isGroupChat, isFalse);
      });

      test('should create groupchat message with nickname', () {
        final message = ParsedMessage(
          id: 'msg-456',
          from: 'room@conference.example.com/Alice',
          to: 'bob@example.com',
          type: 'groupchat',
          body: 'Hello everyone!',
          senderNickname: 'Alice',
        );

        expect(message.isGroupChat, isTrue);
        expect(message.senderNickname, equals('Alice'));
      });

      test('should handle delayed message', () {
        final delayTime = DateTime(2025, 11, 18, 10, 0);
        final message = ParsedMessage(
          id: 'msg-789',
          from: 'alice@example.com',
          to: 'bob@example.com',
          type: 'chat',
          body: 'Offline message',
          delayedTimestamp: delayTime,
          delayReason: 'offline storage',
        );

        expect(message.isDelayed, isTrue);
        expect(message.delayedTimestamp, equals(delayTime));
        expect(message.effectiveTimestamp, equals(delayTime));
      });

      test('should identify correction message', () {
        final message = ParsedMessage(
          id: 'msg-new',
          from: 'alice@example.com',
          to: 'bob@example.com',
          type: 'chat',
          body: 'Corrected message',
          replaceId: 'msg-original',
        );

        expect(message.isCorrection, isTrue);
        expect(message.replaceId, equals('msg-original'));
      });

      test('should identify reply message', () {
        final message = ParsedMessage(
          id: 'msg-reply',
          from: 'bob@example.com',
          to: 'alice@example.com',
          type: 'chat',
          body: 'Re: your question',
          replyToId: 'msg-original',
        );

        expect(message.isReply, isTrue);
        expect(message.replyToId, equals('msg-original'));
      });

      test('should identify retraction message', () {
        final message = ParsedMessage(
          id: 'msg-retract',
          from: 'alice@example.com',
          to: 'bob@example.com',
          type: 'chat',
          retractedId: 'msg-123',
          retractReason: 'Sent by mistake',
        );

        expect(message.isRetraction, isTrue);
        expect(message.retractedId, equals('msg-123'));
      });

      test('should identify receipt message', () {
        final message = ParsedMessage(
          id: 'receipt-1',
          from: 'bob@example.com',
          to: 'alice@example.com',
          type: 'chat',
          receiptId: 'msg-123',
        );

        expect(message.isReceipt, isTrue);
        expect(message.receiptId, equals('msg-123'));
      });

      test('should identify marker message', () {
        final message = ParsedMessage(
          id: 'marker-1',
          from: 'bob@example.com',
          to: 'alice@example.com',
          type: 'chat',
          markerId: 'msg-123',
          markerType: 'displayed',
        );

        expect(message.isMarker, isTrue);
        expect(message.markerId, equals('msg-123'));
        expect(message.markerType, equals('displayed'));
      });

      test('should handle file transfer message', () {
        final message = ParsedMessage(
          id: 'msg-file',
          from: 'alice@example.com',
          to: 'bob@example.com',
          type: 'chat',
          body: 'Check out this photo!',
          fileUrl: 'https://upload.example.com/files/photo.jpg',
          fileName: 'photo.jpg',
          fileSize: 1024000,
          mimeType: 'image/jpeg',
          mediaWidth: 1920,
          mediaHeight: 1080,
        );

        expect(message.isFileTransfer, isTrue);
        expect(message.fileUrl, equals('https://upload.example.com/files/photo.jpg'));
        expect(message.fileName, equals('photo.jpg'));
        expect(message.fileSize, equals(1024000));
        expect(message.mimeType, equals('image/jpeg'));
      });

      test('should identify chat state only message', () {
        final message = ParsedMessage(
          id: 'state-1',
          from: 'alice@example.com',
          to: 'bob@example.com',
          type: 'chat',
          chatState: ChatState.composing,
        );

        expect(message.isChatStateOnly, isTrue);
        expect(message.chatState, equals(ChatState.composing));
      });

      test('should handle error message', () {
        final message = ParsedMessage(
          id: 'msg-error',
          from: 'bob@example.com',
          to: 'alice@example.com',
          type: 'error',
          errorType: 'cancel',
          errorCondition: 'recipient-unavailable',
          errorText: 'User is offline',
        );

        expect(message.isError, isTrue);
        expect(message.errorType, equals('cancel'));
        expect(message.errorCondition, equals('recipient-unavailable'));
      });

      test('should have meaningful toString', () {
        final message = ParsedMessage(
          id: 'msg-123',
          from: 'alice@example.com',
          to: 'bob@example.com',
          type: 'chat',
          body: 'Hello World!',
        );

        final str = message.toString();
        expect(str, contains('ParsedMessage'));
        expect(str, contains('msg-123'));
        expect(str, contains('alice@example.com'));
      });
    });

    group('ParsedPresence', () {
      test('should create available presence', () {
        final presence = ParsedPresence(
          from: 'alice@example.com/resource',
          show: 'chat',
          status: 'Available for chat',
          priority: 10,
        );

        expect(presence.from, equals('alice@example.com/resource'));
        expect(presence.show, equals('chat'));
        expect(presence.status, equals('Available for chat'));
        expect(presence.priority, equals(10));
        expect(presence.isOnline, isTrue);
        expect(presence.isUnavailable, isFalse);
      });

      test('should create unavailable presence', () {
        final presence = ParsedPresence(
          from: 'alice@example.com',
          type: 'unavailable',
        );

        expect(presence.type, equals('unavailable'));
        expect(presence.isOnline, isFalse);
        expect(presence.isUnavailable, isTrue);
      });

      test('should create subscription request', () {
        final presence = ParsedPresence(
          from: 'alice@example.com',
          to: 'bob@example.com',
          type: 'subscribe',
        );

        expect(presence.isSubscribeRequest, isTrue);
        expect(presence.type, equals('subscribe'));
      });

      test('should create subscription confirmation', () {
        final presence = ParsedPresence(
          from: 'bob@example.com',
          to: 'alice@example.com',
          type: 'subscribed',
        );

        expect(presence.isSubscribed, isTrue);
      });

      test('should handle unsubscribe', () {
        final presence = ParsedPresence(
          from: 'alice@example.com',
          to: 'bob@example.com',
          type: 'unsubscribe',
        );

        expect(presence.isUnsubscribe, isTrue);
      });

      test('should handle capabilities', () {
        final presence = ParsedPresence(
          from: 'alice@example.com/mobile',
          capsHash: 'sha-1',
          capsNode: 'http://example.com/client',
          capsVer: 'QgayPKawpkPSDYmwT/WM94uAlu0=',
        );

        expect(presence.hasCapabilities, isTrue);
        expect(presence.capsHash, equals('sha-1'));
        expect(presence.capsNode, equals('http://example.com/client'));
      });

      test('should handle photo update', () {
        final presence = ParsedPresence(
          from: 'alice@example.com',
          photoHash: 'sha1-hash-of-photo',
        );

        expect(presence.hasPhotoUpdate, isTrue);
        expect(presence.photoHash, equals('sha1-hash-of-photo'));
      });

      test('should handle MUC presence', () {
        final presence = ParsedPresence(
          from: 'room@conference.example.com/Alice',
          mucRole: 'participant',
          mucAffiliation: 'member',
          mucStatusCodes: [110],
        );

        expect(presence.isMucPresence, isTrue);
        expect(presence.mucRole, equals('participant'));
        expect(presence.mucAffiliation, equals('member'));
        expect(presence.isSelfPresence, isTrue);
      });

      test('should identify new room creation', () {
        final presence = ParsedPresence(
          from: 'room@conference.example.com/Alice',
          mucStatusCodes: [201],
        );

        expect(presence.isNewRoom, isTrue);
      });

      test('should identify kicked user', () {
        final presence = ParsedPresence(
          from: 'room@conference.example.com/Bob',
          type: 'unavailable',
          mucStatusCodes: [307],
        );

        expect(presence.isKicked, isTrue);
      });

      test('should have meaningful toString', () {
        final presence = ParsedPresence(
          from: 'alice@example.com',
          type: 'unavailable',
          show: 'away',
          status: 'Gone for lunch',
        );

        final str = presence.toString();
        expect(str, contains('ParsedPresence'));
        expect(str, contains('alice@example.com'));
        expect(str, contains('away'));
      });
    });

    group('ParsedIQ', () {
      test('ParsedPingIQ should identify request/response', () {
        final ping = ParsedPingIQ(id: 'ping1', type: 'get');
        expect(ping.isRequest, isTrue);
        expect(ping.isResponse, isFalse);

        final pong = ParsedPingIQ(id: 'ping1', type: 'result');
        expect(pong.isRequest, isFalse);
        expect(pong.isResponse, isTrue);
        expect(pong.isSuccess, isTrue);
      });

      test('ParsedVersionIQ should contain software info', () {
        final version = ParsedVersionIQ(
          id: 'version1',
          type: 'result',
          name: 'Exodus',
          version: '0.9.1',
          os: 'Windows',
        );

        expect(version.name, equals('Exodus'));
        expect(version.version, equals('0.9.1'));
        expect(version.os, equals('Windows'));
      });

      test('ParsedRosterIQ should contain roster items', () {
        final roster = ParsedRosterIQ(
          id: 'roster1',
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
            ),
          ],
          ver: 'ver7',
        );

        expect(roster.items, hasLength(2));
        expect(roster.items[0].xmppJid, equals('alice@example.com'));
        expect(roster.items[0].subscription, equals('both'));
        expect(roster.items[0].isRemove, isFalse);
        expect(roster.ver, equals('ver7'));
      });

      test('ParsedRosterItem should identify remove', () {
        final item = ParsedRosterItem(
          xmppJid: 'alice@example.com',
          subscription: 'remove',
        );

        expect(item.isRemove, isTrue);
      });

      test('ParsedDiscoInfoIQ should contain identities and features', () {
        final disco = ParsedDiscoInfoIQ(
          id: 'disco1',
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

        expect(disco.identities, hasLength(1));
        expect(disco.identities[0].category, equals('client'));
        expect(disco.features, hasLength(2));
        expect(disco.hasFeature('http://jabber.org/protocol/muc'), isTrue);
      });

      test('ParsedVCardIQ should contain user profile', () {
        final vcard = ParsedVCardIQ(
          id: 'vcard1',
          type: 'result',
          fullName: 'Alice Smith',
          nickname: 'Alice',
          email: 'alice@example.com',
          photoData: 'base64-encoded-photo',
          photoType: 'image/jpeg',
        );

        expect(vcard.fullName, equals('Alice Smith'));
        expect(vcard.nickname, equals('Alice'));
        expect(vcard.hasPhoto, isTrue);
      });

      test('ParsedBookmarksIQ should contain conference bookmarks', () {
        final bookmarks = ParsedBookmarksIQ(
          id: 'bookmarks1',
          type: 'result',
          conferences: [
            ConferenceBookmark(
              xmppJid: 'room@conference.example.com',
              name: 'Team Room',
              autojoin: true,
              nickname: 'Alice',
            ),
          ],
          urls: [],
        );

        expect(bookmarks.conferences, hasLength(1));
        expect(bookmarks.conferences[0].autojoin, isTrue);
      });

      test('ParsedErrorIQ should contain error info', () {
        final error = ParsedErrorIQ(
          id: 'req1',
          from: 'server.example.com',
          errorType: 'cancel',
          errorCondition: 'item-not-found',
          errorText: 'The item was not found',
        );

        expect(error.isError, isTrue);
        expect(error.errorType, equals('cancel'));
        expect(error.errorCondition, equals('item-not-found'));
        expect(error.errorText, equals('The item was not found'));
      });
    });

    group('sealed class pattern matching', () {
      test('should support exhaustive switch for top level', () {
        final stanza = ParsedMessage(
          id: 'test',
          from: 'a@b.com',
          to: 'c@d.com',
          type: 'chat',
          body: 'Hi',
        );

        final result = switch (stanza) {
          ParsedMessage() => 'message',
          ParsedPresence() => 'presence',
          ParsedVersionIQ() => 'version',
          ParsedLastActivityIQ() => 'last_activity',
          ParsedPingIQ() => 'ping',
          ParsedRosterIQ() => 'roster',
          ParsedDiscoInfoIQ() => 'disco_info',
          ParsedDiscoItemsIQ() => 'disco_items',
          ParsedVCardIQ() => 'vcard',
          ParsedMAMQueryIQ() => 'mam',
          ParsedBookmarksIQ() => 'bookmarks',
          ParsedFileUploadIQ() => 'file_upload',
          ParsedGenericIQ() => 'generic',
          ParsedErrorIQ() => 'error',
        };

        expect(result, equals('message'));
      });

      test('should extract fields in switch', () {
        final stanza = ParsedMessage(
          id: 'msg-123',
          from: 'alice@example.com',
          to: 'bob@example.com',
          type: 'chat',
          body: 'Hello',
        );

        final body = switch (stanza) {
          ParsedMessage(:final body) => body,
          _ => null,
        };

        expect(body, equals('Hello'));
      });

      test('should handle nested pattern matching', () {
        final stanza = ParsedRosterIQ(
          id: 'roster1',
          type: 'result',
          items: [
            ParsedRosterItem(
              xmppJid: 'alice@example.com',
              name: 'Alice',
              subscription: 'both',
            ),
          ],
        );

        final xmppJid = switch (stanza) {
          ParsedRosterIQ(items: [ParsedRosterItem(:final xmppJid), ...]) => xmppJid,
          _ => null,
        };

        expect(xmppJid, equals('alice@example.com'));
      });
    });

    group('stanza immutability', () {
      test('ParsedMessage fields should be final', () {
        final message = ParsedMessage(
          id: 'msg-123',
          from: 'alice@example.com',
          to: 'bob@example.com',
          type: 'chat',
          body: 'Hello',
        );

        // Fields are final, can't be reassigned
        expect(message.id, equals('msg-123'));
        expect(message.from, equals('alice@example.com'));
      });
    });
  });
}
