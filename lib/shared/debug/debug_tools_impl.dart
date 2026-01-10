/// Debug 工具 - 真实实现 (Debug 模式)
///
/// 集成:
/// - enterprise_state_inspector: Riverpod 状态时间线
/// - flutter_debug_overlay: Debug 面板
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:enterprise_state_inspector/enterprise_state_inspector.dart';
import 'package:flutter_debug_overlay/flutter_debug_overlay.dart';

import '../../core/config/app_review_config.dart';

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
  if (!AppReviewConfig.shouldShowDebugFeatures) {
    return content;
  }

  // 1. 先包装 StateInspectorOverlay (Riverpod 状态追踪)
  // toggleAlignment: 按钮位置（避免遮挡底部导航）
  // togglePadding: 按钮边距
  final withStateInspector = StateInspectorOverlay(
    toggleAlignment: Alignment.centerRight,
    togglePadding: const EdgeInsets.only(right: 8),
    child: content,
  );

  // 2. 再包装 DebugOverlay (日志/HTTP 面板)
  // 使用 DebugOverlay.builder 返回的 builder 函数
  final debugOverlayBuilder = DebugOverlay.builder(
    logBucket: _logBucket,
    httpBucket: _httpBucket,
    // 可以添加自定义 debug entries
    // debugEntries: [CustomDebugEntry()],
  );

  // 调用 builder 函数包装 withStateInspector
  return debugOverlayBuilder(context, withStateInspector);
}
