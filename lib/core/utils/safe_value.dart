/// 安全值获取工具
///
/// 提供防御性编程工具，防止因 API 返回异常数据导致崩溃
library;

/// 安全值获取器
///
/// 使用示例：
/// ```dart
/// // 安全获取字符串
/// final name = SafeValue.string(json['name'], defaultValue: 'Unknown');
///
/// // 安全获取枚举
/// final status = SafeValue.enumValue(MessageStatus.values, json['status'], MessageStatus.pending);
///
/// // 安全获取列表元素
/// final first = SafeValue.listElement(items, 0);
/// ```
class SafeValue {
  SafeValue._();

  // ============================================================================
  // 基础类型安全获取
  // ============================================================================

  /// 安全获取字符串
  ///
  /// - null 返回 defaultValue
  /// - 非字符串类型尝试 toString()
  static String string(dynamic value, {String defaultValue = ''}) {
    if (value == null) return defaultValue;
    if (value is String) return value;
    return value.toString();
  }

  /// 安全获取可空字符串
  ///
  /// - 空字符串也返回 null
  static String? stringOrNull(dynamic value) {
    if (value == null) return null;
    if (value is String) return value.isEmpty ? null : value;
    final str = value.toString();
    return str.isEmpty ? null : str;
  }

  /// 安全获取整数
  static int integer(dynamic value, {int defaultValue = 0}) {
    if (value == null) return defaultValue;
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? defaultValue;
    return defaultValue;
  }

  /// 安全获取可空整数
  static int? integerOrNull(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }

  /// 安全获取浮点数
  static double decimal(dynamic value, {double defaultValue = 0.0}) {
    if (value == null) return defaultValue;
    if (value is double) return value;
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? defaultValue;
    return defaultValue;
  }

  /// 安全获取布尔值
  static bool boolean(dynamic value, {bool defaultValue = false}) {
    if (value == null) return defaultValue;
    if (value is bool) return value;
    if (value is int) return value != 0;
    if (value is String) {
      final lower = value.toLowerCase();
      return lower == 'true' || lower == '1' || lower == 'yes';
    }
    return defaultValue;
  }

  // ============================================================================
  // 枚举安全获取
  // ============================================================================

  /// 安全获取枚举值（通过 name）
  ///
  /// 使用示例：
  /// ```dart
  /// final status = SafeValue.enumByName(
  ///   MessageStatus.values,
  ///   json['status'],
  ///   MessageStatus.pending,
  /// );
  /// ```
  static T enumByName<T extends Enum>(
    List<T> values,
    dynamic name,
    T defaultValue,
  ) {
    if (name == null) return defaultValue;
    final nameStr = name.toString();
    for (final value in values) {
      if (value.name == nameStr) return value;
    }
    return defaultValue;
  }

  /// 安全获取枚举值（通过 index）
  static T enumByIndex<T extends Enum>(
    List<T> values,
    dynamic index,
    T defaultValue,
  ) {
    if (index == null) return defaultValue;
    final idx = integer(index, defaultValue: -1);
    if (idx < 0 || idx >= values.length) return defaultValue;
    return values[idx];
  }

  /// 安全获取可空枚举值
  static T? enumByNameOrNull<T extends Enum>(List<T> values, dynamic name) {
    if (name == null) return null;
    final nameStr = name.toString();
    for (final value in values) {
      if (value.name == nameStr) return value;
    }
    return null;
  }

  // ============================================================================
  // 列表安全操作
  // ============================================================================

  /// 安全获取列表元素
  ///
  /// 使用示例：
  /// ```dart
  /// final first = SafeValue.listElement(items, 0);
  /// final last = SafeValue.listElement(items, items.length - 1);
  /// ```
  static T? listElement<T>(List<T>? list, int index) {
    if (list == null || list.isEmpty) return null;
    if (index < 0 || index >= list.length) return null;
    return list[index];
  }

  /// 安全获取列表第一个元素
  static T? listFirst<T>(List<T>? list) {
    if (list == null || list.isEmpty) return null;
    return list.first;
  }

  /// 安全获取列表最后一个元素
  static T? listLast<T>(List<T>? list) {
    if (list == null || list.isEmpty) return null;
    return list.last;
  }

  /// 安全获取列表元素，带默认值
  static T listElementOrDefault<T>(List<T>? list, int index, T defaultValue) {
    return listElement(list, index) ?? defaultValue;
  }

  // ============================================================================
  // 字符串安全操作
  // ============================================================================

  /// 安全分割字符串并获取指定索引
  ///
  /// 使用示例：
  /// ```dart
  /// final domain = SafeValue.splitGet('user@domain.com', '@', 1);
  /// // 返回 'domain.com'，如果格式不对返回 null
  /// ```
  static String? splitGet(String? value, String separator, int index) {
    if (value == null || value.isEmpty) return null;
    final parts = value.split(separator);
    if (index < 0 || index >= parts.length) return null;
    return parts[index];
  }

  /// 安全分割字符串并获取指定索引，带默认值
  static String splitGetOrDefault(
    String? value,
    String separator,
    int index,
    String defaultValue,
  ) {
    return splitGet(value, separator, index) ?? defaultValue;
  }

  /// 安全截取子字符串
  ///
  /// 自动处理边界，不会抛出 RangeError
  static String substring(String? value, int start, [int? end]) {
    if (value == null || value.isEmpty) return '';
    if (start < 0) start = 0;
    if (start >= value.length) return '';
    final endIndex = end ?? value.length;
    if (endIndex <= start) return '';
    return value.substring(start, endIndex.clamp(start, value.length));
  }

  // ============================================================================
  // Map 安全操作
  // ============================================================================

  /// 安全获取 Map 值
  static T? mapValue<T>(Map<String, dynamic>? map, String key) {
    if (map == null) return null;
    final value = map[key];
    if (value is T) return value;
    return null;
  }

  /// 安全获取嵌套 Map
  static Map<String, dynamic>? nestedMap(
    Map<String, dynamic>? map,
    String key,
  ) {
    if (map == null) return null;
    final value = map[key];
    if (value is Map<String, dynamic>) return value;
    if (value is Map) {
      try {
        return Map<String, dynamic>.from(value);
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  /// 安全获取 List
  static List<T> list<T>(dynamic value) {
    if (value == null) return [];
    if (value is List<T>) return value;
    if (value is List) {
      try {
        return value.cast<T>();
      } catch (_) {
        return [];
      }
    }
    return [];
  }

  // ============================================================================
  // 日期时间安全操作
  // ============================================================================

  /// 安全解析时间戳（毫秒）
  static DateTime? fromMilliseconds(dynamic value) {
    final ms = integerOrNull(value);
    if (ms == null || ms <= 0) return null;
    try {
      return DateTime.fromMillisecondsSinceEpoch(ms);
    } catch (_) {
      return null;
    }
  }

  /// 安全解析时间戳（秒）
  static DateTime? fromSeconds(dynamic value) {
    final seconds = integerOrNull(value);
    if (seconds == null || seconds <= 0) return null;
    try {
      return DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
    } catch (_) {
      return null;
    }
  }

  /// 安全解析 ISO8601 字符串
  static DateTime? fromIso8601(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value);
    return null;
  }

  /// 安全获取时间戳，带默认值
  static DateTime fromMillisecondsOrDefault(
    dynamic value,
    DateTime defaultValue,
  ) {
    return fromMilliseconds(value) ?? defaultValue;
  }
}
