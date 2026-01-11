/// Debug 工具集成配置
///
/// 集成:
/// - enterprise_state_inspector: Riverpod 状态时间线
/// - flutter_debug_overlay: Debug 面板 (2指长按)
///
/// 使用方式:
/// 1. main.dart 中添加 Observer:
///    ```dart
///    ProviderScope(
///      observers: DebugToolsSetup.riverpodObservers,
///      child: MyApp(),
///    )
///    ```
///
/// 2. app.dart 中添加 Overlay:
///    ```dart
///    MaterialApp(
///      builder: DebugToolsSetup.wrapWithOverlay,
///    )
///    ```
///
/// 3. shared_providers.dart 中添加 HTTP 拦截器:
///    ```dart
///    final interceptor = DebugToolsSetup.getDioHttpInterceptor();
///    if (interceptor != null) dio.interceptors.add(interceptor);
///    ```
library;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// 条件导入: 仅在 Debug 模式下导入真实实现
import 'debug_tools_stub.dart'
    if (dart.library.developer) 'debug_tools_impl.dart' as debug_tools;

/// Debug 工具配置
class DebugToolsSetup {
  DebugToolsSetup._();

  /// Riverpod Observers (用于 ProviderScope)
  ///
  /// Debug 模式: 返回 [StateInspectorRiverpodObserver]
  /// Release 模式: 返回空列表
  static List<ProviderObserver> get riverpodObservers {
    return debug_tools.getRiverpodObservers();
  }

  /// 包装 Widget 添加 Debug Overlay
  ///
  /// Debug 模式: 添加 StateInspectorOverlay + DebugOverlay
  /// Release 模式: 直接返回 child
  static Widget wrapWithOverlay(BuildContext context, Widget? child) {
    return debug_tools.wrapWithDebugOverlay(context, child);
  }

  /// 是否启用 Debug 工具
  ///
  /// 注意：实际的条件编译由 `dart.library.developer` 处理
  /// - Debug/Profile 模式: 使用 debug_tools_impl.dart (包含调试依赖)
  /// - Release 模式: 使用 debug_tools_stub.dart (空实现)
  ///
  /// 此属性可用于运行时检查，但实际依赖在编译时已确定
  static bool get isEnabled => kDebugMode || kProfileMode;

  /// 桥接 Talker 日志到 Debug Overlay
  ///
  /// 在 Talker 初始化后调用，将 Talker 日志同步到 flutter_debug_overlay 的 LogBucket
  static void bridgeTalkerToLogBucket() {
    debug_tools.bridgeTalkerToLogBucket();
  }

  /// 获取 Dio HTTP 日志拦截器
  ///
  /// 返回 DioLogInterceptor 用于记录 HTTP 请求到 Debug Overlay 的 HTTP 面板
  /// 返回 null 表示不需要添加拦截器 (Release 模式或调试功能未启用)
  ///
  /// 使用方式:
  /// ```dart
  /// final interceptor = DebugToolsSetup.getDioHttpInterceptor();
  /// if (interceptor != null) dio.interceptors.add(interceptor);
  /// ```
  static Interceptor? getDioHttpInterceptor() {
    return debug_tools.getDioHttpInterceptor();
  }
}
