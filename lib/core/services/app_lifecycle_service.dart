/// 应用生命周期服务（全局基础设施）
///
/// 职责：
/// - 监听应用生命周期变化（前后台切换）
/// - 监听网络连接状态变化
/// - 通过 Stream 广播事件，支持多订阅者
///
/// 使用场景：
/// - IM 模块：前后台切换时验证连接、网络恢复时重连
/// - 数据刷新：前台时刷新数据
/// - 埋点：记录用户使用时长
/// - 推送：前台时静默处理推送
/// - 应用退出：持久化队列刷新、发送 XMPP 下线消息（Phase R24）
///
/// ⚠️ 迁移指南：
/// 当前项目中还有部分地方直接使用 WidgetsBindingObserver：
/// - HomePage: 前台时刷新数据
/// - AuthNotifier: 前台时检查 token
/// 这些是历史遗留，功能正常所以暂未迁移。
///
/// 📌 新增生命周期监听时的建议：
/// - 非 UI 组件（Service、UseCase、Notifier）→ 优先使用本服务
/// - UI 组件（Widget）且逻辑简单 → 可以继续用 WidgetsBindingObserver
/// - 需要跨组件协调 → 优先使用本服务
///
/// 使用方式：
/// ```dart
/// // 在 Provider 中创建单例
/// final appLifecycleServiceProvider = Provider((ref) {
///   final service = AppLifecycleService();
///   service.start();
///   ref.onDispose(() => service.stop());
///   return service;
/// });
///
/// // 订阅事件
/// ref.listen(appLifecycleServiceProvider, (_, service) {
///   service.events.listen((event) {
///     if (event is AppResumedLifecycleEvent) {
///       // 处理应用回前台
///     } else if (event is AppDetachingLifecycleEvent) {
///       // 处理应用即将退出
///     }
///   });
/// });
/// ```
library;

import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// ============================================================================
// 事件定义
// ============================================================================

/// 生命周期事件基类
sealed class AppLifecycleEvent {
  const AppLifecycleEvent();
}

/// 应用回前台事件
class AppResumedLifecycleEvent extends AppLifecycleEvent {
  /// 后台停留时间
  final Duration backgroundDuration;

  const AppResumedLifecycleEvent({required this.backgroundDuration});

  @override
  String toString() =>
      'AppResumedLifecycleEvent(bgDuration: ${backgroundDuration.inSeconds}s)';
}

/// 应用进入后台事件
class AppPausedLifecycleEvent extends AppLifecycleEvent {
  const AppPausedLifecycleEvent();

  @override
  String toString() => 'AppPausedLifecycleEvent()';
}

/// 网络恢复事件
class NetworkRestoredLifecycleEvent extends AppLifecycleEvent {
  const NetworkRestoredLifecycleEvent();

  @override
  String toString() => 'NetworkRestoredLifecycleEvent()';
}

/// 网络断开事件
class NetworkLostLifecycleEvent extends AppLifecycleEvent {
  const NetworkLostLifecycleEvent();

  @override
  String toString() => 'NetworkLostLifecycleEvent()';
}

/// 应用即将销毁事件
///
/// 🔧 Phase R24: 应用退出时的最后通知
/// 触发时机：应用进入 detached 或 hidden 状态
/// 用途：持久化队列刷新、发送 XMPP 下线消息
class AppDetachingLifecycleEvent extends AppLifecycleEvent {
  const AppDetachingLifecycleEvent();

  @override
  String toString() => 'AppDetachingLifecycleEvent()';
}

// ============================================================================
// 服务实现
// ============================================================================

/// 应用生命周期服务
///
/// 监听应用生命周期和网络状态，通过 Stream 广播事件
class AppLifecycleService with WidgetsBindingObserver {
  /// 事件流控制器（广播模式，支持多订阅者）
  final _eventController = StreamController<AppLifecycleEvent>.broadcast();

  /// 事件流
  Stream<AppLifecycleEvent> get events => _eventController.stream;

  /// 上次进入后台的时间
  DateTime? _lastPausedTime;

  /// 网络连接监听订阅
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;

  /// 上次网络状态是否断开
  bool _wasDisconnected = false;

  /// 是否已启动
  bool _isRunning = false;

  /// 日志回调（可选，用于调试）
  void Function(String message)? onLog;

  /// 启动服务
  ///
  /// 注册生命周期监听和网络状态监听
  void start() {
    if (_isRunning) {
      onLog?.call('[LifecycleService] 服务已在运行');
      return;
    }

    _isRunning = true;

    // 注册生命周期监听（不依赖 Widget）
    WidgetsBinding.instance.addObserver(this);

    // 监听网络连接状态变化
    _connectivitySubscription = Connectivity().onConnectivityChanged.listen(
      _onConnectivityChanged,
    );

    onLog?.call('[LifecycleService] 已启动');
  }

  /// 停止服务
  ///
  /// 移除所有监听
  void stop() {
    if (!_isRunning) {
      return;
    }

    _isRunning = false;

    // 移除生命周期监听
    WidgetsBinding.instance.removeObserver(this);

    // 取消网络连接监听
    _connectivitySubscription?.cancel();
    _connectivitySubscription = null;

    // 重置状态
    _lastPausedTime = null;
    _wasDisconnected = false;

    onLog?.call('[LifecycleService] 已停止');
  }

