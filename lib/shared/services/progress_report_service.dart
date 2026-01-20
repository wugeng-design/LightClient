import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/core.dart';
import '../domain/entities/lesson_progress.dart';
import '../domain/repositories/progress_repository.dart';

/// 学习进度上报服务
///
/// 功能：
/// - 防抖上报：避免频繁触发 API 请求
/// - 离线缓存：断网时缓存进度数据，恢复后自动补报
/// - 自动上报：视频播放时定时上报进度
///
/// 使用场景：
/// - 录播课：每 N 秒上报观看进度
/// - 图文课：滚动到底部时上报
/// - 直播课/讨论课：进入时上报
class ProgressReportService {
  ProgressReportService({
    required ProgressRepository progressRepository,
    required SharedPreferences sharedPreferences,
  })  : _repository = progressRepository,
        _prefs = sharedPreferences;

  final ProgressRepository _repository;
  final SharedPreferences _prefs;

  // 防抖配置
  static const Duration _debounceInterval = Duration(seconds: 5);

  // 自动上报配置（录播课）
  static const Duration _autoReportInterval = Duration(seconds: 30);

  // 缓存 key
  static const String _cacheKey = 'progress_report_cache';

  // 防抖定时器（按课节ID分组）
  final Map<int, Timer?> _debounceTimers = {};

  // 自动上报定时器（按课节ID分组）
  final Map<int, Timer?> _autoReportTimers = {};

  // 待上报数据（防抖期间的最新数据）
  final Map<int, _ProgressReportData> _pendingReports = {};

  // 网络状态
  bool _isOnline = true;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;

  /// 初始化服务
  void initialize() {
    _listenToNetworkChanges();
    _replayCachedReportsIfNeeded();
  }

  /// 上报录播课进度（带防抖）
  ///
  /// [lessonId] 课节ID
  /// [watchDuration] 本次新增观看时长(秒)
  /// [currentPosition] 当前播放位置(秒)
  /// [totalDuration] 视频总时长(秒)
  Future<ProgressReportResult?> reportVideoProgress({
    required int lessonId,
    required int watchDuration,
    required int currentPosition,
    required int totalDuration,
  }) async {
    final data = _ProgressReportData(
      lessonId: lessonId,
      type: ProgressReportType.video,
      watchDuration: watchDuration,
      currentPosition: currentPosition,
      totalDuration: totalDuration,
    );

    return _reportWithDebounce(data);
  }

  /// 上报图文课进度（带防抖）
  ///
  /// [lessonId] 课节ID
  /// [scrollProgress] 滚动进度(0-100)
  Future<ProgressReportResult?> reportTextProgress({
    required int lessonId,
    required int scrollProgress,
  }) async {
    final data = _ProgressReportData(
      lessonId: lessonId,
      type: ProgressReportType.text,
      scrollProgress: scrollProgress,
    );

    return _reportWithDebounce(data);
  }

  /// 上报进入直播课/讨论课（立即上报，无防抖）
  ///
  /// [lessonId] 课节ID
  Future<ProgressReportResult?> reportEnter({
    required int lessonId,
  }) async {
    final data = _ProgressReportData(
      lessonId: lessonId,
      type: ProgressReportType.enter,
    );

    return _doReport(data);
  }

  /// 开始自动上报（录播课播放时调用）
  ///
  /// 每 30 秒自动上报一次进度
  void startAutoReport({
    required int lessonId,
    required int Function() getCurrentPosition,
    required int Function() getWatchDuration,
    required int totalDuration,
  }) {
    // 停止之前的定时器
    stopAutoReport(lessonId: lessonId);

    Logger.debug('[ProgressReport] Starting auto report for lesson $lessonId');

    _autoReportTimers[lessonId] = Timer.periodic(_autoReportInterval, (_) {
      reportVideoProgress(
        lessonId: lessonId,
        watchDuration: getWatchDuration(),
        currentPosition: getCurrentPosition(),
        totalDuration: totalDuration,
      );
    });
  }

  /// 停止自动上报
  void stopAutoReport({required int lessonId}) {
    _autoReportTimers[lessonId]?.cancel();
    _autoReportTimers.remove(lessonId);
    Logger.debug('[ProgressReport] Stopped auto report for lesson $lessonId');
  }

  /// 立即上报待处理的进度（用于退出页面等场景）
  Future<void> flushPendingReport({required int lessonId}) async {
    // 取消防抖定时器
    _debounceTimers[lessonId]?.cancel();
    _debounceTimers.remove(lessonId);

    // 上报待处理数据
    final pending = _pendingReports.remove(lessonId);
    if (pending != null) {
      Logger.debug('[ProgressReport] Flushing pending report for lesson $lessonId');
      await _doReport(pending);
    }
  }

  /// 带防抖的上报
  Future<ProgressReportResult?> _reportWithDebounce(_ProgressReportData data) async {
    final lessonId = data.lessonId;

    // 更新待上报数据
    _pendingReports[lessonId] = data;

    // 取消之前的定时器
    _debounceTimers[lessonId]?.cancel();

    // 创建新的定时器
    final completer = Completer<ProgressReportResult?>();

    _debounceTimers[lessonId] = Timer(_debounceInterval, () async {
      final pending = _pendingReports.remove(lessonId);
      _debounceTimers.remove(lessonId);

      if (pending != null) {
        final result = await _doReport(pending);
        if (!completer.isCompleted) {
          completer.complete(result);
        }
      } else {
        if (!completer.isCompleted) {
          completer.complete(null);
        }
      }
    });

    return completer.future;
  }

