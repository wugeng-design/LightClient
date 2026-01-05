/// Coordinator Providers
///
/// 集中管理 ReceiveCoordinator 和 SendCoordinator 的 Provider
///
/// 历史说明：
/// - 原名 pipeline_providers.dart (Phase 11)
/// - 重命名为 coordinator_providers.dart (Phase R1)
///
/// 架构位置：
/// ```
/// UI → MessageActions → SendCoordinator → PersistenceQueue + XmppConnection
///                                               ↓
///                                           Database
///
/// XmppConnection.onMessage/onPresence/onIQ
///                  ↓
///          XmppStreamBridge (桥接)
///                  ↓
///          ReceiveCoordinator.ingest*()
/// ```
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:arise_edx/features/im_v2/core/im_config.dart';
import 'package:arise_edx/features/im_v2/core/jid_helper.dart';
import 'package:arise_edx/features/im_v2/core/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/im_metrics.dart';
import 'package:arise_edx/features/im_v2/data/cache/presence_cache.dart';
import 'package:arise_edx/features/im_v2/data/database/app_database.dart' show ApiUsersCompanion;
import 'package:drift/drift.dart' show Value;
// GroupsDao now imported via conversation_provider.dart
import 'package:arise_edx/features/im_v2/data/parsers/message_parser.dart';
import 'package:arise_edx/features/im_v2/data/parsers/presence_parser.dart';
import 'package:arise_edx/features/im_v2/data/parsers/iq_parser.dart';
import 'package:arise_edx/features/im_v2/data/persistence/persistence_queue.dart';
import 'package:arise_edx/features/im_v2/data/coordinators/receive_coordinator.dart';
import 'package:arise_edx/features/im_v2/data/coordinators/send_coordinator.dart';
import 'package:arise_edx/features/im_v2/data/coordinators/data_sync_orchestrator.dart';
import 'package:arise_edx/features/im_v2/data/managers/managers.dart';
import 'package:arise_edx/features/im_v2/data/coordinators/muc_rejoin_handler.dart';
import 'package:arise_edx/features/im_v2/data/coordinators/xmpp_stream_bridge.dart';
import 'package:arise_edx/features/im_v2/data/coordinators/receipt_handler.dart';
import 'package:arise_edx/features/im_v2/data/coordinators/im_token_refresh_handler.dart';
import 'package:arise_edx/features/im_v2/data/coordinators/im_lifecycle_coordinator.dart';
import 'package:arise_edx/features/im_v2/data/datasources/connection_guardian.dart';
import 'package:arise_edx/features/im_v2/data/processors/message_processor.dart';
import 'package:arise_edx/features/im_v2/data/processors/presence_processor.dart';
import 'package:arise_edx/features/im_v2/data/processors/iq_processor.dart';
import 'package:arise_edx/features/im_v2/data/processors/processor_registry.dart';
import 'package:arise_edx/features/im_v2/data/mappers/message_mapper.dart';
import 'package:arise_edx/shared/providers/shared_providers.dart' show networkInfoProvider;
import 'package:arise_edx/shared/di/shared_dependency_injection.dart' show classRemoteDatasourceProvider, userRemoteDatasourceProvider, classRepositoryProvider;
import 'package:arise_edx/features/auth/di/auth_dependency_injection.dart' show authRemoteDatasourceProvider;
import 'package:arise_edx/shared/data/models/member_info_dto.dart';

// 使用 hide 避免 imConfigProvider 冲突（已在 im_config.dart 定义）
// closeDatabaseCache 函数也从此文件导入
import 'conversation_provider.dart' hide imConfigProvider;
import 'connection_provider.dart';
import 'group_invitation_provider.dart';
import 'im_session_provider.dart';
import 'messages_provider.dart';
import 'subscription_provider.dart' show subscriptionHandlerProvider;
import 'usecase_providers.dart';
import 'api_data_providers.dart' show apiGroupsDaoProvider, apiGroupMembersDaoProvider;

// ===========================================================================
// 底层依赖 Providers
// ===========================================================================
// 注意: groupsDaoProvider 在 conversation_provider.dart 定义
// ===========================================================================

/// PresenceCache Provider
///
/// 在线状态缓存（内存级别）
///
/// Phase 15.1: 监听 imUserBareJidProvider 确保业务用户切换时重建
/// 避免旧用户的在线状态残留
final presenceCacheProvider = Provider<PresenceCache>((ref) {
  // 监听业务用户变化，用户切换时缓存会被清空重建
  ref.watch(imUserBareJidProvider);

  return PresenceCache();
});

// ===========================================================================
// PersistenceQueue Provider
// ===========================================================================

