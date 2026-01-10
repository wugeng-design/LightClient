import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:arise_edx/shared/providers/shared_providers.dart' show dioProvider;
import '../../../../presentation/providers/conversation/conversation_provider.dart'
    show
        conversationRepositoryProvider,
        groupsDaoProvider,
        vCardsDaoProvider,
        contactRepositoryProvider,
        imConfigProvider;
import '../../../../presentation/providers/user/im_session_provider.dart'
    show imUserIdProvider;
import '../../../../presentation/providers/user/im_user_info_provider.dart'
    show imUserInfoServiceProvider;
import 'api_conversation_list_source.dart';
import 'conversation_api_datasource.dart';
import 'conversation_api_datasource_http.dart';
import 'conversation_dto.dart';
import 'conversation_list_data_source.dart';
import 'data_source_mode.dart';
import 'hybrid_conversation_list_source.dart';
import 'xmpp_conversation_list_source.dart';

/// 会话列表数据源配置 Provider
///
/// 从 ImConfig 读取数据源模式配置
///
/// 支持三种模式：
/// - [DataSourceMode.xmpp]: 纯 XMPP 模式
/// - [DataSourceMode.hybridClassId]: ClassId + XMPP 混合模式（当前默认）
/// - [DataSourceMode.apiIncremental]: 全 API 增量混合模式
///
/// 切换方式：
/// - 代码配置：修改 ImConfig.conversationListMode 默认值
/// - 运行时配置：通过 imConfigProvider.overrideWithValue() 覆盖
final conversationListDataSourceModeProvider = Provider<DataSourceMode>((ref) {
  final config = ref.watch(imConfigProvider);
  return config.conversationListMode;
});

/// 会话列表数据源 Provider
///
/// 根据配置的数据源模式创建对应的数据源实现
///
/// 使用方式：
/// ```dart
/// final dataSource = ref.watch(conversationListDataSourceProvider);
/// final conversations = await dataSource.fetchConversations();
/// ```
///
/// 响应式监听：
/// ```dart
/// final stream = ref.watch(conversationListDataSourceProvider).watchConversations();
/// ```
///
/// 支持模式：
/// - xmpp: 纯 XMPP 模式
/// - hybridClassId: ClassId + XMPP 混合模式（当前默认）
/// - apiIncremental: 全 API 增量混合模式
final conversationListDataSourceProvider =
    Provider<ConversationListDataSource>((ref) {
  final mode = ref.watch(conversationListDataSourceModeProvider);

  switch (mode) {
    case DataSourceMode.xmpp:
      // 纯 XMPP 模式：只使用本地 XMPP 数据
      final conversationRepository = ref.watch(conversationRepositoryProvider);
      final vCardsDao = ref.watch(vCardsDaoProvider);
      final groupsDao = ref.watch(groupsDaoProvider);

      return XmppConversationListSource(
        conversationRepository: conversationRepository,
        vCardsDao: vCardsDao,
        groupsDao: groupsDao,
      );

    case DataSourceMode.hybridClassId:
      // 获取依赖
      final conversationRepository = ref.watch(conversationRepositoryProvider);
      final contactRepository = ref.watch(contactRepositoryProvider);
      final groupsDao = ref.watch(groupsDaoProvider);
      final currentUserUid = ref.watch(imUserIdProvider);

      // 获取 ImUserInfoService（可能未初始化）
      dynamic imUserInfoService;
      try {
        imUserInfoService = ref.watch(imUserInfoServiceProvider);
      } catch (e) {
        imUserInfoService = null;
      }

      return HybridConversationListSource(
        conversationRepository: conversationRepository,
        contactRepository: contactRepository,
        groupsDao: groupsDao,
        imUserInfoService: imUserInfoService,
        currentUserUid: currentUserUid,
      );

    case DataSourceMode.apiIncremental:
      // 全 API 增量混合模式：API 初始列表 + XMPP 实时更新
      final apiDatasource = ref.watch(conversationApiDatasourceProvider);
      final conversationRepository = ref.watch(conversationRepositoryProvider);

      return ApiConversationListSource(
        conversationApiDatasource: apiDatasource,
        conversationRepository: conversationRepository,
      );
  }
});

/// 会话列表数据源 Stream Provider
///
/// 响应式监听会话列表变化
///
/// 使用方式：
/// ```dart
/// final conversations = ref.watch(conversationListStreamProvider);
/// conversations.when(
///   data: (list) => ListView(...),
///   loading: () => CircularProgressIndicator(),
///   error: (e, s) => ErrorView(e),
/// );
/// ```
final conversationListStreamProvider =
    StreamProvider<List<ConversationDto>>((ref) {
  final dataSource = ref.watch(conversationListDataSourceProvider);
  return dataSource.watchConversations();
});

// ===========================================================================
// API 数据源 Provider
// ===========================================================================

/// 会话列表 API 数据源 Provider
///
/// 提供 HTTP API 访问能力，用于：
/// - ApiConversationListSource
/// - 独立调用 API（如获取单个会话信息）
///
/// 使用方式：
/// ```dart
/// final apiDatasource = ref.watch(conversationApiDatasourceProvider);
/// final conversation = await apiDatasource.getConversationByJid(jid);
/// ```
final conversationApiDatasourceProvider =
    Provider<ConversationApiDatasource>((ref) {
  final dio = ref.watch(dioProvider);
  return ConversationApiDatasourceHttp(dio);
});

// ===========================================================================
// 一致性验证配置
// ===========================================================================

/// 是否启用一致性验证 Provider
///
/// 从 ImConfig 读取配置
final enableConsistencyValidationProvider = Provider<bool>((ref) {
  final config = ref.watch(imConfigProvider);
  return config.enableConsistencyValidation;
});

/// 一致性验证采样率 Provider
///
/// 从 ImConfig 读取配置
final consistencyValidationSampleRateProvider = Provider<double>((ref) {
  final config = ref.watch(imConfigProvider);
  return config.consistencyValidationSampleRate;
});
