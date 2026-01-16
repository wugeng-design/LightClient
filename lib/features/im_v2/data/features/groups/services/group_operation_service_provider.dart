import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../../shared/providers/shared_providers.dart' show dioProvider;
import '../../../../presentation/providers/infrastructure/api_data_providers.dart'
    show apiGroupMembersDaoProvider, apiGroupsDaoProvider;
import '../../../providers/dao_providers.dart' show conversationsDaoProvider;
import '../../conversations/datasources/conversation_list_data_source_provider.dart'
    show conversationListDataSourceModeProvider, conversationListDataSourceProvider;
import 'api_group_operation_service.dart';
import 'group_operation_service.dart';

/// 群管理操作服务 Provider
///
/// 使用业务 API 进行群管理操作
///
/// 使用方式：
/// ```dart
/// final service = ref.watch(groupOperationServiceProvider);
/// final result = await service.createGroup(
///   name: '测试群',
///   memberJids: ['user1@example.com'],
/// );
/// ```
final groupOperationServiceProvider = Provider<GroupOperationService>((ref) {
  final mode = ref.watch(conversationListDataSourceModeProvider);
  final dio = ref.watch(dioProvider);
  final apiGroupMembersDao = ref.watch(apiGroupMembersDaoProvider);
  final apiGroupsDao = ref.watch(apiGroupsDaoProvider);
  final conversationsDao = ref.watch(conversationsDaoProvider);
  final conversationListDataSource = ref.watch(conversationListDataSourceProvider);

  return ApiGroupOperationService(
    dio: dio,
    dataSourceMode: mode,
    apiGroupMembersDao: apiGroupMembersDao,
    apiGroupsDao: apiGroupsDao,
    conversationsDao: conversationsDao,
    conversationListDataSource: conversationListDataSource,
  );
});
