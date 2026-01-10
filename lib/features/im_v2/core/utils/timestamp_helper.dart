/// Timestamp utility functions for XMPP messages
///
/// Handles:
/// - XEP-0082 (XMPP Date and Time Profiles) parsing
/// - ISO 8601 timestamp formatting
/// - Relative time display ("5 minutes ago")
/// - Timezone conversions
class TimestampHelper {
  // Private constructor - all methods are static
  TimestampHelper._();

  /// Parse XEP-0082 / ISO 8601 timestamp string to DateTime
  ///
  /// Supported formats:
  /// - 2025-11-17T10:30:00Z (UTC)
  /// - 2025-11-17T10:30:00.123Z (with milliseconds)
  /// - 2025-11-17T10:30:00+08:00 (with timezone offset)
  /// - 2025-11-17T10:30:00.123+08:00
  ///
  /// Returns null if parsing fails
  static DateTime? parse(String timestamp) {
    if (timestamp.isEmpty) return null;

    try {
      return DateTime.parse(timestamp);
    } catch (_) {
      // Try alternative formats
      return _tryAlternativeFormats(timestamp);
    }
  }

  /// Parse timestamp, throw if invalid
  static DateTime parseStrict(String timestamp) {
    final result = parse(timestamp);
    if (result == null) {
      throw FormatException('Invalid timestamp format: $timestamp');
    }
    return result;
  }

  /// Format DateTime to XEP-0082 / ISO 8601 string
  ///
  /// Always outputs in UTC with 'Z' suffix
  /// Example: 2025-11-17T10:30:00.123Z
  static String toIso8601(DateTime dateTime) {
    return dateTime.toUtc().toIso8601String();
  }

  /// Format DateTime to XEP-0082 without milliseconds
  ///
  /// Example: 2025-11-17T10:30:00Z
  static String toIso8601NoMillis(DateTime dateTime) {
    final utc = dateTime.toUtc();
    return '${utc.year.toString().padLeft(4, '0')}-'
        '${utc.month.toString().padLeft(2, '0')}-'
        '${utc.day.toString().padLeft(2, '0')}T'
        '${utc.hour.toString().padLeft(2, '0')}:'
        '${utc.minute.toString().padLeft(2, '0')}:'
        '${utc.second.toString().padLeft(2, '0')}Z';
  }

  /// Get relative time string (e.g., "5 minutes ago")
  ///
  /// Returns localized relative time description
  static String toRelative(DateTime dateTime, {DateTime? now}) {
    now ??= DateTime.now();
    final diff = now.difference(dateTime);

    if (diff.isNegative) {
      // Future time
      return _formatFuture(diff.abs());
    }

    return _formatPast(diff);
  }

  /// Format as "just now", "5m", "2h", "3d" (compact)
  static String toRelativeCompact(DateTime dateTime, {DateTime? now}) {
    now ??= DateTime.now();
    final diff = now.difference(dateTime);

    if (diff.isNegative) {
      return _formatFutureCompact(diff.abs());
    }

    return _formatPastCompact(diff);
  }

  /// Check if two DateTimes are on the same day
  static bool isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  /// Check if DateTime is today
  static bool isToday(DateTime dateTime, {DateTime? now}) {
    now ??= DateTime.now();
    return isSameDay(dateTime, now);
  }

  /// Check if DateTime is yesterday
  static bool isYesterday(DateTime dateTime, {DateTime? now}) {
    now ??= DateTime.now();
    final yesterday = now.subtract(const Duration(days: 1));
    return isSameDay(dateTime, yesterday);
  }

  /// Check if DateTime is within this week
  static bool isThisWeek(DateTime dateTime, {DateTime? now}) {
    now ??= DateTime.now();
    final diff = now.difference(dateTime);
    return diff.inDays < 7 && diff.inDays >= 0;
  }

  /// Format for message list display
  ///
  /// - Today: "10:30"
  /// - Yesterday: "Yesterday"
  /// - This week: "Monday"
  /// - This year: "Nov 17"
  /// - Older: "2024/11/17"
  static String toMessageListFormat(DateTime dateTime, {DateTime? now}) {
    now ??= DateTime.now();

    if (isToday(dateTime, now: now)) {
      return _formatTime(dateTime);
    }

    if (isYesterday(dateTime, now: now)) {
      return 'Yesterday';
    }

    if (isThisWeek(dateTime, now: now)) {
      return _weekdayName(dateTime.weekday);
    }

    if (dateTime.year == now.year) {
      return _formatMonthDay(dateTime);
    }

    return _formatFullDate(dateTime);
  }

  /// Format for message bubble display
  ///
  /// Shows time only: "10:30"
  static String toMessageBubbleFormat(DateTime dateTime) {
    return _formatTime(dateTime);
  }

  /// Format for conversation detail header
  ///
  /// - Today: "Today 10:30"
  /// - Yesterday: "Yesterday 10:30"
  /// - This year: "Nov 17, 10:30"
  /// - Older: "2024/11/17 10:30"
  static String toDetailFormat(DateTime dateTime, {DateTime? now}) {
    now ??= DateTime.now();

    final time = _formatTime(dateTime);

    if (isToday(dateTime, now: now)) {
      return 'Today $time';
    }

    if (isYesterday(dateTime, now: now)) {
      return 'Yesterday $time';
    }

    if (dateTime.year == now.year) {
      return '${_formatMonthDay(dateTime)}, $time';
    }

    return '${_formatFullDate(dateTime)} $time';
  }