  /// 销毁服务
  void dispose() {
    stop();
    _eventController.close();
  }

  /// 应用生命周期变化回调
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.inactive:
        // 记录进入后台时间
        _lastPausedTime = DateTime.now();
        onLog?.call('[LifecycleService] 应用进入后台');
        _eventController.add(const AppPausedLifecycleEvent());

      case AppLifecycleState.resumed:
        // 从后台回前台
        _handleAppResumed();

      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
        // 🔧 Phase R24: 应用即将销毁，发送事件通知
        // 用于持久化队列刷新、XMPP 下线消息等清理工作
        onLog?.call('[LifecycleService] 应用即将销毁');
        _eventController.add(const AppDetachingLifecycleEvent());
        break;
    }
  }

  /// 处理应用回前台
  void _handleAppResumed() {
    final lastPaused = _lastPausedTime;
    final elapsed = lastPaused != null
        ? DateTime.now().difference(lastPaused)
        : Duration.zero;

    onLog?.call('[LifecycleService] 应用回前台: bgTime=${elapsed.inSeconds}s');

    _eventController.add(AppResumedLifecycleEvent(backgroundDuration: elapsed));
  }

  /// 处理网络状态变化
  void _onConnectivityChanged(List<ConnectivityResult> results) {
    final hasConnection =
        results.isNotEmpty && results.any((r) => r != ConnectivityResult.none);

    onLog?.call(
        '[LifecycleService] 网络状态: $results, connected=$hasConnection');

    if (!hasConnection) {
      // 记录断开状态
      _wasDisconnected = true;
      onLog?.call('[LifecycleService] 网络断开');
      _eventController.add(const NetworkLostLifecycleEvent());
      return;
    }

    // 网络恢复
    if (_wasDisconnected) {
      _wasDisconnected = false;
      onLog?.call('[LifecycleService] 网络恢复');
      _eventController.add(const NetworkRestoredLifecycleEvent());
    }
  }

  /// 是否正在运行
  bool get isRunning => _isRunning;

  // =========================================================================
  // 便捷订阅方法
  // =========================================================================

  /// 订阅应用回前台事件
  StreamSubscription<AppResumedLifecycleEvent> onAppResumed(
    void Function(AppResumedLifecycleEvent event) callback,
  ) {
    return events
        .where((e) => e is AppResumedLifecycleEvent)
        .cast<AppResumedLifecycleEvent>()
        .listen(callback);
  }

  /// 订阅应用进入后台事件
  StreamSubscription<AppPausedLifecycleEvent> onAppPaused(
    void Function(AppPausedLifecycleEvent event) callback,
  ) {
    return events
        .where((e) => e is AppPausedLifecycleEvent)
        .cast<AppPausedLifecycleEvent>()
        .listen(callback);
  }

  /// 订阅网络恢复事件
  StreamSubscription<NetworkRestoredLifecycleEvent> onNetworkRestored(
    void Function(NetworkRestoredLifecycleEvent event) callback,
  ) {
    return events
        .where((e) => e is NetworkRestoredLifecycleEvent)
        .cast<NetworkRestoredLifecycleEvent>()
        .listen(callback);
  }

  /// 订阅网络断开事件
  StreamSubscription<NetworkLostLifecycleEvent> onNetworkLost(
    void Function(NetworkLostLifecycleEvent event) callback,
  ) {
    return events
        .where((e) => e is NetworkLostLifecycleEvent)
        .cast<NetworkLostLifecycleEvent>()
        .listen(callback);
  }

  /// 订阅应用即将销毁事件
  ///
  /// 🔧 Phase R24: 用于应用退出时的清理工作
  StreamSubscription<AppDetachingLifecycleEvent> onAppDetaching(
    void Function(AppDetachingLifecycleEvent event) callback,
  ) {
    return events
        .where((e) => e is AppDetachingLifecycleEvent)
        .cast<AppDetachingLifecycleEvent>()
        .listen(callback);
  }
}

// ============================================================================
// Riverpod Provider
// ============================================================================

/// 全局应用生命周期服务 Provider
///
/// 这是一个全局单例，在应用启动时创建并立即开始监听。
/// 多个模块可以订阅同一个服务的事件流。
///
/// 使用方式：
/// ```dart
/// // 获取服务（在 ConsumerWidget/ConsumerState 中）
/// final lifecycleService = ref.watch(appLifecycleServiceProvider);
///
/// // 订阅特定事件
/// final subscription = lifecycleService.onAppResumed((event) {
///   // 处理应用回前台
/// });
///
/// // 或者订阅所有事件
/// final subscription = lifecycleService.events.listen((event) {
///   switch (event) {
///     case AppResumedLifecycleEvent():
///       // ...
///     case AppDetachingLifecycleEvent():
///       // 应用退出前的清理工作
///     case NetworkRestoredLifecycleEvent():
///       // ...
///     // ...
///   }
/// });
/// ```
final appLifecycleServiceProvider = Provider<AppLifecycleService>((ref) {
  final service = AppLifecycleService();
  service.start();

  ref.onDispose(() {
    service.dispose();
  });

  return service;
});
