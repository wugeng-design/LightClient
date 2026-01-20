import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/core.dart';
import '../../features/im_v2/data/models/notification_device_model.dart';
import 'analytics_events.dart';
import 'analytics_cache.dart';

/// 数据分析上报队列
///
/// 负责批量上报、事件去重、离线缓存等功能
///
/// 更新: 2025-01-15

class AnalyticsReportQueue {
  // 批量上报配置
  static const int _batchSize = 10; // 累积 10 条事件后立即上报
  static const Duration _batchInterval = Duration(seconds: 30); // 或 30 秒后上报
  static const Duration _deduplicateWindow = Duration(seconds: 1); // 去重时间窗口

  // 队列和定时器
  final List<AnalyticsEvent> _queue = [];
  Timer? _batchTimer;

  // 去重记录（记录最近 1 秒内的事件指纹）
  final Map<String, int> _recentEventFingerprints = {};

  // 离线缓存
  final AnalyticsCache _cache = AnalyticsCache();

  // 网络状态
  bool _isOnline = true;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;

  // SharedPreferences 键名
  static const String _userIdKey = 'analytics_user_id';

  /// 初始化队列（监听网络状态）
  void initialize() {
    _listenToNetworkChanges();
    _replayOfflineEventsIfNeeded();
  }

  /// 添加事件到队列
  void addEvent(AnalyticsEvent event) {
    // 1. 去重检查
    if (_isDuplicate(event)) {
      Logger.debug('[Analytics] Duplicate event filtered: ${event.eventType}');
      return;
    }

    // 2. 添加到队列
    _queue.add(event);
    Logger.debug('[Analytics] Event added to queue: ${event.eventType} (queue size: ${_queue.length})');

    // 3. 判断是否需要立即上报
    if (_queue.length >= _batchSize) {
      _flush();
    } else {
      // 启动定时器（如果还没有启动）
      _batchTimer ??= Timer(_batchInterval, _flush);
    }
  }

  /// 立即上报队列中的所有事件
  Future<void> _flush() async {
    if (_queue.isEmpty) return;

    // 取消定时器
    _batchTimer?.cancel();
    _batchTimer = null;

    // 复制队列并清空（避免上报过程中新事件影响）
    final events = List<AnalyticsEvent>.from(_queue);
    _queue.clear();

    Logger.info('[Analytics] Flushing ${events.length} events...');

    // 检查网络状态
    if (!_isOnline) {
      Logger.warning('[Analytics] Offline, caching ${events.length} events');
      await _cache.cacheEvents(events);
      return;
    }

    // 尝试上报
    try {
      await _sendEvents(events);
      Logger.info('[Analytics] ✅ Successfully sent ${events.length} events');
    } catch (e) {
      Logger.error('[Analytics] ❌ Failed to send events: $e');
      // 发送失败，缓存到本地
      await _cache.cacheEvents(events);
    }
  }

  /// 发送事件到服务器
  Future<void> _sendEvents(List<AnalyticsEvent> events) async {
    // TODO: 实现实际的网络请求
    // 这里需要调用后端的 POST /api/v1/analytics/events 接口

    // 获取用户基础信息
    final commonInfo = await _getCommonInfo();

    // 将事件转换为 JSON 并注入基础信息
    final eventsWithCommonInfo = events.map((e) {
      final eventJson = e.toJson();
      // 将基础信息添加到每个事件的顶层
      return {
        ...commonInfo,
        ...eventJson,
      };
    }).toList();

    final payload = {
      'events': eventsWithCommonInfo,
    };

    // 模拟网络请求
    // final response = await http.post(
    //   Uri.parse('${AppConfig.baseUrl}/api/v1/analytics/events'),
    //   headers: {'Content-Type': 'application/json'},
    //   body: jsonEncode(payload),
    // );
    //
    // if (response.statusCode != 200) {
    //   throw Exception('Server returned ${response.statusCode}');
    // }

    // 临时：只记录日志（显示第一个事件的完整结构）
    Logger.debug('[Analytics] Payload ready: ${payload['events']!.length} events');
    if (eventsWithCommonInfo.isNotEmpty) {
      Logger.debug('[Analytics] Sample event with common info: ${eventsWithCommonInfo.first}');
    }
  }