/// PersistenceQueue Provider
///
/// 持久化操作队列，批量执行数据库操作
/// Phase 15.1: 使用 appDatabaseRequiredProvider 确保数据库已初始化
/// Phase 24: 添加 RetractedOriginalsDao 支持"重新编辑"功能
/// MAM 完整性同步: 添加 ConversationSyncMetaDao 和 MamSyncTasksDao 支持会话删除清理
/// v7: 使用 RosterDao 替代 ContactsDao
final persistenceQueueProvider = Provider<PersistenceQueue>((ref) {
  final db = ref.watch(appDatabaseRequiredProvider);
  final messagesDao = ref.watch(messagesDaoProvider);
  final conversationsDao = ref.watch(conversationsDaoProvider);
  final rosterDao = ref.watch(rosterDaoProvider);
  final groupsDao = ref.watch(groupsDaoProvider);
  final retractedOriginalsDao = ref.watch(retractedOriginalsDaoProvider);
  final syncMetaDao = ref.watch(conversationSyncMetaDaoProvider);
  final mamSyncTasksDao = ref.watch(mamSyncTasksDaoProvider);
  final presenceCache = ref.watch(presenceCacheProvider);
  final eventBus = ref.watch(eventBusProvider);
  final config = ref.watch(imConfigProvider);

  return PersistenceQueue(
    db: db,
    messagesDao: messagesDao,
    conversationsDao: conversationsDao,
    rosterDao: rosterDao,
    groupsDao: groupsDao,
    retractedOriginalsDao: retractedOriginalsDao,
    syncMetaDao: syncMetaDao,
    mamSyncTasksDao: mamSyncTasksDao,
    presenceCache: presenceCache,
    eventBus: eventBus,
    config: config,
  );
});

// ===========================================================================
// SendCoordinator Provider
// ===========================================================================

/// ConnectionGuardian Provider
///
/// 连接守护者，统一管理连接状态：
/// - 提供快速连接可用性检查
/// - 发送失败时触发重连（带节流）
/// - 委托实际心跳检测给 HeartbeatManager
/// - 委托重连调度给 ReconnectManager
final connectionGuardianProvider = Provider<ConnectionGuardian>((ref) {
  final xmppConnection = ref.watch(xmppConnectionProvider);

  return ConnectionGuardian(
    isConnected: () => xmppConnection.isConnected,
    isConnectionHealthy: () => xmppConnection.isConnectionHealthy,
    triggerReconnect: (reason) {
      // 委托给 XmppConnection 内部的 ReconnectManager
      imLog('ConnectionGuardian 触发重连: ${reason.name}', tag: 'Guardian');
      xmppConnection.scheduleReconnect(reason: reason);
    },
  );
});

/// SendCoordinator Provider
///
/// 发送协调器，处理消息发送的完整流程：
/// - 保存消息到数据库
/// - 序列化为 XMPP XML
/// - 发送到服务器
/// - 处理失败情况
///
/// 连接管理策略：
/// - 发送前：快速检查连接可用性（不发 ping）
/// - 发送失败：通知 ConnectionGuardian（由其决定是否重连）
/// - 定时心跳：由 HeartbeatManager 统一管理（30秒周期）
///
/// 历史：outboundPipelineProvider → sendCoordinatorProvider (Phase R1)
final sendCoordinatorProvider = Provider<SendCoordinator>((ref) {
  final queue = ref.watch(persistenceQueueProvider);
  final serializer = ref.watch(messageSerializerProvider);
  final xmppConnection = ref.watch(xmppConnectionProvider);
  final eventBus = ref.watch(eventBusProvider);
  final config = ref.watch(imConfigProvider);
  final guardian = ref.watch(connectionGuardianProvider);

  return SendCoordinator(
    queue: queue,
    serializer: serializer,
    send: xmppConnection.send,
    eventBus: eventBus,
    config: config,
    // 连接管理回调（由 Guardian 提供）
    isConnectionAvailable: () => guardian.isAvailable,
    notifySendFailure: guardian.notifySendFailure,
  );
});

// ===========================================================================
// ReceiveCoordinator Providers
// ===========================================================================

/// MessageParser Provider
final messageParserProvider = Provider<MessageParser>((ref) {
  return MessageParser();
});

/// PresenceParser Provider
final presenceParserProvider = Provider<PresenceParser>((ref) {
  return PresenceParser();
});

/// IQParser Provider
final iqParserProvider = Provider<IQParser>((ref) {
  return IQParser();
});

/// MessageProcessor Provider
///
/// Phase 17.4 修复: 使用 connectedImJidProvider（真实 XMPP JID）
/// 而不是 businessUserBareJidProvider（业务系统 user id）
///
/// 问题: businessUserBareJidProvider 返回 "103394275@domain"
///       但 XMPP 连接使用 "test1@domain"，导致 isSentByMe() 判断错误
final messageProcessorProvider = Provider<MessageProcessor>((ref) {
  // 使用真实的 XMPP 连接 JID
  final connectedJid = ref.watch(connectedImJidProvider);
  // 如果未连接，使用空字符串（不会匹配任何消息）
  final currentUserBareJid = connectedJid ?? '';
  return MessageProcessor(currentUserBareJid);
});

/// PresenceProcessor Provider
final presenceProcessorProvider = Provider<PresenceProcessor>((ref) {
  return PresenceProcessor();
});

/// IQProcessor Provider
final iqProcessorProvider = Provider<IQProcessor>((ref) {
  return IQProcessor();
});

/// ProcessorRegistry Provider
final processorRegistryProvider = Provider<ProcessorRegistry>((ref) {
  final messageProcessor = ref.watch(messageProcessorProvider);
  final presenceProcessor = ref.watch(presenceProcessorProvider);
  final iqProcessor = ref.watch(iqProcessorProvider);

  return ProcessorRegistry(
    messageProcessor: messageProcessor,
    presenceProcessor: presenceProcessor,
    iqProcessor: iqProcessor,
  );
});

