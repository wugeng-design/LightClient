/// IM 模块管理
///
/// 包含模块级别的管理和协调：
/// - ImModuleManager: 模块生命周期管理
/// - SendCoordinator: 发送协调器
/// - handlers/: 模块级处理器
/// - conversation_visibility: 会话可见性
library;

export 'im_module_manager.dart';
export 'send_coordinator.dart';
export 'conversation_visibility.dart';

// Handlers
export 'handlers/im_token_refresh_handler.dart';
export 'handlers/receipt_handler.dart';
