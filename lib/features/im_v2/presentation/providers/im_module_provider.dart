/// IM 模块 Provider
///
/// 提供 ImModuleManager 的 Riverpod Provider 集成
///
/// 架构说明：
/// - ImModuleManager 统一管理所有 IM 核心组件
/// - 工厂在此注入，ImModuleManager 内部自包含
/// - 逐步替代分散的组件 Provider
///
/// 使用方式：
/// ```dart
/// // 获取 ImModuleManager
/// final manager = ref.watch(imModuleManagerProvider);
///
/// // 初始化（只需业务参数）
/// await manager.initialize(ImModuleInitParams(
///   userId: 123,
///   userBareJid: 'user@domain',
/// ));
///
/// // 连接
/// await manager.connect(ImConnectParams(
///   fullJid: 'user@domain/mobile',
///   password: 'token',
///   websocketUrl: 'wss://...',
/// ));
/// ```
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:arise_edx/core/services/app_lifecycle_service.dart';
import 'package:arise_edx/features/im_v2/core/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/im_config.dart';
import 'package:arise_edx/features/im_v2/core/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/transient_state_manager.dart';
import 'package:arise_edx/features/im_v2/core/event_dispatcher.dart';

import 'package:arise_edx/features/im_v2/data/coordinators/im_module_manager.dart';
import 'package:arise_edx/features/im_v2/data/database/app_database.dart';
import 'package:arise_edx/features/im_v2/data/datasources/xmpp_connection.dart';
import 'package:arise_edx/features/im_v2/data/persistence/persistence_queue.dart';
import 'package:arise_edx/features/im_v2/data/receivers/message_receiver.dart';
import 'package:arise_edx/features/im_v2/data/receivers/presence_receiver.dart';
import 'package:arise_edx/features/im_v2/data/receivers/iq_receiver.dart';
import 'package:arise_edx/features/im_v2/data/coordinators/send_coordinator.dart';
import 'package:arise_edx/features/im_v2/data/coordinators/receipt_handler.dart';
import 'package:arise_edx/features/im_v2/data/coordinators/subscription_handler.dart';
import 'package:arise_edx/features/im_v2/data/coordinators/senders/roster_sender.dart';
import 'package:arise_edx/features/im_v2/data/outbound/message_serializer.dart';

import 'package:arise_edx/features/auth/di/auth_dependency_injection.dart'
    show authRemoteDatasourceProvider;

// ===========================================================================
// ImModuleManager Provider
// ===========================================================================

/// ImModuleManager 单例 Provider
///
/// 全局唯一的 IM 模块管理器，工厂在此注入
///
/// 设计原则：
/// - 工厂在构造时注入（一次性）
/// - initialize/connect 只需要业务参数
/// - ImModuleManager 内部自包含，知道如何创建组件
///
/// 注意：
/// - 这是单例，不会因用户切换而重建
/// - 用户切换通过调用 manager.shutdown() + manager.initialize() 处理
final imModuleManagerProvider = Provider<ImModuleManager>((ref) {
  final config = ImConfig.forCurrentEnvironment();

  // 获取全局生命周期服务
  final lifecycleService = ref.watch(appLifecycleServiceProvider);

  final manager = ImModuleManager(
    config: config,
    // 注入全局生命周期服务（共享，不需要自己创建和销毁）
    lifecycleService: lifecycleService,
    // 数据库工厂：创建 AppDatabase 并包装为 DatabaseDependencies
    databaseFactory: (int userId) async {
      imLog('ImModuleManager: 创建数据库 userId=$userId', tag: 'ImModule');
      final db = AppDatabase(userId: userId);

      // 创建 PersistenceQueue（需要 DAO 和其他依赖）
      // 注意：这里创建的是 ImModuleManager 内部使用的 PersistenceQueue
      // 与 Riverpod Provider 层的 persistenceQueueProvider 独立
      final persistenceQueue = PersistenceQueue.forImModule(db: db);

      return DatabaseDependencies(
        persistenceQueue: persistenceQueue,
        closeDatabase: () async {
          imLog('ImModuleManager: 关闭数据库 userId=$userId', tag: 'ImModule');
          await db.close();
        },
      );
    },
    // XmppConnection 工厂
    connectionFactory: ({
      required EventBus eventBus,
      required ImConfig config,
    }) {
      imLog('ImModuleManager: 创建 XmppConnection', tag: 'ImModule');
      return XmppConnection(eventBus: eventBus, config: config);
    },
    // Token 刷新回调（可选）
    getImTokenCallback: () async {
      final authDatasource = ref.read(authRemoteDatasourceProvider);
      final tokenResult = await authDatasource.getImToken();
      return tokenResult.token;
    },
  );

  ref.onDispose(() {
    manager.dispose();
  });

  return manager;
});

