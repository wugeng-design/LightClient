/// 群组/MUC 功能
///
/// 包含群组相关的所有功能：
/// - MUC 管理器
/// - 群组服务（头像、状态）
/// - 群组数据源
/// - 群组事件处理
library;

export 'muc_manager.dart';
export 'room_join_state_tracker.dart';

// Services
export 'services/group_avatar_service.dart';
export 'services/group_operation_service.dart';
export 'services/group_operation_service_provider.dart';
export 'services/group_status_manager.dart';

// Datasources
export 'datasources/group_list_data_source.dart';
export 'datasources/group_list_data_source_impl.dart';
export 'datasources/group_member_data_source.dart';
export 'datasources/group_member_data_source_impl.dart';
export 'datasources/api_group_info.dart';
export 'datasources/group_status.dart';

// Handlers
export 'handlers/muc_rejoin_handler.dart';
