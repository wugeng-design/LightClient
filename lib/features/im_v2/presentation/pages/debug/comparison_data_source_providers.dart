/// 数据源对比调试 Provider
///
/// 为对比调试页面创建独立的数据源实例，每个数据源模式一个独立的 Provider。
/// 使用 Provider.family 实现数据源隔离，不共用全局配置。
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/features/conversations/datasources/api_conversation_list_source.dart';
import '../../../data/features/conversations/datasources/conversation_dto.dart';
import '../../../data/features/conversations/datasources/conversation_list_data_source.dart';
import '../../../data/features/conversations/datasources/conversation_list_data_source_provider.dart'
    show conversationApiDatasourceProvider, apiGroupSyncServiceProvider;
import '../../../data/features/conversations/datasources/data_source_mode.dart';
import '../../../data/features/conversations/datasources/hybrid_conversation_list_source.dart';
import '../../../data/features/conversations/datasources/xmpp_conversation_list_source.dart';
import '../../providers/conversation/conversation_provider.dart';
import '../../providers/infrastructure/api_data_providers.dart'
    show apiGroupsDaoRequiredProvider;
import '../../providers/user/im_session_provider.dart';
import '../../providers/user/im_user_info_provider.dart';
import 'comparison_models.dart';

// =============================================================================
// 独立数据源 Provider（用于对比调试）
// =============================================================================

/// 为指定数据源模式创建独立的数据源实例
///
/// 使用 Provider.family 根据模式参数创建独立实例，
/// 与全局 [conversationListDataSourceProvider] 互不影响。
///
/// 使用方式：
/// ```dart
/// final xmppSource = ref.watch(comparisonDataSourceProvider(DataSourceMode.xmpp));
/// final hybridSource = ref.watch(comparisonDataSourceProvider(DataSourceMode.hybridClassId));
/// final apiSource = ref.watch(comparisonDataSourceProvider(DataSourceMode.apiIncremental));
/// ```
final comparisonDataSourceProvider =
    Provider.family<ConversationListDataSource?, DataSourceMode>((ref, mode) {
  switch (mode) {
    case DataSourceMode.xmpp:
      // 纯 XMPP 模式
      final conversationRepository =
          ref.watch(conversationRepositoryProvider);
      final vCardsDao = ref.watch(vCardsDaoProvider);
      final groupsDao = ref.watch(groupsDaoProvider);

      return XmppConversationListSource(
        conversationRepository: conversationRepository,
        vCardsDao: vCardsDao,
        groupsDao: groupsDao,
      );

    case DataSourceMode.hybridClassId:
      // Hybrid 模式
      final conversationRepository =
          ref.watch(conversationRepositoryProvider);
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
      // API 增量模式
      final apiDatasource = ref.watch(conversationApiDatasourceProvider);
      final conversationRepository =
          ref.watch(conversationRepositoryProvider);
      final apiGroupSyncService = ref.watch(apiGroupSyncServiceProvider);
      final apiGroupsDao = ref.watch(apiGroupsDaoRequiredProvider);
      final apiUsersDao = ref.watch(apiUsersDaoProvider);
      final vCardsDao = ref.watch(vCardsDaoProvider);

      return ApiConversationListSource(
        conversationApiDatasource: apiDatasource,
        conversationRepository: conversationRepository,
        apiGroupSyncService: apiGroupSyncService,
        apiGroupsDao: apiGroupsDao,
        apiUsersDao: apiUsersDao,
        vCardsDao: vCardsDao,
      );
  }
});

// =============================================================================
// 三个数据源的独立 StreamProvider
// =============================================================================

/// XMPP 数据源会话列表 Provider
final xmppComparisonConversationsProvider =
    StreamProvider<List<ConversationDto>>((ref) {
  final dataSource =
      ref.watch(comparisonDataSourceProvider(DataSourceMode.xmpp));
  if (dataSource == null) {
    return Stream.value([]);
  }
  return dataSource.watchConversations();
});

/// Hybrid 数据源会话列表 Provider
final hybridComparisonConversationsProvider =
    StreamProvider<List<ConversationDto>>((ref) {
  final dataSource =
      ref.watch(comparisonDataSourceProvider(DataSourceMode.hybridClassId));
  if (dataSource == null) {
    return Stream.value([]);
  }
  return dataSource.watchConversations();
});

/// API 数据源会话列表 Provider
final apiComparisonConversationsProvider =
    StreamProvider<List<ConversationDto>>((ref) {
  final dataSource =
      ref.watch(comparisonDataSourceProvider(DataSourceMode.apiIncremental));
  if (dataSource == null) {
    return Stream.value([]);
  }
  return dataSource.watchConversations();
});

// =============================================================================
// 对比指标 Provider
// =============================================================================

/// 数据源对比指标 Provider
///
/// 聚合三个数据源的状态和一致性分析结果
final comparisonMetricsProvider = Provider<ComparisonMetrics>((ref) {
  final xmppAsync = ref.watch(xmppComparisonConversationsProvider);
  final hybridAsync = ref.watch(hybridComparisonConversationsProvider);
  final apiAsync = ref.watch(apiComparisonConversationsProvider);

  // 构建数据源状态
  final xmppState = DataSourceState(
    mode: DataSourceMode.xmpp,
    conversations: xmppAsync,
  );

  final hybridState = DataSourceState(
    mode: DataSourceMode.hybridClassId,
    conversations: hybridAsync,
  );

  final apiState = DataSourceState(
    mode: DataSourceMode.apiIncremental,
    conversations: apiAsync,
  );

  // 分析一致性问题
  List<ConsistencyIssue> issues = [];
  if (xmppAsync.hasValue && hybridAsync.hasValue && apiAsync.hasValue) {
    final analyzer = ComparisonAnalyzer();
    issues = analyzer.analyze(
      xmppList: xmppAsync.value!,
      hybridList: hybridAsync.value!,
      apiList: apiAsync.value!,
    );
  }

  return ComparisonMetrics(
    xmpp: xmppState,
    hybrid: hybridState,
    api: apiState,
    issues: issues,
    comparedAt: DateTime.now(),
  );
});

// =============================================================================
// 刷新控制 Provider
// =============================================================================

/// 强制刷新所有数据源
///
/// 调用后会触发所有三个数据源重新获取数据
final comparisonRefreshProvider = FutureProvider<void>((ref) async {
  final xmppSource =
      ref.read(comparisonDataSourceProvider(DataSourceMode.xmpp));
  final hybridSource =
      ref.read(comparisonDataSourceProvider(DataSourceMode.hybridClassId));
  final apiSource =
      ref.read(comparisonDataSourceProvider(DataSourceMode.apiIncremental));

  // 并行刷新所有数据源
  await Future.wait([
    if (xmppSource != null) xmppSource.forceRefresh(),
    if (hybridSource != null) hybridSource.forceRefresh(),
    if (apiSource != null) apiSource.forceRefresh(),
  ]);

  // 刷新 StreamProvider
  ref.invalidate(xmppComparisonConversationsProvider);
  ref.invalidate(hybridComparisonConversationsProvider);
  ref.invalidate(apiComparisonConversationsProvider);
});