/// ImModuleManager 状态流 Provider
///
/// 监听模块状态变化
final imModuleStateProvider = StreamProvider<ImModuleState>((ref) {
  final manager = ref.watch(imModuleManagerProvider);
  return manager.stateStream;
});

/// ImModuleManager 健康状态 Provider
///
/// 获取当前健康状态（同步）
final imModuleHealthProvider = Provider<ImModuleHealth>((ref) {
  // 监听状态变化以触发重建
  ref.watch(imModuleStateProvider);
  final manager = ref.watch(imModuleManagerProvider);
  return manager.getHealth();
});

// ===========================================================================
// 组件访问 Provider（从 ImModuleManager 获取）
// ===========================================================================
// 这些 Provider 用于向后兼容，逐步迁移后可删除
// ===========================================================================

/// EventBus Provider（从 ImModuleManager 获取）
///
/// 注意：如果 ImModuleManager 未初始化，返回 null
/// 使用 imEventBusRequiredProvider 获取非空版本
final imEventBusProvider = Provider<EventBus?>((ref) {
  final manager = ref.watch(imModuleManagerProvider);
  return manager.eventBus;
});

/// EventBus Required Provider
///
/// 抛出异常如果未初始化
final imEventBusRequiredProvider = Provider<EventBus>((ref) {
  final eventBus = ref.watch(imEventBusProvider);
  if (eventBus == null) {
    throw StateError('ImModuleManager 未初始化，EventBus 不可用');
  }
  return eventBus;
});

/// XmppConnection Provider（从 ImModuleManager 获取）
final imXmppConnectionProvider = Provider<XmppConnection?>((ref) {
  final manager = ref.watch(imModuleManagerProvider);
  return manager.xmppConnection;
});

/// XmppConnection Required Provider
final imXmppConnectionRequiredProvider = Provider<XmppConnection>((ref) {
  final connection = ref.watch(imXmppConnectionProvider);
  if (connection == null) {
    throw StateError('ImModuleManager 未初始化，XmppConnection 不可用');
  }
  return connection;
});

/// PersistenceQueue Provider（从 ImModuleManager 获取）
final imPersistenceQueueProvider = Provider<PersistenceQueue?>((ref) {
  final manager = ref.watch(imModuleManagerProvider);
  return manager.persistenceQueue;
});

/// PersistenceQueue Required Provider
final imPersistenceQueueRequiredProvider = Provider<PersistenceQueue>((ref) {
  final queue = ref.watch(imPersistenceQueueProvider);
  if (queue == null) {
    throw StateError('ImModuleManager 未初始化，PersistenceQueue 不可用');
  }
  return queue;
});

/// TransientStateManager Provider（从 ImModuleManager 获取）
final imTransientStateManagerProvider = Provider<TransientStateManager?>((ref) {
  final manager = ref.watch(imModuleManagerProvider);
  return manager.transientStateManager;
});

/// EventDispatcher Provider（从 ImModuleManager 获取）
final imEventDispatcherProvider = Provider<EventDispatcher?>((ref) {
  final manager = ref.watch(imModuleManagerProvider);
  return manager.eventDispatcher;
});

/// MessageReceiver Provider（从 ImModuleManager 获取）
final imMessageReceiverProvider = Provider<MessageReceiver?>((ref) {
  final manager = ref.watch(imModuleManagerProvider);
  return manager.messageReceiver;
});