  /// 执行实际上报
  Future<ProgressReportResult?> _doReport(_ProgressReportData data) async {
    if (!_isOnline) {
      Logger.warning('[ProgressReport] Offline, caching report for lesson ${data.lessonId}');
      await _cacheReport(data);
      return null;
    }

    try {
      Logger.debug('[ProgressReport] Reporting progress for lesson ${data.lessonId}, type: ${data.type.value}');

      final result = await _repository.reportProgress(
        lessonId: data.lessonId,
        type: data.type,
        watchDuration: data.watchDuration,
        currentPosition: data.currentPosition,
        totalDuration: data.totalDuration,
        scrollProgress: data.scrollProgress,
      );

      Logger.info('[ProgressReport] ✅ Progress reported: lesson ${data.lessonId}, '
          'status: ${result.status.displayName}, completed: ${result.completed}');

      return result;
    } catch (e) {
      Logger.error('[ProgressReport] ❌ Failed to report progress: $e');
      // 上报失败，缓存到本地
      await _cacheReport(data);
      return null;
    }
  }

  /// 缓存上报数据
  Future<void> _cacheReport(_ProgressReportData data) async {
    try {
      final cached = _prefs.getStringList(_cacheKey) ?? [];
      cached.add(jsonEncode(data.toJson()));
      await _prefs.setStringList(_cacheKey, cached);
      Logger.debug('[ProgressReport] Cached report for lesson ${data.lessonId}');
    } catch (e) {
      Logger.error('[ProgressReport] Failed to cache report: $e');
    }
  }

  /// 监听网络状态变化
  void _listenToNetworkChanges() {
    _connectivitySubscription = Connectivity().onConnectivityChanged.listen((results) {
      final wasOffline = !_isOnline;
      _isOnline = !results.contains(ConnectivityResult.none);

      Logger.debug('[ProgressReport] Network status: ${_isOnline ? "Online" : "Offline"}');

      // 从离线恢复在线，触发补报
      if (wasOffline && _isOnline) {
        Logger.info('[ProgressReport] Network restored, replaying cached reports...');
        _replayCachedReports();
      }
    });
  }

  /// 补报缓存的进度
  Future<void> _replayCachedReports() async {
    try {
      final cached = _prefs.getStringList(_cacheKey);
      if (cached == null || cached.isEmpty) {
        Logger.debug('[ProgressReport] No cached reports to replay');
        return;
      }

      Logger.info('[ProgressReport] Replaying ${cached.length} cached reports...');

      final failed = <String>[];

      for (final jsonStr in cached) {
        try {
          final data = _ProgressReportData.fromJson(jsonDecode(jsonStr));
          await _repository.reportProgress(
            lessonId: data.lessonId,
            type: data.type,
            watchDuration: data.watchDuration,
            currentPosition: data.currentPosition,
            totalDuration: data.totalDuration,
            scrollProgress: data.scrollProgress,
          );
        } catch (e) {
          Logger.warning('[ProgressReport] Failed to replay one report: $e');
          failed.add(jsonStr);
        }
      }

      // 更新缓存（保留失败的）
      if (failed.isEmpty) {
        await _prefs.remove(_cacheKey);
        Logger.info('[ProgressReport] ✅ All cached reports replayed');
      } else {
        await _prefs.setStringList(_cacheKey, failed);
        Logger.warning('[ProgressReport] ${failed.length} reports still cached');
      }
    } catch (e) {
      Logger.error('[ProgressReport] Failed to replay cached reports: $e');
    }
  }

  /// 启动时检查并补报
  void _replayCachedReportsIfNeeded() {
    // 延迟 3 秒后检查，避免影响启动性能
    Future.delayed(const Duration(seconds: 3), () {
      _replayCachedReports();
    });
  }

  /// 清理资源
  void dispose() {
    // 取消所有定时器
    for (final timer in _debounceTimers.values) {
      timer?.cancel();
    }
    _debounceTimers.clear();

    for (final timer in _autoReportTimers.values) {
      timer?.cancel();
    }
    _autoReportTimers.clear();

    _connectivitySubscription?.cancel();
    Logger.debug('[ProgressReport] Service disposed');
  }
}

/// 进度上报数据（内部使用）
class _ProgressReportData {
  const _ProgressReportData({
    required this.lessonId,
    required this.type,
    this.watchDuration,
    this.currentPosition,
    this.totalDuration,
    this.scrollProgress,
  });

  final int lessonId;
  final ProgressReportType type;
  final int? watchDuration;
  final int? currentPosition;
  final int? totalDuration;
  final int? scrollProgress;

  Map<String, dynamic> toJson() {
    return {
      'lessonId': lessonId,
      'type': type.value,
      if (watchDuration != null) 'watchDuration': watchDuration,
      if (currentPosition != null) 'currentPosition': currentPosition,
      if (totalDuration != null) 'totalDuration': totalDuration,
      if (scrollProgress != null) 'scrollProgress': scrollProgress,
    };
  }

  factory _ProgressReportData.fromJson(Map<String, dynamic> json) {
    return _ProgressReportData(
      lessonId: json['lessonId'] as int,
      type: ProgressReportType.fromString(json['type'] as String),
      watchDuration: json['watchDuration'] as int?,
      currentPosition: json['currentPosition'] as int?,
      totalDuration: json['totalDuration'] as int?,
      scrollProgress: json['scrollProgress'] as int?,
    );
  }
}
