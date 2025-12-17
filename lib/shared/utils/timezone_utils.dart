/// 时区工具类
///
/// 提供常用时区列表和友好显示格式
class TimezoneUtils {
  TimezoneUtils._();

  /// 时区数据：id -> 显示名称
  static const Map<String, String> _timezoneNames = {
    'Asia/Shanghai': 'UTC+8 北京/上海',
    'Asia/Hong_Kong': 'UTC+8 香港',
    'Asia/Taipei': 'UTC+8 台北',
    'Asia/Singapore': 'UTC+8 新加坡',
    'Asia/Tokyo': 'UTC+9 东京',
    'Asia/Seoul': 'UTC+9 首尔',
    'Asia/Bangkok': 'UTC+7 曼谷',
    'Asia/Dubai': 'UTC+4 迪拜',
    'Asia/Kolkata': 'UTC+5:30 孟买',
    'Europe/London': 'UTC+0 伦敦',
    'Europe/Paris': 'UTC+1 巴黎',
    'Europe/Berlin': 'UTC+1 柏林',
    'Europe/Moscow': 'UTC+3 莫斯科',
    'America/New_York': 'UTC-5 纽约',
    'America/Chicago': 'UTC-6 芝加哥',
    'America/Denver': 'UTC-7 丹佛',
    'America/Los_Angeles': 'UTC-8 洛杉矶',
    'America/Vancouver': 'UTC-8 温哥华',
    'America/Toronto': 'UTC-5 多伦多',
    'America/Sao_Paulo': 'UTC-3 圣保罗',
    'Australia/Sydney': 'UTC+10 悉尼',
    'Australia/Melbourne': 'UTC+10 墨尔本',
    'Pacific/Auckland': 'UTC+12 奥克兰',
  };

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
  /// 返回 TimezoneInfo 列表，包含 id 和友好显示名称
  static List<TimezoneInfo> getCommonTimezones() {
    return _timezoneNames.entries
        .map((e) => TimezoneInfo(id: e.key, displayName: e.value))
        .toList();
  }

  /// 根据时区 ID 获取友好显示名称
  ///
  /// 如果未找到，返回原始 ID
  static String getDisplayName(String timezoneId) {
    return _timezoneNames[timezoneId] ?? timezoneId;
  }

  /// 获取用户当前时区
  ///
  /// 尝试根据系统时区缩写推断完整时区 ID，
  /// 如果无法推断则返回 Asia/Shanghai 作为默认值
  static TimezoneInfo getCurrentTimezone() {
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
      displayName: getDisplayName(timezoneId),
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
    return _timezoneNames.containsKey(timezoneId);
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
