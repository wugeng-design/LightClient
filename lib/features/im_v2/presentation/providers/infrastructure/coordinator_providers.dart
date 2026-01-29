/// Coordinator Providers
///
/// 集中管理 SendCoordinator 和相关 Coordinator 的 Provider
///
/// 历史说明：
/// - 原名 pipeline_providers.dart (Phase 11)
/// - 重命名为 coordinator_providers.dart (Phase R1)
/// - ReceiveCoordinator 已废弃，由三个独立的 Receiver 替代 (Phase R20)
///
/// 架构位置：
/// ```
/// UI → MessageActions → SendCoordinator → PersistenceQueue + XmppConnection
///                                               ↓
///                                           Database
///
/// XmppConnection.onMessage/onPresence/onIQ
///                  ↓
///          MessageReceiver / PresenceReceiver / IQReceiver
///                  ↓
///          Parser → Processor → PersistenceQueue
/// ```
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:arise_edx/features/im_v2/core/async/cancellation_token.dart';
import 'package:arise_edx/features/im_v2/core/config/im_config.dart';
import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/monitoring/im_metrics.dart';
import 'package:arise_edx/features/im_v2/core/events/event_dispatcher.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/storage/presence_cache.dart';
import 'package:arise_edx/features/im_v2/data/module/send_coordinator.dart';
import 'package:arise_edx/features/im_v2/data/features/sync/data_sync_orchestrator.dart';
import 'package:arise_edx/features/im_v2/data/features/contacts/roster_manager.dart';
import 'package:arise_edx/features/im_v2/data/features/groups/muc_manager.dart';
import 'package:arise_edx/features/im_v2/data/features/sync/mam/mam_manager.dart';
import 'package:arise_edx/features/im_v2/data/features/sync/class/class_sync_manager.dart';
import 'package:arise_edx/features/im_v2/data/features/sync/retry/retry_manager.dart';
import 'package:arise_edx/features/im_v2/data/features/groups/handlers/muc_rejoin_handler.dart';
import 'package:arise_edx/features/im_v2/data/features/groups/room_join_state_tracker.dart';
import 'package:arise_edx/features/im_v2/data/models/class_dto.dart';
import 'package:arise_edx/shared/providers/shared_providers.dart' show networkInfoProvider;
import 'package:arise_edx/shared/di/shared_dependency_injection.dart' show classRemoteDatasourceProvider, userRemoteDatasourceProvider, classRepositoryProvider;
import 'package:arise_edx/shared/data/models/member_info_dto.dart';

// 使用 hide 避免 imConfigProvider 冲突（已在 im_config.dart 定义）
// closeDatabase 函数从此文件导入
import '../conversation/conversation_provider.dart' hide imConfigProvider;
import '../connection/connection_provider.dart';
import '../user/im_session_provider.dart';
import '../message/messages_provider.dart';
import 'api_data_providers.dart' show apiGroupsDaoProvider, apiGroupMembersDaoProvider;
import '../connection/im_module_provider.dart' show imPersistenceQueueRequiredProvider, imEventBusRequiredProvider, imEventDispatcherProvider, imSendCoordinatorRequiredProvider, imModuleStateProvider, imXmppConnectionProvider;
import 'package:arise_edx/features/im_v2/data/module/im_module_manager.dart' show ImModuleState;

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

/// RoomJoinStateTracker Provider
///
/// 房间加入状态追踪器（内存级别）
///
/// 追踪当前会话中已成功加入的 MUC 房间。
/// XMPP MUC 特性：断开连接 = 自动离开所有群。
///
/// 使用场景：
/// - MAM 请求前检查群是否已加入（避免 forbidden 错误）
/// - 群加入成功后标记状态
/// - 连接断开时重置所有状态
///
/// Phase: MAM 完整性同步系统 - MUC 状态追踪
final roomJoinStateTrackerProvider = Provider<RoomJoinStateTracker>((ref) {
  // 监听业务用户变化，用户切换时状态会被清空重建
  ref.watch(imUserBareJidProvider);

  return RoomJoinStateTracker();
});

// ===========================================================================
// TransientStateManager & EventDispatcher Providers
// ===========================================================================

/// EventDispatcher Provider
///
/// @deprecated 已迁移到 ImModuleManager，使用 imEventDispatcherProvider 替代
///
/// 委托到 ImModuleManager 管理的 EventDispatcher
final eventDispatcherProvider = Provider<EventDispatcher>((ref) {
  final dispatcher = ref.watch(imEventDispatcherProvider);
  if (dispatcher == null) {
    throw StateError('ImModuleManager 未初始化，EventDispatcher 不可用');
  }
  return dispatcher;
});

