/// 安全的 JSON 解析工具
///
/// 防止服务器返回异常数据导致应用崩溃
/// 所有外部数据解析都应使用这些方法
library;

import '../logging/logger.dart';

/// 安全 JSON 解析器
class SafeJsonParser {
  SafeJsonParser._();

  /// 安全地将值转换为 Map<String, dynamic>
  ///
  /// 如果转换失败返回 null
  static Map<String, dynamic>? asMap(dynamic value) {
    if (value == null) return null;
    if (value is Map<String, dynamic>) return value;
    if (value is Map) {
      try {
        return Map<String, dynamic>.from(value);
      } catch (e) {
        Logger.warning('SafeJsonParser: Failed to convert Map', error: e);
        return null;
      }
    }
    return null;
  }

  /// 安全地将值转换为 List<dynamic>
  ///
  /// 如果转换失败返回空列表
  static List<dynamic> asList(dynamic value) {
    if (value == null) return [];
    if (value is List<dynamic>) return value;
    if (value is List) {
      try {
        return List<dynamic>.from(value);
      } catch (e) {
        Logger.warning('SafeJsonParser: Failed to convert List', error: e);
        return [];
      }
    }
    return [];
  }

  /// 安全地解析 Map 列表
  ///
  /// 过滤掉无法解析的元素，不会抛出异常
  static List<Map<String, dynamic>> asMapList(dynamic value) {
    final list = asList(value);
    final result = <Map<String, dynamic>>[];
    for (final item in list) {
      final map = asMap(item);
      if (map != null) {
        result.add(map);
      }
    }
    return result;
  }

  /// 安全地解析对象列表
  ///
  /// [fromJson] 解析函数
  /// 过滤掉解析失败的元素，不会抛出异常
  static List<T> parseList<T>(
    dynamic value,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    final maps = asMapList(value);
    final result = <T>[];
    for (final map in maps) {
      try {
        result.add(fromJson(map));
      } catch (e) {
        Logger.warning('SafeJsonParser: Failed to parse list item', error: e);
        // 跳过解析失败的元素
      }
    }
    return result;
  }

  /// 安全地解析单个对象
  ///
  /// [fromJson] 解析函数
  /// 如果解析失败返回 null
  static T? parseObject<T>(
    dynamic value,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    final map = asMap(value);
    if (map == null) return null;
    try {
      return fromJson(map);
    } catch (e) {
      Logger.warning('SafeJsonParser: Failed to parse object', error: e);
      return null;
    }
  }

  /// 安全地获取字符串值
  static String? getString(Map<String, dynamic>? json, String key) {
    if (json == null) return null;
    final value = json[key];
    if (value == null) return null;
    if (value is String) return value;
    return value.toString();
  }

  /// 安全地获取字符串值，带默认值
  static String getStringOrDefault(
    Map<String, dynamic>? json,
    String key, [
    String defaultValue = '',
  ]) {
    return getString(json, key) ?? defaultValue;
  }

  /// 安全地获取整数值
  static int? getInt(Map<String, dynamic>? json, String key) {
    if (json == null) return null;
    final value = json[key];
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }

  /// 安全地获取整数值，带默认值
  static int getIntOrDefault(
    Map<String, dynamic>? json,
    String key, [
    int defaultValue = 0,
  ]) {
    return getInt(json, key) ?? defaultValue;
  }

  /// 安全地获取布尔值
  static bool? getBool(Map<String, dynamic>? json, String key) {
    if (json == null) return null;
    final value = json[key];
    if (value == null) return null;
    if (value is bool) return value;
    if (value is int) return value != 0;
    if (value is String) {
      return value.toLowerCase() == 'true' || value == '1';
    }
    return null;
  }

  /// 安全地获取布尔值，带默认值
  static bool getBoolOrDefault(
    Map<String, dynamic>? json,
    String key, [
    bool defaultValue = false,
  ]) {
    return getBool(json, key) ?? defaultValue;
  }

  /// 安全地获取 double 值
  static double? getDouble(Map<String, dynamic>? json, String key) {
    if (json == null) return null;
    final value = json[key];
    if (value == null) return null;
    if (value is double) return value;
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }

  /// 安全地获取嵌套 Map
  static Map<String, dynamic>? getMap(Map<String, dynamic>? json, String key) {
    if (json == null) return null;
    return asMap(json[key]);
  }

  /// 安全地获取列表
  static List<dynamic> getList(Map<String, dynamic>? json, String key) {
    if (json == null) return [];
    return asList(json[key]);
  }
}