/// ReceiveCoordinator Provider
///
/// 接收协调器，处理从 XMPP 服务器接收的消息：
/// - 解析 XML 为 Domain 实体
/// - 处理业务逻辑（回执、标记、撤回等）
/// - 持久化到数据库
/// - 发送事件通知 UI
///
/// 历史：inboundPipelineProvider → receiveCoordinatorProvider (Phase R1)
final receiveCoordinatorProvider = Provider<ReceiveCoordinator>((ref) {
  final messageParser = ref.watch(messageParserProvider);
  final presenceParser = ref.watch(presenceParserProvider);
  final iqParser = ref.watch(iqParserProvider);
  final registry = ref.watch(processorRegistryProvider);
  final queue = ref.watch(persistenceQueueProvider);
  final eventBus = ref.watch(eventBusProvider);

  final coordinator = ReceiveCoordinator(
    messageParser: messageParser,
    presenceParser: presenceParser,
    iqParser: iqParser,
    registry: registry,
    persistenceQueue: queue,
    eventBus: eventBus,
  );

  // 初始化协调器
  coordinator.initialize();

  // Phase R10: 添加 dispose 回调，防止内存泄漏
  ref.onDispose(() {
    coordinator.dispose();
  });

  return coordinator;
});

// ===========================================================================
// XmppStreamBridge Provider
// ===========================================================================

/// XmppStreamBridge Provider
///
/// 自动连接 XmppConnection 事件流到 ReceiveCoordinator
///
/// 注意：
/// - 当 Provider 首次被 watch/read 时，桥接自动建立
/// - 当 Provider 被 dispose 时，桥接自动断开
/// - 依赖 xmppConnectionProvider 和 receiveCoordinatorProvider
final xmppStreamBridgeProvider = Provider<XmppStreamBridge>((ref) {
  final xmppConnection = ref.watch(xmppConnectionProvider);
  final receiveCoordinator = ref.watch(receiveCoordinatorProvider);

  // ⚠️ 时序关键：必须在 XmppStreamBridge.connect 之前初始化 Handler
  // 否则消息到达时 Handler 可能还未订阅 EventBus 事件
  ref.read(receiptHandlerProvider);
  ref.read(subscriptionHandlerProvider);
  ref.read(mucRejoinHandlerProvider);
  ref.read(imTokenRefreshHandlerProvider); // Phase 2.3.4: Token 刷新处理器

  final bridge = XmppStreamBridge.connect(
    onMessage: xmppConnection.onMessage,
    onPresence: xmppConnection.onPresence,
    onIQ: xmppConnection.onIQ,
    coordinator: receiveCoordinator,
  );

  // 注册 dispose 回调
  ref.onDispose(() {
    bridge.dispose();
  });

  return bridge;
});

// ===========================================================================
// ReceiptHandler Provider - 自动回执处理
// ===========================================================================

/// ReceiptHandler Provider
///
/// 自动处理送达回执 (XEP-0184)：
/// - 监听 ReceiptRequested 事件
/// - 根据 ImConfig.autoSendReceipt 配置决定是否发送回执
///
/// 注意：
/// - 在 XmppStreamBridge 初始化时自动启动
/// - 当 Provider 被 dispose 时自动停止
final receiptHandlerProvider = Provider<ReceiptHandler>((ref) {
  final eventBus = ref.watch(eventBusProvider);
  final serializer = ref.watch(messageSerializerProvider);
  final xmppConnection = ref.watch(xmppConnectionProvider);
  final config = ref.watch(imConfigProvider);

  final handler = ReceiptHandler(
    eventBus: eventBus,
    serializer: serializer,
    send: xmppConnection.send,
    config: config,
  );

  // 启动处理器
  handler.start();

  // 注册 dispose 回调
  ref.onDispose(() {
    handler.dispose();
  });

  return handler;
});

// ===========================================================================
// ImTokenRefreshHandler - IM Token 刷新处理器
// ===========================================================================

/// ImTokenRefreshHandler Provider
///
/// Phase 2.3.4: Token 过期处理
///
/// 自动处理 IM Token 过期：
/// - 监听 ImTokenExpiredEvent 事件
/// - 调用 getImToken() 获取新 Token
/// - 使用新 Token 重新连接
///
/// 注意：
/// - 在 XmppStreamBridge 初始化时自动启动
/// - 当 Provider 被 dispose 时自动停止
final imTokenRefreshHandlerProvider = Provider<ImTokenRefreshHandler>((ref) {
  final eventBus = ref.watch(eventBusProvider);
  final authDatasource = ref.watch(authRemoteDatasourceProvider);
  final connectionNotifier = ref.read(connectionProvider.notifier);

  final handler = ImTokenRefreshHandler(
    eventBus: eventBus,
    getImToken: () async {
      final tokenResult = await authDatasource.getImToken();
      // 缓存用于手动重试
      ref.read(lastUsedImTokenProvider.notifier).state = tokenResult.token;
      return tokenResult.token;
    },
    connect: ({required String userBareJid, required String password}) async {
      final result = await connectionNotifier.connect(
        userBareJid: userBareJid,
        password: password,
      );
      return result.success;
    },
  );

  // 启动处理器
  handler.start();

  // 注册 dispose 回调
  ref.onDispose(() {
    handler.dispose();
  });

  return handler;
});

