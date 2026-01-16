/// ConversationDataEnsurer Provider
///
/// 提供 ConversationDataEnsurer 实例
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../presentation/providers/conversation/conversation_provider.dart'
    show apiUsersDaoProvider;
import '../../../../presentation/providers/infrastructure/api_data_providers.dart'
    show apiGroupsDaoRequiredProvider;
import '../datasources/conversation_list_data_source_provider.dart'
    show apiGroupSyncServiceProvider;
import 'conversation_data_ensurer.dart';

/// ConversationDataEnsurer Provider
///
/// 确保进入聊天页前数据完整
final conversationDataEnsurerProvider = Provider<ConversationDataEnsurer>((ref) {
  final apiGroupSyncService = ref.watch(apiGroupSyncServiceProvider);
  final apiGroupsDao = ref.watch(apiGroupsDaoRequiredProvider);
  final apiUsersDao = ref.watch(apiUsersDaoProvider);

  return ConversationDataEnsurer(
    apiGroupSyncService: apiGroupSyncService,
    apiGroupsDao: apiGroupsDao,
    apiUsersDao: apiUsersDao,
  );
});
