import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:arise_edx/shared/providers/shared_providers.dart' show dioProvider;
import '../../../../domain/entities/conversation_list_item.dart';
import '../../../../domain/usecases/conversation/aggregate_conversations_use_case.dart';
import '../../../../presentation/providers/conversation/conversation_provider.dart'
    show
        apiUsersDaoProvider,
        contactRepositoryProvider,
        conversationRepositoryProvider,
        groupsDaoProvider,
        imConfigProvider,
        vCardsDaoProvider;
import '../../../../presentation/providers/infrastructure/api_data_providers.dart'
    show apiGroupsDaoRequiredProvider, apiGroupMembersDaoRequiredProvider;
import '../../../../presentation/providers/user/im_session_provider.dart'
    show imUserIdProvider;
import '../../../../presentation/providers/user/im_user_info_provider.dart'
    show imUserInfoServiceProvider;
import '../../../../presentation/providers/group/group_api_sync_trigger.dart'
    show groupApiSyncTriggerProvider;
import '../../../providers/dao_providers.dart' show conversationsDaoProvider;
import '../../communities/community_dto.dart';
import '../../sync/api/api_group_sync_service.dart';
import 'api_conversation_list_source.dart';
import 'conversation_api_datasource.dart';
import 'conversation_api_datasource_http.dart';
import 'conversation_dto.dart';
import 'conversation_list_data_source.dart';
import 'data_source_mode.dart';
import 'hybrid_conversation_list_source.dart';