// ===========================================================================
// MucRejoinHandler - MUC 重入处理器
// ===========================================================================

/// MucRejoinHandler Provider
///
/// MUC 重入处理器，监听自己加入群聊的事件
/// 调用 MamManager.onRejoinedRoom 重置同步起点
///
/// Phase: MAM 完整性同步系统 - 群聊重入处理
final mucRejoinHandlerProvider = Provider<MucRejoinHandler>((ref) {
  final eventBus = ref.watch(eventBusProvider);
  final mamManager = ref.watch(mamManagerProvider);

  final handler = MucRejoinHandler(
    eventBus: eventBus,
    mamManager: mamManager,
  );

  // 启动处理器
  handler.start();

  ref.onDispose(() {
    handler.dispose();
  });

  return handler;
});

// ===========================================================================
// Manager 层 Providers - 按 XMPP 协议能力划分
// ===========================================================================
// 架构位置：
// ```
// DataSyncOrchestrator (编排层)
//        ↓ delegates
// Manager Layer (能力层)
//  ├─ RosterManager  (XEP-0144)
//  ├─ MucManager     (XEP-0045)
//  ├─ MamManager     (XEP-0313)
//  ├─ ClassSyncManager (业务)
//  └─ RetryManager   (本地)
// ```
// ===========================================================================

/// RosterManager Provider
///
/// Roster（联系人）管理器，处理 XEP-0144 Roster 协议：
/// - Roster 同步
/// - 联系人 CRUD
/// - 订阅关系管理
final rosterManagerProvider = Provider<RosterManager>((ref) {
  final sendCoordinator = ref.watch(sendCoordinatorProvider);
  final eventBus = ref.watch(eventBusProvider);
  final rosterDao = ref.watch(rosterDaoProvider);
  final receiveCoordinator = ref.watch(receiveCoordinatorProvider);

  final manager = RosterManagerImpl(
    sendCoordinator: sendCoordinator,
    eventBus: eventBus,
    rosterDao: rosterDao,
    flushCallback: receiveCoordinator.flush,
  );

  ref.onDispose(() {
    manager.dispose();
  });

  return manager;
});

/// MucManager Provider
///
/// MUC（群聊）管理器，处理 XEP-0045 MUC 和 Bookmarks：
/// - Bookmarks 同步
/// - 群组数据库管理
/// - MUC 房间加入/离开
final mucManagerProvider = Provider<MucManager>((ref) {
  final sendCoordinator = ref.watch(sendCoordinatorProvider);
  final eventBus = ref.watch(eventBusProvider);
  final groupsDao = ref.watch(groupsDaoProvider);
  final conversationsDao = ref.watch(conversationsDaoProvider);
  final receiveCoordinator = ref.watch(receiveCoordinatorProvider);

  final manager = MucManagerImpl(
    sendCoordinator: sendCoordinator,
    eventBus: eventBus,
    groupsDao: groupsDao,
    conversationsDao: conversationsDao,
    flushCallback: receiveCoordinator.flush,
  );

  ref.onDispose(() {
    manager.dispose();
  });

  return manager;
});

/// MamManager Provider
///
/// MAM（消息归档）管理器，处理 XEP-0313 MAM：
/// - MAM 历史请求
/// - 首屏消息加载
/// - 批量并发控制
/// - 完整性同步（时间片分段）
/// - Gap Detection（事件驱动）
/// - 会话同步管理（群聊重入、会话删除）
///
/// 合并了原 MamSyncManager 的功能，提供统一的 MAM 操作入口
final mamManagerProvider = Provider<MamManager>((ref) {
  final sendCoordinator = ref.watch(sendCoordinatorProvider);
  final syncMetaDao = ref.watch(conversationSyncMetaDaoProvider);
  final config = ref.watch(imConfigProvider);
  final eventBus = ref.watch(eventBusProvider);
  final tasksDao = ref.watch(mamSyncTasksDaoProvider);
  final conversationsDao = ref.watch(conversationsDaoProvider);
  final messagesDao = ref.watch(messagesDaoProvider);
  final groupsDao = ref.watch(groupsDaoProvider);
  final rosterDao = ref.watch(rosterDaoProvider);
  final networkInfo = ref.watch(networkInfoProvider);
  final receiveCoordinator = ref.watch(receiveCoordinatorProvider);

  final manager = MamManagerImpl(
    sendCoordinator: sendCoordinator,
    syncMetaDao: syncMetaDao,
    config: config,
    eventBus: eventBus,
    tasksDao: tasksDao,
    conversationsDao: conversationsDao,
    messagesDao: messagesDao,
    groupsDao: groupsDao,
    rosterDao: rosterDao,
    networkInfo: networkInfo,
    flushCallback: receiveCoordinator.flush,
  );

  ref.onDispose(() {
    manager.dispose();
  });

  return manager;
});

