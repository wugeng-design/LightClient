import 'package:flutter_test/flutter_test.dart';
import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';

void main() {
  group('JidHelper', () {
    group('parseJid', () {
      test('should parse bare JID with localpart', () {
        final result = JidHelper.parseJid('user@example.com');
        expect(result.jidLocalpart, equals('user'));
        expect(result.jidDomain, equals('example.com'));
        expect(result.jidResource, isNull);
      });

      test('should parse full JID with resource', () {
        final result = JidHelper.parseJid('user@example.com/mobile');
        expect(result.jidLocalpart, equals('user'));
        expect(result.jidDomain, equals('example.com'));
        expect(result.jidResource, equals('mobile'));
      });

      test('should parse domain-only JID', () {
        final result = JidHelper.parseJid('conference.example.com');
        expect(result.jidLocalpart, isNull);
        expect(result.jidDomain, equals('conference.example.com'));
        expect(result.jidResource, isNull);
      });

      test('should parse MUC occupant JID', () {
        final result = JidHelper.parseJid('room@conference.example.com/nickname');
        expect(result.jidLocalpart, equals('room'));
        expect(result.jidDomain, equals('conference.example.com'));
        expect(result.jidResource, equals('nickname'));
      });

      test('should handle complex resource with special characters', () {
        final result = JidHelper.parseJid('user@example.com/Mobile-v2.0');
        expect(result.jidResource, equals('Mobile-v2.0'));
      });

      test('should handle resource with @', () {
        final result = JidHelper.parseJid('user@example.com/email@device');
        expect(result.jidLocalpart, equals('user'));
        expect(result.jidDomain, equals('example.com'));
        expect(result.jidResource, equals('email@device'));
      });

      test('should throw on empty JID', () {
        expect(() => JidHelper.parseJid(''), throwsArgumentError);
      });

      test('should throw on empty localpart with @', () {
        expect(() => JidHelper.parseJid('@example.com'), throwsArgumentError);
      });

      test('should throw on empty domain with @', () {
        expect(() => JidHelper.parseJid('user@'), throwsArgumentError);
      });

      test('should throw on empty resource with /', () {
        expect(() => JidHelper.parseJid('user@example.com/'), throwsArgumentError);
      });
    });

    group('toBareJid', () {
      test('should return bare JID from full JID', () {
        expect(
          JidHelper.toBareJid('user@example.com/mobile'),
          equals('user@example.com'),
        );
      });

      test('should return same JID if already bare', () {
        expect(
          JidHelper.toBareJid('user@example.com'),
          equals('user@example.com'),
        );
      });

      test('should return domain-only JID as-is', () {
        expect(
          JidHelper.toBareJid('conference.example.com'),
          equals('conference.example.com'),
        );
      });

      test('should handle MUC room JID', () {
        expect(
          JidHelper.toBareJid('room@conference.example.com/nickname'),
          equals('room@conference.example.com'),
        );
      });
    });

    group('getJidDomain', () {
      test('should extract domain from bare JID', () {
        expect(JidHelper.getJidDomain('user@example.com'), equals('example.com'));
      });

      test('should extract domain from full JID', () {
        expect(
          JidHelper.getJidDomain('user@example.com/mobile'),
          equals('example.com'),
        );
      });

      test('should return domain-only JID', () {
        expect(
          JidHelper.getJidDomain('conference.example.com'),
          equals('conference.example.com'),
        );
      });
    });

    group('getJidLocalpart', () {
      test('should extract localpart', () {
        expect(JidHelper.getJidLocalpart('user@example.com'), equals('user'));
      });

      test('should return null for domain-only JID', () {
        expect(JidHelper.getJidLocalpart('conference.example.com'), isNull);
      });
    });

    group('getJidResource', () {
      test('should extract resource', () {
        expect(
          JidHelper.getJidResource('user@example.com/mobile'),
          equals('mobile'),
        );
      });

      test('should return null if no resource', () {
        expect(JidHelper.getJidResource('user@example.com'), isNull);
      });
    });

    group('hasJidResource', () {
      test('should return true for JID with resource', () {
        expect(JidHelper.hasJidResource('user@example.com/mobile'), isTrue);
      });

      test('should return false for bare JID', () {
        expect(JidHelper.hasJidResource('user@example.com'), isFalse);
      });
    });

    group('equalsFullJid', () {
      test('should match identical JIDs', () {
        expect(
          JidHelper.equalsFullJid('user@example.com', 'user@example.com'),
          isTrue,
        );
      });

      test('should be case-insensitive for localpart', () {
        expect(
          JidHelper.equalsFullJid('User@example.com', 'user@example.com'),
          isTrue,
        );
      });

      test('should be case-insensitive for domain', () {
        expect(
          JidHelper.equalsFullJid('user@Example.COM', 'user@example.com'),
          isTrue,
        );
      });

      test('should be case-sensitive for resource', () {
        expect(
          JidHelper.equalsFullJid('user@example.com/Mobile', 'user@example.com/mobile'),
          isFalse,
        );
      });

      test('should not match different JIDs', () {
        expect(
          JidHelper.equalsFullJid('user1@example.com', 'user2@example.com'),
          isFalse,
        );
      });

      test('should not match JID with and without resource', () {
        expect(
          JidHelper.equalsFullJid('user@example.com', 'user@example.com/mobile'),
          isFalse,
        );
      });
    });

    group('equalsBareJid', () {
      test('should match same bare JID with different resources', () {
        expect(
          JidHelper.equalsBareJid(
            'user@example.com/mobile',
            'user@example.com/desktop',
          ),
          isTrue,
        );
      });

      test('should match bare JID with full JID', () {
        expect(
          JidHelper.equalsBareJid('user@example.com', 'user@example.com/mobile'),
          isTrue,
        );
      });

      test('should be case-insensitive', () {
        expect(
          JidHelper.equalsBareJid('USER@example.com', 'user@EXAMPLE.com'),
          isTrue,
        );
      });

      test('should not match different users', () {
        expect(
          JidHelper.equalsBareJid('user1@example.com', 'user2@example.com'),
          isFalse,
        );
      });
    });

    group('isGroupJid', () {
      test('should identify conference subdomain', () {
        expect(JidHelper.isGroupJid('room@conference.example.com'), isTrue);
      });

      test('should identify muc subdomain', () {
        expect(JidHelper.isGroupJid('room@muc.example.com'), isTrue);
      });

      test('should identify room subdomain', () {
        expect(JidHelper.isGroupJid('room@room.example.com'), isTrue);
      });

      test('should be case-insensitive', () {
        expect(JidHelper.isGroupJid('room@CONFERENCE.example.com'), isTrue);
      });

      test('should not identify regular JID as group', () {
        expect(JidHelper.isGroupJid('user@example.com'), isFalse);
      });
    });

    group('isValidJid', () {
      test('should validate bare JID', () {
        expect(JidHelper.isValidJid('user@example.com'), isTrue);
      });

      test('should validate full JID', () {
        expect(JidHelper.isValidJid('user@example.com/mobile'), isTrue);
      });

      test('should validate domain-only JID', () {
        expect(JidHelper.isValidJid('example.com'), isTrue);
      });

      test('should reject empty string', () {
        expect(JidHelper.isValidJid(''), isFalse);
      });

      test('should reject multiple @', () {
        expect(JidHelper.isValidJid('user@@example.com'), isFalse);
      });

      test('should reject multiple /', () {
        expect(JidHelper.isValidJid('user@example.com//mobile'), isFalse);
      });

      test('should reject / before @', () {
        expect(JidHelper.isValidJid('user/resource@example.com'), isFalse);
      });

      test('should reject empty localpart', () {
        expect(JidHelper.isValidJid('@example.com'), isFalse);
      });

      test('should reject empty domain after @', () {
        expect(JidHelper.isValidJid('user@'), isFalse);
      });
    });

    group('buildFullJid', () {
      test('should build bare JID', () {
        expect(
          JidHelper.buildFullJid(jidLocalpart: 'user', jidDomain: 'example.com'),
          equals('user@example.com'),
        );
      });

      test('should build full JID', () {
        expect(
          JidHelper.buildFullJid(
            jidLocalpart: 'user',
            jidDomain: 'example.com',
            jidResource: 'mobile',
          ),
          equals('user@example.com/mobile'),
        );
      });

      test('should build domain-only JID', () {
        expect(
          JidHelper.buildFullJid(jidDomain: 'conference.example.com'),
          equals('conference.example.com'),
        );
      });

      test('should handle null localpart', () {
        expect(
          JidHelper.buildFullJid(jidDomain: 'example.com', jidResource: 'test'),
          equals('example.com/test'),
        );
      });

      test('should handle empty localpart as null', () {
        expect(
          JidHelper.buildFullJid(jidLocalpart: '', jidDomain: 'example.com'),
          equals('example.com'),
        );
      });

      test('should handle empty resource as null', () {
        expect(
          JidHelper.buildFullJid(jidLocalpart: 'user', jidDomain: 'example.com', jidResource: ''),
          equals('user@example.com'),
        );
      });

      test('should throw on empty domain', () {
        expect(() => JidHelper.buildFullJid(jidDomain: ''), throwsArgumentError);
      });
    });

    group('withJidResource', () {
      test('should add resource to bare JID', () {
        expect(
          JidHelper.withJidResource('user@example.com', 'mobile'),
          equals('user@example.com/mobile'),
        );
      });

      test('should replace existing resource', () {
        expect(
          JidHelper.withJidResource('user@example.com/desktop', 'mobile'),
          equals('user@example.com/mobile'),
        );
      });
    });

    group('withoutJidResource', () {
      test('should remove resource', () {
        expect(
          JidHelper.withoutJidResource('user@example.com/mobile'),
          equals('user@example.com'),
        );
      });

      test('should return same if no resource', () {
        expect(
          JidHelper.withoutJidResource('user@example.com'),
          equals('user@example.com'),
        );
      });
    });

    group('getNickname', () {
      test('should extract nickname from MUC occupant JID', () {
        expect(
          JidHelper.getNickname('room@conference.example.com/john'),
          equals('john'),
        );
      });

      test('should return null for room JID without nickname', () {
        expect(
          JidHelper.getNickname('room@conference.example.com'),
          isNull,
        );
      });
    });

    group('isOccupantFullJid', () {
      test('should identify MUC occupant', () {
        expect(
          JidHelper.isOccupantFullJid('room@conference.example.com/john'),
          isTrue,
        );
      });

      test('should not identify room without occupant', () {
        expect(
          JidHelper.isOccupantFullJid('room@conference.example.com'),
          isFalse,
        );
      });

      test('should not identify regular full JID', () {
        expect(
          JidHelper.isOccupantFullJid('user@example.com/mobile'),
          isFalse,
        );
      });
    });

    group('real-world scenarios', () {
      test('should handle conversation filtering like in repository', () {
        // 模拟 FakeImRepository 中的逻辑
        final message1ToJid = 'alice@example.com/mobile';
        final message1FromJid = 'me@example.com/desktop';

        // Simulate: when sent by me, use toJid; otherwise use fromJid
        String getConversationJid(bool isSentByMe) =>
            isSentByMe
                ? JidHelper.toBareJid(message1ToJid)
                : JidHelper.toBareJid(message1FromJid);

        final bareJid = getConversationJid(true);

        expect(bareJid, equals('alice@example.com'));
        expect(JidHelper.equalsBareJid(bareJid, 'alice@example.com'), isTrue);
      });

      test('should distinguish between 1:1 and group chats', () {
        final jid1 = 'alice@example.com';
        final jid2 = 'team@conference.example.com';

        expect(JidHelper.isGroupJid(jid1), isFalse);
        expect(JidHelper.isGroupJid(jid2), isTrue);
      });

      test('should handle multiple resources for same user', () {
        final mobile = 'user@example.com/mobile';
        final desktop = 'user@example.com/desktop';
        final web = 'user@example.com/web';

        expect(JidHelper.equalsBareJid(mobile, desktop), isTrue);
        expect(JidHelper.equalsBareJid(desktop, web), isTrue);
        expect(JidHelper.equalsFullJid(mobile, desktop), isFalse);
      });
    });
  });
}
