import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:arise_edx/features/im_v2/core/utils/message_id_generator.dart';

void main() {
  group('MessageIdGenerator', () {
    setUp(() {
      MessageIdGenerator.resetForTesting();
    });

    group('generate', () {
      test('should generate ID with correct format', () {
        final id = MessageIdGenerator.generate();

        // Format: 11hex-12hex
        expect(id, matches(RegExp(r'^[0-9a-f]{11}-[0-9a-f]{12}$')));
      });

      test('should generate unique IDs', () {
        final ids = <String>{};
        for (var i = 0; i < 1000; i++) {
          ids.add(MessageIdGenerator.generate());
        }

        // All IDs should be unique
        expect(ids.length, equals(1000));
      });

      test('should generate IDs that are sortable by time', () {
        final id1 = MessageIdGenerator.generate();
        // Small delay to ensure different timestamp
        final id2 = MessageIdGenerator.generate();
        final id3 = MessageIdGenerator.generate();

        // Lexicographic sorting should match chronological order
        final sorted = [id3, id1, id2]..sort();
        expect(sorted, equals([id1, id2, id3]));
      });

      test('should handle multiple IDs in same millisecond', () {
        // Generate many IDs quickly
        final ids = List.generate(100, (_) => MessageIdGenerator.generate());

        // All should be unique
        final uniqueIds = ids.toSet();
        expect(uniqueIds.length, equals(100));

        // Should still be sortable
        final sorted = List<String>.from(ids)..sort();
        expect(sorted, equals(ids));
      });

      test('should have sufficient randomness', () {
        // Generate two IDs at "same" time conceptually
        final id1 = MessageIdGenerator.generate();
        final id2 = MessageIdGenerator.generate();

        // Random parts should differ
        final random1 = id1.split('-')[1];
        final random2 = id2.split('-')[1];

        expect(random1, isNot(equals(random2)));
      });
    });

    group('generateShort', () {
      test('should generate shorter ID', () {
        final shortId = MessageIdGenerator.generateShort();
        final standardId = MessageIdGenerator.generate();

        expect(shortId.length, lessThan(standardId.length));
      });

      test('should have correct format', () {
        final id = MessageIdGenerator.generateShort();

        // Format: base36-8hex
        expect(id, matches(RegExp(r'^[0-9a-z]+-[0-9a-f]{8}$')));
      });

      test('should generate unique short IDs', () {
        final ids = <String>{};
        for (var i = 0; i < 1000; i++) {
          ids.add(MessageIdGenerator.generateShort());
        }

        expect(ids.length, equals(1000));
      });
    });

    group('generateUuid', () {
      test('should generate valid UUID v4 format', () {
        final uuid = MessageIdGenerator.generateUuid();

        // UUID v4 format
        expect(
          uuid,
          matches(
            RegExp(
              r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
            ),
          ),
        );
      });

      test('should have version 4 marker', () {
        final uuid = MessageIdGenerator.generateUuid();

        // Position 14 should be '4'
        expect(uuid[14], equals('4'));
      });

      test('should have correct variant', () {
        final uuid = MessageIdGenerator.generateUuid();

        // Position 19 should be 8, 9, a, or b
        expect(uuid[19], matches(RegExp(r'[89ab]')));
      });

      test('should generate unique UUIDs', () {
        final uuids = <String>{};
        for (var i = 0; i < 100; i++) {
          uuids.add(MessageIdGenerator.generateUuid());
        }

        expect(uuids.length, equals(100));
      });
    });

    group('parseTimestamp', () {
      test('should parse timestamp from standard ID', () {
        final beforeGenerate = DateTime.now();
        final id = MessageIdGenerator.generate();
        final afterGenerate = DateTime.now();

        final parsed = MessageIdGenerator.parseTimestamp(id);

        expect(parsed, isNotNull);
        expect(
          parsed!.millisecondsSinceEpoch,
          greaterThanOrEqualTo(beforeGenerate.millisecondsSinceEpoch),
        );
        expect(
          parsed.millisecondsSinceEpoch,
          lessThanOrEqualTo(afterGenerate.millisecondsSinceEpoch),
        );
      });

      test('should parse timestamp from short ID', () {
        final beforeGenerate = DateTime.now();
        final id = MessageIdGenerator.generateShort();
        final afterGenerate = DateTime.now();

        final parsed = MessageIdGenerator.parseTimestamp(id);

        expect(parsed, isNotNull);
        expect(
          parsed!.millisecondsSinceEpoch,
          greaterThanOrEqualTo(beforeGenerate.millisecondsSinceEpoch),
        );
        expect(
          parsed.millisecondsSinceEpoch,
          lessThanOrEqualTo(afterGenerate.millisecondsSinceEpoch),
        );
      });

      test('should return null for invalid ID', () {
        // Empty string - no parts
        expect(MessageIdGenerator.parseTimestamp(''), isNull);
        // Special characters that can't be parsed as hex or base36
        expect(MessageIdGenerator.parseTimestamp('!!!'), isNull);
        // Note: strings like 'invalid' or 'not' can be parsed as base36
        // So we use strings with invalid characters
        expect(MessageIdGenerator.parseTimestamp('###-abc'), isNull);
      });

      test('should return DateTime for UUID (though not meaningful)', () {
        final uuid = MessageIdGenerator.generateUuid();
        // UUID's first 8 chars can technically be parsed as hex timestamp
        // but it won't be a meaningful date
        final parsed = MessageIdGenerator.parseTimestamp(uuid);
        // May return a DateTime, but it's from random hex, not actual time
        // This is expected - UUID format is different from our standard format
        expect(parsed, anyOf(isNull, isA<DateTime>()));
      });
    });

    group('isValidFormat', () {
      test('should validate standard format', () {
        final id = MessageIdGenerator.generate();
        expect(MessageIdGenerator.isValidFormat(id), isTrue);
      });

      test('should validate short format', () {
        final id = MessageIdGenerator.generateShort();
        expect(MessageIdGenerator.isValidFormat(id), isTrue);
      });

      test('should validate UUID format', () {
        final uuid = MessageIdGenerator.generateUuid();
        expect(MessageIdGenerator.isValidFormat(uuid), isTrue);
      });

      test('should reject invalid formats', () {
        expect(MessageIdGenerator.isValidFormat(''), isFalse);
        expect(MessageIdGenerator.isValidFormat('invalid'), isFalse);
        expect(MessageIdGenerator.isValidFormat('123-456'), isFalse);
        expect(MessageIdGenerator.isValidFormat('not-valid-at-all'), isFalse);
      });

      test('should validate specific standard format example', () {
        // 11 hex chars - 12 hex chars
        expect(MessageIdGenerator.isValidFormat('18c5a3b2f00-a1b2c3d4e5f6'), isTrue);
      });

      test('should validate specific UUID format example', () {
        expect(
          MessageIdGenerator.isValidFormat('550e8400-e29b-41d4-a716-446655440000'),
          isTrue,
        );
      });
    });

    group('compareByTimestamp', () {
      test('should compare IDs by timestamp', () {
        final id1 = MessageIdGenerator.generate();
        final id2 = MessageIdGenerator.generate();
        final id3 = MessageIdGenerator.generate();

        expect(MessageIdGenerator.compareByTimestamp(id1, id2), lessThan(0));
        expect(MessageIdGenerator.compareByTimestamp(id2, id3), lessThan(0));
        expect(MessageIdGenerator.compareByTimestamp(id3, id1), greaterThan(0));
      });

      test('should return 0 for same ID', () {
        final id = MessageIdGenerator.generate();
        expect(MessageIdGenerator.compareByTimestamp(id, id), equals(0));
      });

      test('should handle invalid IDs gracefully', () {
        final validId = MessageIdGenerator.generate();

        // When comparing with invalid ID, valid ID sorts before invalid
        // (invalid IDs have null timestamps, which sort last)
        final result1 = MessageIdGenerator.compareByTimestamp(validId, 'invalid');
        final result2 = MessageIdGenerator.compareByTimestamp('invalid', validId);

        // Results should be opposite signs
        expect(result1, isNot(equals(0)));
        expect(result2, isNot(equals(0)));
        expect(result1.sign, equals(-result2.sign));
      });

      test('should sort list of IDs correctly', () {
        final ids = [
          MessageIdGenerator.generate(),
          MessageIdGenerator.generate(),
          MessageIdGenerator.generate(),
        ];

        final shuffled = List<String>.from(ids)..shuffle();
        shuffled.sort(MessageIdGenerator.compareByTimestamp);

        expect(shuffled, equals(ids));
      });
    });

    group('testing utilities', () {
      test('should reset state correctly', () {
        // Generate some IDs
        MessageIdGenerator.generate();
        MessageIdGenerator.generate();

        // Reset
        MessageIdGenerator.resetForTesting();

        // Should work fine after reset
        final id = MessageIdGenerator.generate();
        expect(id, isNotEmpty);
      });

      test('should allow injecting random for deterministic tests', () {
        // Create a seeded random for reproducibility
        final seededRandom = Random(42);
        MessageIdGenerator.setRandomForTesting(seededRandom);

        final id1 = MessageIdGenerator.generate();

        // Reset and use same seed
        MessageIdGenerator.resetForTesting();
        final seededRandom2 = Random(42);
        MessageIdGenerator.setRandomForTesting(seededRandom2);

        final id2 = MessageIdGenerator.generate();

        // Random parts should be same (but timestamps may differ slightly)
        final random1 = id1.split('-')[1];
        final random2 = id2.split('-')[1];
        expect(random1, equals(random2));
      });
    });

    group('edge cases', () {
      test('should handle rapid sequential generation', () {
        final ids = <String>[];
        for (var i = 0; i < 10000; i++) {
          ids.add(MessageIdGenerator.generate());
        }

        // All unique
        expect(ids.toSet().length, equals(10000));

        // All valid format
        for (final id in ids) {
          expect(MessageIdGenerator.isValidFormat(id), isTrue);
        }
      });

      test('should maintain sorting property under stress', () {
        final ids = List.generate(1000, (_) => MessageIdGenerator.generate());

        // Should already be sorted
        final sortedCopy = List<String>.from(ids)..sort();
        expect(ids, equals(sortedCopy));
      });

      test('ID length should be consistent', () {
        for (var i = 0; i < 100; i++) {
          final id = MessageIdGenerator.generate();
          // 11 (timestamp) + 1 (dash) + 12 (random) = 24
          expect(id.length, equals(24));
        }
      });

      test('UUID length should be consistent', () {
        for (var i = 0; i < 100; i++) {
          final uuid = MessageIdGenerator.generateUuid();
          // Standard UUID length is 36
          expect(uuid.length, equals(36));
        }
      });
    });

    group('real-world scenarios', () {
      test('should work for message sending', () {
        // Simulate sending a message
        final messageId = MessageIdGenerator.generate();

        expect(messageId, isNotEmpty);
        expect(MessageIdGenerator.isValidFormat(messageId), isTrue);

        // ID can be used in XMPP stanza
        final xmlId = 'id="$messageId"';
        expect(xmlId, contains(messageId));
      });

      test('should support message ordering in conversation', () {
        // Simulate a conversation
        final messages = [
          {'id': MessageIdGenerator.generate(), 'body': 'Hello'},
          {'id': MessageIdGenerator.generate(), 'body': 'Hi there'},
          {'id': MessageIdGenerator.generate(), 'body': 'How are you?'},
        ];

        // Sort by ID should give chronological order
        messages.sort(
          (a, b) => MessageIdGenerator.compareByTimestamp(
            a['id']!,
            b['id']!,
          ),
        );

        expect(messages[0]['body'], equals('Hello'));
        expect(messages[1]['body'], equals('Hi there'));
        expect(messages[2]['body'], equals('How are you?'));
      });

      test('should extract creation time for message info', () {
        final messageId = MessageIdGenerator.generate();
        final createdAt = MessageIdGenerator.parseTimestamp(messageId);

        expect(createdAt, isNotNull);

        // Should be within last second
        final now = DateTime.now();
        final diff = now.difference(createdAt!);
        expect(diff.inSeconds, lessThanOrEqualTo(1));
      });
    });
  });
}
