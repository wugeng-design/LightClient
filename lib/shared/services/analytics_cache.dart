import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/core.dart';
import 'analytics_events.dart';

/// 数据分析离线缓存
///
/// 负责在离线时缓存事件数据，并在恢复网络时补报
///
/// 更新: 2025-01-15

class AnalyticsCache {
  static const String _cacheKey = 'analytics_events_cache';
  static const int _maxCacheSize = 1000; // 最多缓存 1000 条事件

  /// 缓存事件到本地存储
  ///
  /// 将无法发送的事件保存到 SharedPreferences
  Future<void> cacheEvents(List<AnalyticsEvent> events) async {
    if (events.isEmpty) return;

    try {
      final prefs = await SharedPreferences.getInstance();

      // 读取现有缓存
      final cached = await _loadCachedData();

      // 将事件转换为 JSON
      final newEventJsons = events.map((e) => e.toJson()).toList();

      // 添加新事件（限制总数）
      final allEvents = [...cached, ...newEventJsons];
      final eventsToCache = allEvents.length > _maxCacheSize
          ? allEvents.sublist(allEvents.length - _maxCacheSize)
          : allEvents;

      // 序列化并保存
      await prefs.setString(_cacheKey, jsonEncode(eventsToCache));
    } catch (e) {
      // 缓存失败不影响主流程，只记录日志
      Logger.error('[Analytics] Failed to cache events: $e');
    }
  }

  /// 读取缓存的事件
  ///
  /// 返回所有缓存的事件，用于网络恢复后补报
  Future<List<Map<String, dynamic>>> loadCachedEvents() async {
    return await _loadCachedData();
  }

  /// 清空缓存
  ///
  /// 在成功上报后清空缓存
  Future<void> clearCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_cacheKey);
    } catch (e) {
      Logger.error('[Analytics] Failed to clear cache: $e');
    }
  }

  /// 获取缓存大小（事件数量）
  Future<int> getCacheSize() async {
    final cached = await _loadCachedData();
    return cached.length;
  }

  /// 从 SharedPreferences 读取缓存数据
  Future<List<Map<String, dynamic>>> _loadCachedData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = prefs.getString(_cacheKey);

      if (jsonStr == null || jsonStr.isEmpty) {
        return [];
      }

      final List<dynamic> jsonList = jsonDecode(jsonStr);
      return jsonList.cast<Map<String, dynamic>>();
    } catch (e) {
      Logger.error('[Analytics] Failed to load cached data: $e');
      return [];
    }
  }

  /// 部分删除缓存（删除已成功上报的事件）
  ///
  /// [count] 要删除的事件数量（从头开始）
  Future<void> removeFirstN(int count) async {
    if (count <= 0) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = await _loadCachedData();

      if (cached.isEmpty || count >= cached.length) {
        // 如果要删除的数量大于等于缓存总数，直接清空
        await clearCache();
        return;
      }

      // 保留剩余的事件
      final remaining = cached.sublist(count);
      await prefs.setString(_cacheKey, jsonEncode(remaining));
    } catch (e) {
      Logger.error('[Analytics] Failed to remove cached events: $e');
    }
  }
}
