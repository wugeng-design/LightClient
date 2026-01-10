import 'package:flutter_test/flutter_test.dart';
import 'package:arise_edx/features/im_v2/data/protocol/processors/processor_registry.dart';
import 'package:arise_edx/features/im_v2/data/protocol/processors/message_processor.dart';
import 'package:arise_edx/features/im_v2/data/protocol/processors/presence_processor.dart';
import 'package:arise_edx/features/im_v2/data/protocol/processors/iq_processor.dart';
import 'package:arise_edx/features/im_v2/data/protocol/stanzas/parsed_xmpp_stanza.dart';

void main() {
  group('ProcessorRegistry', () {
    const currentUserJid = 'bob@example.com';
    late ProcessorRegistry registry;

    setUp(() {
      registry = ProcessorRegistry(
        messageProcessor: MessageProcessor(currentUserJid),
        presenceProcessor: PresenceProcessor(),
        iqProcessor: IQProcessor(),
      );
    });

    group('process', () {
      test('should route ParsedMessage to MessageProcessor', () {
        final stanza = ParsedMessage(
          id: 'msg-1',
          from: 'alice@example.com',
          to: currentUserJid,
          type: 'chat',
          body: 'Hello!',
        );

        final result = registry.process(stanza);

        expect(result.hasResults, isTrue);
        expect(result.events, isNotEmpty);
        // MessageProcessor 会产生 MessageReceived 和 ConversationUpdated 事件
      });

      test('should route ParsedPresence to PresenceProcessor', () {
        final stanza = ParsedPresence(
          from: 'alice@example.com',
          show: 'chat',
          status: 'Available',
        );

        final result = registry.process(stanza);

        expect(result.hasResults, isTrue);
        expect(result.events, isNotEmpty);
        expect(result.actions, isNotEmpty);
        // PresenceProcessor 会产生 PresenceChanged 事件和 SavePresence 操作
      });

      test('should route ParsedPingIQ to IQProcessor', () {
        final stanza = ParsedPingIQ(
          id: 'ping-1',
          from: 'server.example.com',
          type: 'result',
        );

        final result = registry.process(stanza);

        expect(result.hasResults, isTrue);
        expect(result.events, isNotEmpty);
        // IQProcessor 会产生 PingResult 事件
      });

      test('should route ParsedRosterIQ to IQProcessor', () {
        final stanza = ParsedRosterIQ(
          id: 'roster-1',
          type: 'result',
          items: [
            ParsedRosterItem(
              xmppJid: 'alice@example.com',
              subscription: 'both',
              groups: [],
            ),
          ],
        );

        final result = registry.process(stanza);

        expect(result.hasResults, isTrue);
        expect(result.events, isNotEmpty);
        expect(result.actions, isNotEmpty);
        // IQProcessor 会产生 RosterUpdated 事件和 SaveRosterItem 操作
      });

      test('should route ParsedDiscoInfoIQ to IQProcessor', () {
        final stanza = ParsedDiscoInfoIQ(
          id: 'disco-1',
          from: 'alice@example.com',
          type: 'result',
          identities: [
            DiscoIdentity(
              category: 'client',
              type: 'pc',
            ),
          ],
          features: ['http://jabber.org/protocol/disco#info'],
        );

        final result = registry.process(stanza);

        expect(result.hasResults, isTrue);
        expect(result.events, isNotEmpty);
        // IQProcessor 会产生 ServiceDiscovered 事件
      });

      test('should route ParsedErrorIQ to IQProcessor', () {
        final stanza = ParsedErrorIQ(
          id: 'error-1',
          from: 'server.example.com',
          errorType: 'cancel',
          errorCondition: 'item-not-found',
          errorText: 'Not found',
        );

        final result = registry.process(stanza);

        expect(result.hasResults, isTrue);
        expect(result.events, isNotEmpty);
        // IQProcessor 会产生 MessageProcessingError 事件
      });
    });

    group('canProcess', () {
      test('should return true for ParsedMessage', () {
        final stanza = ParsedMessage(
          id: 'msg-1',
          from: 'alice@example.com',
          to: currentUserJid,
          type: 'chat',
        );

        expect(registry.canProcess(stanza), isTrue);
      });

      test('should return true for ParsedPresence', () {
        final stanza = ParsedPresence(
          from: 'alice@example.com',
        );

        expect(registry.canProcess(stanza), isTrue);
      });

      test('should return true for ParsedIQ and its subtypes', () {
        final pingIQ = ParsedPingIQ(
          id: 'ping-1',
          type: 'get',
        );
        expect(registry.canProcess(pingIQ), isTrue);

        final rosterIQ = ParsedRosterIQ(
          id: 'roster-1',
          type: 'result',
          items: [],
        );
        expect(registry.canProcess(rosterIQ), isTrue);

        final discoIQ = ParsedDiscoInfoIQ(
          id: 'disco-1',
          type: 'result',
          identities: [],
          features: [],
        );
        expect(registry.canProcess(discoIQ), isTrue);
      });
    });

    group('getStanzaTypeName', () {
      test('should return "Message" for ParsedMessage', () {
        final stanza = ParsedMessage(
          id: 'msg-1',
          from: 'alice@example.com',
          to: currentUserJid,
          type: 'chat',
        );

        expect(registry.getStanzaTypeName(stanza), equals('Message'));
      });

      test('should return "Presence" for ParsedPresence', () {
        final stanza = ParsedPresence(
          from: 'alice@example.com',
        );

        expect(registry.getStanzaTypeName(stanza), equals('Presence'));
      });

      test('should return "IQ (type)" for ParsedIQ subtypes', () {
        final pingIQ = ParsedPingIQ(
          id: 'ping-1',
          type: 'get',
        );
        expect(
          registry.getStanzaTypeName(pingIQ),
          equals('IQ (ParsedPingIQ)'),
        );

        final rosterIQ = ParsedRosterIQ(
          id: 'roster-1',
          type: 'result',
          items: [],
        );
        expect(
          registry.getStanzaTypeName(rosterIQ),
          equals('IQ (ParsedRosterIQ)'),
        );
      });
    });
  });
}
