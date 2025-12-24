import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/logging/logger.dart';
import '../../domain/entities/class_info.dart';
import '../../domain/entities/class_members.dart';
import '../../domain/entities/course.dart';
import '../../domain/enums/enums.dart';
import '../../domain/repositories/class_repository.dart';
import '../datasources/class_remote_datasource.dart';
import '../models/class_info_dto.dart';

/// Class repository implementation with 15-day persistent cache
///
/// **缓存策略（v2.6 优化）**：
/// - ✅ **15 天有效期**：班级信息变化不频繁
/// - ✅ **两级缓存**：内存（快）+ SharedPreferences（持久化）
/// - ✅ **SWR 模式**：缓存过期时后台刷新，但不清理旧数据
/// - ✅ **API 失败回退**：使用过期缓存兜底，保证本地有数可用
/// - ✅ **触发点**：
///   - 下拉刷新（forceRefresh）
///   - 发现新会话（自动检查 hasClassId）
class ClassRepositoryImpl implements ClassRepository {
  ClassRepositoryImpl(
    this._remoteDatasource,
    this._prefs,
  );

  final ClassRemoteDatasource _remoteDatasource;
  final SharedPreferences _prefs;

  // ============================================================================
  // Cache Configuration
  // ============================================================================

  /// Cache validity: 15 days (class info rarely changes)
  static const Duration _cacheValidDuration = Duration(days: 15);

  /// Cache keys
  static const String _cacheKeyPrefix = 'class_list_cache_';
  static const String _cacheTimeKeyPrefix = 'class_list_cache_timestamp_';

  // ============================================================================
  // Memory Cache (Level 1: Fast)
  // ============================================================================

  /// Memory cache: status → classes
  final Map<String, List<ClassInfo>> _memoryCache = {};

  // ============================================================================
  // Public API
  // ============================================================================

  @override
  Future<List<ClassInfo>> getClasses({
    ClassStatus? status,
  }) async {
    final cacheKey = _getCacheKey(status);
    final cacheTimeKey = _getCacheTimeKey(status);

    // 1. Check memory cache (fastest) ⚡
    if (_memoryCache.containsKey(cacheKey)) {
      final cached = _memoryCache[cacheKey]!;
      Logger.debug('[ClassCache] Memory cache hit (${cached.length} classes)');
      return cached;
    }

    // 2. Check persistent cache (SharedPreferences) 💾
    final cachedJson = _prefs.getString(cacheKey);
    final cachedTime = _prefs.getInt(cacheTimeKey);

    if (cachedJson != null && cachedTime != null) {
      final classes = _parseCachedJson(cachedJson);
      _memoryCache[cacheKey] = classes; // Warm up memory cache

      final cacheAge = DateTime.now().millisecondsSinceEpoch - cachedTime;
      final isExpired = cacheAge >= _cacheValidDuration.inMilliseconds;

      if (!isExpired) {
        // ✅ Valid cache
        Logger.debug('[ClassCache] Persistent cache hit (${classes.length} classes, age: ${(cacheAge / 3600000).toStringAsFixed(1)}h)');
        return classes;
      } else {
        // ⚠️ Cache expired, but return it first (SWR pattern)
        Logger.debug('[ClassCache] Cache expired (age: ${(cacheAge / 86400000).toStringAsFixed(1)} days), using stale data + background refresh');

        // Background refresh (Fire-and-forget) 🔄
        _backgroundRefresh(status, cacheKey, cacheTimeKey);

        // Return stale data immediately (SWR)
        return classes;
      }
    }

    // 3. No cache, fetch from API (cold start)
    Logger.debug('[ClassCache] Cold start, fetching from API...');
    return await _fetchAndCache(status, cacheKey, cacheTimeKey);
  }

  @override
  Future<List<ClassInfo>> forceRefresh({
    ClassStatus? status,
  }) async {
    final cacheKey = _getCacheKey(status);
    final cacheTimeKey = _getCacheTimeKey(status);

    Logger.debug('[ClassCache] Force refresh triggered');

    // ⭐ 不先清除内存缓存，等 API 成功后再更新
    // 这样 API 失败时仍有缓存可用
    try {
      // Call API
      final dtos = await _remoteDatasource.getClasses(
        status: status?.value,
      );
      final classes = dtos.map((e) => e.toEntity()).toList();

      // API 成功后才更新缓存
      await _saveToPersistentCache(classes, cacheKey, cacheTimeKey);
      _memoryCache[cacheKey] = classes;

      Logger.debug('[ClassCache] Force refresh success (${classes.length} classes)');
      return classes;
    } catch (e) {
      Logger.warning('[ClassCache] Force refresh API failed: $e');

      // API 失败，返回旧缓存（内存或持久化）
      if (_memoryCache.containsKey(cacheKey)) {
        Logger.debug('[ClassCache] Fallback to memory cache');
        return _memoryCache[cacheKey]!;
      }

      final cachedJson = _prefs.getString(cacheKey);
      if (cachedJson != null) {
        final classes = _parseCachedJson(cachedJson);
        Logger.debug('[ClassCache] Fallback to persistent cache (${classes.length} classes)');
        _memoryCache[cacheKey] = classes;
        return classes;
      }

      // 无缓存可用，抛出异常
      rethrow;
    }
  }

