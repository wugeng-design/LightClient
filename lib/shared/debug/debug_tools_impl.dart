/// Debug 工具 - 真实实现 (Debug 模式)
///
/// 集成:
/// - enterprise_state_inspector: Riverpod 状态时间线
/// - flutter_debug_overlay: Debug 面板
library;

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:enterprise_state_inspector/enterprise_state_inspector.dart';
import 'package:flutter_debug_overlay/flutter_debug_overlay.dart';
import 'package:talker_flutter/talker_flutter.dart' as talker;

import '../../core/config/dist_config.dart';
import '../../core/logging/talker_logger_adapter.dart';

/// 全局 LogBucket 实例 (用于 flutter_debug_overlay)
final LogBucket _logBucket = LogBucket();

/// 全局 HttpBucket 实例 (用于 HTTP 请求日志)
final HttpBucket _httpBucket = HttpBucket();

/// 获取 LogBucket (供外部桥接 Talker)
LogBucket get debugLogBucket => _logBucket;

/// 获取 HttpBucket (供外部桥接 HTTP 日志)
HttpBucket get debugHttpBucket => _httpBucket;

/// 返回 Riverpod Observers
///
/// 包含 StateInspectorRiverpodObserver 用于状态追踪
List<ProviderObserver> getRiverpodObservers() {
  return [
    StateInspectorRiverpodObserver(),
  ];
}

/// 包装 Widget 添加 Debug Overlays
///
/// 叠加顺序 (从内到外):
/// 1. child (原始内容)
/// 2. StateInspectorOverlay (Riverpod 状态时间线，浮动按钮)
/// 3. DebugOverlay (日志/HTTP 面板，2指长按触发)
///
/// 注意: 仅在 shouldShowDebugFeatures 时启用
/// - Debug 模式: 始终启用
/// - Release + DIST=internal: 启用
/// - Release + DIST=appstore: 禁用
Widget wrapWithDebugOverlay(BuildContext context, Widget? child) {
  final content = child ?? const SizedBox.shrink();

  // 非调试模式直接返回
  if (!DistConfig.shouldShowDebugFeatures) {
    return content;
  }

  // 确保 DebugOverlay 已启用
  DebugOverlay.enabled = true;

  // 1. 先包装 StateInspectorOverlay (Riverpod 状态追踪)
  final withStateInspector = StateInspectorOverlay(
    toggleAlignment: Alignment.centerRight,
    togglePadding: const EdgeInsets.only(right: 8),
    child: content,
  );

  // 2. 再包装 DebugOverlay (日志/HTTP 面板)
  return DebugOverlay(
    logBucket: _logBucket,
    httpBucket: _httpBucket,
    child: withStateInspector,
  );
}

/// Talker 日志订阅
StreamSubscription<talker.TalkerData>? _talkerSubscription;

/// 桥接 Talker 日志到 Debug Overlay 的 LogBucket
///
/// 在 Talker 初始化后调用，将所有 Talker 日志同步到 flutter_debug_overlay
void bridgeTalkerToLogBucket() {
  if (!DistConfig.shouldShowDebugFeatures) {
    return;
  }

  if (!TalkerLoggerAdapter.isInitialized) {
    return;
  }

  // 启用 DebugOverlay（LogBucket.add 依赖此标志）
  DebugOverlay.enabled = true;

  // 避免重复订阅
  _talkerSubscription?.cancel();

  // 订阅 Talker 日志流
  _talkerSubscription = TalkerLoggerAdapter.instance.stream.listen((data) {
    final level = _mapTalkerLevel(data);
    _logBucket.add(LogEvent(
      level: level,
      message: data.generateTextMessage(),
    ));
  });
}

/// 将 Talker 日志类型映射到 LogBucket 级别
LogLevel _mapTalkerLevel(talker.TalkerData data) {
  if (data is talker.TalkerError) {
    return LogLevel.error;
  } else if (data is talker.TalkerException) {
    return LogLevel.error;
  } else if (data is talker.TalkerLog) {
    final logLevel = data.logLevel;
    if (logLevel == null) return LogLevel.info;
    switch (logLevel) {
      case talker.LogLevel.critical:
        return LogLevel.error;
      case talker.LogLevel.error:
        return LogLevel.error;
      case talker.LogLevel.warning:
        return LogLevel.warning;
      case talker.LogLevel.info:
        return LogLevel.info;
      case talker.LogLevel.debug:
        return LogLevel.debug;
      // ignore: deprecated_member_use
      case talker.LogLevel.verbose:
        return LogLevel.trace;
    }
  }
  return LogLevel.info;
}

/// 获取 Dio HTTP 日志拦截器 (用于 Debug Overlay 的 HTTP 面板)
///
/// 返回 null 表示不需要添加拦截器 (调试功能未启用)
Interceptor? getDioHttpInterceptor() {
  if (!DistConfig.shouldShowDebugFeatures) {
    return null;
  }

  // 确保 DebugOverlay 已启用
  DebugOverlay.enabled = true;

  return DioLogInterceptor(_httpBucket);
}
