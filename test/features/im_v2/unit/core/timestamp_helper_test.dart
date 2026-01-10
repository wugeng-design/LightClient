import 'package:flutter_test/flutter_test.dart';
import 'package:arise_edx/features/im_v2/core/utils/timestamp_helper.dart';

void main() {
  group('TimestampHelper', () {
    group('parse', () {
      test('should parse ISO 8601 UTC timestamp', () {
        final result = TimestampHelper.parse('2025-11-17T10:30:00Z');
        expect(result, isNotNull);
        expect(result!.isUtc, isTrue);
        expect(result.year, equals(2025));
        expect(result.month, equals(11));
        expect(result.day, equals(17));
        expect(result.hour, equals(10));
        expect(result.minute, equals(30));
        expect(result.second, equals(0));
      });

      test('should parse ISO 8601 with milliseconds', () {
        final result = TimestampHelper.parse('2025-11-17T10:30:00.123Z');
        expect(result, isNotNull);
        expect(result!.millisecond, equals(123));
      });

      test('should parse ISO 8601 with timezone offset', () {
        final result = TimestampHelper.parse('2025-11-17T10:30:00+08:00');
        expect(result, isNotNull);
        // Should be converted to UTC: 10:30 + 8h = 02:30 UTC
        expect(result!.toUtc().hour, equals(2));
      });

      test('should parse date time with space separator', () {
        final result = TimestampHelper.parse('2025-11-17 10:30:00');
        expect(result, isNotNull);
        expect(result!.hour, equals(10));
      });

      test('should parse Unix timestamp in milliseconds', () {
        // 1700000000000 = 2023-11-14 22:13:20 UTC
        final result = TimestampHelper.parse('1700000000000');
        expect(result, isNotNull);
        expect(result!.year, equals(2023));
        expect(result.month, equals(11));
      });

      test('should return null for empty string', () {
        expect(TimestampHelper.parse(''), isNull);
      });

      test('should return null for invalid format', () {
        expect(TimestampHelper.parse('not-a-timestamp'), isNull);
        expect(TimestampHelper.parse('2025/11/17'), isNull);
      });
    });

    group('parseStrict', () {
      test('should parse valid timestamp', () {
        final result = TimestampHelper.parseStrict('2025-11-17T10:30:00Z');
        expect(result.year, equals(2025));
      });

      test('should throw on invalid timestamp', () {
        expect(
          () => TimestampHelper.parseStrict('invalid'),
          throwsFormatException,
        );
      });
    });

    group('toIso8601', () {
      test('should format DateTime to ISO 8601 UTC', () {
        final dateTime = DateTime.utc(2025, 11, 17, 10, 30, 0, 123);
        final result = TimestampHelper.toIso8601(dateTime);
        expect(result, equals('2025-11-17T10:30:00.123Z'));
      });

      test('should convert local time to UTC', () {
        final local = DateTime(2025, 11, 17, 10, 30, 0);
        final result = TimestampHelper.toIso8601(local);
        expect(result, endsWith('Z'));
        expect(result, contains('T'));
      });
    });

    group('toIso8601NoMillis', () {
      test('should format without milliseconds', () {
        final dateTime = DateTime.utc(2025, 11, 17, 10, 30, 45, 999);
        final result = TimestampHelper.toIso8601NoMillis(dateTime);
        expect(result, equals('2025-11-17T10:30:45Z'));
      });

      test('should pad single digits', () {
        final dateTime = DateTime.utc(2025, 1, 5, 9, 3, 7);
        final result = TimestampHelper.toIso8601NoMillis(dateTime);
        expect(result, equals('2025-01-05T09:03:07Z'));
      });
    });

    group('toRelative', () {
      test('should show "just now" for < 60 seconds', () {
        final now = DateTime(2025, 11, 17, 10, 30, 0);
        final past = DateTime(2025, 11, 17, 10, 29, 30);
        expect(TimestampHelper.toRelative(past, now: now), equals('just now'));
      });

      test('should show minutes ago', () {
        final now = DateTime(2025, 11, 17, 10, 30, 0);
        final past = DateTime(2025, 11, 17, 10, 25, 0);
        expect(TimestampHelper.toRelative(past, now: now), equals('5 minutes ago'));
      });

      test('should show singular minute', () {
        final now = DateTime(2025, 11, 17, 10, 30, 0);
        final past = DateTime(2025, 11, 17, 10, 29, 0);
        expect(TimestampHelper.toRelative(past, now: now), equals('1 minute ago'));
      });

      test('should show hours ago', () {
        final now = DateTime(2025, 11, 17, 10, 30, 0);
        final past = DateTime(2025, 11, 17, 8, 30, 0);
        expect(TimestampHelper.toRelative(past, now: now), equals('2 hours ago'));
      });

      test('should show days ago', () {
        final now = DateTime(2025, 11, 17, 10, 30, 0);
        final past = DateTime(2025, 11, 14, 10, 30, 0);
        expect(TimestampHelper.toRelative(past, now: now), equals('3 days ago'));
      });

      test('should show weeks ago', () {
        final now = DateTime(2025, 11, 17, 10, 30, 0);
        final past = DateTime(2025, 11, 3, 10, 30, 0);
        expect(TimestampHelper.toRelative(past, now: now), equals('2 weeks ago'));
      });

      test('should show months ago', () {
        final now = DateTime(2025, 11, 17, 10, 30, 0);
        final past = DateTime(2025, 8, 17, 10, 30, 0);
        expect(TimestampHelper.toRelative(past, now: now), equals('3 months ago'));
      });

      test('should show years ago', () {
        final now = DateTime(2025, 11, 17, 10, 30, 0);
        final past = DateTime(2023, 11, 17, 10, 30, 0);
        expect(TimestampHelper.toRelative(past, now: now), equals('2 years ago'));
      });

      test('should handle future time', () {
        final now = DateTime(2025, 11, 17, 10, 30, 0);
        final future = DateTime(2025, 11, 17, 10, 35, 0);
        expect(TimestampHelper.toRelative(future, now: now), equals('in 5 minutes'));
      });
    });

    group('toRelativeCompact', () {
      test('should show "now" for < 60 seconds', () {
        final now = DateTime(2025, 11, 17, 10, 30, 0);
        final past = DateTime(2025, 11, 17, 10, 29, 30);
        expect(TimestampHelper.toRelativeCompact(past, now: now), equals('now'));
      });

      test('should show compact minutes', () {
        final now = DateTime(2025, 11, 17, 10, 30, 0);
        final past = DateTime(2025, 11, 17, 10, 25, 0);
        expect(TimestampHelper.toRelativeCompact(past, now: now), equals('5m'));
      });

      test('should show compact hours', () {
        final now = DateTime(2025, 11, 17, 10, 30, 0);
        final past = DateTime(2025, 11, 17, 8, 30, 0);
        expect(TimestampHelper.toRelativeCompact(past, now: now), equals('2h'));
      });

      test('should show compact days', () {
        final now = DateTime(2025, 11, 17, 10, 30, 0);
        final past = DateTime(2025, 11, 14, 10, 30, 0);
        expect(TimestampHelper.toRelativeCompact(past, now: now), equals('3d'));
      });

      test('should show compact weeks', () {
        final now = DateTime(2025, 11, 17, 10, 30, 0);
        final past = DateTime(2025, 11, 3, 10, 30, 0);
        expect(TimestampHelper.toRelativeCompact(past, now: now), equals('2w'));
      });

      test('should show compact years', () {
        final now = DateTime(2025, 11, 17, 10, 30, 0);
        final past = DateTime(2023, 11, 17, 10, 30, 0);
        expect(TimestampHelper.toRelativeCompact(past, now: now), equals('2y'));
      });
    });

    group('isSameDay', () {
      test('should return true for same day', () {
        final a = DateTime(2025, 11, 17, 10, 30);
        final b = DateTime(2025, 11, 17, 23, 59);
        expect(TimestampHelper.isSameDay(a, b), isTrue);
      });

      test('should return false for different days', () {
        final a = DateTime(2025, 11, 17, 23, 59);
        final b = DateTime(2025, 11, 18, 0, 0);
        expect(TimestampHelper.isSameDay(a, b), isFalse);
      });
    });

    group('isToday', () {
      test('should return true for today', () {
        final now = DateTime(2025, 11, 17, 10, 30);
        final today = DateTime(2025, 11, 17, 8, 0);
        expect(TimestampHelper.isToday(today, now: now), isTrue);
      });

      test('should return false for yesterday', () {
        final now = DateTime(2025, 11, 17, 10, 30);
        final yesterday = DateTime(2025, 11, 16, 10, 30);
        expect(TimestampHelper.isToday(yesterday, now: now), isFalse);
      });
    });

    group('isYesterday', () {
      test('should return true for yesterday', () {
        final now = DateTime(2025, 11, 17, 10, 30);
        final yesterday = DateTime(2025, 11, 16, 10, 30);
        expect(TimestampHelper.isYesterday(yesterday, now: now), isTrue);
      });

      test('should return false for today', () {
        final now = DateTime(2025, 11, 17, 10, 30);
        final today = DateTime(2025, 11, 17, 8, 0);
        expect(TimestampHelper.isYesterday(today, now: now), isFalse);
      });
    });

    group('isThisWeek', () {
      test('should return true for date within 7 days', () {
        final now = DateTime(2025, 11, 17, 10, 30);
        final withinWeek = DateTime(2025, 11, 12, 10, 30);
        expect(TimestampHelper.isThisWeek(withinWeek, now: now), isTrue);
      });

      test('should return false for date older than 7 days', () {
        final now = DateTime(2025, 11, 17, 10, 30);
        final olderThanWeek = DateTime(2025, 11, 10, 10, 30);
        expect(TimestampHelper.isThisWeek(olderThanWeek, now: now), isFalse);
      });
    });

    group('toMessageListFormat', () {
      test('should show time for today', () {
        final now = DateTime(2025, 11, 17, 14, 30);
        final today = DateTime(2025, 11, 17, 10, 30);
        expect(
          TimestampHelper.toMessageListFormat(today, now: now),
          equals('10:30'),
        );
      });

      test('should show "Yesterday" for yesterday', () {
        final now = DateTime(2025, 11, 17, 10, 30);
        final yesterday = DateTime(2025, 11, 16, 10, 30);
        expect(
          TimestampHelper.toMessageListFormat(yesterday, now: now),
          equals('Yesterday'),
        );
      });

      test('should show weekday for this week', () {
        final now = DateTime(2025, 11, 17, 10, 30); // Monday
        final friday = DateTime(2025, 11, 14, 10, 30);
        expect(
          TimestampHelper.toMessageListFormat(friday, now: now),
          equals('Friday'),
        );
      });

      test('should show month and day for this year', () {
        final now = DateTime(2025, 11, 17, 10, 30);
        final older = DateTime(2025, 8, 15, 10, 30);
        expect(
          TimestampHelper.toMessageListFormat(older, now: now),
          equals('Aug 15'),
        );
      });

      test('should show full date for previous year', () {
        final now = DateTime(2025, 11, 17, 10, 30);
        final lastYear = DateTime(2024, 11, 17, 10, 30);
        expect(
          TimestampHelper.toMessageListFormat(lastYear, now: now),
          equals('2024/11/17'),
        );
      });
    });

    group('toMessageBubbleFormat', () {
      test('should show time only', () {
        final dateTime = DateTime(2025, 11, 17, 10, 30);
        expect(TimestampHelper.toMessageBubbleFormat(dateTime), equals('10:30'));
      });

      test('should pad single digits', () {
        final dateTime = DateTime(2025, 11, 17, 9, 5);
        expect(TimestampHelper.toMessageBubbleFormat(dateTime), equals('09:05'));
      });
    });

    group('toDetailFormat', () {
      test('should show "Today" with time for today', () {
        final now = DateTime(2025, 11, 17, 14, 30);
        final today = DateTime(2025, 11, 17, 10, 30);
        expect(
          TimestampHelper.toDetailFormat(today, now: now),
          equals('Today 10:30'),
        );
      });

      test('should show "Yesterday" with time', () {
        final now = DateTime(2025, 11, 17, 10, 30);
        final yesterday = DateTime(2025, 11, 16, 15, 45);
        expect(
          TimestampHelper.toDetailFormat(yesterday, now: now),
          equals('Yesterday 15:45'),
        );
      });

      test('should show month day with time for this year', () {
        final now = DateTime(2025, 11, 17, 10, 30);
        final older = DateTime(2025, 8, 15, 14, 20);
        expect(
          TimestampHelper.toDetailFormat(older, now: now),
          equals('Aug 15, 14:20'),
        );
      });

      test('should show full date with time for previous year', () {
        final now = DateTime(2025, 11, 17, 10, 30);
        final lastYear = DateTime(2024, 11, 17, 9, 15);
        expect(
          TimestampHelper.toDetailFormat(lastYear, now: now),
          equals('2024/11/17 09:15'),
        );
      });
    });

    group('startOfDay', () {
      test('should return midnight', () {
        final dateTime = DateTime(2025, 11, 17, 10, 30, 45);
        final start = TimestampHelper.startOfDay(dateTime);
        expect(start.hour, equals(0));
        expect(start.minute, equals(0));
        expect(start.second, equals(0));
        expect(start.day, equals(17));
      });
    });

    group('endOfDay', () {
      test('should return 23:59:59.999', () {
        final dateTime = DateTime(2025, 11, 17, 10, 30, 45);
        final end = TimestampHelper.endOfDay(dateTime);
        expect(end.hour, equals(23));
        expect(end.minute, equals(59));
        expect(end.second, equals(59));
        expect(end.millisecond, equals(999));
        expect(end.day, equals(17));
      });
    });

    group('epoch conversions', () {
      test('should convert to milliseconds', () {
        final dateTime = DateTime.utc(2025, 1, 1, 0, 0, 0);
        final millis = TimestampHelper.toMillisecondsSinceEpoch(dateTime);
        expect(millis, equals(1735689600000));
      });

      test('should convert from milliseconds', () {
        final dateTime = TimestampHelper.fromMillisecondsSinceEpoch(1735689600000);
        expect(dateTime.year, equals(2025));
        expect(dateTime.month, equals(1));
        expect(dateTime.day, equals(1));
      });
    });

    group('real-world scenarios', () {
      test('should format message list correctly', () {
        final now = DateTime(2025, 11, 17, 10, 30);

        // Recent message
        final recent = DateTime(2025, 11, 17, 10, 25);
        expect(
          TimestampHelper.toMessageListFormat(recent, now: now),
          equals('10:25'),
        );

        // Yesterday's message
        final yesterday = DateTime(2025, 11, 16, 20, 15);
        expect(
          TimestampHelper.toMessageListFormat(yesterday, now: now),
          equals('Yesterday'),
        );
      });

      test('should parse XMPP delay timestamp', () {
        // From XEP-0203 Delayed Delivery
        final delayStamp = '2025-11-17T10:30:00Z';
        final parsed = TimestampHelper.parse(delayStamp);
        expect(parsed, isNotNull);
        expect(parsed!.hour, equals(10));
      });

      test('should handle timezone conversions', () {
        // Message sent from +08:00 timezone
        final beijingTime = TimestampHelper.parse('2025-11-17T10:30:00+08:00');
        // Should be 02:30 UTC
        expect(beijingTime!.toUtc().hour, equals(2));

        // Format back to ISO 8601
        final iso = TimestampHelper.toIso8601(beijingTime);
        expect(iso, contains('02:30:00'));
        expect(iso, endsWith('Z'));
      });
    });
  });
}