  /// Get start of day (00:00:00)
  static DateTime startOfDay(DateTime dateTime) {
    return DateTime(dateTime.year, dateTime.month, dateTime.day);
  }

  /// Get end of day (23:59:59.999)
  static DateTime endOfDay(DateTime dateTime) {
    return DateTime(
      dateTime.year,
      dateTime.month,
      dateTime.day,
      23,
      59,
      59,
      999,
    );
  }

  /// Get timestamp in milliseconds since epoch (for database)
  static int toMillisecondsSinceEpoch(DateTime dateTime) {
    return dateTime.millisecondsSinceEpoch;
  }

  /// Create DateTime from milliseconds since epoch
  static DateTime fromMillisecondsSinceEpoch(int milliseconds) {
    return DateTime.fromMillisecondsSinceEpoch(milliseconds);
  }

  // ========== Private Helper Methods ==========

  static DateTime? _tryAlternativeFormats(String timestamp) {
    // Try common variations
    final patterns = [
      // Without T separator
      RegExp(r'^(\d{4})-(\d{2})-(\d{2}) (\d{2}):(\d{2}):(\d{2})$'),
      // Unix timestamp (seconds)
      RegExp(r'^(\d{10})$'),
      // Unix timestamp (milliseconds)
      RegExp(r'^(\d{13})$'),
    ];

    // Pattern 1: Date time with space
    final match1 = patterns[0].firstMatch(timestamp);
    if (match1 != null) {
      return DateTime(
        int.parse(match1.group(1)!),
        int.parse(match1.group(2)!),
        int.parse(match1.group(3)!),
        int.parse(match1.group(4)!),
        int.parse(match1.group(5)!),
        int.parse(match1.group(6)!),
      );
    }

    // Pattern 2: Unix timestamp (seconds)
    final match2 = patterns[1].firstMatch(timestamp);
    if (match2 != null) {
      final seconds = int.parse(match2.group(1)!);
      return DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
    }

    // Pattern 3: Unix timestamp (milliseconds)
    final match3 = patterns[2].firstMatch(timestamp);
    if (match3 != null) {
      final milliseconds = int.parse(match3.group(1)!);
      return DateTime.fromMillisecondsSinceEpoch(milliseconds);
    }

    return null;
  }

  static String _formatPast(Duration diff) {
    if (diff.inSeconds < 60) {
      return 'just now';
    }
    if (diff.inMinutes < 60) {
      final minutes = diff.inMinutes;
      return '$minutes ${minutes == 1 ? 'minute' : 'minutes'} ago';
    }
    if (diff.inHours < 24) {
      final hours = diff.inHours;
      return '$hours ${hours == 1 ? 'hour' : 'hours'} ago';
    }
    if (diff.inDays < 7) {
      final days = diff.inDays;
      return '$days ${days == 1 ? 'day' : 'days'} ago';
    }
    if (diff.inDays < 30) {
      final weeks = diff.inDays ~/ 7;
      return '$weeks ${weeks == 1 ? 'week' : 'weeks'} ago';
    }
    if (diff.inDays < 365) {
      final months = diff.inDays ~/ 30;
      return '$months ${months == 1 ? 'month' : 'months'} ago';
    }
    final years = diff.inDays ~/ 365;
    return '$years ${years == 1 ? 'year' : 'years'} ago';
  }

  static String _formatFuture(Duration diff) {
    if (diff.inSeconds < 60) {
      return 'in a moment';
    }
    if (diff.inMinutes < 60) {
      final minutes = diff.inMinutes;
      return 'in $minutes ${minutes == 1 ? 'minute' : 'minutes'}';
    }
    if (diff.inHours < 24) {
      final hours = diff.inHours;
      return 'in $hours ${hours == 1 ? 'hour' : 'hours'}';
    }
    final days = diff.inDays;
    return 'in $days ${days == 1 ? 'day' : 'days'}';
  }

  static String _formatPastCompact(Duration diff) {
    if (diff.inSeconds < 60) {
      return 'now';
    }
    if (diff.inMinutes < 60) {
      return '${diff.inMinutes}m';
    }
    if (diff.inHours < 24) {
      return '${diff.inHours}h';
    }
    if (diff.inDays < 7) {
      return '${diff.inDays}d';
    }
    if (diff.inDays < 365) {
      return '${diff.inDays ~/ 7}w';
    }
    return '${diff.inDays ~/ 365}y';
  }

  static String _formatFutureCompact(Duration diff) {
    if (diff.inSeconds < 60) {
      return 'soon';
    }
    if (diff.inMinutes < 60) {
      return '+${diff.inMinutes}m';
    }
    if (diff.inHours < 24) {
      return '+${diff.inHours}h';
    }
    return '+${diff.inDays}d';
  }

  static String _formatTime(DateTime dateTime) {
    return '${dateTime.hour.toString().padLeft(2, '0')}:'
        '${dateTime.minute.toString().padLeft(2, '0')}';
  }

  static String _formatMonthDay(DateTime dateTime) {
    final monthNames = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${monthNames[dateTime.month - 1]} ${dateTime.day}';
  }

  static String _formatFullDate(DateTime dateTime) {
    return '${dateTime.year}/${dateTime.month.toString().padLeft(2, '0')}/'
        '${dateTime.day.toString().padLeft(2, '0')}';
  }

  static String _weekdayName(int weekday) {
    const names = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    return names[weekday - 1];
  }
}