  /// 获取公共基础信息（用户ID、设备ID等）
  Future<Map<String, dynamic>> _getCommonInfo() async {
    try {
      // 获取用户ID（从 SharedPreferences 读取）
      final prefs = await SharedPreferences.getInstance();
      final userId = prefs.getInt(_userIdKey);

      // 获取设备信息
      final deviceInfo = await DeviceInfoHelper.getDeviceInfo();

      return {
        if (userId != null) 'userId': userId,
        'deviceId': deviceInfo.deviceId,
        'platform': deviceInfo.platform,
        if (deviceInfo.deviceModel != null) 'deviceModel': deviceInfo.deviceModel,
        if (deviceInfo.osVersion != null) 'osVersion': deviceInfo.osVersion,
        if (deviceInfo.appVersion != null) 'appVersion': deviceInfo.appVersion,
      };
    } catch (e) {
      Logger.error('[Analytics] Failed to get common info: $e');
      // 返回最基本的信息
      return {
        'deviceId': 'unknown',
        'platform': 'unknown',
      };
    }
  }

  /// 去重检查
  bool _isDuplicate(AnalyticsEvent event) {
    // 生成事件指纹（事件类型 + 时间戳秒级）
    final fingerprint = '${event.eventType}_${event.timestamp}';
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;

    // 清理过期的指纹（超过去重窗口）
    _recentEventFingerprints.removeWhere((key, timestamp) {
      return now - timestamp > _deduplicateWindow.inSeconds;
    });

    // 检查是否重复
    if (_recentEventFingerprints.containsKey(fingerprint)) {
      return true;
    }

    // 记录新指纹
    _recentEventFingerprints[fingerprint] = now;
    return false;
  }

  /// 监听网络状态变化
  void _listenToNetworkChanges() {
    _connectivitySubscription = Connectivity().onConnectivityChanged.listen((results) {
      final wasOffline = !_isOnline;
      _isOnline = !results.contains(ConnectivityResult.none);

      Logger.debug('[Analytics] Network status: ${_isOnline ? "Online" : "Offline"}');

      // 从离线恢复在线，触发补报
      if (wasOffline && _isOnline) {
        Logger.info('[Analytics] Network restored, replaying cached events...');
        _replayOfflineEvents();
      }
    });
  }

  /// 补报离线缓存的事件
  Future<void> _replayOfflineEvents() async {
    try {
      final cachedEvents = await _cache.loadCachedEvents();

      if (cachedEvents.isEmpty) {
        Logger.debug('[Analytics] No cached events to replay');
        return;
      }

      Logger.info('[Analytics] Replaying ${cachedEvents.length} cached events...');

      // 尝试发送缓存的事件
      await _sendCachedEvents(cachedEvents);

      // 发送成功，清空缓存
      await _cache.clearCache();
      Logger.info('[Analytics] ✅ Successfully replayed cached events');
    } catch (e) {
      Logger.error('[Analytics] ❌ Failed to replay cached events: $e');
      // 发送失败，保留缓存等待下次重试
    }
  }

  /// 启动时检查并补报离线事件
  void _replayOfflineEventsIfNeeded() {
    // 延迟 2 秒后检查，避免影响启动性能
    Future.delayed(const Duration(seconds: 2), () {
      _replayOfflineEvents();
    });
  }

  /// 发送缓存的事件（JSON 格式）
  Future<void> _sendCachedEvents(List<Map<String, dynamic>> events) async {
    // TODO: 实现实际的网络请求

    // 获取用户基础信息
    final commonInfo = await _getCommonInfo();

    // 将基础信息注入到缓存的事件中
    final eventsWithCommonInfo = events.map((eventJson) {
      return {
        ...commonInfo,
        ...eventJson,
      };
    }).toList();

    // TODO: 实现网络请求
    // final payload = {'events': eventsWithCommonInfo};
    // final response = await http.post(...);

    // 模拟网络请求
    Logger.debug('[Analytics] Sending ${eventsWithCommonInfo.length} cached events with common info');
    if (eventsWithCommonInfo.isNotEmpty) {
      Logger.debug('[Analytics] Sample cached event: ${eventsWithCommonInfo.first}');
    }

    // 临时：直接成功
    await Future.delayed(const Duration(milliseconds: 100));
  }

  /// 强制立即上报（用于 App 进入后台等场景）
  Future<void> flushImmediately() async {
    Logger.info('[Analytics] Force flush triggered');
    await _flush();
  }

  /// 获取当前队列大小
  int get queueSize => _queue.length;

  /// 获取缓存大小
  Future<int> getCacheSize() async {
    return await _cache.getCacheSize();
  }

  /// 清理资源
  void dispose() {
    _batchTimer?.cancel();
    _connectivitySubscription?.cancel();
    Logger.debug('[Analytics] Queue disposed');
  }
}
