import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../presentation/providers/conversation/conversation_provider.dart'
    show apiUsersDaoProvider;
import 'api_user_info_source.dart';
import 'user_info_data_source.dart';
import 'user_info_dto.dart';

/// 用户信息数据源 Provider
///
/// 统一从 ApiUsers 表获取用户信息
///
/// 使用方式：
/// ```dart
/// final dataSource = ref.watch(userInfoDataSourceProvider);
/// final userInfo = await dataSource.getUserInfo(bareJid);
/// ```
///
/// 响应式监听：
/// ```dart
/// final userInfoStream = ref.watch(userInfoDataSourceProvider).watchUserInfo(bareJid);
/// ```
final userInfoDataSourceProvider = Provider<UserInfoDataSource>((ref) {
  final apiUsersDao = ref.watch(apiUsersDaoProvider);
  return ApiUserInfoSource(apiUsersDao: apiUsersDao);
});

/// 用户信息 Stream Provider
///
/// 响应式监听单个用户信息变化
///
/// 使用方式：
/// ```dart
/// final userInfo = ref.watch(userInfoStreamProvider(bareJid));
/// userInfo.when(
///   data: (info) => info != null ? UserAvatar(info) : Placeholder(),
///   loading: () => LoadingIndicator(),
///   error: (e, s) => ErrorView(e),
/// );
/// ```
final userInfoStreamProvider = StreamProvider.family<UserInfoDto?, String>((ref, bareJid) {
  final dataSource = ref.watch(userInfoDataSourceProvider);
  return dataSource.watchUserInfo(bareJid);
});

/// 批量用户信息 Provider
///
/// 一次性获取多个用户的信息
///
/// 使用方式：
/// ```dart
/// final usersInfo = await ref.read(batchUserInfoProvider(bareJids).future);
/// ```
final batchUserInfoProvider = FutureProvider.family<Map<String, UserInfoDto>, List<String>>((ref, bareJids) async {
  final dataSource = ref.watch(userInfoDataSourceProvider);
  return dataSource.getUserInfoBatch(bareJids);
});
