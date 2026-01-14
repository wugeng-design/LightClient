import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../../shared/providers/shared_providers.dart' show dioProvider;
import '../../../../presentation/providers/infrastructure/api_data_providers.dart'
    show apiGroupMembersDaoProvider, apiGroupsDaoProvider;
import '../../../../presentation/providers/infrastructure/repository_providers.dart'
    show groupRepositoryProvider;
import '../../../../presentation/providers/user/im_session_provider.dart'
    show imSessionProvider;
import '../../conversations/datasources/conversation_list_data_source_provider.dart'
    show conversationListDataSourceModeProvider;
import '../../conversations/datasources/data_source_mode.dart';
import 'api_group_operation_service.dart';
import 'group_operation_service.dart';
import 'xmpp_group_operation_service.dart';

/// 群管理操作服务 Provider
///
/// 根据 DataSourceMode 配置创建对应的服务实现：
/// - xmpp: XmppGroupOperationService（使用 XMPP XEP-0045）
/// - hybridClassId/apiIncremental: ApiGroupOperationService（使用业务 API）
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

  switch (mode) {
    case DataSourceMode.xmpp:
      // 纯 XMPP 模式：使用 XMPP 协议
      final groupRepository = ref.watch(groupRepositoryProvider);
      final session = ref.watch(imSessionProvider);
      final currentUserBareJid = session?.userBareJid ?? '';

      return XmppGroupOperationService(
        groupRepository: groupRepository,
        currentUserBareJid: currentUserBareJid,
      );

    case DataSourceMode.hybridClassId:
    case DataSourceMode.apiIncremental:
      // API 模式：使用业务 API
      final dio = ref.watch(dioProvider);
      final apiGroupMembersDao = ref.watch(apiGroupMembersDaoProvider);
      final apiGroupsDao = ref.watch(apiGroupsDaoProvider);
      return ApiGroupOperationService(
        dio: dio,
        dataSourceMode: mode,
        apiGroupMembersDao: apiGroupMembersDao,
        apiGroupsDao: apiGroupsDao,
      );
  }
});
