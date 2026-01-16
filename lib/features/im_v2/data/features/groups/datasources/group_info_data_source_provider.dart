import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../presentation/providers/infrastructure/api_data_providers.dart'
    show apiGroupsDaoRequiredProvider;
import 'api_group_info_source.dart';
import 'group_info_data_source.dart';
import 'group_info_dto.dart';

/// 群信息数据源 Provider
///
/// 统一从 ApiGroups 表获取群信息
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
  final apiGroupsDao = ref.watch(apiGroupsDaoRequiredProvider);
  return ApiGroupInfoSource(apiGroupsDao: apiGroupsDao);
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
