import '../../core/i18n/app_localizations.dart';

/// 时区工具类
///
/// 提供常用时区列表和友好显示格式
class TimezoneUtils {
  TimezoneUtils._();

  /// 时区 UTC 偏移量（分钟）
  ///
  /// 正数表示东时区（UTC+），负数表示西时区（UTC-）
  /// 注意：此处使用标准时间偏移量，不考虑夏令时
  static const Map<String, int> _timezoneOffsets = {
    'Asia/Shanghai': 8 * 60, // UTC+8
    'Asia/Hong_Kong': 8 * 60, // UTC+8
    'Asia/Taipei': 8 * 60, // UTC+8
    'Asia/Singapore': 8 * 60, // UTC+8
    'Asia/Tokyo': 9 * 60, // UTC+9
    'Asia/Seoul': 9 * 60, // UTC+9
    'Asia/Bangkok': 7 * 60, // UTC+7
    'Asia/Dubai': 4 * 60, // UTC+4
    'Asia/Kolkata': 5 * 60 + 30, // UTC+5:30
    'Europe/London': 0, // UTC+0
    'Europe/Paris': 1 * 60, // UTC+1
    'Europe/Berlin': 1 * 60, // UTC+1
    'Europe/Moscow': 3 * 60, // UTC+3
    'America/New_York': -5 * 60, // UTC-5
    'America/Chicago': -6 * 60, // UTC-6
    'America/Denver': -7 * 60, // UTC-7
    'America/Los_Angeles': -8 * 60, // UTC-8
    'America/Vancouver': -8 * 60, // UTC-8
    'America/Toronto': -5 * 60, // UTC-5
    'America/Sao_Paulo': -3 * 60, // UTC-3
    'Australia/Sydney': 10 * 60, // UTC+10
    'Australia/Melbourne': 10 * 60, // UTC+10
    'Pacific/Auckland': 12 * 60, // UTC+12
  };

  /// 支持的时区 ID 列表（按显示顺序）
  static const List<String> _timezoneIds = [
    'Asia/Shanghai',
    'Asia/Hong_Kong',
    'Asia/Taipei',
    'Asia/Singapore',
    'Asia/Tokyo',
    'Asia/Seoul',
    'Asia/Bangkok',
    'Asia/Dubai',
    'Asia/Kolkata',
    'Europe/London',
    'Europe/Paris',
    'Europe/Berlin',
    'Europe/Moscow',
    'America/New_York',
    'America/Chicago',
    'America/Denver',
    'America/Los_Angeles',
    'America/Vancouver',
    'America/Toronto',
    'America/Sao_Paulo',
    'Australia/Sydney',
    'Australia/Melbourne',
    'Pacific/Auckland',
  ];

  /// 格式化 UTC 偏移量字符串
  static String _formatUtcOffset(int offsetMinutes) {
    final hours = offsetMinutes ~/ 60;
    final minutes = offsetMinutes.abs() % 60;
    final sign = hours >= 0 ? '+' : '';
    if (minutes == 0) {
      return 'UTC$sign$hours';
    }
    return 'UTC$sign$hours:${minutes.toString().padLeft(2, '0')}';
  }