/// RetryManager Provider
///
/// 失败消息重试管理器：
/// - 查询可重试的失败消息
/// - 自动重试调度
/// - 重试次数和过期控制
final retryManagerProvider = Provider<RetryManager>((ref) {
  final messagesDao = ref.watch(messagesDaoProvider);
  final sendCoordinator = ref.watch(sendCoordinatorProvider);
  final config = ref.watch(imConfigProvider);

  final manager = RetryManagerImpl(
    messagesDao: messagesDao,
    sendCoordinator: sendCoordinator,
    config: config,
  );

  ref.onDispose(() {
    manager.dispose();
  });

  return manager;
});

/// ClassSyncManager Provider
///
/// 班级同步管理器（业务逻辑）：
/// - 班级发现和书签补全
/// - classId 映射管理
/// - 班级成员同步
///
/// v18 重构：使用 ApiUsersDao 保存业务用户信息
/// v18 重构：使用 ApiGroupsDao/ApiGroupMembersDao 保存业务群组/成员数据
final classSyncManagerProvider = Provider<ClassSyncManager>((ref) {
  final groupsDao = ref.watch(groupsDaoProvider);
  final apiGroupsDao = ref.watch(apiGroupsDaoProvider);
  final apiGroupMembersDao = ref.watch(apiGroupMembersDaoProvider);
  final conversationsDao = ref.watch(conversationsDaoProvider);
  final apiUsersDao = ref.watch(apiUsersDaoProvider);
  final config = ref.watch(imConfigProvider);
  final receiveCoordinator = ref.watch(receiveCoordinatorProvider);
  final classRemoteDatasource = ref.watch(classRemoteDatasourceProvider);
  final classRepository = ref.watch(classRepositoryProvider);

  // v18: 这些 DAO 是可选的，如果数据库未初始化则跳过
  if (apiGroupsDao == null || apiGroupMembersDao == null) {
    imLogWarn('ClassSyncManager: ApiGroupsDao 或 ApiGroupMembersDao 未初始化', tag: 'Provider');
    throw StateError('ApiGroupsDao 或 ApiGroupMembersDao 未初始化');
  }

  final manager = ClassSyncManagerImpl(
    groupsDao: groupsDao,
    apiGroupsDao: apiGroupsDao,
    apiGroupMembersDao: apiGroupMembersDao,
    conversationsDao: conversationsDao,
    apiUsersDao: apiUsersDao,
    config: config,
    flushCallback: receiveCoordinator.flush,
    // 班级列表获取器
    classListFetcher: () async {
      try {
        final classes = await classRemoteDatasource.getClasses();
        return classes
            .where((c) => c.classBareJid != null)
            .map((c) => (
                  classId: c.id,
                  classBareJid: c.classBareJid!,
                  name: c.name ?? '',
                ))
            .toList();
      } catch (e) {
        imLogWarn('获取班级列表失败: $e', tag: 'ClassSyncManager');
        return [];
      }
    },
    // 班级成员获取器
    membersFetcher: (int classId) async {
      try {
        final members = await classRemoteDatasource.getClassMembers(
          classId: classId,
        );
        final result = <ClassMemberInfo>[];

        void addMembers(List<MemberInfoDto>? memberList, String role) {
          if (memberList == null) return;
          for (final member in memberList) {
            if (member.bareJid == null) continue;
            result.add((
              memberBareJid: member.bareJid!,
              uid: member.id,
              nickname: member.nickname ?? '',
              avatar: (member.avatar?.isEmpty ?? true) ? null : member.avatar,
              role: role,
            ));
          }
        }

        addMembers(members.seniorTeacher, 'seniorTeacher');
        addMembers(members.teacher, 'teacher');
        addMembers(members.classMonitor, 'classMonitor');
        addMembers(members.student, 'student');

        return result;
      } catch (e) {
        imLogWarn('获取班级成员失败 (classId=$classId): $e',
            tag: 'ClassSyncManager');
        return [];
      }
    },
    classRepository: classRepository,
  );

  ref.onDispose(() {
    manager.dispose();
  });

  return manager;
});

// ===========================================================================
// DataSyncOrchestrator - 数据同步编排器（新架构）
// ===========================================================================

