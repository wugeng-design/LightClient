/// Debug 工具 - Stub 实现 (Release 模式)
///
/// Release 模式下返回空实现，不引入任何 Debug 依赖
library;

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 返回空 Observer 列表
List<ProviderObserver> getRiverpodObservers() => const [];

/// 直接返回 child，不添加任何 Overlay
Widget wrapWithDebugOverlay(BuildContext context, Widget? child) {
  return child ?? const SizedBox.shrink();
}

/// 空实现 - Release 模式不桥接日志
void bridgeTalkerToLogBucket() {}

/// 空实现 - Release 模式不添加 HTTP 日志拦截器
Interceptor? getDioHttpInterceptor() => null;