  /// 系统时区缩写 -> 时区 ID 的映射
  /// 用于根据系统返回的缩写推断完整时区 ID
  static const Map<String, String> _abbreviationToId = {
    // 中国标准时间
    'CST': 'Asia/Shanghai', // China Standard Time (注意: CST 有歧义)
    'CCT': 'Asia/Shanghai', // China Coast Time
    'GMT+8': 'Asia/Shanghai',
    'UTC+8': 'Asia/Shanghai',
    '+08': 'Asia/Shanghai',
    '+0800': 'Asia/Shanghai',
    // 日本/韩国
    'JST': 'Asia/Tokyo',
    'KST': 'Asia/Seoul',
    'GMT+9': 'Asia/Tokyo',
    'UTC+9': 'Asia/Tokyo',
    '+09': 'Asia/Tokyo',
    // 美国东部
    'EST': 'America/New_York',
    'EDT': 'America/New_York',
    'GMT-5': 'America/New_York',
    'UTC-5': 'America/New_York',
    '-05': 'America/New_York',
    // 美国中部
    'CDT': 'America/Chicago',
    'GMT-6': 'America/Chicago',
    'UTC-6': 'America/Chicago',
    '-06': 'America/Chicago',
    // 美国山地
    'MST': 'America/Denver',
    'MDT': 'America/Denver',
    'GMT-7': 'America/Denver',
    'UTC-7': 'America/Denver',
    '-07': 'America/Denver',
    // 美国太平洋
    'PST': 'America/Los_Angeles',
    'PDT': 'America/Los_Angeles',
    'GMT-8': 'America/Los_Angeles',
    'UTC-8': 'America/Los_Angeles',
    '-08': 'America/Los_Angeles',
    // 英国
    'GMT': 'Europe/London',
    'BST': 'Europe/London',
    'UTC': 'Europe/London',
    'UTC+0': 'Europe/London',
    '+00': 'Europe/London',
    // 欧洲中部
    'CET': 'Europe/Paris',
    'CEST': 'Europe/Paris',
    'GMT+1': 'Europe/Paris',
    'UTC+1': 'Europe/Paris',
    '+01': 'Europe/Paris',
    // 澳大利亚东部
    'AEST': 'Australia/Sydney',
    'AEDT': 'Australia/Sydney',
    'GMT+10': 'Australia/Sydney',
    'UTC+10': 'Australia/Sydney',
    '+10': 'Australia/Sydney',
    // 新西兰
    'NZST': 'Pacific/Auckland',
    'NZDT': 'Pacific/Auckland',
    'GMT+12': 'Pacific/Auckland',
    'UTC+12': 'Pacific/Auckland',
    '+12': 'Pacific/Auckland',
  };

  /// 获取常用时区列表（用于选择器）
  ///
  /// [l10n] 本地化对象，用于获取本地化城市名称
  /// 返回 TimezoneInfo 列表，包含 id 和友好显示名称
  static List<TimezoneInfo> getCommonTimezones(AppLocalizations l10n) {
    return _timezoneIds.map((id) {
      return TimezoneInfo(
        id: id,
        displayName: getDisplayName(id, l10n),
      );
    }).toList();
  }

  /// 根据时区 ID 获取友好显示名称
  ///
  /// [timezoneId] 时区 ID（如 'Asia/Shanghai'）
  /// [l10n] 本地化对象，用于获取本地化城市名称
  /// 如果未找到，返回原始 ID
  static String getDisplayName(String timezoneId, AppLocalizations l10n) {
    final offsetMinutes = _timezoneOffsets[timezoneId];
    if (offsetMinutes == null) {
      return timezoneId;
    }
    final utcPrefix = _formatUtcOffset(offsetMinutes);
    final cityName = l10n.getTimezoneCityName(timezoneId);
    return '$utcPrefix $cityName';
  }

  /// 获取用户当前时区
  ///
  /// [l10n] 本地化对象，用于获取本地化城市名称
  /// 尝试根据系统时区缩写推断完整时区 ID，
  /// 如果无法推断则返回 Asia/Shanghai 作为默认值
  static TimezoneInfo getCurrentTimezone(AppLocalizations l10n) {
    final now = DateTime.now();
    final timezoneName = now.timeZoneName;
    final offsetHours = now.timeZoneOffset.inHours;
    final offsetMinutes = now.timeZoneOffset.inMinutes % 60;

    // 尝试从缩写映射中查找
    String? timezoneId = _abbreviationToId[timezoneName];

    // 如果缩写无法识别，尝试根据偏移量推断
    if (timezoneId == null) {
      timezoneId = _guessTimezoneByOffset(offsetHours, offsetMinutes);
    }

    // 如果仍然无法确定，使用默认值
    timezoneId ??= 'Asia/Shanghai';

    return TimezoneInfo(
      id: timezoneId,
      displayName: getDisplayName(timezoneId, l10n),
    );
  }