/// DataSyncOrchestrator Provider
///
/// 数据同步编排器，协调各 Manager 完成数据同步流程：
/// - 编排同步流程（首屏优先 → Roster/Bookmarks → 新会话 MAM → 后台任务）
/// - 管理同步进度
/// - 支持取消操作
///
/// 架构说明：
/// - 薄编排层，委托给各 Manager (RosterManager, MucManager, MamManager)
/// - 替代了旧的 God Class 实现（已删除）
final dataSyncOrchestratorProvider = Provider<DataSyncOrchestrator>((ref) {
  // Manager 依赖
  final rosterManager = ref.watch(rosterManagerProvider);
  final mucManager = ref.watch(mucManagerProvider);
  final mamManager = ref.watch(mamManagerProvider);
  final classSyncManager = ref.watch(classSyncManagerProvider);
  final retryManager = ref.watch(retryManagerProvider);

  // 基础设施依赖
  final eventBus = ref.watch(eventBusProvider);
  final conversationsDao = ref.watch(conversationsDaoProvider);
  final config = ref.watch(imConfigProvider);
  final currentUserBareJid = ref.watch(connectedImJidProvider);
  final retractedOriginalsDao = ref.watch(retractedOriginalsDaoProvider);
  final perfCollector = ref.watch(initPerformanceProvider);
  final apiDeps = ref.watch(apiDependencyProvider);
  final apiUsersDao = ref.watch(apiUsersDaoProvider);

  final orchestrator = DataSyncOrchestrator(
    rosterManager: rosterManager,
    mucManager: mucManager,
    mamManager: mamManager,
    classSyncManager: classSyncManager,
    retryManager: retryManager,
    eventBus: eventBus,
    conversationsDao: conversationsDao,
    config: config,
    currentUserBareJid: currentUserBareJid,
    retractedOriginalsDao: retractedOriginalsDao,
    perfCollector: perfCollector,
    // v18: 批量用户信息保存到 ApiUsers 表（业务数据）
    batchEnsureUsersInfo: apiDeps?.batchUsersByJidsFetcher != null
        ? (List<String> bareJids) async {
            try {
              if (bareJids.isEmpty) return;

              final normalizedJids = bareJids
                  .map((jid) => JidHelper.normalizeBareJid(jid))
                  .toSet()
                  .toList();

              final fetcher = apiDeps!.batchUsersByJidsFetcher!;
              final users = await fetcher(normalizedJids);

              if (users.isEmpty) return;

              // v18: 保存到 ApiUsers 表（业务用户信息）
              for (final user in users) {
                await apiUsersDao.upsertFromApi(
                  bareJid: JidHelper.normalizeBareJid(user.bareJid),
                  uid: user.uid,
                  name: user.nickname,
                  avatar: user.avatar,
                  gender: _genderIntToString(user.gender),
                );
              }
            } catch (e) {
              imLogWarn('批量用户信息同步失败: $e', tag: 'DataSyncOrchestrator');
            }
          }
        : null,
  );

  ref.onDispose(() {
    orchestrator.dispose();
  });

  return orchestrator;
});

/// 同步进度 Provider（新架构）
///
/// 提供数据同步进度供 UI 展示
/// 使用新的 DataSyncOrchestrator
final syncProgressOrchestratorProvider = StreamProvider<SyncProgress>((ref) {
  final orchestrator = ref.watch(dataSyncOrchestratorProvider);
  return orchestrator.progressStream;
});

/// 触发数据同步 Provider（新架构）
///
/// 在 XmppStreamBridge 建立后自动触发数据同步
final triggerDataSyncOrchestratorProvider = FutureProvider<void>((ref) async {
  ref.watch(xmppStreamBridgeProvider);
  final orchestrator = ref.read(dataSyncOrchestratorProvider);
  await orchestrator.startSync();
});

// ===========================================================================
// API 依赖 Provider - 统一管理 API Fetcher
// ===========================================================================

/// API 依赖类型
///
/// 封装班级成员和批量用户获取的 API 方法
/// 用于 DataSyncOrchestrator 和 ImUserInfoService
class ApiDependency {
  /// 班级成员获取器
  /// gender: 0=未知, 1=男, 2=女
  /// v11: classId 改为 int 类型
  final Future<List<({String memberBareJid, int uid, String nickname, String? avatar, int? gender, String role})>>
      Function(int classId)? classMembersFetcher;

  /// 批量用户获取器（从 uid 列表获取用户信息）
  /// gender: 0=未知, 1=男, 2=女
  final Future<List<({int uid, String bareJid, String nickname, String? avatar, int? gender})>>
      Function(List<int> uids)? batchUsersFetcher;

  /// 批量用户获取器（从 bareJid 列表获取用户信息）v2.7 新增
  /// gender: 0=未知, 1=男, 2=女
  final Future<List<({int uid, String bareJid, String nickname, String? avatar, int? gender})>>
      Function(List<String> bareJids)? batchUsersByJidsFetcher;

  const ApiDependency({
    this.classMembersFetcher,
    this.batchUsersFetcher,
    this.batchUsersByJidsFetcher,
  });
}

