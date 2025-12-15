/// Repository Providers - DataSource 和 Repository 的依赖注入
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/datasources/xmpp_connection.dart';
import '../../data/outbound/message_serializer.dart';
import '../../data/repositories/connection_repository_impl.dart';
import '../../data/repositories/group_repository_impl.dart';
import '../../data/repositories/message_repository_impl.dart';
import '../../domain/repositories/connection_repository.dart';
import '../../domain/repositories/group_repository.dart';
import '../../domain/repositories/message_repository.dart';
import 'connection_provider.dart';
import 'conversation_provider.dart';
import 'coordinator_providers.dart';
import 'messages_provider.dart';

// ===========================================================================
// DataSource Providers
// ===========================================================================

/// MessageSerializer Provider - 消息序列化器
final messageSerializerProvider = Provider<MessageSerializer>((ref) {
  return MessageSerializer();
});

/// XmppConnection Provider - XMPP 连接管理器
///
/// Phase 15.1: eventBusProvider 已监听 imUserBareJidProvider
/// 业务用户切换时 EventBus 失效 → XmppConnection 也会被重建
final xmppConnectionProvider = Provider<XmppConnection>((ref) {
  final eventBus = ref.watch(eventBusProvider);
  final config = ref.watch(imConfigProvider);
  final connection = XmppConnection(eventBus: eventBus, config: config);
  ref.onDispose(() => connection.disconnect());
  return connection;
});

// ===========================================================================
// Repository Providers
// ===========================================================================

/// MessageRepository Provider - 消息操作 Domain 层接口
final messageRepositoryProvider = Provider<MessageRepository>((ref) {
  final sendCoordinator = ref.watch(sendCoordinatorProvider);
  final messagesDao = ref.watch(messagesDaoProvider);
  final currentUserBareJid = ref.watch(connectedImJidProvider) ?? '';

  return MessageRepositoryImpl(
    sendCoordinator: sendCoordinator,
    messagesDao: messagesDao,
    currentUserBareJid: currentUserBareJid,
  );
});

/// ConnectionRepository Provider - 连接管理 Domain 层接口
final connectionRepositoryProvider = Provider<ConnectionRepository>((ref) {
  final xmppConnection = ref.watch(xmppConnectionProvider);
  final eventBus = ref.watch(eventBusProvider);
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
  final sendCoordinator = ref.watch(sendCoordinatorProvider);
  final imConfig = ref.watch(imConfigProvider);
  final currentUserBareJid = ref.watch(connectedImJidProvider) ?? '';

  return GroupRepositoryImpl(
    groupsDao,
    sendCoordinator: sendCoordinator,
    config: imConfig,
    currentUserBareJid: currentUserBareJid,
  );
});
