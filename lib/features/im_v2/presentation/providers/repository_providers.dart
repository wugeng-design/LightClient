/// Repository Providers - DataSource 和 Repository 的依赖注入
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:arise_edx/core/storage/secure_storage_service.dart';
import 'package:arise_edx/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:arise_edx/features/im_v2/core/im_logger.dart';

import '../../data/datasources/xmpp_connection.dart';
import '../../data/outbound/message_serializer.dart';
import '../../data/repositories/connection_repository_impl.dart';
import '../../data/repositories/group_repository_impl.dart';
import '../../data/repositories/message_repository_impl.dart';
import '../../domain/repositories/connection_repository.dart';
import '../../domain/repositories/group_repository.dart';
import '../../domain/repositories/message_repository.dart';
import 'api_data_providers.dart' show apiGroupsDaoProvider;
import 'connection_provider.dart';
import 'conversation_provider.dart';
import 'coordinator_providers.dart';
import 'messages_provider.dart';
import 'upload_providers.dart';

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
///
/// Phase R16: 设置凭证刷新回调，重连时自动获取最新密码
final xmppConnectionProvider = Provider<XmppConnection>((ref) {
  final eventBus = ref.watch(eventBusProvider);
  final config = ref.watch(imConfigProvider);
  final connection = XmppConnection(eventBus: eventBus, config: config);

  // Phase R16: 设置凭证刷新回调
  // 重连时从 SecureStorage 获取最新密码
  final secureStorage = ref.watch(secureStorageServiceProvider);
  connection.setCredentialRefresher((bareJid) async {
    imLog('凭证刷新: 从 SecureStorage 读取密码', tag: 'XmppProvider');
    final password = await secureStorage.read(
      AuthRepositoryImpl.imAuthPasswordKey,
    );
    if (password == null || password.isEmpty) {
      throw StateError('未找到存储的登录密码，请重新登录');
    }
    return password;
  });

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
  final apiGroupsDao = ref.watch(apiGroupsDaoProvider);
  final sendCoordinator = ref.watch(sendCoordinatorProvider);
  final imConfig = ref.watch(imConfigProvider);
  final currentUserBareJid = ref.watch(connectedImJidProvider) ?? '';

  // v18: apiGroupsDao 可能为 null（数据库未初始化时）
  if (apiGroupsDao == null) {
    throw StateError('ApiGroupsDao not initialized');
  }

  return GroupRepositoryImpl(
    groupsDao,
    apiGroupsDao: apiGroupsDao,
    sendCoordinator: sendCoordinator,
    config: imConfig,
    currentUserBareJid: currentUserBareJid,
  );
});