  /// 根据偏移量推断时区 ID
  static String? _guessTimezoneByOffset(int hours, int minutes) {
    // 根据常见偏移量推断
    if (minutes == 0) {
      switch (hours) {
        case 8:
          return 'Asia/Shanghai';
        case 9:
          return 'Asia/Tokyo';
        case 7:
          return 'Asia/Bangkok';
        case 0:
          return 'Europe/London';
        case 1:
          return 'Europe/Paris';
        case -5:
          return 'America/New_York';
        case -6:
          return 'America/Chicago';
        case -7:
          return 'America/Denver';
        case -8:
          return 'America/Los_Angeles';
        case 10:
          return 'Australia/Sydney';
        case 12:
          return 'Pacific/Auckland';
      }
    } else if (hours == 5 && minutes == 30) {
      return 'Asia/Kolkata';
    }
    return null;
  }

  /// 检查时区 ID 是否有效
  static bool isValidTimezone(String timezoneId) {
    return _timezoneOffsets.containsKey(timezoneId);
  }

  /// 获取时区的 UTC 偏移量（分钟）
  ///
  /// 如果时区 ID 无效，返回 null
  static int? getUtcOffsetMinutes(String timezoneId) {
    return _timezoneOffsets[timezoneId];
  }

  /// 将指定时区的本地时间转换为 UTC 秒级时间戳
  ///
  /// [localDateTime] 用户在指定时区下选择的本地时间（DateTime 对象，不含时区信息）
  /// [timezoneId] 时区 ID（如 'Asia/Shanghai'）
  ///
  /// 返回 UTC 秒级时间戳，用于发送给服务器
  ///
  /// 示例：
  /// ```dart
  /// // 用户在上海时区选择 2025-12-20 10:00
  /// final localTime = DateTime(2025, 12, 20, 10, 0);
  /// final utcSeconds = TimezoneUtils.convertToUtcSeconds(localTime, 'Asia/Shanghai');
  /// // 结果：对应 UTC 时间 2025-12-20 02:00 的秒级时间戳
  /// ```
  ///
  /// 如果时区 ID 无效，会使用设备当前时区作为 fallback
  static int convertToUtcSeconds(DateTime localDateTime, String timezoneId) {
    final offsetMinutes = _timezoneOffsets[timezoneId];

    if (offsetMinutes == null) {
      // fallback: 使用设备当前时区（兼容旧行为）
      return localDateTime.toUtc().millisecondsSinceEpoch ~/ 1000;
    }

    // 构造一个 UTC DateTime，其年月日时分秒与用户输入相同
    // 然后减去时区偏移量得到真正的 UTC 时间
    final utcDateTime = DateTime.utc(
      localDateTime.year,
      localDateTime.month,
      localDateTime.day,
      localDateTime.hour,
      localDateTime.minute,
      localDateTime.second,
    ).subtract(Duration(minutes: offsetMinutes));

    return utcDateTime.millisecondsSinceEpoch ~/ 1000;
  }

  /// 将 UTC 秒级时间戳转换为指定时区的本地时间
  ///
  /// [utcSeconds] UTC 秒级时间戳
  /// [timezoneId] 目标时区 ID（如 'Asia/Shanghai'）
  ///
  /// 返回该时区下的本地 DateTime
  ///
  /// 如果时区 ID 无效，会使用设备当前时区作为 fallback
  static DateTime convertFromUtcSeconds(int utcSeconds, String timezoneId) {
    final offsetMinutes = _timezoneOffsets[timezoneId];
    final utcDateTime =
        DateTime.fromMillisecondsSinceEpoch(utcSeconds * 1000, isUtc: true);

    if (offsetMinutes == null) {
      // fallback: 使用设备当前时区
      return utcDateTime.toLocal();
    }

    // 加上时区偏移量得到该时区的本地时间
    final localDateTime = utcDateTime.add(Duration(minutes: offsetMinutes));

    // 返回一个"本地"DateTime（isUtc=false），但其值是目标时区的时间
    return DateTime(
      localDateTime.year,
      localDateTime.month,
      localDateTime.day,
      localDateTime.hour,
      localDateTime.minute,
      localDateTime.second,
    );
  }
}

/// 时区信息
class TimezoneInfo {
  final String id;
  final String displayName;

  const TimezoneInfo({
    required this.id,
    required this.displayName,
  });

  @override
  String toString() => displayName;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TimezoneInfo &&
          runtimeType == other.runtimeType &&
          id == other.id;

  @override
  int get hashCode => id.hashCode;
}
