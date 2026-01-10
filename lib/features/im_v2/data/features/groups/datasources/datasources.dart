/// 群组数据源
///
/// 包含群列表和群成员数据源接口与实现
///
/// 多模式群信息数据源：
/// - [GroupInfoDataSource]: 抽象接口
/// - [XmppGroupInfoSource]: XMPP 模式（Groups 表）
/// - [HybridGroupInfoSource]: 混合模式（ApiGroups + Groups）
/// - [ApiGroupInfoSource]: API 模式（ApiGroups 表）
/// - [GroupInfoDto]: 群信息 DTO
///
/// Provider:
/// - [groupInfoDataSourceProvider]: 根据模式创建数据源
/// - [groupInfoStreamProvider]: 响应式监听群信息
/// - [batchGroupInfoProvider]: 批量获取群信息
library;

// 模型
export 'api_group_info.dart';
export 'group_status.dart';
export 'group_info_dto.dart';

// 接口
export 'group_list_data_source.dart';
export 'group_member_data_source.dart';
export 'group_info_data_source.dart';

// 实现
export 'group_list_data_source_impl.dart';
export 'group_member_data_source_impl.dart';
export 'xmpp_group_info_source.dart';
export 'api_group_info_source.dart';
export 'hybrid_group_info_source.dart';

// Provider
export 'group_info_data_source_provider.dart';