/// 会话列表数据源配置 Provider
///
/// 从 ImConfig 读取数据源模式配置
///
/// 支持两种模式：
/// - [DataSourceMode.hybridClassId]: ClassId + XMPP 混合模式（staging/prod）
/// - [DataSourceMode.apiIncremental]: 全 API 增量混合模式（dev）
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
/// - hybridClassId: ClassId + XMPP 混合模式（staging/prod）
/// - apiIncremental: 全 API 增量混合模式（dev）
final conversationListDataSourceProvider =
    Provider<ConversationListDataSource>((ref) {
  final mode = ref.watch(conversationListDataSourceModeProvider);

  switch (mode) {
    case DataSourceMode.hybridClassId:
      // ClassId + XMPP 混合模式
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
      final apiGroupSyncService = ref.watch(apiGroupSyncServiceProvider);
      final apiGroupsDao = ref.watch(apiGroupsDaoRequiredProvider);
      final apiUsersDao = ref.watch(apiUsersDaoProvider);
      final vCardsDao = ref.watch(vCardsDaoProvider);
      final conversationsDao = ref.watch(conversationsDaoProvider);

      // 激活群 API 同步触发器（监听 XMPP 消息，自动同步未知群）
      ref.watch(groupApiSyncTriggerProvider);

      return ApiConversationListSource(
        conversationApiDatasource: apiDatasource,
        conversationRepository: conversationRepository,
        apiGroupSyncService: apiGroupSyncService,
        apiGroupsDao: apiGroupsDao,
        apiUsersDao: apiUsersDao,
        vCardsDao: vCardsDao,
        conversationsDao: conversationsDao,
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

/// 总未读消息数 Provider
///
/// 计算所有会话的未读消息总和，用于 Tab 栏红点显示
///
/// 使用方式：
/// ```dart
/// final totalUnread = ref.watch(totalUnreadCountProvider);
/// if (totalUnread > 0) showRedDot();
/// ```
final totalUnreadCountProvider = Provider<int>((ref) {
  final conversationsAsync = ref.watch(conversationListStreamProvider);

  return conversationsAsync.when(
    data: (conversations) {
      // 计算所有会话的未读总和
      int total = 0;
      for (final conv in conversations) {
        total += conv.unreadCount;
      }
      return total;
    },
    loading: () => 0,
    error: (_, __) => 0,
  );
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

/// v2 API 群同步服务 Provider
///
/// 用于将 v2 API 数据同步到本地数据库：
/// - 会话数据 → ApiGroups
/// - 成员数据 → ApiGroupMembers
/// - 用户信息 → ApiUsers
///
/// 仅在 [DataSourceMode.apiIncremental] 模式下使用
final apiGroupSyncServiceProvider = Provider<ApiGroupSyncService>((ref) {
  final apiDatasource = ref.watch(conversationApiDatasourceProvider);
  final apiGroupsDao = ref.watch(apiGroupsDaoRequiredProvider);
  final apiGroupMembersDao = ref.watch(apiGroupMembersDaoRequiredProvider);
  final apiUsersDao = ref.watch(apiUsersDaoProvider);

  return ApiGroupSyncService(
    apiDatasource: apiDatasource,
    apiGroupsDao: apiGroupsDao,
    apiGroupMembersDao: apiGroupMembersDao,
    apiUsersDao: apiUsersDao,
  );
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

// ===========================================================================
// 社区聚合 Provider（仅 apiIncremental 模式）
// ===========================================================================

/// 社区列表 Provider
///
/// 获取当前缓存的社区信息列表，用于社区聚合显示。
///
/// 注意：
/// - 仅在 [DataSourceMode.apiIncremental] 模式下有数据
/// - 其他模式返回空列表
/// - 社区信息来自 API 响应的 communityList 字段
///
/// 响应性说明：
/// - 依赖 conversationListStreamProvider 确保在会话数据更新时重新读取社区缓存
/// - 解决下拉刷新后社区聚合不更新的问题
///
/// 使用方式：
/// ```dart
/// final communities = ref.watch(communityListProvider);
/// for (final community in communities) {
///   print('${community.name}: ${community.typeDisplayName}');
/// }
/// ```
final communityListProvider = Provider<List<CommunityDto>>((ref) {
  final mode = ref.watch(conversationListDataSourceModeProvider);

  // 仅 apiIncremental 模式支持社区
  if (mode != DataSourceMode.apiIncremental) {
    return const [];
  }

  // 依赖会话流，确保在会话数据更新时重新读取社区缓存
  // 这解决了下拉刷新后社区列表不更新的问题
  final conversationsAsync = ref.watch(conversationListStreamProvider);

  // 只有当会话数据加载成功时才读取社区缓存
  if (!conversationsAsync.hasValue) {
    return const [];
  }

  final dataSource = ref.watch(conversationListDataSourceProvider);

  // 确保是 ApiConversationListSource 类型
  if (dataSource is ApiConversationListSource) {
    return dataSource.communities;
  }

  return const [];
});

/// 聚合缓存 Provider（内部使用）
///
/// 构建并缓存聚合结果，支持：
/// - 主列表使用 sortedItems
/// - 社区详情页使用 communityItems[id] 快速查找
///
/// 注意：这是内部 Provider，不直接暴露给 UI 层
final _aggregationCacheProvider = Provider<AggregationCache?>((ref) {
  final mode = ref.watch(conversationListDataSourceModeProvider);
  final conversationsAsync = ref.watch(conversationListStreamProvider);

  return conversationsAsync.whenOrNull(
    data: (conversations) {
      // 收集所有会话 ID（用于结构变化检测）
      final conversationIds = conversations.map((c) => c.roomBareJid).toSet();

      // apiIncremental 模式：启用社区聚合
      if (mode == DataSourceMode.apiIncremental) {
        final communities = ref.watch(communityListProvider);
        if (communities.isNotEmpty) {
          return _buildAggregatedCache(conversations, communities, conversationIds);
        }
      }

      // 其他模式或无社区信息：扁平显示
      return _buildFlatCache(conversations, conversationIds);
    },
  );
});

/// 构建聚合缓存（社区模式）
AggregationCache _buildAggregatedCache(
  List<ConversationDto> conversations,
  List<CommunityDto> communities,
  Set<String> conversationIds,
) {
  final useCase = AggregateConversationsUseCase();
  final sortedItems = useCase.execute(conversations, communities);

  // 构建快速查找映射
  final communityItems = <int, CommunityAggregateItem>{};
  final singleItems = <String, SingleConversationItem>{};

  for (final item in sortedItems) {
    if (item is CommunityAggregateItem) {
      communityItems[item.communityId] = item;
    } else if (item is SingleConversationItem) {
      singleItems[item.roomBareJid] = item;
    }
  }

  return AggregationCache(
    communityItems: communityItems,
    singleItems: singleItems,
    sortedItems: sortedItems,
    conversationIds: conversationIds,
  );
}

/// 构建扁平缓存（非社区模式）
AggregationCache _buildFlatCache(
  List<ConversationDto> conversations,
  Set<String> conversationIds,
) {
  final items = conversations
      .map((c) => SingleConversationItem(conversation: c))
      .toList();

  // 排序：置顶优先，然后按最后活动时间降序
  items.sort((a, b) {
    if (a.isPinned && !b.isPinned) return -1;
    if (!a.isPinned && b.isPinned) return 1;

    final aTime = a.lastActivityTime;
    final bTime = b.lastActivityTime;
    if (aTime == null && bTime == null) return 0;
    if (aTime == null) return 1;
    if (bTime == null) return -1;
    return bTime.compareTo(aTime);
  });

  // 构建快速查找映射
  final singleItems = <String, SingleConversationItem>{
    for (final item in items) item.roomBareJid: item
  };

  return AggregationCache(
    communityItems: const {},
    singleItems: singleItems,
    sortedItems: items.cast<ConversationListItem>(),
    conversationIds: conversationIds,
  );
}

/// 聚合后的会话列表项 Provider
///
/// 将相同 communityId 的会话聚合为社区项，其他会话保持为普通会话项。
///
/// 聚合规则：
/// - 仅在 [DataSourceMode.apiIncremental] 模式下启用聚合
/// - 其他模式下所有会话都是 [SingleConversationItem]
///
/// 使用方式：
/// ```dart
/// final items = ref.watch(conversationListItemsProvider);
/// items.when(
///   data: (list) => ListView.builder(
///     itemCount: list.length,
///     itemBuilder: (context, index) {
///       final item = list[index];
///       return switch (item) {
///         SingleConversationItem(:final conversation) => ConversationTile(...),
///         CommunityAggregateItem() => CommunityTile(item: item),
///       };
///     },
///   ),
///   loading: () => CircularProgressIndicator(),
///   error: (e, s) => ErrorView(e),
/// );
/// ```
final conversationListItemsProvider =
    Provider<AsyncValue<List<ConversationListItem>>>((ref) {
  final conversationsAsync = ref.watch(conversationListStreamProvider);

  // 检查 Stream 状态
  if (conversationsAsync.isLoading) {
    return const AsyncValue.loading();
  }

  if (conversationsAsync.hasError) {
    return AsyncValue.error(
      conversationsAsync.error!,
      conversationsAsync.stackTrace!,
    );
  }

  // 获取缓存
  final cache = ref.watch(_aggregationCacheProvider);
  if (cache == null) {
    return const AsyncValue.loading();
  }

  return AsyncValue.data(cache.sortedItems);
});

/// 单个社区聚合项 Provider（Family 模式）
///
/// 使用 family 模式，每个社区独立 watch。
/// 这样当其他社区的数据变化时，不会触发当前社区详情页重建。
///
/// 使用方式：
/// ```dart
/// // 在 CommunityDetailPage 中
/// final communityItem = ref.watch(communityAggregateItemProvider(communityId));
/// if (communityItem == null) {
///   return NotFoundView();
/// }
/// return CommunityContent(item: communityItem);
/// ```
final communityAggregateItemProvider =
    Provider.family<CommunityAggregateItem?, int>((ref, communityId) {
  final cache = ref.watch(_aggregationCacheProvider);
  return cache?.getCommunity(communityId);
});

/// 会话列表总未读数 Provider
///
/// 计算所有会话的未读消息总数，用于：
/// - 底部导航栏消息 Tab 的红点显示
/// - App Badge 数字
///
/// 计算规则：
/// - 遍历所有会话（包括社区聚合项内的子会话）
/// - 累加 unreadCount
///
/// 使用方式：
/// ```dart
/// final totalUnread = ref.watch(totalUnreadCountProvider);
/// ```
final totalUnreadCountProvider = Provider<int>((ref) {
  final conversationsAsync = ref.watch(conversationListStreamProvider);

  return conversationsAsync.whenOrNull(
        data: (conversations) {
          int total = 0;
          for (final conv in conversations) {
            total += conv.unreadCount;
          }
          return total;
        },
      ) ??
      0;
});