// ===========================================================================
// SendCoordinator Provider
// ===========================================================================

/// SendCoordinator Provider
///
/// @deprecated 已迁移到 ImModuleManager，使用 imSendCoordinatorRequiredProvider 替代
///
/// 委托到 ImModuleManager 管理的 SendCoordinator
///
/// 历史：outboundPipelineProvider → sendCoordinatorProvider (Phase R1)
final sendCoordinatorProvider = Provider<SendCoordinator>((ref) {
  return ref.watch(imSendCoordinatorRequiredProvider);
});

// ===========================================================================
// 已删除的 Provider（已迁移到 ImModuleManager）
// ===========================================================================
// 以下 Provider 已由 ImModuleManager 统一管理：
// - Parser/Processor/Registry Provider
// - ReceiveCoordinator/Receiver Provider
// - XmppStreamBridge Provider
// - ReceiptHandler/ImTokenRefreshHandler Provider
//
// 如需访问这些组件，请使用 im_module_provider.dart 中的访问器
// ===========================================================================

// ===========================================================================
// MucRejoinHandler - MUC 重入处理器
// ===========================================================================

/// MucRejoinHandler Provider
///
/// MUC 重入处理器，监听自己加入/离开群聊的事件
/// - 加入时：调用 MamManager.onRoomJoined 触发 MAM 同步
/// - 离开时：更新 RoomJoinStateTracker 状态
///
/// Phase: MAM 完整性同步系统 - 群聊重入处理
final mucRejoinHandlerProvider = Provider<MucRejoinHandler>((ref) {
  final eventBus = ref.watch(imEventBusRequiredProvider);
  final mamManager = ref.watch(mamManagerProvider);
  final roomStateTracker = ref.watch(roomJoinStateTrackerProvider);

  final handler = MucRejoinHandler(
    eventBus: eventBus,
    mamManager: mamManager,
    roomStateTracker: roomStateTracker,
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
  final eventBus = ref.watch(imEventBusRequiredProvider);
  final rosterDao = ref.watch(rosterDaoProvider);
  final persistenceQueue = ref.watch(imPersistenceQueueRequiredProvider);

  final manager = RosterManagerImpl(
    sendCoordinator: sendCoordinator,
    eventBus: eventBus,
    rosterDao: rosterDao,
    flushCallback: persistenceQueue.flush,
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
  final eventBus = ref.watch(imEventBusRequiredProvider);
  final groupsDao = ref.watch(groupsDaoProvider);
  final conversationsDao = ref.watch(conversationsDaoProvider);
  final persistenceQueue = ref.watch(imPersistenceQueueRequiredProvider);
  final roomStateTracker = ref.watch(roomJoinStateTrackerProvider);

  final manager = MucManagerImpl(
    sendCoordinator: sendCoordinator,
    eventBus: eventBus,
    groupsDao: groupsDao,
    conversationsDao: conversationsDao,
    roomStateTracker: roomStateTracker,
    flushCallback: persistenceQueue.flush,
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
/// - MUC MAM 待处理队列（等待群加入后执行）
///
/// 合并了原 MamSyncManager 的功能，提供统一的 MAM 操作入口
final mamManagerProvider = Provider<MamManager>((ref) {
  final sendCoordinator = ref.watch(sendCoordinatorProvider);
  final syncMetaDao = ref.watch(conversationSyncMetaDaoProvider);
  final config = ref.watch(imConfigProvider);
  final eventBus = ref.watch(imEventBusRequiredProvider);
  final roomStateTracker = ref.watch(roomJoinStateTrackerProvider);
  final tasksDao = ref.watch(mamSyncTasksDaoProvider);
  final conversationsDao = ref.watch(conversationsDaoProvider);
  final messagesDao = ref.watch(messagesDaoProvider);
  final groupsDao = ref.watch(groupsDaoProvider);
  final rosterDao = ref.watch(rosterDaoProvider);
  final networkInfo = ref.watch(networkInfoProvider);
  final persistenceQueue = ref.watch(imPersistenceQueueRequiredProvider);

  // 🔧 修复：提供 XMPP 连接检查回调，避免在断开/重连时发送 MAM 请求
  // 使用 ref.read 获取当前连接状态（而非 watch），因为这是一个回调函数
  final xmppConnection = ref.watch(imXmppConnectionProvider);

  final manager = MamManagerImpl(
    sendCoordinator: sendCoordinator,
    syncMetaDao: syncMetaDao,
    config: config,
    eventBus: eventBus,
    roomStateTracker: roomStateTracker,
    tasksDao: tasksDao,
    conversationsDao: conversationsDao,
    messagesDao: messagesDao,
    groupsDao: groupsDao,
    rosterDao: rosterDao,
    networkInfo: networkInfo,
    flushCallback: persistenceQueue.flush,
    // 连接检查回调：检查 XMPP 连接是否可用
    isConnectionAvailable: () => xmppConnection?.isConnected ?? false,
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
  final persistenceQueue = ref.watch(imPersistenceQueueRequiredProvider);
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
    flushCallback: persistenceQueue.flush,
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

  // 🔧 修复：确保 MucRejoinHandler 在 Orchestrator 创建时启动
  // 问题：MucRejoinHandler 监听 GroupEventReceived 事件，当群加入成功时调用 MamManager.onRoomJoined()
  // 如果 handler 没有启动，待处理的 MAM 请求队列永远不会被处理
  // 通过 watch 确保 handler 在同步开始前已启动
  ref.watch(mucRejoinHandlerProvider);

  // 基础设施依赖
  final eventBus = ref.watch(imEventBusRequiredProvider);
  final conversationsDao = ref.watch(conversationsDaoProvider);
  final messagesDao = ref.watch(messagesDaoProvider);
  final groupsDao = ref.watch(groupsDaoProvider);
  final config = ref.watch(imConfigProvider);
  // 🔧 修复：使用回调获取 JID，避免 watch 导致断网时 Provider 重建
  // 原问题：ref.watch(connectedImJidProvider) 在断网时返回 null，触发 Provider 重建
  // 修复后：通过回调在需要时获取最新 JID，Provider 生命周期与连接状态解耦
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
    messagesDao: messagesDao,
    groupsDao: groupsDao,
    config: config,
    // 🔧 修复：改用回调获取当前 JID，避免依赖变化导致重建
    getCurrentUserBareJid: () => ref.read(connectedImJidProvider),
    retractedOriginalsDao: retractedOriginalsDao,
    perfCollector: perfCollector,
    // v18: 批量用户信息保存到 ApiUsers 表（业务数据）
    // v25.1: 只有当 nickname 非空时才更新 name，避免覆盖已有数据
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
              // v25.1: 只有当 nickname 非空时才更新 name
              for (final user in users) {
                await apiUsersDao.upsertFromApi(
                  bareJid: JidHelper.normalizeBareJid(user.bareJid),
                  uid: user.uid,
                  // 只有当 nickname 非空时才传入，避免覆盖已有昵称
                  name: user.nickname.isNotEmpty ? user.nickname : null,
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
/// @deprecated 已迁移到 ImModuleManager，连接成功后自动触发数据同步
/// 保留此 Provider 仅为向后兼容
final triggerDataSyncOrchestratorProvider = FutureProvider<void>((ref) async {
  // v19: XmppStreamBridge 已迁移到 ImModuleManager，无需显式 watch
  final orchestrator = ref.read(dataSyncOrchestratorProvider);
  await orchestrator.startSync();
});

// ===========================================================================
// 同步状态追踪器（防止重复触发）
// ===========================================================================

/// 同步状态
///
/// 用于追踪当前是否有同步任务正在运行，防止重复触发。
class _SyncState {
  /// 同步是否正在运行
  final bool isRunning;

  const _SyncState({this.isRunning = false});

  @override
  String toString() => '_SyncState(isRunning: $isRunning)';
}

/// 同步状态管理器
class _SyncStateNotifier extends StateNotifier<_SyncState> {
  _SyncStateNotifier() : super(const _SyncState());

  /// 标记同步开始
  void markRunning() {
    if (!state.isRunning) {
      state = const _SyncState(isRunning: true);
    }
  }

  /// 标记同步停止
  void markStopped() {
    if (state.isRunning) {
      state = const _SyncState(isRunning: false);
    }
  }
}

/// 同步状态 Provider（私有）
///
/// 追踪当前同步是否正在运行，防止 autoSyncTriggerProvider 重复触发。
/// - 连接成功后 markRunning()
/// - 连接断开后 markStopped()
/// - 重连时可以重新启动同步
final _syncStateProvider =
    StateNotifierProvider<_SyncStateNotifier, _SyncState>((ref) {
  return _SyncStateNotifier();
});

/// 自动同步触发器 Provider（稳健版）
///
/// 同时监听数据库状态和连接状态，确保两者都就绪后才启动同步。
/// 解决问题：
/// - 循环依赖：无法在 imModuleManagerProvider 中设置 callback
/// - 时序问题：ImModuleState.connected 触发时数据库可能未就绪
/// - 重复执行：通过 _syncStateProvider 防止重复触发 startSync()
///
/// UI 层使用方式：
/// ```dart
/// // 在需要自动同步的 Widget 中激活此 Provider
/// ref.watch(autoSyncTriggerProvider);
/// ```
///
/// 触发时机：
/// - 数据库就绪 + XMPP 已连接 + 同步未运行 → 启动数据同步
/// - 连接状态从 connected 变为 disconnected → 停止数据同步并重置状态
final autoSyncTriggerProvider = Provider<void>((ref) {
  // 监听数据库状态
  final dbAsync = ref.watch(appDatabaseProvider);
  // 监听连接状态
  final moduleStateAsync = ref.watch(imModuleStateProvider);
  final moduleState = moduleStateAsync.valueOrNull;
  // 监听同步状态（防止重复触发）
  final syncState = ref.watch(_syncStateProvider);

  // 仅当数据库就绪且已连接时才执行同步
  dbAsync.whenData((db) {
    if (db == null) return; // 数据库未初始化
    if (moduleState != ImModuleState.connected) return; // 未连接
    if (syncState.isRunning) return; // 同步已在运行，跳过

    // ⚠️ 重要：在 microtask 前捕获所有 ref，避免 provider 依赖变化后的 ref 访问异常
    // Riverpod 不允许在依赖变化后、provider 重建前使用 ref
    final syncNotifier = ref.read(_syncStateProvider.notifier);
    late final DataSyncOrchestrator orchestrator;
    try {
      // 确保 MucRejoinHandler 启动（监听群加入事件）
      ref.read(mucRejoinHandlerProvider);
      orchestrator = ref.read(dataSyncOrchestratorProvider);
    } catch (e, stack) {
      imLogError('获取同步依赖失败', tag: 'AutoSync', error: e, stackTrace: stack);
      return;
    }

    // 使用 Future.microtask 避免在 Provider 构建期间触发副作用
    Future.microtask(() {
      try {
        // 标记同步开始（必须在 startSync 前，防止并发触发）
        syncNotifier.markRunning();
        imLog('✅ 数据库就绪 + XMPP 已连接，启动自动同步', tag: 'AutoSync');
        orchestrator.startSync();
      } catch (e, stack) {
        // 启动失败时重置状态，允许重试
        syncNotifier.markStopped();
        imLogError('自动数据同步失败', tag: 'AutoSync', error: e, stackTrace: stack);
      }
    });
  });

  // 监听断开连接
  ref.listen(imModuleStateProvider, (previous, next) {
    final prevState = previous?.valueOrNull;
    final currState = next.valueOrNull;

    // 从连接状态变为断开状态时停止同步
    if (prevState == ImModuleState.connected &&
        currState == ImModuleState.disconnected) {
      // 重置同步状态，允许重连后重新启动
      ref.read(_syncStateProvider.notifier).markStopped();

      imLog('🔌 连接断开，停止数据同步', tag: 'AutoSync');
      try {
        final orchestrator = ref.read(dataSyncOrchestratorProvider);
        orchestrator.stopSync();
      } catch (e) {
        imLogWarn('停止数据同步失败: $e', tag: 'AutoSync');
      }
    }
  });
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
  /// isSystemAccount: 是否是系统账号（系统账号 uid=0）
  final Future<
          List<
              ({
                int uid,
                String bareJid,
                String nickname,
                String? avatar,
                int? gender,
                bool isSystemAccount,
              })>>
      Function(List<int> uids)? batchUsersFetcher;

  /// 批量用户获取器（从 bareJid 列表获取用户信息）v2.7 新增
  /// gender: 0=未知, 1=男, 2=女
  /// isSystemAccount: 是否是系统账号（系统账号 uid=0）
  final Future<
          List<
              ({
                int uid,
                String bareJid,
                String nickname,
                String? avatar,
                int? gender,
                bool isSystemAccount,
              })>>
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
                  // uid 路径不会返回系统账号（uid=0 会被过滤）
                  isSystemAccount: false,
                ))
            .toList();
      } catch (e) {
        imLogWarn('批量获取用户失败: $e', tag: 'API');
        return [];
      }
    },
    // v2.7: 批量用户获取器（通过 bareJid）
    // API: POST /api/v2/users/batch-jid
    batchUsersByJidsFetcher: (List<String> bareJids) async {
      try {
        final users = await userRemoteDatasource.batchGetUsersByJids(bareJids);

        // 🔍 Debug: 追踪 API 返回的原始数据
        for (final u in users) {
          imLog(
            'API 返回: bareJid=${u.bareJid}, nickname=${u.nickname}, avatar=${u.avatar}',
            tag: 'batchUsersByJids',
          );
        }

        return users
            .where((u) => u.bareJid != null && u.bareJid!.isNotEmpty)
            .map((u) => (
                  uid: u.id, // id 是必需字段（系统账号为 0）
                  bareJid: u.bareJid!,
                  nickname: u.nickname ?? '',
                  avatar: (u.avatar?.isEmpty ?? true) ? null : u.avatar,
                  gender: u.gender,
                  isSystemAccount: u.isSystemAccount ?? false,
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
/// @deprecated 已迁移到 ImModuleManager，连接成功后自动触发数据同步
/// 保留此 Provider 仅为向后兼容
final triggerDataSyncProvider = FutureProvider<void>((ref) async {
  // v19: XmppStreamBridge 已迁移到 ImModuleManager，无需显式 watch
  final orchestrator = ref.read(dataSyncOrchestratorProvider);
  await orchestrator.startSync();
});

// ===========================================================================
// ImLifecycleCoordinator - 已删除
// ===========================================================================
// v19 重构：ImLifecycleCoordinator 的职责已迁移到 ImModuleManager
//
// 原职责分配：
// - XmppStreamBridge 初始化 → ImModuleManager.startReceiving()
// - 数据同步触发 → ImModuleManager.onConnected → DataSyncOrchestrator
// - 数据同步停止 → ImModuleManager.onDisconnected
// - 失败消息重试 → RetryManager（自动监听连接事件）
// - 数据库关闭 → ImModuleManager.dispose()
//
// 如需手动触发数据同步，请使用 dataSyncOrchestratorProvider
// ===========================================================================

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

// ===========================================================================
// 会话列表 MAM 预加载
// ===========================================================================

/// 已触发 MAM 同步的会话集合（内存级别，防止重复请求）
///
/// 用于会话列表可见时，为没有消息的群触发 MAM 同步
/// 会话切换或重新进入列表时不会重复触发
final _mamPreloadTriggeredProvider = StateProvider<Set<String>>((ref) => {});

/// 触发单个会话的 MAM 同步（用于会话列表预加载）
///
/// 功能：
/// - 会话列表中群聊可见且没有消息时，触发 MAM 同步拉取最新消息
/// - 防重复：同一个会话只触发一次
/// - 不阻塞 UI：异步执行
///
/// 用法（在 ConversationTile 中）：
/// ```dart
/// if (conversation.isGroup && conversation.lastMessage == null) {
///   ref.read(triggerConversationMamProvider(conversation.id));
/// }
/// ```
final triggerConversationMamProvider = Provider.family<void, String>((ref, conversationBareJid) {
  // 检查是否已触发过
  final triggered = ref.read(_mamPreloadTriggeredProvider);
  if (triggered.contains(conversationBareJid)) {
    return; // 已触发过，跳过
  }

  // 标记为已触发
  ref.read(_mamPreloadTriggeredProvider.notifier).update((state) => {...state, conversationBareJid});

  // 异步执行 MAM 同步
  Future(() async {
    try {
      final mamManager = ref.read(mamManagerProvider);
      final token = CancellationToken();

      imLog('📥 会话列表预加载 MAM: $conversationBareJid', tag: 'MamPreload');

      final result = await mamManager.fetchForConversations(
        [conversationBareJid],
        token,
        priority: false,
      );

      if (result.successCount > 0) {
        imLogSuccess('📥 预加载 MAM 成功: $conversationBareJid', tag: 'MamPreload');
      } else if (result.failureCount > 0) {
        imLogWarn('📥 预加载 MAM 失败: $conversationBareJid', tag: 'MamPreload');
      }
    } catch (e) {
      imLogWarn('📥 预加载 MAM 异常: $conversationBareJid - $e', tag: 'MamPreload');
    }
  });
});