/// API 依赖 Provider
///
/// 提供统一的 API 获取器，供多个组件复用：
/// - DataSyncOrchestrator: 班级群成员同步
/// - ImUserInfoService: 用户信息获取
///
/// 依赖 classRemoteDatasource 和 userRemoteDatasource 实现具体 API 调用
final apiDependencyProvider = Provider<ApiDependency?>((ref) {
  final classRemoteDatasource = ref.watch(classRemoteDatasourceProvider);
  final userRemoteDatasource = ref.watch(userRemoteDatasourceProvider);

  return ApiDependency(
    // 班级成员获取器
    // v11: classId 改为 int 类型
    classMembersFetcher: (int classId) async {
      try {
        final members = await classRemoteDatasource.getClassMembers(
          classId: classId,
        );
        final result =
            <({String memberBareJid, int uid, String nickname, String? avatar, int? gender, String role})>[];

        // 遍历不同角色列表，转换为统一格式
        void addMembers(List<MemberInfoDto>? memberList, String role) {
          if (memberList == null) return;
          for (final member in memberList) {
            // bareJid 可能为 null，跳过没有 JID 的成员
            if (member.bareJid == null) continue;
            result.add((
              memberBareJid: member.bareJid!,
              uid: member.id, // id 是必需字段
              nickname: member.nickname ?? '',
              avatar: (member.avatar?.isEmpty ?? true) ? null : member.avatar,
              gender: member.gender,
              role: role,
            ));
          }
        }

        addMembers(members.seniorTeacher, 'seniorTeacher');
        addMembers(members.teacher, 'teacher');
        addMembers(members.classMonitor, 'classMonitor');
        addMembers(members.student, 'student');

        return result;
      } catch (e) {
        imLogWarn('获取班级成员失败 (classId=$classId): $e', tag: 'API');
        return [];
      }
    },
    // 批量用户获取器（通过 UID）
    // API: POST /api/v1/users/batch
    batchUsersFetcher: (List<int> uids) async {
      try {
        final users = await userRemoteDatasource.batchGetUsers(uids);
        return users
            .where((u) => u.bareJid != null && u.bareJid!.isNotEmpty)
            .map((u) => (
                  uid: u.id,
                  bareJid: u.bareJid!,
                  nickname: u.nickname,
                  avatar: u.avatar.isEmpty ? null : u.avatar,
                  gender: u.gender,
                ))
            .toList();
      } catch (e) {
        imLogWarn('批量获取用户失败: $e', tag: 'API');
        return [];
      }
    },
    // v2.7: 批量用户获取器（通过 bareJid）
    // API: POST /api/v1/users/batch-jid
    batchUsersByJidsFetcher: (List<String> bareJids) async {
      try {
        final users = await userRemoteDatasource.batchGetUsersByJids(bareJids);
        return users
            .where((u) => u.bareJid != null && u.bareJid!.isNotEmpty)
            .map((u) => (
                  uid: u.id, // id 是必需字段
                  bareJid: u.bareJid!,
                  nickname: u.nickname ?? '',
                  avatar: (u.avatar?.isEmpty ?? true) ? null : u.avatar,
                  gender: u.gender,
                ))
            .toList();
      } catch (e) {
        imLogWarn('批量获取用户失败 (by jids): $e', tag: 'API');
        return [];
      }
    },
  );
});

/// 同步进度 Provider
///
/// 提供数据同步进度供 UI 展示（基于 DataSyncOrchestrator）
final syncProgressProvider = StreamProvider<SyncProgress>((ref) {
  // v3.0: 重定向到新的 Orchestrator
  final orchestrator = ref.watch(dataSyncOrchestratorProvider);
  return orchestrator.progressStream;
});

/// 触发数据同步 Provider
///
/// 在 XmppStreamBridge 建立后自动触发数据同步
/// 使用方式：在连接成功后 watch 此 Provider
final triggerDataSyncProvider = FutureProvider<void>((ref) async {
  // 确保 XmppStreamBridge 已建立
  ref.watch(xmppStreamBridgeProvider);

  final orchestrator = ref.read(dataSyncOrchestratorProvider);
  await orchestrator.startSync();
});

// ===========================================================================
// ImLifecycleCoordinator - IM 生命周期统一管理
// ===========================================================================

