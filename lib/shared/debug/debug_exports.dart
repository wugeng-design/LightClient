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

// 条件重导出
// 注意：利用 dart.library.developer 进行条件导出
// developer library 仅在 debug 模式下可用
// 在 Release 模式下，使用 stub 实现
export 'debug_stub.dart'
    if (dart.library.developer) 'debug_impl.dart';
