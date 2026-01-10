import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../presentation/providers/conversation/conversation_provider.dart'
    show groupsDaoProvider;
import '../../../../presentation/providers/infrastructure/api_data_providers.dart'
    show apiGroupsDaoRequiredProvider;
import '../../conversations/datasources/conversation_list_data_source_provider.dart'
    show conversationListDataSourceModeProvider;
import '../../conversations/datasources/data_source_mode.dart';
import 'api_group_info_source.dart';
import 'group_info_data_source.dart';
import 'group_info_dto.dart';
import 'hybrid_group_info_source.dart';
import 'xmpp_group_info_source.dart';

/// 群信息数据源 Provider
///
/// 根据 DataSourceMode 配置创建对应的数据源实现：
/// - xmpp: XmppGroupInfoSource（仅 Groups）
/// - hybridClassId: HybridGroupInfoSource（ApiGroups + Groups）
/// - apiIncremental: ApiGroupInfoSource（仅 ApiGroups）
///
/// 使用方式：
/// ```dart
/// final dataSource = ref.watch(groupInfoDataSourceProvider);
/// final groupInfo = await dataSource.getGroupInfo(roomBareJid);
/// ```
///
/// 响应式监听：
/// ```dart
/// final groupInfoStream = ref.watch(groupInfoDataSourceProvider).watchGroupInfo(roomBareJid);
/// ```
final groupInfoDataSourceProvider = Provider<GroupInfoDataSource>((ref) {
  final mode = ref.watch(conversationListDataSourceModeProvider);

  switch (mode) {
    case DataSourceMode.xmpp:
      // 纯 XMPP 模式：仅使用 Groups
      final groupsDao = ref.watch(groupsDaoProvider);
      return XmppGroupInfoSource(groupsDao: groupsDao);

    case DataSourceMode.hybridClassId:
      // 混合模式：ApiGroups 优先，Groups 兜底
      final apiGroupsDao = ref.watch(apiGroupsDaoRequiredProvider);
      final groupsDao = ref.watch(groupsDaoProvider);
      return HybridGroupInfoSource(
        apiGroupsDao: apiGroupsDao,
        groupsDao: groupsDao,
      );

    case DataSourceMode.apiIncremental:
      // API 增量模式：仅使用 ApiGroups
      final apiGroupsDao = ref.watch(apiGroupsDaoRequiredProvider);
      return ApiGroupInfoSource(apiGroupsDao: apiGroupsDao);
  }
});

/// 群信息 Stream Provider
///
/// 响应式监听单个群信息变化
///
/// 使用方式：
/// ```dart
/// final groupInfo = ref.watch(groupInfoStreamProvider(roomBareJid));
/// groupInfo.when(
///   data: (info) => info != null ? GroupAvatar(info) : Placeholder(),
///   loading: () => LoadingIndicator(),
///   error: (e, s) => ErrorView(e),
/// );
/// ```
final groupInfoStreamProvider = StreamProvider.family<GroupInfoDto?, String>((ref, roomBareJid) {
  final dataSource = ref.watch(groupInfoDataSourceProvider);
  return dataSource.watchGroupInfo(roomBareJid);
});

/// 批量群信息 Provider
///
/// 一次性获取多个群的信息
///
/// 使用方式：
/// ```dart
/// final groupsInfo = await ref.read(batchGroupInfoProvider(roomBareJids).future);
/// ```
final batchGroupInfoProvider = FutureProvider.family<Map<String, GroupInfoDto>, List<String>>((ref, roomBareJids) async {
  final dataSource = ref.watch(groupInfoDataSourceProvider);
  return dataSource.getGroupInfoBatch(roomBareJids);
});
