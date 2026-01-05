/// 数据源层导出
///
/// 统一导出所有模型、接口和实现
library;

// ============ 模型 ============

export 'models/api_group_info.dart';
export 'models/business_role.dart';
export 'models/group_status.dart';
export 'models/member_sync_result.dart';

// ============ 接口 ============

export 'interfaces/group_list_data_source.dart';
export 'interfaces/group_member_data_source.dart';
export 'interfaces/permission_service.dart';

// ============ 实现 ============

export 'impl/group_list_data_source_impl.dart';
export 'impl/group_member_data_source_impl.dart';
export 'impl/permission_service_impl.dart';