/// PresenceReceiver Provider（从 ImModuleManager 获取）
final imPresenceReceiverProvider = Provider<PresenceReceiver?>((ref) {
  final manager = ref.watch(imModuleManagerProvider);
  return manager.presenceReceiver;
});

/// IQReceiver Provider（从 ImModuleManager 获取）
final imIQReceiverProvider = Provider<IQReceiver?>((ref) {
  final manager = ref.watch(imModuleManagerProvider);
  return manager.iqReceiver;
});

// ===========================================================================
// 连接状态 Provider
// ===========================================================================

/// 已连接的 JID Provider
///
/// 返回当前已连接的 bare JID，未连接返回 null
final imConnectedJidProvider = Provider<String?>((ref) {
  // 监听状态变化
  ref.watch(imModuleStateProvider);
  final manager = ref.watch(imModuleManagerProvider);
  return manager.connectedJid;
});

/// 是否已连接 Provider
final isImConnectedProvider = Provider<bool>((ref) {
  // 监听状态变化
  ref.watch(imModuleStateProvider);
  final manager = ref.watch(imModuleManagerProvider);
  return manager.state == ImModuleState.connected;
});

/// 是否已初始化 Provider
final isImInitializedProvider = Provider<bool>((ref) {
  // 监听状态变化
  ref.watch(imModuleStateProvider);
  final manager = ref.watch(imModuleManagerProvider);
  return manager.state == ImModuleState.initialized ||
      manager.state == ImModuleState.connected ||
      manager.state == ImModuleState.disconnected ||
      manager.state == ImModuleState.connecting;
});

// ===========================================================================
// 发送层 Provider
// ===========================================================================

/// SendCoordinator Provider（从 ImModuleManager 获取）
final imSendCoordinatorProvider = Provider<SendCoordinator?>((ref) {
  final manager = ref.watch(imModuleManagerProvider);
  return manager.sendCoordinator;
});

/// SendCoordinator Required Provider
final imSendCoordinatorRequiredProvider = Provider<SendCoordinator>((ref) {
  final coordinator = ref.watch(imSendCoordinatorProvider);
  if (coordinator == null) {
    throw StateError('ImModuleManager 未初始化，SendCoordinator 不可用');
  }
  return coordinator;
});

/// MessageSerializer Provider（从 ImModuleManager 获取）
final imMessageSerializerProvider = Provider<MessageSerializer?>((ref) {
  final manager = ref.watch(imModuleManagerProvider);
  return manager.messageSerializer;
});

// ===========================================================================
// Sender 和 Handler Provider
// ===========================================================================

/// RosterSender Provider（从 ImModuleManager 获取）
final imRosterSenderProvider = Provider<RosterSender?>((ref) {
  final manager = ref.watch(imModuleManagerProvider);
  return manager.rosterSender;
});

/// RosterSender Required Provider
final imRosterSenderRequiredProvider = Provider<RosterSender>((ref) {
  final sender = ref.watch(imRosterSenderProvider);
  if (sender == null) {
    throw StateError('ImModuleManager 未初始化，RosterSender 不可用');
  }
  return sender;
});

/// ReceiptHandler Provider（从 ImModuleManager 获取）
final imReceiptHandlerProvider = Provider<ReceiptHandler?>((ref) {
  final manager = ref.watch(imModuleManagerProvider);
  return manager.receiptHandler;
});

/// SubscriptionHandler Provider（从 ImModuleManager 获取）
final imSubscriptionHandlerProvider = Provider<SubscriptionHandler?>((ref) {
  final manager = ref.watch(imModuleManagerProvider);
  return manager.subscriptionHandler;
});

/// 待处理订阅请求数量 Provider
///
/// 用于 UI 显示待处理的订阅请求数量
final imPendingSubscriptionCountProvider = Provider<int>((ref) {
  final handler = ref.watch(imSubscriptionHandlerProvider);
  return handler?.pendingCount ?? 0;
});
