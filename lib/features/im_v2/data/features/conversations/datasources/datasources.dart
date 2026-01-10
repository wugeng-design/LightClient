/// 会话列表数据源模块
///
/// 提供会话列表的多数据源抽象，支持：
/// - 纯 XMPP 模式
/// - ClassId + XMPP 混合模式（当前默认）
/// - 全 API 增量混合模式
///
/// 导出：
/// - DataSourceMode: 数据源模式枚举
/// - ConversationDto: 会话数据传输对象
/// - MemberDto: 成员数据传输对象
/// - ConversationListDataSource: 数据源抽象接口
/// - ConsistencyValidator: 一致性验证器
/// - HybridConversationListSource: ClassId + XMPP 混合模式实现
/// - XmppConversationListSource: 纯 XMPP 模式实现
/// - ApiConversationListSource: 全 API 增量混合模式实现
/// - ConversationApiDatasource: API 数据源接口
/// - ConsistencyValidationService: 一致性验证服务
library;

export 'data_source_mode.dart';
export 'conversation_dto.dart';
export 'member_dto.dart';
export 'conversation_list_data_source.dart';
export 'conversation_api_datasource.dart';
export 'conversation_api_datasource_http.dart';
export 'hybrid_conversation_list_source.dart';
export 'xmpp_conversation_list_source.dart';
export 'api_conversation_list_source.dart';
export 'consistency_validation_service.dart';
export 'conversation_list_data_source_provider.dart';