/// ImLifecycleCoordinator Provider
///
/// IM 生命周期协调器，监听连接状态事件，自动触发初始化/清理流程：
/// - 连接成功 → 初始化 XmppStreamBridge → 触发数据同步
/// - 断开连接 → 重置初始化状态
///
/// 架构位置：
/// ```
/// ConnectionNotifier.connect() 成功
///              ↓
///     EventBus.emit(ConnectionStateChanged.connected)
///              ↓
///     ImLifecycleCoordinator._onConnected()
///              ↓
///     XmppStreamBridge + DataSyncOrchestrator (新架构)
/// ```
///
/// 设计优势：
/// - 初始化逻辑从 UI 层移到 Data 层
/// - 通过事件驱动，解耦连接管理和模块初始化
/// - 显式的初始化/清理顺序，易于调试
///
/// v3.0: 已迁移到 DataSyncOrchestrator（新架构）
final imLifecycleCoordinatorProvider = Provider<ImLifecycleCoordinator>((ref) {
  final eventBus = ref.watch(eventBusProvider);

  // 缓存 DataSyncOrchestrator 引用
  // 因为断开连接时数据库已关闭，无法再通过 Provider 获取
  DataSyncOrchestrator? cachedDataSyncOrchestrator;

  // Phase R18: 防止在 Provider dispose 后访问 ref
  // EventBus 回调可能在 dispose 过程中触发，此时 ref.read 会抛出异常
  var isProviderDisposed = false;

  final coordinator = ImLifecycleCoordinator(
    eventBus: eventBus,
    initializeStreamBridge: () {
      // Phase R18: 检查 Provider 是否已被 dispose
      if (isProviderDisposed) {
        imLogWarn('Provider 已 dispose，跳过 StreamBridge 初始化', tag: 'ImLifecycle');
        return;
      }

      try {
        // 读取 xmppStreamBridgeProvider 会触发其初始化
        // 包括 ReceiptHandler、SubscriptionHandler、MucRejoinHandler 的初始化
        ref.read(xmppStreamBridgeProvider);

        // 激活 groupInvitationsProvider，确保 EventBus 监听器在连接时就处于活动状态
        // 这样才能接收 GroupInvitationReceived 事件并触发自动加入逻辑
        ref.read(groupInvitationsProvider);
      } catch (e, stack) {
        // 在 dispose 过程中调用 ref.read 可能抛出 StateError
        imLogError('StreamBridge 初始化失败（可能是 dispose 过程中）',
            tag: 'ImLifecycle', error: e, stackTrace: stack);
      }
    },
    triggerDataSync: () async {
      // Phase R18: 检查 Provider 是否已被 dispose
      if (isProviderDisposed) {
        imLogWarn('Provider 已 dispose，跳过数据同步', tag: 'ImLifecycle');
        return;
      }

      try {
        cachedDataSyncOrchestrator = ref.read(dataSyncOrchestratorProvider);
        await cachedDataSyncOrchestrator!.startSync();
      } catch (e, stack) {
        imLogError('触发数据同步失败', tag: 'ImLifecycle', error: e, stackTrace: stack);
      }
    },
    // 🔧 P1 修复：改为 async 以等待后台任务完成
    stopDataSync: () async {
      // v3.0: 停止数据同步（使用新的 DataSyncOrchestrator）
      // 使用缓存的引用，避免断开时数据库已关闭的问题
      if (cachedDataSyncOrchestrator != null) {
        await cachedDataSyncOrchestrator!.stopSync();
        cachedDataSyncOrchestrator = null; // 清理缓存
      } else {
        imLog('DataSyncOrchestrator 未缓存，跳过停止', tag: 'ImLifecycle');
      }
    },
    closeDatabaseCache: () async {
      // 关闭数据库缓存（主动断开时调用）
      await closeDatabaseCache();
    },
    retryFailedMessages: () async {
      // Phase R18: 检查 Provider 是否已被 dispose
      if (isProviderDisposed) {
        imLogWarn('Provider 已 dispose，跳过失败消息重试', tag: 'ImLifecycle');
        return;
      }

      // 自动重发失败消息和待发送消息（连接恢复后调用）
      try {
        final messagesDao = ref.read(messagesDaoProvider);
        final sendCoordinator = ref.read(sendCoordinatorProvider);

        // Phase R17-fix: 1. 先处理 pendingSend 消息（优先级高，上传已完成）
        final pendingMessages = await messagesDao.getPendingSendMessages(limit: 50);
        if (pendingMessages.isNotEmpty) {
          imLog('找到 ${pendingMessages.length} 条待发送消息，开始发送...', tag: 'ImLifecycle');

          for (final message in pendingMessages) {
            try {
              final imMessage = MessageMapper.toDomain(message);
              // 直接发送（不是重发，不增加 retryCount）
              await sendCoordinator.sendMessage(imMessage);
              imLogSuccess('待发送消息已发送: ${message.id}', tag: 'ImLifecycle');
            } catch (e) {
              imLogError('待发送消息发送失败: ${message.id}', tag: 'ImLifecycle', error: e);
              // 发送失败会由 SendCoordinator 将状态更新为 failed
            }
            await Future.delayed(const Duration(milliseconds: 200));
          }
          imLogSuccess('待发送消息处理完成，共 ${pendingMessages.length} 条', tag: 'ImLifecycle');
        }

        // 2. 再处理 failed 消息（原有逻辑）
        // 获取可重试的失败消息（24小时内，最多3次重试，最多50条）
        final failedMessages = await messagesDao.getRetryableFailedMessages(
          maxRetryCount: 3,
          expireHours: 24,
          limit: 50,
        );

        if (failedMessages.isEmpty) {
          if (pendingMessages.isEmpty) {
            imLog('没有需要重试的消息', tag: 'ImLifecycle');
          }
          return;
        }

        imLog('找到 ${failedMessages.length} 条失败消息，开始重试...', tag: 'ImLifecycle');

        // 逐条重试，避免并发冲突
        for (final message in failedMessages) {
          try {
            // 转换为 domain 实体
            final imMessage = MessageMapper.toDomain(message);
            await sendCoordinator.resendMessage(imMessage);
            imLogSuccess('重发成功: ${message.id}', tag: 'ImLifecycle');
          } catch (e) {
            imLogError('重发失败: ${message.id}', tag: 'ImLifecycle', error: e);
            // 单条失败不影响其他消息，继续重试
          }
          // 每条消息之间稍微延迟，避免服务器压力
          await Future.delayed(const Duration(milliseconds: 200));
        }

        imLogSuccess('失败消息重试完成，共处理 ${failedMessages.length} 条', tag: 'ImLifecycle');
      } catch (e, stack) {
        imLogError('获取待发送/失败消息出错', tag: 'ImLifecycle', error: e, stackTrace: stack);
      }
    },
  );

  // 自动开始监听连接状态变化
  coordinator.startListening();

  // 注册 dispose 回调
  ref.onDispose(() {
    // Phase R18: 标记 Provider 已 dispose，阻止后续回调中的 ref.read 调用
    isProviderDisposed = true;
    coordinator.dispose();
  });

  return coordinator;
});

// ===========================================================================
// 辅助函数
// ===========================================================================

/// 将性别 int 转换为字符串
///
/// API 返回: 0=未知, 1=男, 2=女
/// ApiUsers.gender: 'unknown', 'male', 'female'
String? _genderIntToString(int? gender) {
  if (gender == null) return null;
  switch (gender) {
    case 1:
      return 'male';
    case 2:
      return 'female';
    default:
      return 'unknown';
  }
}
