/// Repository Providers - DataSource 和 Repository 的依赖注入
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../connection/im_module_provider.dart' show imXmppConnectionRequiredProvider, imEventBusRequiredProvider;

import '../../../data/protocol/serializers/message_serializer.dart';
import '../../../data/repositories/connection_repository_impl.dart';
import '../../../data/repositories/group_repository_impl.dart';
import '../../../data/repositories/message_repository_impl.dart';
import '../../../domain/repositories/connection_repository.dart';
import '../../../domain/repositories/group_repository.dart';
import '../../../domain/repositories/message_repository.dart';
import 'api_data_providers.dart' show apiGroupsDaoProvider;
import '../connection/connection_provider.dart';
import '../conversation/conversation_provider.dart';
import '../user/im_session_provider.dart' show imSessionProvider;
import 'coordinator_providers.dart';
import '../message/messages_provider.dart';
import '../media/upload_providers.dart';

// ===========================================================================
// DataSource Providers
// ===========================================================================

/// MessageSerializer Provider - 消息序列化器
final messageSerializerProvider = Provider<MessageSerializer>((ref) {
  return MessageSerializer();
});

// ===========================================================================
// Repository Providers
// ===========================================================================

/// MessageRepository Provider - 消息操作 Domain 层接口
final messageRepositoryProvider = Provider<MessageRepository>((ref) {
  final sendCoordinator = ref.watch(sendCoordinatorProvider);
  final messagesDao = ref.watch(messagesDaoProvider);
  final mediaMessageSender = ref.watch(mediaMessageSenderProvider);
  final currentUserBareJid = ref.watch(connectedImJidProvider) ?? '';

  return MessageRepositoryImpl(
    sendCoordinator: sendCoordinator,
    messagesDao: messagesDao,
    mediaMessageSender: mediaMessageSender,
    currentUserBareJid: currentUserBareJid,
  );
});

/// ConnectionRepository Provider - 连接管理 Domain 层接口
final connectionRepositoryProvider = Provider<ConnectionRepository>((ref) {
  final xmppConnection = ref.watch(imXmppConnectionRequiredProvider);
  final eventBus = ref.watch(imEventBusRequiredProvider);
  final imConfig = ref.watch(imConfigProvider);

  return ConnectionRepositoryImpl(
    xmppConnection: xmppConnection,
    eventBus: eventBus,
    config: imConfig,
  );
});

/// GroupRepository Provider - 群组管理 Domain 层接口
final groupRepositoryProvider = Provider<GroupRepository>((ref) {
  final groupsDao = ref.watch(groupsDaoProvider);
  final apiGroupsDao = ref.watch(apiGroupsDaoProvider);
  final sendCoordinator = ref.watch(sendCoordinatorProvider);

  // 从 ImSession 获取（统一来源）
  final session = ref.watch(imSessionProvider);
  final mucDomain = session?.mucDomain ?? '';
  final currentUserNickname = session?.nickname ?? 'user';
  final currentUserBareJid = session?.userBareJid ?? '';

  // v18: apiGroupsDao 可能为 null（数据库未初始化时）
  if (apiGroupsDao == null) {
    throw StateError('ApiGroupsDao not initialized');
  }

  return GroupRepositoryImpl(
    groupsDao,
    apiGroupsDao: apiGroupsDao,
    sendCoordinator: sendCoordinator,
    mucDomain: mucDomain,
    currentUserNickname: currentUserNickname,
    currentUserBareJid: currentUserBareJid,
  );
});