  @override
  Future<bool> hasClassId(int classId) async {
    // Check all cached class lists (all status values)
    final allStatuses = [
      null, // No filter
      ClassStatus.notStarted,
      ClassStatus.ongoing,
      ClassStatus.completed,
    ];

    for (final status in allStatuses) {
      final cacheKey = _getCacheKey(status);

      // Check memory cache first
      if (_memoryCache.containsKey(cacheKey)) {
        final classes = _memoryCache[cacheKey]!;
        if (classes.any((c) => c.id == classId)) {
          return true;
        }
        continue;
      }

      // Check persistent cache
      final cachedJson = _prefs.getString(cacheKey);
      if (cachedJson != null) {
        final classes = _parseCachedJson(cachedJson);
        if (classes.any((c) => c.id == classId)) {
          return true;
        }
      }
    }

    return false;
  }

  @override
  Future<ClassMembers> getClassMembers({
    required int classId,
  }) async {
    final dto = await _remoteDatasource.getClassMembers(classId: classId);
    return dto.toEntity();
  }

  @override
  Future<List<Course>> getClassCourses({
    required int classId,
    CourseStatus? status,
  }) async {
    final dtos = await _remoteDatasource.getClassCourses(
      classId: classId,
      status: status?.value,
    );
    return dtos.map((e) => e.toEntity()).toList();
  }

  @override
  Future<void> clearCache() async {
    Logger.info('[ClassCache] Clearing all cache (logout)...');

    // 1. Clear memory cache
    _memoryCache.clear();

    // 2. Clear persistent cache (all status variants)
    final allStatuses = [
      null, // No filter (all)
      ClassStatus.notStarted,
      ClassStatus.ongoing,
      ClassStatus.completed,
    ];

    for (final status in allStatuses) {
      final cacheKey = _getCacheKey(status);
      final cacheTimeKey = _getCacheTimeKey(status);
      await _prefs.remove(cacheKey);
      await _prefs.remove(cacheTimeKey);
    }

    Logger.debug('[ClassCache] All cache cleared');
  }

  // ============================================================================
  // Private Helpers
  // ============================================================================

  /// Generate cache key
  String _getCacheKey(ClassStatus? status) {
    return '$_cacheKeyPrefix${status?.value ?? 'all'}';
  }

  /// Generate cache time key
  String _getCacheTimeKey(ClassStatus? status) {
    return '$_cacheTimeKeyPrefix${status?.value ?? 'all'}';
  }

  /// Fetch from API and cache
  ///
  /// ⭐ 安全模式：API 成功后才更新缓存，失败时优先使用旧缓存
  Future<List<ClassInfo>> _fetchAndCache(
    ClassStatus? status,
    String cacheKey,
    String cacheTimeKey,
  ) async {
    try {
      // Call API
      final dtos = await _remoteDatasource.getClasses(
        status: status?.value,
      );
      final classes = dtos.map((e) => e.toEntity()).toList();

      // API 成功后才更新缓存 ✅
      await _saveToPersistentCache(classes, cacheKey, cacheTimeKey);
      _memoryCache[cacheKey] = classes;

      Logger.debug('[ClassCache] Fetched and cached ${classes.length} classes');
      return classes;
    } catch (e, stackTrace) {
      Logger.warning('[ClassCache] API failed: $e');

      // API 失败，优先使用内存缓存 ⛑️
      if (_memoryCache.containsKey(cacheKey)) {
        Logger.debug('[ClassCache] Fallback to memory cache');
        return _memoryCache[cacheKey]!;
      }

      // 其次使用持久化缓存 ⛑️
      final cachedJson = _prefs.getString(cacheKey);
      if (cachedJson != null) {
        final classes = _parseCachedJson(cachedJson);
        Logger.debug('[ClassCache] Fallback to persistent cache (${classes.length} classes)');
        _memoryCache[cacheKey] = classes;
        return classes;
      }

      // 无缓存可用，抛出异常
      Logger.warning('[ClassCache] No fallback cache available');
      Error.throwWithStackTrace(e, stackTrace);
    }
  }

  /// Background refresh (Fire-and-forget)
  void _backgroundRefresh(
    ClassStatus? status,
    String cacheKey,
    String cacheTimeKey,
  ) {
    Future(() async {
      try {
        await _fetchAndCache(status, cacheKey, cacheTimeKey);
        Logger.debug('[ClassCache] Background refresh completed');
      } catch (e) {
        Logger.warning('[ClassCache] Background refresh failed: $e (keeping stale cache)');
      }
    });
  }

  /// Save to persistent cache (SharedPreferences)
  Future<void> _saveToPersistentCache(
    List<ClassInfo> classes,
    String cacheKey,
    String cacheTimeKey,
  ) async {
    // Convert to JSON
    final dtos = classes.map((entity) => ClassInfoDto.fromEntity(entity)).toList();
    final json = jsonEncode(dtos.map((dto) => dto.toJson()).toList());

    // Save to SharedPreferences
    await _prefs.setString(cacheKey, json);
    await _prefs.setInt(cacheTimeKey, DateTime.now().millisecondsSinceEpoch);
  }

  /// Parse cached JSON
  List<ClassInfo> _parseCachedJson(String cachedJson) {
    try {
      final List<dynamic> jsonList = jsonDecode(cachedJson) as List;
      final dtos = jsonList.map((json) => ClassInfoDto.fromJson(json as Map<String, dynamic>)).toList();
      return dtos.map((dto) => dto.toEntity()).toList();
    } catch (e) {
      Logger.warning('[ClassCache] Failed to parse cached JSON: $e');
      return [];
    }
  }
}
