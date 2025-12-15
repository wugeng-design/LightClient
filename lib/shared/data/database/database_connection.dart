/// Shared数据库连接工厂
///
/// 使用条件导入实现平台适配

// 条件导入：根据平台选择不同的实现
export 'database_connection_native.dart'
    if (dart.library.html) 'database_connection_web.dart';
