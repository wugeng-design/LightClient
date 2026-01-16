/// 用户信息数据源模块
///
/// 统一从 ApiUsers 表获取用户信息
///
/// 导出：
/// - UserInfoDto: 用户信息数据传输对象
/// - UserInfoDataSource: 数据源抽象接口
/// - ApiUserInfoSource: API 模式实现
/// - userInfoDataSourceProvider: 数据源 Provider
library;

export 'user_info_dto.dart';
export 'user_info_data_source.dart';
export 'api_user_info_source.dart';
export 'user_info_data_source_provider.dart';
