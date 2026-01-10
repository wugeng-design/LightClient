/// 用户信息数据源模块
///
/// 提供用户信息的多数据源抽象，支持：
/// - 纯 XMPP 模式（VCards）
/// - ClassId + XMPP 混合模式（ApiUsers + VCards，当前默认）
/// - 全 API 增量模式（仅 ApiUsers）
///
/// 导出：
/// - UserInfoDto: 用户信息数据传输对象
/// - UserInfoDataSource: 数据源抽象接口
/// - XmppUserInfoSource: 纯 XMPP 模式实现
/// - HybridUserInfoSource: 混合模式实现
/// - ApiUserInfoSource: API 模式实现
/// - userInfoDataSourceProvider: 数据源 Provider
library;

export 'user_info_dto.dart';
export 'user_info_data_source.dart';
export 'xmpp_user_info_source.dart';
export 'hybrid_user_info_source.dart';
export 'api_user_info_source.dart';
export 'user_info_data_source_provider.dart';
