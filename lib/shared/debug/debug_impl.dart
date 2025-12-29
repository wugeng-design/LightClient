/// Debug 功能 - 真实实现（Debug/Profile 模式）
///
/// 重新导出所有 debug 页面和功能。
/// 仅在 Debug/Profile 构建中使用。
library;

// Debug 页面
export '../../features/auth/presentation/pages/auth_debug_page.dart';
export '../../features/im_v2/presentation/pages/im_debug_page_v2.dart';
export '../../features/im_v2/presentation/pages/debug/debug_unread_messages_page.dart';
export '../../features/im_v2/presentation/pages/debug/group_member_debug_page.dart';
export 'env_switch_page.dart';

// Debug 对话框方法在各自的页面中定义，这里不需要重新导出
// 如果需要统一管理，可以将它们抽取到单独的文件
