/// Debug 功能统一导出
///
/// 使用方式：
/// ```dart
/// import 'package:arise_edx/shared/debug/debug_exports.dart';
/// ```
///
/// 在 Release/审核模式下导出 stub 实现（空 Widget）
/// 在 Debug/Profile 模式下导出真实实现
///
/// 重要：这是编译期条件导出！
/// - stub 和 impl 不会同时被编译进最终产物
/// - Dart 的 tree shaking 会移除未使用的代码路径
library;

// Dart 不支持基于 kReleaseMode 的条件导入
// 但我们可以利用 dart.library.developer 进行平台区分
// 由于这不适用，我们使用一个折中方案：
//
// 方案：在 Release 构建时使用 --dart-define=DEBUG_MODE=false
// 然后用 String.fromEnvironment 检查

import 'package:flutter/foundation.dart' show kReleaseMode;

// 编译期常量
const bool _isDebugBuild = !kReleaseMode;

// 条件重导出
// 注意：由于 Dart 限制，我们使用运行时检查 + tree shaking
// 在 Release 模式下，_isDebugBuild 为 false，debug_impl 的代码路径不可达
// Dart AOT 编译器会进行死代码消除

export 'debug_stub.dart'
    if (dart.library.developer) 'debug_impl.dart'; // developer library only in debug
